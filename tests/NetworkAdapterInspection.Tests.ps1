[CmdletBinding()]
param()

$projectRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $projectRoot 'src\NetworkAdapterInspection\Classification\Get-NetworkAdapterCategory.ps1')
. (Join-Path $projectRoot 'src\NetworkAdapterInspection\Analysis\Get-PhysicalAdapterInterpretation.ps1')

$script:Passed = 0
$script:Failed = 0

function Assert-Equal {
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()][object]$Actual,
        [AllowNull()][object]$Expected
    )

    if ($Actual -eq $Expected) {
        Write-Output "PASS: $Name"
        $script:Passed++
        return
    }

    Write-Output "FAIL: $Name (expected '$Expected', got '$Actual')"
    $script:Failed++
}

function Assert-Contains {
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()][string]$Actual,
        [Parameter(Mandatory)][string]$ExpectedText
    )

    if ($Actual -like "*$ExpectedText*") {
        Write-Output "PASS: $Name"
        $script:Passed++
        return
    }

    Write-Output "FAIL: $Name (missing '$ExpectedText')"
    $script:Failed++
}

function New-TestAdapter {
    param(
        [string]$Name = 'Test Adapter',
        [string]$InterfaceDescription = 'Test Adapter',
        [AllowNull()][object]$HardwareInterface = $null,
        [AllowNull()][object]$Virtual = $null,
        [AllowNull()][string]$MediaType = $null,
        [AllowNull()][string]$PhysicalMediaType = $null
    )

    [PSCustomObject]@{
        Name                 = $Name
        InterfaceDescription = $InterfaceDescription
        HardwareInterface    = $HardwareInterface
        Virtual              = $Virtual
        MediaType            = $MediaType
        PhysicalMediaType    = $PhysicalMediaType
    }
}

$ethernet = New-TestAdapter -Name 'Ethernet' -InterfaceDescription 'Intel(R) Ethernet Connection' -HardwareInterface $true -Virtual $false -MediaType '802.3' -PhysicalMediaType '802.3'
Assert-Equal 'Physical Ethernet classification' (Get-NetworkAdapterCategory $ethernet).Category 'Physical Ethernet'

$wifi = New-TestAdapter -Name 'Wi-Fi' -InterfaceDescription 'Intel(R) Wi-Fi 6 AX201' -HardwareInterface $true -Virtual $false -MediaType 'Native 802.11' -PhysicalMediaType 'Native 802.11'
Assert-Equal 'Physical Wi-Fi classification' (Get-NetworkAdapterCategory $wifi).Category 'Physical Wi-Fi'

$wan = New-TestAdapter -Name 'Local Area Connection' -InterfaceDescription 'WAN Miniport (IKEv2)'
Assert-Equal 'WAN Miniport classification' (Get-NetworkAdapterCategory $wan).Category 'Virtual / Tunnel / WAN Miniport'

$hyperV = New-TestAdapter -Name 'vEthernet (Default Switch)' -InterfaceDescription 'Hyper-V Virtual Ethernet Adapter' -HardwareInterface $false -Virtual $true -MediaType '802.3'
Assert-Equal 'Hyper-V classification' (Get-NetworkAdapterCategory $hyperV).Category 'Virtual / Tunnel / WAN Miniport'

$vpn = New-TestAdapter -Name 'Work VPN' -InterfaceDescription 'WireGuard Tunnel' -HardwareInterface $false -Virtual $true
Assert-Equal 'VPN tunnel classification' (Get-NetworkAdapterCategory $vpn).Category 'Virtual / Tunnel / WAN Miniport'

$unknownUsb = New-TestAdapter -Name 'USB Network' -InterfaceDescription 'Generic USB Network Adapter' -HardwareInterface $true -Virtual $false -MediaType 'Unknown' -PhysicalMediaType 'Unspecified'
$unknownUsbResult = Get-NetworkAdapterCategory $unknownUsb
Assert-Equal 'Unknown USB adapter classification' $unknownUsbResult.Category 'Unknown / Unclassified'
Assert-Equal 'Unknown USB adapter message' $unknownUsbResult.Message 'Not enough evidence to confidently classify this adapter.'

