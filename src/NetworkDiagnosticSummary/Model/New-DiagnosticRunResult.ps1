function New-DiagnosticRunResult {
    [CmdletBinding()]
    param([string]$RunId,[datetime]$StartTimestamp,[datetime]$EndTimestamp,[object]$HostContext,[object[]]$ModuleResults,[object[]]$LayerSummaries,[object[]]$CorrelationFindings,[object]$FirstMeaningfulDiscrepancy,[object]$ConditionalNextGuidance,[object]$Safety,[object]$RawEvidenceRegistry,[object[]]$ExecutionLog)
    [PSCustomObject]@{
        ContractVersion='0.6.0';RunId=$RunId;StartTimestamp=$StartTimestamp;EndTimestamp=$EndTimestamp
        DurationMilliseconds=[Math]::Max(0,[int64]($EndTimestamp-$StartTimestamp).TotalMilliseconds);HostContext=$HostContext
        ModuleResults=@($ModuleResults);LayerSummaries=@($LayerSummaries);CorrelationFindings=@($CorrelationFindings)
        FirstMeaningfulDiscrepancy=$FirstMeaningfulDiscrepancy;ConditionalNextGuidance=$ConditionalNextGuidance;Safety=$Safety
        RawEvidenceRegistry=$RawEvidenceRegistry;ExecutionLog=@($ExecutionLog)
    }
}
