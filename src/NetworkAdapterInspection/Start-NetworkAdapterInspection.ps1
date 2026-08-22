[CmdletBinding()]
param()

$featureRoot = $PSScriptRoot

. (Join-Path $featureRoot 'Execution\Get-NetworkAdapterData.ps1')
. (Join-Path $featureRoot 'Classification\Get-NetworkAdapterCategory.ps1')
. (Join-Path $featureRoot 'Analysis\Get-PhysicalAdapterInterpretation.ps1')
. (Join-Path $featureRoot 'Presentation\Show-NetworkAdapterInspection.ps1')

# Collect once so the raw evidence and analyzed results describe the same moment.
$data = Get-NetworkAdapterData
$classifiedAdapters = foreach ($adapter in $data.Adapters) {
    $classification = Get-NetworkAdapterCategory -Adapter $adapter
    $status = [string]$adapter.Status
    $interpretation = $null

    if ($classification.Category -in @('Physical Ethernet', 'Physical Wi-Fi')) {
        $interpretation = Get-PhysicalAdapterInterpretation -Category $classification.Category -Status $status
    }

    [PSCustomObject]@{
        Name                 = $adapter.Name
        InterfaceDescription = $adapter.InterfaceDescription
        Status               = $adapter.Status
        MacAddress           = $adapter.MacAddress
        LinkSpeed            = $adapter.LinkSpeed
        ifIndex              = $adapter.ifIndex
        Category             = $classification.Category
        ClassificationReason = $classification.Reason
        ClassificationMessage = $classification.Message
        Interpretation       = $interpretation
    }
}

$inspection = [PSCustomObject]@{
    Command            = $data.Command
    ClassifiedAdapters = @($classifiedAdapters)
    RawOutput          = $data.RawOutput
}

Show-NetworkAdapterInspection -Inspection $inspection
