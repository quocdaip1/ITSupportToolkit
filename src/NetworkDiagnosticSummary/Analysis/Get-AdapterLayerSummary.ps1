function Get-AdapterLayerSummary {
    [CmdletBinding()] param([Parameter(Mandatory)][object]$ModuleResult)
    $items=@($ModuleResult.Data.ClassifiedAdapters);$physical=@($items|Where-Object{$_.Category-in @('Physical Ethernet','Physical Wi-Fi')});$up=@($physical|Where-Object Status -EQ 'Up')
    if($ModuleResult.ExecutionStatus-eq'ERROR'){return New-LayerSummary ADAPTER 'Adapter' EVIDENCE_UNAVAILABLE ERROR BLOCKED 'Adapter evidence is unavailable.' @() @('Adapter collection') 'Adapter collection did not complete.' @() @('A collection error does not prove adapter failure.') @('Review the preserved collection error.') $ModuleResult.RawEvidenceReferences $ModuleResult.Errors}
    $state=if($up.Count){'EVIDENCE_CONFIRMED'}else{'TESTED_NOT_CONFIRMED'}
    New-LayerSummary ADAPTER 'Adapter' $state $ModuleResult.ExecutionStatus $(if($up.Count){'NONE'}else{'INVESTIGATE'}) $(if($up.Count){"$($up.Count) operational physical adapter evidence item(s) observed."}else{'Operational physical adapter evidence was not confirmed.'}) $up @() 'Adapter status and classification evidence was evaluated.' @('At least one physical adapter reports an operational interface state.') @('Valid IP configuration','Gateway reachability','External connectivity') @('Inspect adapter, device, driver, and physical link evidence.') $ModuleResult.RawEvidenceReferences $ModuleResult.Errors
}
