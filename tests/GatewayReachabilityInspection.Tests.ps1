[CmdletBinding()]
param()

$projectRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $projectRoot 'src\GatewayReachabilityInspection\Execution\Invoke-GatewayIcmpProbe.ps1')
. (Join-Path $projectRoot 'src\GatewayReachabilityInspection\Correlation\Join-GatewayReachabilityData.ps1')
. (Join-Path $projectRoot 'src\GatewayReachabilityInspection\Analysis\Get-GatewayReachabilityInterpretation.ps1')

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

function New-AddressEvidence {
    param([string]$IPAddress, [AllowNull()][object]$PrefixLength)
    [PSCustomObject]@{ IPAddress = $IPAddress; PrefixLength = $PrefixLength }
}

function Assert-SubnetRelationship {
    param([string]$Name, [string]$Gateway, [object[]]$Addresses, [string]$Expected)
    $actual = Get-GatewaySubnetRelationship -Gateway $Gateway -InterfaceAddresses $Addresses
    Assert-Equal $Name $actual.Classification $Expected
}

Assert-SubnetRelationship 'Gateway inside /24' '192.168.1.1' @((New-AddressEvidence '192.168.1.99' 24)) 'On-link gateway candidate'
Assert-SubnetRelationship 'Gateway outside /24' '192.168.10.1' @((New-AddressEvidence '192.168.1.99' 24)) 'Off-subnet gateway candidate'
Assert-SubnetRelationship 'Gateway inside /16 boundary' '10.20.255.254' @((New-AddressEvidence '10.20.5.10' 16)) 'On-link gateway candidate'
Assert-SubnetRelationship 'Gateway outside /16 boundary' '10.21.0.1' @((New-AddressEvidence '10.20.5.10' 16)) 'Off-subnet gateway candidate'
Assert-SubnetRelationship 'Gateway inside /25 boundary' '192.168.1.254' @((New-AddressEvidence '192.168.1.130' 25)) 'On-link gateway candidate'
Assert-SubnetRelationship 'Gateway outside /25 boundary' '192.168.1.126' @((New-AddressEvidence '192.168.1.130' 25)) 'Off-subnet gateway candidate'

$multipleWithMatch = @(
    (New-AddressEvidence '192.168.1.99' 24),
    (New-AddressEvidence '10.20.30.40' 24)
)
Assert-SubnetRelationship 'Multiple addresses match one subnet' '10.20.30.1' $multipleWithMatch 'On-link gateway candidate'
Assert-SubnetRelationship 'Multiple addresses match one subnet in reverse order' '10.20.30.1' @($multipleWithMatch[1], $multipleWithMatch[0]) 'On-link gateway candidate'

$multipleNoMatch = @(
    (New-AddressEvidence '192.168.1.99' 24),
    (New-AddressEvidence '10.20.30.40' 24)
)
Assert-SubnetRelationship 'Multiple addresses match no subnet' '172.16.1.1' $multipleNoMatch 'Off-subnet gateway candidate'
Assert-SubnetRelationship 'No-match result is address-order independent' '172.16.1.1' @($multipleNoMatch[1], $multipleNoMatch[0]) 'Off-subnet gateway candidate'
Assert-SubnetRelationship 'Missing prefix is ambiguous' '192.168.1.1' @((New-AddressEvidence '192.168.1.99' $null)) 'Ambiguous / cannot determine'
Assert-SubnetRelationship 'Prefix below zero is ambiguous' '192.168.1.1' @((New-AddressEvidence '192.168.1.99' -1)) 'Ambiguous / cannot determine'
Assert-SubnetRelationship 'Prefix above 32 is ambiguous' '192.168.1.1' @((New-AddressEvidence '192.168.1.99' 33)) 'Ambiguous / cannot determine'
Assert-SubnetRelationship 'Invalid IPv4 is ambiguous' '192.168.1.1' @((New-AddressEvidence 'invalid' 24)) 'Ambiguous / cannot determine'
Assert-SubnetRelationship 'No IPv4 records is ambiguous' '192.168.1.1' @() 'Ambiguous / cannot determine'
Assert-SubnetRelationship 'Nonmatch plus unevaluable is ambiguous' '192.168.1.1' @((New-AddressEvidence '10.0.0.10' 24), (New-AddressEvidence 'invalid' 24)) 'Ambiguous / cannot determine'
Assert-SubnetRelationship 'Valid match wins while invalid evidence is preserved' '192.168.1.1' @((New-AddressEvidence 'invalid' 24), (New-AddressEvidence '192.168.1.99' 24)) 'On-link gateway candidate'

