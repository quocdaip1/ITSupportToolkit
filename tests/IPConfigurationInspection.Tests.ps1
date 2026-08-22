[CmdletBinding()]
param()

$projectRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $projectRoot 'src\IPConfigurationInspection\Execution\Get-IPConfigurationData.ps1')
. (Join-Path $projectRoot 'src\IPConfigurationInspection\Conversion\Convert-PrefixLengthToSubnetMask.ps1')
. (Join-Path $projectRoot 'src\IPConfigurationInspection\Correlation\Join-IPConfigurationData.ps1')
. (Join-Path $projectRoot 'src\IPConfigurationInspection\Analysis\Get-IPv4ConfigurationInterpretation.ps1')

$script:Passed = 0
$script:Failed = 0

function Assert-Equal {
    param([string]$Name, [AllowNull()][object]$Actual, [AllowNull()][object]$Expected)
    if ($Actual -eq $Expected) {
        Write-Output "PASS: $Name"
        $script:Passed++
    }
    else {
        Write-Output "FAIL: $Name (expected '$Expected', got '$Actual')"
        $script:Failed++
    }
}

function Assert-Contains {
    param([string]$Name, [AllowNull()][string]$Actual, [string]$ExpectedText)
    if ($Actual -like "*$ExpectedText*") {
        Write-Output "PASS: $Name"
        $script:Passed++
    }
    else {
        Write-Output "FAIL: $Name (missing '$ExpectedText')"
        $script:Failed++
    }
}

function Assert-Throws {
    param([string]$Name, [scriptblock]$Action)
    try {
        & $Action
        Write-Output "FAIL: $Name (expected an error)"
        $script:Failed++
    }
    catch {
        Write-Output "PASS: $Name"
        $script:Passed++
    }
}

foreach ($case in @(
    @{ Prefix = 0; Mask = '0.0.0.0' },
    @{ Prefix = 8; Mask = '255.0.0.0' },
    @{ Prefix = 16; Mask = '255.255.0.0' },
    @{ Prefix = 24; Mask = '255.255.255.0' },
    @{ Prefix = 25; Mask = '255.255.255.128' },
    @{ Prefix = 26; Mask = '255.255.255.192' },
    @{ Prefix = 31; Mask = '255.255.255.254' },
    @{ Prefix = 32; Mask = '255.255.255.255' }
)) {
    Assert-Equal "Prefix /$($case.Prefix) conversion" (Convert-PrefixLengthToSubnetMask $case.Prefix) $case.Mask
}
Assert-Throws 'Prefix below zero is rejected' { Convert-PrefixLengthToSubnetMask -1 }
Assert-Throws 'Prefix above 32 is rejected' { Convert-PrefixLengthToSubnetMask 33 }

$cimRawResult = Invoke-IPConfigurationReadOnlyQuery `
    -Name 'CimNetworkAdapterConfiguration' `
    -Command 'Simulated read-only CIM query' `
    -Query {
        [PSCustomObject]@{
            Index               = 7
            InterfaceIndex      = 12
            Description         = 'Test Ethernet Adapter'
            DHCPEnabled         = $true
            DHCPServer          = '192.168.1.1'
            DHCPLeaseObtained   = '20260822080000.000000+420'
            DHCPLeaseExpires    = '20260823080000.000000+420'
            UnrelatedProperty   = 'Must not replace the explicit debug fields'
        }
    } `
    -RawProperties @('Index', 'InterfaceIndex', 'Description', 'DHCPEnabled', 'DHCPServer', 'DHCPLeaseObtained', 'DHCPLeaseExpires')

foreach ($requiredCimProperty in @('Index', 'InterfaceIndex', 'Description', 'DHCPEnabled', 'DHCPServer', 'DHCPLeaseObtained', 'DHCPLeaseExpires')) {
    Assert-Contains "Raw CIM output displays $requiredCimProperty" $cimRawResult.RawOutput $requiredCimProperty
}
Assert-Contains 'Raw CIM output distinguishes Index value' $cimRawResult.RawOutput '7'
Assert-Contains 'Raw CIM output distinguishes InterfaceIndex value' $cimRawResult.RawOutput '12'

