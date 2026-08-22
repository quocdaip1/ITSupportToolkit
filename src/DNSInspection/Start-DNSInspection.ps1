[CmdletBinding()]
param([string]$ConfigurationPath)

$featureRoot = $PSScriptRoot
$projectRoot = Split-Path (Split-Path $featureRoot -Parent) -Parent
$adapterRoot = Join-Path $projectRoot 'src\NetworkAdapterInspection'
$ipRoot = Join-Path $projectRoot 'src\IPConfigurationInspection'

. (Join-Path $featureRoot 'Configuration\Read-DNSInspectionConfiguration.ps1')
. (Join-Path $featureRoot 'Execution\Get-DNSServerInventory.ps1')
. (Join-Path $featureRoot 'Execution\Get-DNSSuffixContext.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-DefaultDNSQuery.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-DirectDNSQuery.ps1')
. (Join-Path $featureRoot 'Correlation\Join-DNSServerInterfaceData.ps1')
. (Join-Path $featureRoot 'Analysis\Get-DNSErrorClassification.ps1')
. (Join-Path $featureRoot 'Analysis\Convert-DNSQueryResult.ps1')
. (Join-Path $featureRoot 'Analysis\Get-DNSAnswerSetComparison.ps1')
. (Join-Path $featureRoot 'Analysis\Get-DNSRecordChainComparison.ps1')
. (Join-Path $featureRoot 'Analysis\Get-DNSServerConsistency.ps1')
. (Join-Path $featureRoot 'Analysis\Get-DefaultVsDirectDNSComparison.ps1')
. (Join-Path $featureRoot 'Analysis\Get-DNSInspectionInterpretation.ps1')
. (Join-Path $featureRoot 'Presentation\Show-DNSInspection.ps1')
. (Join-Path $adapterRoot 'Execution\Get-NetworkAdapterData.ps1')
. (Join-Path $adapterRoot 'Classification\Get-NetworkAdapterCategory.ps1')
. (Join-Path $ipRoot 'Execution\Get-IPConfigurationData.ps1')
. (Join-Path $ipRoot 'Correlation\Join-IPConfigurationData.ps1')

$configuration = Read-DNSInspectionConfiguration -ConfigurationPath $ConfigurationPath
$inventory = Get-DNSServerInventory

$adapters = @()
try {
    $adapterData = Get-NetworkAdapterData
    $adapters = @($adapterData.Adapters | ForEach-Object {
        $classification = Get-NetworkAdapterCategory -Adapter $_
        [PSCustomObject]@{ Name = $_.Name; InterfaceIndex = $_.InterfaceIndex; InterfaceDescription = $_.InterfaceDescription; Status = $_.Status; MediaConnectionState = $_.MediaConnectionState; Category = $classification.Category }
    })
}
catch { $adapters = @() }

$ipSources = @(Get-IPConfigurationData)
$interfaceSource = Get-IPConfigurationSource -Sources $ipSources -Name 'NetIPInterface'
$ipInterfaces = if ($interfaceSource.Error) { @() } else { @($interfaceSource.Records) }
$correlatedInventory = Join-DNSServerInterfaceData -Inventory $inventory -Adapters $adapters -IPInterfaces $ipInterfaces

if (-not (Test-DNSInspectionConfigurationActive -Configuration $configuration)) {
    Show-DNSInspection -Configuration $configuration -Inventory $inventory -CorrelatedInventory $correlatedInventory
    return
}

$suffixContext = if (@($configuration.ActiveQueries | Where-Object NameForm -EQ 'SHORT_NAME').Count) { @(Get-DNSSuffixContext) } else { @() }
$queryAnalyses = @()
foreach ($query in @($configuration.ActiveQueries)) {
    # The sequence function guarantees one default attempt followed by every
    # direct server attempt. A failure is evidence and does not stop the list.
    $probeSet = Invoke-DNSQueryProbeSequence -Query $query -DirectProbeServers $correlatedInventory.DirectProbeServers
    $defaultResult = $probeSet.DefaultResult
    $directResults = @($probeSet.DirectResults)
    $allResults = @($probeSet.Results)
    $addressComparison = Get-DNSAnswerSetComparison -Results $allResults
    $chainComparison = Get-DNSRecordChainComparison -Results $allResults
    $defaultVsDirect = Get-DefaultVsDirectDNSComparison -DefaultResult $defaultResult -DirectResults $directResults
    $queryAnalyses += [PSCustomObject]@{
        Query = $query; DefaultResult = $defaultResult; DirectResults = $directResults; Results = $allResults
        AddressComparison = $addressComparison; ChainComparison = $chainComparison; DefaultVsDirect = $defaultVsDirect
        Interpretation = Get-DNSInspectionInterpretation -DefaultVsDirect $defaultVsDirect -AddressComparison $addressComparison -ChainComparison $chainComparison
    }
}
$queryAnalyses = @($queryAnalyses)
Show-DNSInspection -Configuration $configuration -Inventory $inventory -CorrelatedInventory $correlatedInventory -QueryAnalyses $queryAnalyses -SuffixContext $suffixContext