function New-NeighborRecord {
    param([string]$State, [AllowNull()][string]$LinkLayerAddress = 'AA-BB-CC-DD-EE-FF')
    [PSCustomObject]@{ State = $State; LinkLayerAddress = $LinkLayerAddress; IPAddress = '192.168.1.1'; InterfaceIndex = 12 }
}

foreach ($case in @(
    @{ State = 'Reachable'; Expected = 'RECENTLY_CONFIRMED' },
    @{ State = 'Stale'; Expected = 'CACHED_OR_TRANSITIONAL' },
    @{ State = 'Delay'; Expected = 'CACHED_OR_TRANSITIONAL' },
    @{ State = 'Probe'; Expected = 'CACHED_OR_TRANSITIONAL' },
    @{ State = 'Permanent'; Expected = 'CONFIGURED_ONLY' },
    @{ State = 'Incomplete'; Expected = 'NEGATIVE_OR_UNUSABLE' },
    @{ State = 'Unreachable'; Expected = 'NEGATIVE_OR_UNUSABLE' },
    @{ State = 'FutureState'; Expected = 'AMBIGUOUS' }
)) {
    Assert-Equal "Neighbor strength: $($case.State)" (Get-NeighborEvidenceStrength (New-NeighborRecord $case.State)) $case.Expected
}
Assert-Equal 'Missing neighbor record is unusable' (Get-NeighborEvidenceStrength $null) 'NEGATIVE_OR_UNUSABLE'
Assert-Equal 'Missing MAC is unusable' (Get-NeighborEvidenceStrength (New-NeighborRecord 'Reachable' $null)) 'NEGATIVE_OR_UNUSABLE'
Assert-Equal 'All-zero MAC is unusable' (Get-NeighborEvidenceStrength (New-NeighborRecord 'Reachable' '00-00-00-00-00-00')) 'NEGATIVE_OR_UNUSABLE'

$attempts = @(
    [PSCustomObject]@{ Succeeded = $true; ResponseTimeMilliseconds = 1 },
    [PSCustomObject]@{ Succeeded = $true; ResponseTimeMilliseconds = 2 },
    [PSCustomObject]@{ Succeeded = $false; ErrorMessage = 'Timed out' }
)
$icmpSummary = Get-IcmpProbeSummary -Attempts $attempts
Assert-Equal 'ICMP attempt count' $icmpSummary.AttemptCount 3
Assert-Equal 'ICMP success count' $icmpSummary.SuccessCount 2
Assert-Equal 'ICMP failure count' $icmpSummary.FailureCount 1
Assert-Equal 'ICMP packet loss calculation' $icmpSummary.PacketLossPercent 33.33

$analysisOne = [PSCustomObject]@{
    InterfaceAlias = 'Ethernet'; InterfaceDescription = 'Physical'; InterfaceIndex = 12; AdapterCategory = 'Physical Ethernet'
    Addresses = @((New-AddressEvidence '192.168.1.99' 24))
    DefaultRouteFinding = [PSCustomObject]@{ UsableRoutes = @(
        [PSCustomObject]@{ NextHop = '192.168.1.1'; RouteMetric = 0; InterfaceMetric = 25; Protocol = 'Dhcp'; Usable = $true },
        [PSCustomObject]@{ NextHop = '192.168.1.1'; RouteMetric = 50; InterfaceMetric = 25; Protocol = 'NetMgmt'; Usable = $true },
        [PSCustomObject]@{ NextHop = '192.168.1.254'; RouteMetric = 10; InterfaceMetric = 25; Protocol = 'Manual'; Usable = $true }
    ) }
}
$targets = @(Get-GatewayProbeTargets -IPConfigurationAnalyses @($analysisOne))
Assert-Equal 'Duplicate gateway routes produce two unique targets total' $targets.Count 2
$gatewayOneTarget = $targets | Where-Object Gateway -EQ '192.168.1.1'
Assert-Equal 'Duplicate gateway probed once' @($gatewayOneTarget).Count 1
Assert-Equal 'Duplicate gateway preserves both route records' $gatewayOneTarget.Routes.Count 2
Assert-Equal 'Empty analyses produce no gateway target' @(Get-GatewayProbeTargets -IPConfigurationAnalyses @()).Count 0

