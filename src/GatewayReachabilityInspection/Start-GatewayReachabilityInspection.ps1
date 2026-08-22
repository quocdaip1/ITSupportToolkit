[CmdletBinding()]
param()

$featureRoot = $PSScriptRoot
$projectRoot = Split-Path (Split-Path $featureRoot -Parent) -Parent
$adapterRoot = Join-Path $projectRoot 'src\NetworkAdapterInspection'
$ipRoot = Join-Path $projectRoot 'src\IPConfigurationInspection'

. (Join-Path $adapterRoot 'Execution\Get-NetworkAdapterData.ps1')
. (Join-Path $adapterRoot 'Classification\Get-NetworkAdapterCategory.ps1')
. (Join-Path $ipRoot 'Execution\Get-IPConfigurationData.ps1')
. (Join-Path $ipRoot 'Correlation\Join-IPConfigurationData.ps1')
. (Join-Path $ipRoot 'Conversion\Convert-PrefixLengthToSubnetMask.ps1')
. (Join-Path $ipRoot 'Analysis\Get-IPv4ConfigurationInterpretation.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-GatewayIcmpProbe.ps1')
. (Join-Path $featureRoot 'Execution\Get-GatewayNeighborData.ps1')
. (Join-Path $featureRoot 'Correlation\Join-GatewayReachabilityData.ps1')
. (Join-Path $featureRoot 'Analysis\Get-GatewayReachabilityInterpretation.ps1')
. (Join-Path $featureRoot 'Presentation\Show-GatewayReachabilityInspection.ps1')

$adapterData = Get-NetworkAdapterData
$connectedPhysicalAdapters = foreach ($adapter in $adapterData.Adapters) {
    $classification = Get-NetworkAdapterCategory -Adapter $adapter
    if ($classification.Category -in @('Physical Ethernet', 'Physical Wi-Fi') -and [string]$adapter.Status -eq 'Up') {
        [PSCustomObject]@{
            Name                 = $adapter.Name
            InterfaceDescription = $adapter.InterfaceDescription
            InterfaceIndex       = $adapter.InterfaceIndex
            Status               = $adapter.Status
            Category             = $classification.Category
        }
    }
}

$ipSources = @(Get-IPConfigurationData)
$correlatedIP = if (@($connectedPhysicalAdapters).Count -gt 0) {
    @(Join-IPConfigurationData -ConnectedPhysicalAdapters @($connectedPhysicalAdapters) -Sources $ipSources)
}
else {
    @()
}
$ipAnalyses = @($correlatedIP | ForEach-Object { Get-IPv4ConfigurationAnalysis -CorrelatedAdapter $_ })
$routeSource = Get-IPConfigurationSource -Sources $ipSources -Name 'NetRoute'

# A route collection failure is not the same as having no gateway. Do not
# create targets when usable gateways cannot be determined safely.
$targets = if ($routeSource.Error -or $ipAnalyses.Count -eq 0) { @() } else { @(Get-GatewayProbeTargets -IPConfigurationAnalyses $ipAnalyses) }
$targets = @($targets)
$probeResults = foreach ($target in $targets) {
    [PSCustomObject]@{
        Key         = $target.Key
        IcmpSummary = Invoke-GatewayIcmpProbe -Gateway $target.Gateway -Count 3
    }
}

$neighborData = if ($targets.Count -gt 0) {
    Get-GatewayNeighborData
}
else {
    [PSCustomObject]@{
        Command = 'Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop'
        WasRun = $false
        Records = @()
        RawOutput = ''
        Error = $null
    }
}

$correlatedGatewayResults = if ($targets.Count -gt 0) {
    @(Join-GatewayReachabilityData -Targets $targets -ProbeResults @($probeResults) -NeighborData $neighborData)
}
else {
    @()
}
$gatewayAnalyses = @($correlatedGatewayResults | ForEach-Object { Add-GatewayReachabilityAnalysis -CorrelatedResult $_ })

Show-GatewayReachabilityInspection `
    -Analyses $gatewayAnalyses `
    -IPConfigurationAnalyses $ipAnalyses `
    -NeighborData $neighborData `
    -RouteCollectionError $routeSource.Error
