function New-LayerSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('ADAPTER','IP_CONFIGURATION','GATEWAY','EXTERNAL_CONNECTIVITY','DNS')][string]$LayerId,
        [Parameter(Mandatory)][string]$DisplayName,
        [Parameter(Mandatory)][ValidateSet('EVIDENCE_CONFIRMED','PARTIAL_EVIDENCE','DISCREPANCY_OBSERVED','TESTED_NOT_CONFIRMED','NOT_TESTED','EVIDENCE_UNAVAILABLE')][string]$EvidenceState,
        [Parameter(Mandatory)][ValidateSet('COMPLETED','PARTIAL','ERROR','NOT_EXECUTED')][string]$ExecutionStatus,
        [string]$DiagnosticAttentionLevel = 'NONE', [string]$Summary = '',
        [object[]]$EvidenceItems = @(), [object[]]$MissingEvidenceItems = @(), [string]$Interpretation = '',
        [string[]]$WhatThisProves = @(), [string[]]$WhatThisDoesNotProve = @(), [string[]]$NextHypotheses = @(),
        [string[]]$RawEvidenceReferences = @(), [object[]]$CollectionErrors = @()
    )
    [PSCustomObject]@{
        LayerId=$LayerId;DisplayName=$DisplayName;EvidenceState=$EvidenceState;ExecutionStatus=$ExecutionStatus
        DiagnosticAttentionLevel=$DiagnosticAttentionLevel;Summary=$Summary;EvidenceItems=@($EvidenceItems);MissingEvidenceItems=@($MissingEvidenceItems)
        Interpretation=$Interpretation;WhatThisProves=@($WhatThisProves);WhatThisDoesNotProve=@($WhatThisDoesNotProve)
        NextHypotheses=@($NextHypotheses);RawEvidenceReferences=@($RawEvidenceReferences);CollectionErrors=@($CollectionErrors)
    }
}

function New-CollectionErrorImpact {
    [CmdletBinding()]
    param([string]$ErrorId,[string]$SourceModule,[string]$SourceOperation,[ValidateSet('NON_BLOCKING','PARTIAL_BLOCKER','BLOCKING')][string]$Impact,[bool]$BlocksEvaluation,[string[]]$AffectedEvidence,[string[]]$AvailableAlternativeEvidence,[object]$PreservedError)
    [PSCustomObject]@{ErrorId=$ErrorId;SourceModule=$SourceModule;SourceOperation=$SourceOperation;Impact=$Impact;BlocksEvaluation=$BlocksEvaluation;AffectedEvidence=@($AffectedEvidence);AvailableAlternativeEvidence=@($AvailableAlternativeEvidence);PreservedError=$PreservedError}
}