# PowerShell 5.1 unwraps a single pipeline result into a scalar. V0.3 must
# normalize the target collection before any .Count-based control flow.
$zeroTargets = Get-GatewayProbeTargets -IPConfigurationAnalyses @()
$zeroTargets = @($zeroTargets)
$zeroNeighborPathExecuted = $false
if ($zeroTargets.Count -gt 0) {
    $zeroNeighborPathExecuted = $true
}
Assert-Equal 'Zero targets normalize to Object[] count zero' $zeroTargets.Count 0
Assert-Equal 'Zero targets do not execute neighbor path' $zeroNeighborPathExecuted $false

$singleGatewayAnalysis = [PSCustomObject]@{
    InterfaceAlias = 'Wi-Fi'; InterfaceDescription = 'Physical Wi-Fi'; InterfaceIndex = 12; AdapterCategory = 'Physical Wi-Fi'
    Addresses = @((New-AddressEvidence '192.168.1.99' 24))
    DefaultRouteFinding = [PSCustomObject]@{ UsableRoutes = @(
        [PSCustomObject]@{ NextHop = '192.168.1.1'; RouteMetric = 0; InterfaceMetric = 50; Protocol = 'NetMgmt'; Usable = $true }
    ) }
}
$singleTargetScalar = Get-GatewayProbeTargets -IPConfigurationAnalyses @($singleGatewayAnalysis)
Assert-Equal 'PowerShell 5.1 single target begins as PSCustomObject scalar' ($singleTargetScalar -is [PSCustomObject]) $true
$singleTargets = @($singleTargetScalar)
Assert-Equal 'Single PSCustomObject normalizes to one-element Object[]' $singleTargets.Count 1
Assert-Equal 'Single usable gateway target is preserved' $singleTargets[0].Key '12|192.168.1.1'

$singleNeighborPathExecuted = $false
$singleCorrelationPathExecuted = $false
$singleJoinedResults = @()
if ($singleTargets.Count -gt 0) {
    $singleNeighborPathExecuted = $true
    $singleNeighborData = [PSCustomObject]@{
        Error = $null
        Records = @([PSCustomObject]@{
            InterfaceIndex = 12
            IPAddress = '192.168.1.1'
            LinkLayerAddress = 'AA-BB-CC-DD-EE-FF'
            State = 'Reachable'
        })
    }
    $singleProbeResults = @([PSCustomObject]@{
        Key = '12|192.168.1.1'
        IcmpSummary = [PSCustomObject]@{
            AttemptCount = 3; SuccessCount = 3; FailureCount = 0; PacketLossPercent = 0; Attempts = @()
        }
    })
    $singleJoinedResults = @(Join-GatewayReachabilityData -Targets $singleTargets -ProbeResults $singleProbeResults -NeighborData $singleNeighborData)
    $singleCorrelationPathExecuted = $true
}
Assert-Equal 'Single target executes neighbor path' $singleNeighborPathExecuted $true
Assert-Equal 'Single target executes gateway correlation path' $singleCorrelationPathExecuted $true
Assert-Equal 'Single target produces one correlated result' $singleJoinedResults.Count 1

$multipleTargets = Get-GatewayProbeTargets -IPConfigurationAnalyses @($analysisOne)
$multipleTargets = @($multipleTargets)
Assert-Equal 'Multiple targets normalize to expected count' $multipleTargets.Count 2
Assert-Equal 'Multiple target key one is preserved' (@($multipleTargets.Key) -contains '12|192.168.1.1') $true
Assert-Equal 'Multiple target key two is preserved' (@($multipleTargets.Key) -contains '12|192.168.1.254') $true

$startSource = Get-Content -LiteralPath (Join-Path $projectRoot 'src\GatewayReachabilityInspection\Start-GatewayReachabilityInspection.ps1') -Raw
Assert-Contains 'Production start normalizes target collection explicitly' $startSource '$targets = @($targets)'

