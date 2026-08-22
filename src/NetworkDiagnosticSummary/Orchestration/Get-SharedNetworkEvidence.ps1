function Get-SharedNetworkEvidence {
    [CmdletBinding()] param()
    $errors=@();$adapterData=$null
    try{$adapterData=Get-NetworkAdapterData}catch{$errors+=New-CollectionErrorImpact 'adapter-collection' 'network.adapter-inspection' 'Get-NetworkAdapterData' BLOCKING $true @('Adapter classification','Physical adapter correlation') @('DNS inventory and configured default resolver may remain available.') $_}
    $ipSources=@(Get-IPConfigurationData)
    foreach($source in @($ipSources|Where-Object Error)){$errors+=New-CollectionErrorImpact "ip-$($source.Name)" 'network.ip-configuration-inspection' $source.Command PARTIAL_BLOCKER $true @($source.Name) @($ipSources|Where-Object{-not$_.Error}|ForEach-Object{$_.Name}) $source.Error}
    [PSCustomObject]@{AdapterData=$adapterData;IPSources=@($ipSources);Errors=@($errors);AcceptedDuplications=@([PSCustomObject]@{DuplicationKind='READ_ONLY_COLLECTION_DUPLICATION';Command='Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop';Reason='Preserve validated module contracts';Risk='Low'})}
}
