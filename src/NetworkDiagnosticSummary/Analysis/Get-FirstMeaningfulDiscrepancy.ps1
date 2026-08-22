function Get-FirstMeaningfulDiscrepancy {
    [CmdletBinding()] param([Parameter(Mandatory)][object[]]$LayerSummaries,[object[]]$CorrelationFindings=@())
    $mixed=@($CorrelationFindings|Where-Object FindingType -EQ 'MIXED_CROSS_LAYER_EVIDENCE'|Select-Object -First 1)
    if($mixed.Count){return [PSCustomObject]@{Kind='MIXED_CROSS_LAYER_EVIDENCE';LayerId=$null;RelatedLayers=@($mixed[0].RelatedLayers);ReasonCode='HIGHER_LAYER_POSITIVE_EVIDENCE_BYPASSES_LOWER_NONCONFIRMATION';EvidenceReferences=@();Interpretation=$mixed[0].Interpretation;IsRootCauseEstablished=$false}}
    foreach($layer in @($LayerSummaries)){
        $blocking=@($layer.CollectionErrors|Where-Object{$_.Impact-eq'BLOCKING'-and$_.BlocksEvaluation})
        if($blocking.Count){return [PSCustomObject]@{Kind='COLLECTION_BLOCKER';LayerId=$layer.LayerId;RelatedLayers=@($layer.LayerId);ReasonCode='BLOCKING_COLLECTION_ERROR';EvidenceReferences=@($layer.RawEvidenceReferences);Interpretation='A blocking collection error prevented meaningful evaluation.';IsRootCauseEstablished=$false}}
        if($layer.EvidenceState-in@('TESTED_NOT_CONFIRMED','DISCREPANCY_OBSERVED','EVIDENCE_UNAVAILABLE')){return [PSCustomObject]@{Kind='LINEAR_EVIDENCE_GAP';LayerId=$layer.LayerId;RelatedLayers=@($layer.LayerId);ReasonCode=$layer.EvidenceState;EvidenceReferences=@($layer.RawEvidenceReferences);Interpretation='This is the earliest tested layer where the expected evidence chain is not supported.';IsRootCauseEstablished=$false}}
    }
    [PSCustomObject]@{Kind='NONE_OBSERVED';LayerId=$null;RelatedLayers=@();ReasonCode='NO_MEANINGFUL_DISCREPANCY_IN_TESTED_LAYERS';EvidenceReferences=@();Interpretation='No meaningful discrepancy was observed in the tested layers.';IsRootCauseEstablished=$false}
}
