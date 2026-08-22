function Show-NetworkDiagnosticEvidence {
    [CmdletBinding()] param([Parameter(Mandatory)][object]$DiagnosticRunResult)
    foreach($layer in @($DiagnosticRunResult.LayerSummaries)){
        Write-Output "`n[$($layer.LayerId)] $($layer.DisplayName)"
        Write-Output "Evidence: $($layer.EvidenceItems|Out-String -Width 4096)"
        Write-Output "Interpretation: $($layer.Interpretation)"
        Write-Output "Proves: $($layer.WhatThisProves -join '; ')"
        Write-Output "Does not prove: $($layer.WhatThisDoesNotProve -join '; ')"
        Write-Output "Next hypotheses: $($layer.NextHypotheses -join '; ')"
        Write-Output "Raw references: $($layer.RawEvidenceReferences -join ', ')"
    }
}
