[CmdletBinding()]
param([string]$ConfigurationPath)

$featureRoot = $PSScriptRoot
$projectRoot = Split-Path (Split-Path $featureRoot -Parent) -Parent
$adapterRoot = Join-Path $projectRoot 'src\NetworkAdapterInspection'
$ipRoot = Join-Path $projectRoot 'src\IPConfigurationInspection'
$gatewayRoot = Join-Path $projectRoot 'src\GatewayReachabilityInspection'

. (Join-Path $featureRoot 'Configuration\Read-ExternalTargetConfiguration.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-ExternalIcmpProbe.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-ExternalTcpProbe.ps1')
. (Join-Path $featureRoot 'Analysis\Get-GatewayPrerequisiteStatus.ps1')
. (Join-Path $featureRoot 'Analysis\Get-ExternalTargetRelationship.ps1')
. (Join-Path $featureRoot 'Analysis\Get-ExternalConnectivityInterpretation.ps1')
. (Join-Path $featureRoot 'Presentation\Show-ExternalConnectivityInspection.ps1')
. (Join-Path $adapterRoot 'Execution\Get-NetworkAdapterData.ps1')
. (Join-Path $adapterRoot 'Classification\Get-NetworkAdapterCategory.ps1')
. (Join-Path $ipRoot 'Execution\Get-IPConfigurationData.ps1')
. (Join-Path $ipRoot 'Correlation\Join-IPConfigurationData.ps1')
. (Join-Path $ipRoot 'Conversion\Convert-PrefixLengthToSubnetMask.ps1')
. (Join-Path $ipRoot 'Analysis\Get-IPv4ConfigurationInterpretation.ps1')
. (Join-Path $gatewayRoot 'Execution\Invoke-GatewayIcmpProbe.ps1')
. (Join-Path $gatewayRoot 'Correlation\Join-GatewayReachabilityData.ps1')
. (Join-Path $gatewayRoot 'Analysis\Get-GatewayReachabilityInterpretation.ps1')

$configuration = Read-ExternalTargetConfiguration -ConfigurationPath $ConfigurationPath
if (-not (Test-ExternalTargetConfigurationActive -Configuration $configuration)) {
    Show-ExternalConnectivityInspection -Configuration $configuration -NoActiveConfiguration
    return
}

# V0.1 and V0.2 establish which physical adapters are connected and preserve
# every IPv4/prefix pair. Collection remains read-only.
$adapterData = Get-NetworkAdapterData
$connectedPhysicalAdapters = @(
    foreach ($adapter in $adapterData.Adapters) {
        $category = Get-NetworkAdapterCategory -Adapter $adapter
        if ($category.Category -in @('Physical Ethernet', 'Physical Wi-Fi') -and [string]$adapter.Status -eq 'Up') {
            [PSCustomObject]@{ Name = $adapter.Name; InterfaceDescription = $adapter.InterfaceDescription; InterfaceIndex = $adapter.InterfaceIndex; Status = $adapter.Status; Category = $category.Category }
        }
    }
)
$ipSources = @(Get-IPConfigurationData)
$correlatedIP = if ($connectedPhysicalAdapters.Count) { @(Join-IPConfigurationData -ConnectedPhysicalAdapters $connectedPhysicalAdapters -Sources $ipSources) } else { @() }
$ipAnalyses = @($correlatedIP | ForEach-Object { Get-IPv4ConfigurationAnalysis -CorrelatedAdapter $_ })
$localAddresses = @($ipAnalyses | ForEach-Object { @($_.Addresses) })

$results = @(
    foreach ($target in $configuration.ActiveTargets) {
        $relationship = Get-ExternalTargetRelationship -Target $target.IPAddress -LocalAddresses $localAddresses
        [PSCustomObject]@{ Description = $target.Description; Target = $target.Address; Configuration = $target; Relationship = $relationship; IcmpSummary = $null; TcpResults = @(); Conclusion = $null }
    }
)

$eligibleResults = @($results | Where-Object { $_.Relationship.Eligible })
$gatewayProbeResults = @()
if ($eligibleResults.Count -gt 0) {
    $routeSource = Get-IPConfigurationSource -Sources $ipSources -Name 'NetRoute'
    $gatewayTargets = if ($routeSource.Error -or $ipAnalyses.Count -eq 0) { @() } else { @(Get-GatewayProbeTargets -IPConfigurationAnalyses $ipAnalyses) }
    $gatewayTargets = @($gatewayTargets)
    $gatewayProbeResults = @(
        foreach ($gatewayTarget in $gatewayTargets) {
            [PSCustomObject]@{ Key = $gatewayTarget.Key; IcmpSummary = Invoke-GatewayIcmpProbe -Gateway $gatewayTarget.Gateway -Count 3 }
        }
    )
}
$gatewayPrerequisite = Get-GatewayPrerequisiteStatus -GatewayProbeResults $gatewayProbeResults

foreach ($result in $eligibleResults) {
    $target = $result.Configuration
    if ($target.ICMPEnabled) {
        $result.IcmpSummary = Invoke-ExternalIcmpProbe -Target $target.IPAddress -Count $configuration.IcmpAttempts
    }
    $result.TcpResults = @(
        foreach ($port in $target.TcpPorts) {
            Invoke-ExternalTcpProbe -Target $target.IPAddress -Port $port -TimeoutMilliseconds $configuration.TcpTimeoutMilliseconds
        }
    )
    $result.Conclusion = Get-ExternalConnectivityInterpretation -IcmpSummary $result.IcmpSummary -TcpResults $result.TcpResults
}

Show-ExternalConnectivityInspection -Configuration $configuration -Results $results -GatewayPrerequisite $gatewayPrerequisite
