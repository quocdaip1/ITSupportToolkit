[CmdletBinding()]
param()

$featureRoot = $PSScriptRoot
$projectRoot = Split-Path (Split-Path $featureRoot -Parent) -Parent
$adapterFeatureRoot = Join-Path $projectRoot 'src\NetworkAdapterInspection'

. (Join-Path $adapterFeatureRoot 'Execution\Get-NetworkAdapterData.ps1')
. (Join-Path $adapterFeatureRoot 'Classification\Get-NetworkAdapterCategory.ps1')
. (Join-Path $featureRoot 'Execution\Get-IPConfigurationData.ps1')
. (Join-Path $featureRoot 'Correlation\Join-IPConfigurationData.ps1')
. (Join-Path $featureRoot 'Conversion\Convert-PrefixLengthToSubnetMask.ps1')
. (Join-Path $featureRoot 'Analysis\Get-IPv4ConfigurationInterpretation.ps1')
. (Join-Path $featureRoot 'Presentation\Show-IPConfigurationInspection.ps1')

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

$sources = @(Get-IPConfigurationData)
$correlatedAdapters = @(Join-IPConfigurationData -ConnectedPhysicalAdapters @($connectedPhysicalAdapters) -Sources $sources)
$analyses = @($correlatedAdapters | ForEach-Object { Get-IPv4ConfigurationAnalysis -CorrelatedAdapter $_ })

Show-IPConfigurationInspection `
    -Analyses $analyses `
    -Sources $sources `
    -AdapterCommand $adapterData.Command `
    -AdapterRawOutput $adapterData.RawOutput