$neighborData = [PSCustomObject]@{
    Error = $null
    Records = @(
        [PSCustomObject]@{ InterfaceIndex = 12; IPAddress = '192.168.1.1'; LinkLayerAddress = 'AA-BB-CC-DD-EE-FF'; State = 'Reachable' },
        [PSCustomObject]@{ InterfaceIndex = 24; IPAddress = '192.168.1.1'; LinkLayerAddress = '11-22-33-44-55-66'; State = 'Reachable' },
        [PSCustomObject]@{ InterfaceIndex = 12; IPAddress = '192.168.1.254'; LinkLayerAddress = '77-88-99-AA-BB-CC'; State = 'Stale' }
    )
}
$probeResults = foreach ($target in $targets) {
    [PSCustomObject]@{ Key = $target.Key; IcmpSummary = [PSCustomObject]@{ AttemptCount = 3; SuccessCount = 1; FailureCount = 2; PacketLossPercent = 66.67; Attempts = @() } }
}
$joined = @(Join-GatewayReachabilityData -Targets $targets -ProbeResults @($probeResults) -NeighborData $neighborData)
$joinedGatewayOne = $joined | Where-Object Gateway -EQ '192.168.1.1'
Assert-Equal 'Neighbor correlation matches InterfaceIndex and IPAddress' $joinedGatewayOne.NeighborRecords.Count 1
Assert-Equal 'Wrong-interface neighbor excluded' $joinedGatewayOne.NeighborRecords[0].InterfaceIndex 12

function New-IcmpSummary {
    param([int]$SuccessCount)
    [PSCustomObject]@{ AttemptCount = 3; SuccessCount = $SuccessCount; FailureCount = 3 - $SuccessCount; PacketLossPercent = if ($SuccessCount -eq 0) { 100 } else { 0 }; Attempts = @() }
}

$onLink = Get-GatewaySubnetRelationship '192.168.1.1' @((New-AddressEvidence '192.168.1.99' 24))
$offSubnet = Get-GatewaySubnetRelationship '192.168.10.1' @((New-AddressEvidence '192.168.1.99' 24))
$ambiguousSubnet = Get-GatewaySubnetRelationship '192.168.1.1' @()

function New-NeighborEvidence {
    param([string]$Strength)
    [PSCustomObject]@{ Strength = $Strength }
}

$successReachable = Get-GatewayReachabilityInterpretation (New-IcmpSummary 3) @((New-NeighborEvidence 'RECENTLY_CONFIRMED')) $onLink
Assert-Contains 'Success plus Reachable interpretation' $successReachable.Interpretation 'recent Layer 2 neighbor confirmation'
Assert-Contains 'ICMP success limitation excludes network health' $successReachable.Limitation 'does not verify'

$successStale = Get-GatewayReachabilityInterpretation (New-IcmpSummary 1) @((New-NeighborEvidence 'CACHED_OR_TRANSITIONAL')) $onLink
Assert-Contains 'Success plus Stale interpretation' $successStale.Interpretation 'cached or transitional'
Assert-Contains 'Stale is not recent proof' $successStale.Interpretation 'not independent proof of recent'

$successPermanent = Get-GatewayReachabilityInterpretation (New-IcmpSummary 1) @((New-NeighborEvidence 'CONFIGURED_ONLY')) $onLink
Assert-Contains 'Success plus Permanent interpretation' $successPermanent.Interpretation 'statically configured'
Assert-Contains 'Permanent is not recent ARP proof' $successPermanent.Interpretation 'does not prove recent ARP resolution'

$failStale = Get-GatewayReachabilityInterpretation (New-IcmpSummary 0) @((New-NeighborEvidence 'CACHED_OR_TRANSITIONAL')) $onLink
Assert-Contains 'Failure plus Stale avoids down conclusion' $failStale.Interpretation 'Do not conclude the gateway is down'

$failOnLinkNegative = Get-GatewayReachabilityInterpretation (New-IcmpSummary 0) @((New-NeighborEvidence 'NEGATIVE_OR_UNUSABLE')) $onLink
Assert-Contains 'Failure plus negative on-link prioritizes Layer 2' $failOnLinkNegative.Interpretation 'Layer 2 adjacency'

$failOffSubnetNegative = Get-GatewayReachabilityInterpretation (New-IcmpSummary 0) @((New-NeighborEvidence 'NEGATIVE_OR_UNUSABLE')) $offSubnet
Assert-Contains 'Off-subnet failure verifies routing design first' $failOffSubnetNegative.Interpretation 'intended routing design'
Assert-Equal 'Off-subnet failure does not claim definite VLAN failure' ($failOffSubnetNegative.Interpretation -match 'VLAN is (wrong|incorrect)') $false

$failAmbiguousNegative = Get-GatewayReachabilityInterpretation (New-IcmpSummary 0) @() $ambiguousSubnet
Assert-Contains 'Ambiguous subnet avoids Layer 2 attribution' $failAmbiguousNegative.Interpretation 'Do not attribute this result to Layer 2'