$ambiguous = New-TestAdapter -Name 'Adapter 7' -InterfaceDescription 'Generic Network Device'
$ambiguousResult = Get-NetworkAdapterCategory $ambiguous
Assert-Equal 'Ambiguous adapter classification' $ambiguousResult.Category 'Unknown / Unclassified'
Assert-Equal 'Ambiguous adapter must not become Virtual' ($ambiguousResult.Category -eq 'Virtual / Tunnel / WAN Miniport') $false
Assert-Equal 'Ambiguous adapter must not become Ethernet' ($ambiguousResult.Category -eq 'Physical Ethernet') $false
Assert-Equal 'Ambiguous adapter must not become Wi-Fi' ($ambiguousResult.Category -eq 'Physical Wi-Fi') $false

$conflicting = New-TestAdapter -Name 'Conflicting Adapter' -InterfaceDescription 'Generic Adapter' -HardwareInterface $true -Virtual $true -MediaType 'Native 802.11'
Assert-Equal 'Conflicting evidence classification' (Get-NetworkAdapterCategory $conflicting).Category 'Unknown / Unclassified'

$virtualEthernetMedia = New-TestAdapter -Name 'Software Adapter' -InterfaceDescription 'Test Virtual Interface' -HardwareInterface $false -Virtual $true -MediaType '802.3'
Assert-Equal 'Virtual 802.3 must not become physical Ethernet' (Get-NetworkAdapterCategory $virtualEthernetMedia).Category 'Virtual / Tunnel / WAN Miniport'

# Real-machine regression: Bluetooth PAN can report Ethernet media even though
# Windows identifies it as a virtual, non-hardware interface. MediaType alone
# must never make this adapter a physical Ethernet adapter.
$bluetoothPan = New-TestAdapter -Name 'Bluetooth Network Connection' -InterfaceDescription 'Bluetooth Device (Personal Area Network)' -HardwareInterface $false -Virtual $true -MediaType '802.3' -PhysicalMediaType 'BlueTooth'
$bluetoothPanResult = Get-NetworkAdapterCategory $bluetoothPan
Assert-Equal 'Bluetooth PAN classification' $bluetoothPanResult.Category 'Virtual / Tunnel / WAN Miniport'
Assert-Equal 'Bluetooth PAN 802.3 must not become physical Ethernet' ($bluetoothPanResult.Category -eq 'Physical Ethernet') $false

$upText = Get-PhysicalAdapterInterpretation -Category 'Physical Ethernet' -Status 'Up'
foreach ($requiredLimit in @('valid IP configuration', 'DHCP success', 'gateway reachability', 'DNS resolution', 'Internet connectivity')) {
    Assert-Contains "Up interpretation includes '$requiredLimit'" $upText $requiredLimit
}

$disconnectedText = Get-PhysicalAdapterInterpretation -Category 'Physical Ethernet' -Status 'Disconnected'
Assert-Contains 'Disconnected Ethernet interpretation' $disconnectedText 'cable, dock, and switch port'

$disabledText = Get-PhysicalAdapterInterpretation -Category 'Physical Wi-Fi' -Status 'Disabled'
Assert-Contains 'Disabled interpretation is report-only' $disabledText 'does not enable or modify'

$sourceFiles = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\NetworkAdapterInspection') -Filter '*.ps1' -Recurse
$sourceText = ($sourceFiles | Get-Content) -join "`n"
foreach ($forbiddenCommand in @(
    'Enable-NetAdapter',
    'Disable-NetAdapter',
    'Restart-NetAdapter',
    'Set-NetIPInterface',
    'New-NetIPAddress',
    'Remove-NetIPAddress',
    'Set-DnsClientServerAddress',
    'netsh winsock reset',
    'netsh int ip reset',
    'ipconfig /release',
    'ipconfig /renew'
)) {
    Assert-Equal "Source excludes repair command: $forbiddenCommand" ($sourceText -match [regex]::Escape($forbiddenCommand)) $false
}

Write-Output "`nTests passed: $script:Passed"
Write-Output "Tests failed: $script:Failed"

if ($script:Failed -gt 0) {
    throw "$script:Failed test(s) failed."
}
