function Show-NetworkDiagnosticSummary {
    [CmdletBinding()] param([Parameter(Mandatory)][object]$DiagnosticRunResult)
    Write-Output 'NETWORK DIAGNOSTIC SUMMARY'
    Write-Output "Run: $($DiagnosticRunResult.RunId)"
    foreach($layer in @($DiagnosticRunResult.LayerSummaries)){Write-Output "`n$($layer.DisplayName)";Write-Output "  $($layer.EvidenceState) / $($layer.ExecutionStatus)";Write-Output "  $($layer.Summary)"}
    Write-Output "`nCorrelation"
    Write-Output "  $($DiagnosticRunResult.FirstMeaningfulDiscrepancy.Kind)"
    Write-Output "  $($DiagnosticRunResult.FirstMeaningfulDiscrepancy.Interpretation)"
    $guidance=$DiagnosticRunResult.ConditionalNextGuidance
    if($guidance.RecommendationType-eq'CONDITIONAL_IF_ISSUE_PERSISTS'){Write-Output "`nIf the reported issue still exists:";Write-Output "  Continue with $($guidance.DisplayName.ToLowerInvariant()) diagnostics."}
    elseif($guidance.RecommendationType-ne'NO_FOLLOW_UP_IDENTIFIED'){Write-Output "`nSuggested review:";Write-Output "  $($guidance.DisplayName): $($guidance.Reason)"}
    Write-Output "`nSafety"
    Write-Output '  V0.6 correlation added no active probes.'
    Write-Output "  Underlying diagnostic traffic generated: $($DiagnosticRunResult.Safety.UnderlyingDiagnosticRunGeneratedTraffic)"
}