foreach ($case in @(
    @{ Address = '10.20.30.40'; Type = 'Private IPv4' },
    @{ Address = '172.16.0.1'; Type = 'Private IPv4' },
    @{ Address = '172.31.255.254'; Type = 'Private IPv4' },
    @{ Address = '172.15.1.1'; Type = 'Other IPv4' },
    @{ Address = '172.32.1.1'; Type = 'Other IPv4' },
    @{ Address = '192.168.10.20'; Type = 'Private IPv4' },
    @{ Address = '169.254.0.1'; Type = 'APIPA' },
    @{ Address = '169.254.255.254'; Type = 'APIPA' },
    @{ Address = '169.253.255.254'; Type = 'Other IPv4' },
    @{ Address = 'not-an-address'; Type = 'Invalid IPv4' }
)) {
    Assert-Equal "IPv4 type: $($case.Address)" (Get-IPv4AddressType $case.Address) $case.Type
}

$noGateway = Get-DefaultRouteFinding -Routes @()
Assert-Equal 'No routes means missing gateway' $noGateway.Finding 'Missing Default Gateway'

$oneGateway = Get-DefaultRouteFinding -Routes @(
    [PSCustomObject]@{ NextHop = '192.168.1.1'; RouteMetric = 0; InterfaceMetric = 25; Protocol = 'Dhcp' }
)
Assert-Equal 'One usable route means gateway configured' $oneGateway.Finding 'Gateway configured'
Assert-Equal 'One gateway evidence preserved' $oneGateway.Routes.Count 1

$twoGateways = Get-DefaultRouteFinding -Routes @(
    [PSCustomObject]@{ NextHop = '192.168.1.1'; RouteMetric = 0; InterfaceMetric = 25; Protocol = 'Dhcp' },
    [PSCustomObject]@{ NextHop = '192.168.1.254'; RouteMetric = 50; InterfaceMetric = 25; Protocol = 'NetMgmt' }
)
Assert-Equal 'Two usable gateways detected' $twoGateways.Finding 'Multiple Default Gateways detected'
Assert-Equal 'Both gateway routes preserved' $twoGateways.Routes.Count 2
Assert-Equal 'Second route metric preserved' $twoGateways.Routes[1].RouteMetric 50
Assert-Equal 'Second route protocol preserved' $twoGateways.Routes[1].Protocol 'NetMgmt'

$mixedGateways = Get-DefaultRouteFinding -Routes @(
    [PSCustomObject]@{ NextHop = '0.0.0.0'; RouteMetric = 0; InterfaceMetric = 25; Protocol = 'Local' },
    [PSCustomObject]@{ NextHop = '192.168.1.1'; RouteMetric = 0; InterfaceMetric = 25; Protocol = 'Dhcp' }
)
Assert-Equal 'Unusable plus usable route is gateway configured' $mixedGateways.Finding 'Gateway configured'
Assert-Equal 'Unusable route remains as evidence' $mixedGateways.Routes.Count 2
Assert-Equal 'Zero next hop marked unusable' $mixedGateways.Routes[0].Usable $false
Assert-Equal 'Real next hop marked usable' $mixedGateways.Routes[1].Usable $true

$dhcpEnabled = Get-DhcpFinding `
    -InterfaceRecords @([PSCustomObject]@{ Dhcp = 'Enabled' }) `
    -CimRecords @([PSCustomObject]@{ DHCPEnabled = $true; DHCPServer = '192.168.1.1'; DHCPLeaseObtained = '20260822080000.000000+420'; DHCPLeaseExpires = '20260823080000.000000+420' })
Assert-Equal 'DHCP enabled state' $dhcpEnabled.State 'DHCP enabled'
Assert-Equal 'DHCP server preserved' $dhcpEnabled.LeaseRecords[0].DHCPServer '192.168.1.1'
Assert-Contains 'DHCP enabled is not success' $dhcpEnabled.Interpretation 'does not prove'

$dhcpDisabled = Get-DhcpFinding `
    -InterfaceRecords @([PSCustomObject]@{ Dhcp = 'Disabled' }) `
    -CimRecords @([PSCustomObject]@{ DHCPEnabled = $false; DHCPServer = $null; DHCPLeaseObtained = $null; DHCPLeaseExpires = $null })
