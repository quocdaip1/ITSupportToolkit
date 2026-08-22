function Get-NetworkCorrelationFindings {
    [CmdletBinding()] param([Parameter(Mandatory)][object[]]$LayerSummaries)
    $layers=@{};foreach($layer in @($LayerSummaries)){$layers[$layer.LayerId]=$layer}
    $findings=@()
    if($layers.GATEWAY.EvidenceState-eq'TESTED_NOT_CONFIRMED'-and$layers.EXTERNAL_CONNECTIVITY.EvidenceState-eq'EVIDENCE_CONFIRMED'){
        $findings+=[PSCustomObject]@{FindingType='MIXED_CROSS_LAYER_EVIDENCE';RelatedLayers=@('GATEWAY','EXTERNAL_CONNECTIVITY');Evidence='External communication evidence exists despite lack of gateway ICMP confirmation.';Interpretation='Gateway ICMP nonconfirmation does not erase higher-layer external evidence.';WhatCannotBeConcluded=@('The gateway is unavailable.','The evidence is impossible or contradictory.')}
    }
    if($layers.EXTERNAL_CONNECTIVITY.EvidenceState-eq'EVIDENCE_CONFIRMED'-and$layers.DNS.EvidenceState-in@('TESTED_NOT_CONFIRMED','PARTIAL_EVIDENCE','DISCREPANCY_OBSERVED')){
        $findings+=[PSCustomObject]@{FindingType='DNS_FOCUS_AFTER_EXTERNAL_EVIDENCE';RelatedLayers=@('EXTERNAL_CONNECTIVITY','DNS');Evidence='External communication evidence exists while DNS evidence is not fully confirmed.';Interpretation='The next useful review may be DNS-specific.';WhatCannotBeConcluded=@('Gateway or IP configuration caused the DNS evidence.')}
    }
    if(-not$findings.Count){$findings+=[PSCustomObject]@{FindingType='NO_CROSS_LAYER_DISCREPANCY_OBSERVED';RelatedLayers=@();Evidence='No required mixed cross-layer pattern was observed in tested layers.';Interpretation='This is scoped evidence, not a global condition statement.';WhatCannotBeConcluded=@('All network behavior is correct.')}}
    return @($findings)
}