$neighborQueryFailed = Get-GatewayReachabilityInterpretation (New-IcmpSummary 1) @() $onLink 'Access denied'
Assert-Contains 'Neighbor query failure preserves ICMP success' $neighborQueryFailed.Interpretation 'replied to ICMP'

# Sanitized regression fixture captured from a previously validated real-machine
# scenario: one Wi-Fi interface, one on-link gateway, three successful ICMP
# replies, and a recently confirmed neighbor mapping.
$validatedRealMachineResult = [PSCustomObject]@{
    Key                  = '12|192.0.2.1'
    InterfaceAlias       = 'Wi-Fi'
    InterfaceDescription = 'Validated physical Wi-Fi adapter'
    InterfaceIndex       = 12
    AdapterCategory      = 'Physical Wi-Fi'
    Gateway              = '192.0.2.1'
    InterfaceAddresses   = @([PSCustomObject]@{ IPAddress = '192.0.2.99'; PrefixLength = 24 })
    Routes               = @([PSCustomObject]@{ NextHop = '192.0.2.1'; RouteMetric = 0; InterfaceMetric = 50; Protocol = 'NetMgmt'; Usable = $true })
    IcmpSummary          = [PSCustomObject]@{ AttemptCount = 3; SuccessCount = 3; FailureCount = 0; PacketLossPercent = 0; Attempts = @() }
    NeighborRecords      = @([PSCustomObject]@{ InterfaceIndex = 12; IPAddress = '192.0.2.1'; LinkLayerAddress = '02-00-00-00-00-01'; State = 'Reachable' })
    NeighborQueryError   = $null
}
$validatedRealMachineAnalysis = Add-GatewayReachabilityAnalysis -CorrelatedResult $validatedRealMachineResult
Assert-Equal 'Validated Wi-Fi gateway is on-link' $validatedRealMachineAnalysis.SubnetRelationship.Classification 'On-link gateway candidate'
Assert-Equal 'Validated gateway preserves three successful replies' $validatedRealMachineAnalysis.IcmpSummary.SuccessCount 3
Assert-Equal 'Validated gateway preserves zero percent loss' $validatedRealMachineAnalysis.IcmpSummary.PacketLossPercent 0
Assert-Equal 'Validated Reachable neighbor is recently confirmed' $validatedRealMachineAnalysis.NeighborEvidence[0].Strength 'RECENTLY_CONFIRMED'
Assert-Equal 'Validated neighbor preserves InterfaceIndex' $validatedRealMachineAnalysis.NeighborEvidence[0].InterfaceIndex 12
Assert-Equal 'Validated neighbor preserves gateway IP' $validatedRealMachineAnalysis.NeighborEvidence[0].IPAddress '192.0.2.1'
Assert-Contains 'Validated result explains recent Layer 2 and ICMP evidence' $validatedRealMachineAnalysis.Interpretation.Interpretation 'recent Layer 2 neighbor confirmation and ICMP reachability'

$presentationText = Get-Content -LiteralPath (Join-Path $projectRoot 'src\GatewayReachabilityInspection\Presentation\Show-GatewayReachabilityInspection.ps1') -Raw
foreach ($safetyLine in @(
    'System configuration change: None',
    'Active network probe: Yes',
    'Network traffic: 3 ICMP Echo requests per unique gateway target',
    'Runtime neighbor cache/state may update naturally as Windows performs normal network communication.',
    'Admin required: Normally no',
    'Risk: Low',
    'Rollback: Not applicable'
)) {
    Assert-Contains "Safety output includes: $safetyLine" $presentationText $safetyLine
}

$sourceFiles = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\GatewayReachabilityInspection') -Filter '*.ps1' -Recurse
$sourceText = ($sourceFiles | Get-Content) -join "`n"
foreach ($forbiddenCommand in @(
    'Clear-NetNeighbor', 'Remove-NetNeighbor', 'New-NetRoute',
    'Remove-NetRoute', 'Set-NetRoute', 'arp -d', 'ipconfig /release',
    'ipconfig /renew', 'Restart-NetAdapter', 'Disable-NetAdapter',
    'Enable-NetAdapter', 'Set-NetIPInterface', 'Set-DnsClientServerAddress',
    'Resolve-DnsName'
)) {
    Assert-Equal "V0.3 source excludes command: $forbiddenCommand" ($sourceText -match [regex]::Escape($forbiddenCommand)) $false
}

Write-Output "`nTests passed: $script:Passed"
Write-Output "Tests failed: $script:Failed"
if ($script:Failed -gt 0) {
    throw "$script:Failed test(s) failed."
}