Assert-Equal 'DHCP disabled state' $dhcpDisabled.State 'DHCP disabled'

$dhcpConflict = Get-DhcpFinding `
    -InterfaceRecords @([PSCustomObject]@{ Dhcp = 'Enabled' }) `
    -CimRecords @([PSCustomObject]@{ DHCPEnabled = $false })
Assert-Equal 'Conflicting DHCP evidence' $dhcpConflict.State 'Conflicting DHCP data'

$adapter12 = [PSCustomObject]@{ Name = 'Ethernet'; InterfaceDescription = 'Physical adapter'; InterfaceIndex = 12; Category = 'Physical Ethernet'; Status = 'Up' }
$adapter24 = [PSCustomObject]@{ Name = 'Wi-Fi'; InterfaceDescription = 'Wireless adapter'; InterfaceIndex = 24; Category = 'Physical Wi-Fi'; Status = 'Up' }
$sources = @(
    [PSCustomObject]@{ Name = 'NetIPAddress'; Records = @(
        [PSCustomObject]@{ InterfaceIndex = 12; IPAddress = '192.168.1.20'; PrefixLength = 24; AddressState = 'Preferred'; PrefixOrigin = 'Dhcp'; SuffixOrigin = 'Dhcp'; SkipAsSource = $false },
        [PSCustomObject]@{ InterfaceIndex = 24; IPAddress = '10.0.0.20'; PrefixLength = 24; AddressState = 'Preferred'; PrefixOrigin = 'Dhcp'; SuffixOrigin = 'Dhcp'; SkipAsSource = $false }
    ) },
    [PSCustomObject]@{ Name = 'NetIPInterface'; Records = @(
        [PSCustomObject]@{ InterfaceIndex = 12; Dhcp = 'Enabled'; ConnectionState = 'Connected' },
        [PSCustomObject]@{ InterfaceIndex = 24; Dhcp = 'Enabled'; ConnectionState = 'Connected' }
    ) },
    [PSCustomObject]@{ Name = 'NetRoute'; Records = @(
        [PSCustomObject]@{ InterfaceIndex = 12; NextHop = '192.168.1.1' },
        [PSCustomObject]@{ InterfaceIndex = 24; NextHop = '10.0.0.1' }
    ) },
    [PSCustomObject]@{ Name = 'DnsClientServerAddress'; Records = @(
        [PSCustomObject]@{ InterfaceIndex = 12; ServerAddresses = @('192.168.1.1') },
        [PSCustomObject]@{ InterfaceIndex = 24; ServerAddresses = @('10.0.0.1') }
    ) },
    [PSCustomObject]@{ Name = 'CimNetworkAdapterConfiguration'; Records = @(
        [PSCustomObject]@{ InterfaceIndex = 12; DHCPEnabled = $true; DHCPServer = '192.168.1.1' },
        [PSCustomObject]@{ InterfaceIndex = 24; DHCPEnabled = $true; DHCPServer = '10.0.0.1' }
    ) }
)
$joined = @(Join-IPConfigurationData -ConnectedPhysicalAdapters @($adapter12, $adapter24) -Sources $sources)
Assert-Equal 'Two connected physical adapters remain separate' $joined.Count 2
Assert-Equal 'InterfaceIndex 12 gets only its address' $joined[0].AddressRecords[0].IPAddress '192.168.1.20'
Assert-Equal 'InterfaceIndex 24 gets only its address' $joined[1].AddressRecords[0].IPAddress '10.0.0.20'
Assert-Equal 'InterfaceIndex 12 gets only its DHCP server' $joined[0].CimRecords[0].DHCPServer '192.168.1.1'
Assert-Equal 'InterfaceIndex 24 gets only its DHCP server' $joined[1].CimRecords[0].DHCPServer '10.0.0.1'

function New-CorrelatedAddressTestAdapter {
    param([object[]]$AddressRecords)
    [PSCustomObject]@{
        InterfaceAlias = 'Ethernet'; InterfaceDescription = 'Test'; InterfaceIndex = 12
        AdapterCategory = 'Physical Ethernet'; AdapterStatus = 'Up'
        AddressRecords = $AddressRecords
        InterfaceRecords = @([PSCustomObject]@{ Dhcp = 'Enabled'; ConnectionState = 'Connected' })
        DefaultRouteRecords = @(); DnsRecords = @(); CimRecords = @()
    }
}

$addressOne = [PSCustomObject]@{ IPAddress = '192.168.1.20'; PrefixLength = 24; AddressState = 'Preferred'; PrefixOrigin = 'Manual'; SuffixOrigin = 'Manual'; SkipAsSource = $false }
$addressTwo = [PSCustomObject]@{ IPAddress = '192.168.1.21'; PrefixLength = 24; AddressState = 'Preferred'; PrefixOrigin = 'Manual'; SuffixOrigin = 'Manual'; SkipAsSource = $true }
$analysisA = Get-IPv4ConfigurationAnalysis (New-CorrelatedAddressTestAdapter @($addressOne, $addressTwo))
$analysisB = Get-IPv4ConfigurationAnalysis (New-CorrelatedAddressTestAdapter @($addressTwo, $addressOne))
Assert-Equal 'Multiple address finding order A' $analysisA.AddressFinding 'Multiple IPv4 addresses detected on this interface.'
Assert-Equal 'Multiple address finding order B' $analysisB.AddressFinding 'Multiple IPv4 addresses detected on this interface.'
Assert-Equal 'All addresses preserved order A' $analysisA.Addresses.Count 2
Assert-Equal 'All addresses preserved order B' $analysisB.Addresses.Count 2
Assert-Equal 'Address set unchanged when order changes' (($analysisA.Addresses.IPAddress | Sort-Object) -join ',') (($analysisB.Addresses.IPAddress | Sort-Object) -join ',')
Assert-Equal 'SkipAsSource evidence preserved' (@($analysisA.Addresses | Where-Object SkipAsSource -EQ $true).Count) 1

$privateText = $analysisA.Addresses[0].Interpretation
Assert-Contains 'Private address required wording' $privateText 'Private IPv4 address detected'
Assert-Contains 'Private address validity limitation' $privateText 'Valid format != correct network configuration.'
foreach ($forbiddenConclusion in @('Network healthy', 'IP correct', 'Internet working')) {
    Assert-Equal "Private address excludes conclusion: $forbiddenConclusion" ($privateText -match [regex]::Escape($forbiddenConclusion)) $false
}

$apipaRecord = [PSCustomObject]@{ IPAddress = '169.254.42.10'; PrefixLength = 16; AddressState = 'Preferred'; PrefixOrigin = 'WellKnown'; SuffixOrigin = 'Link'; SkipAsSource = $false }
$apipaAnalysis = Get-IPv4ConfigurationAnalysis (New-CorrelatedAddressTestAdapter @($apipaRecord))
Assert-Equal 'APIPA analysis classification' $apipaAnalysis.Addresses[0].AddressType 'APIPA'
Assert-Contains 'APIPA evidence includes range' $apipaAnalysis.Addresses[0].Interpretation '169.254.0.0/16'

$missingAddressAnalysis = Get-IPv4ConfigurationAnalysis (New-CorrelatedAddressTestAdapter @())
Assert-Equal 'Missing IPv4 address finding' $missingAddressAnalysis.AddressFinding 'Missing IPv4 address'

$sourceFiles = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\IPConfigurationInspection') -Filter '*.ps1' -Recurse
$sourceText = ($sourceFiles | Get-Content) -join "`n"
foreach ($forbiddenCommand in @(
    'Test-Connection', 'Test-NetConnection', 'Resolve-DnsName',
    'ipconfig /renew', 'ipconfig /release', 'Restart-NetAdapter',
    'Enable-NetAdapter', 'Disable-NetAdapter', 'Set-NetIPInterface',
    'New-NetIPAddress', 'Remove-NetIPAddress', 'Set-DnsClientServerAddress'
)) {
    Assert-Equal "V0.2 source excludes command: $forbiddenCommand" ($sourceText -match [regex]::Escape($forbiddenCommand)) $false
}

Write-Output "`nTests passed: $script:Passed"
Write-Output "Tests failed: $script:Failed"
if ($script:Failed -gt 0) {
    throw "$script:Failed test(s) failed."
}
