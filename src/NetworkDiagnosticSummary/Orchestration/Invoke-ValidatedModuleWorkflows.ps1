function Invoke-ValidatedModuleWorkflows {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Shared,[Parameter(Mandatory)][object]$Registry,[string]$ExternalConnectivityConfigurationPath,[string]$DNSInspectionConfigurationPath)

    $modules=@();$log=@();$probeRegistry=[ordered]@{Gateway=@{};External=@{};DNS=@{}}
    $classified=@();$physical=@()
    $start=Get-Date
    if($Shared.AdapterData){
        foreach($adapter in @($Shared.AdapterData.Adapters)){$category=Get-NetworkAdapterCategory $adapter;$item=[PSCustomObject]@{Name=$adapter.Name;InterfaceDescription=$adapter.InterfaceDescription;Status=$adapter.Status;MacAddress=$adapter.MacAddress;LinkSpeed=$adapter.LinkSpeed;ifIndex=$adapter.ifIndex;InterfaceIndex=$adapter.InterfaceIndex;MediaConnectionState=$adapter.MediaConnectionState;Category=$category.Category;ClassificationReason=$category.Reason;ClassificationMessage=$category.Message;Interpretation=if($category.Category-in@('Physical Ethernet','Physical Wi-Fi')){Get-PhysicalAdapterInterpretation $category.Category ([string]$adapter.Status)}else{$null}};$classified+=$item;if($item.Category-in@('Physical Ethernet','Physical Wi-Fi')-and$item.Status-eq'Up'){$physical+=[PSCustomObject]@{Name=$item.Name;InterfaceDescription=$item.InterfaceDescription;InterfaceIndex=$item.InterfaceIndex;Status=$item.Status;Category=$item.Category}}}
        $adapterData=[PSCustomObject]@{Command=$Shared.AdapterData.Command;ClassifiedAdapters=@($classified);RawOutput=$Shared.AdapterData.RawOutput}
        $raw=Add-RawEvidenceItem $Registry 'network.adapter-inspection' 'adapter-inventory' $Shared.AdapterData.Command $adapterData $Shared.AdapterData.RawOutput
        $modules+=New-AdapterModuleResult $start (Get-Date) COMPLETED $adapterData @() @($raw.EvidenceReferenceId)
    }else{$modules+=New-AdapterModuleResult $start (Get-Date) ERROR $null @($Shared.Errors|Where-Object SourceModule -EQ 'network.adapter-inspection') @()}

    $start=Get-Date;$correlated=@();$ipAnalyses=@()
    if($Shared.AdapterData){$correlated=@(Join-IPConfigurationData @($physical) $Shared.IPSources);$ipAnalyses=@($correlated|ForEach-Object{Get-IPv4ConfigurationAnalysis $_})}
    $ipData=[PSCustomObject]@{ConnectedPhysicalAdapters=@($physical);Sources=@($Shared.IPSources);CorrelatedAdapters=@($correlated);Analyses=@($ipAnalyses)}
    $ipRaw=Add-RawEvidenceItem $Registry 'network.ip-configuration-inspection' 'ip-sources' 'Get-IPConfigurationData (validated V0.2 collection)' $ipData (($Shared.IPSources|ForEach-Object{$_.RawOutput})-join"`n")
    $ipErrors=@($Shared.Errors|Where-Object SourceModule -EQ 'network.ip-configuration-inspection')
    $ipStatus=if (-not $Shared.AdapterData) {'ERROR'} elseif ($ipErrors.Count) {'PARTIAL'} else {'COMPLETED'}
    $modules+=New-IPConfigurationModuleResult $start (Get-Date) $ipStatus $ipData $ipErrors @($ipRaw.EvidenceReferenceId)

    $start=Get-Date;$targets=@();$gatewayProbeResults=@();$gatewayAnalyses=@();$neighborData=[PSCustomObject]@{Command='Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop';WasRun=$false;Records=@();RawOutput='';Error=$null}
    $route=Get-IPConfigurationSource $Shared.IPSources 'NetRoute'
    if ($Shared.AdapterData -and -not $route.Error -and $ipAnalyses.Count) {$targets=@(Get-GatewayProbeTargets $ipAnalyses)}
    foreach($target in @($targets)){$key="$($target.InterfaceIndex)|$($target.Gateway)";if(-not$probeRegistry.Gateway.ContainsKey($key)){$probeRegistry.Gateway[$key]=Invoke-GatewayIcmpProbe $target.Gateway 3};$gatewayProbeResults+=[PSCustomObject]@{Key=$target.Key;IcmpSummary=$probeRegistry.Gateway[$key]}}
    if($targets.Count){$neighborData=Get-GatewayNeighborData;$joined=@(Join-GatewayReachabilityData $targets @($gatewayProbeResults) $neighborData);$gatewayAnalyses=@($joined|ForEach-Object{Add-GatewayReachabilityAnalysis $_})}
    $gatewayData=[PSCustomObject]@{Targets=@($targets);ProbeResults=@($gatewayProbeResults);NeighborData=$neighborData;Analyses=@($gatewayAnalyses)}
    $gatewayRaw=Add-RawEvidenceItem $Registry 'network.gateway-reachability-inspection' 'gateway-results' 'Validated V0.3 gateway workflow' $gatewayData (($gatewayProbeResults|Out-String -Width 4096)+$neighborData.RawOutput)
    $gatewayTraffic=[PSCustomObject]@{ModuleId='network.gateway-reachability-inspection';GeneratedActiveTraffic=($targets.Count-gt0);TrafficTypes=@($(if($targets.Count){'ICMP_ECHO'}));AttemptCount=($targets.Count*3);TargetCount=$targets.Count;ConfigurationReference=$null}
    $gatewayStatus=if($route.Error){'PARTIAL'}else{'COMPLETED'}
    $modules+=New-GatewayModuleResult $start (Get-Date) $gatewayStatus $gatewayData @() @($gatewayRaw.EvidenceReferenceId) $gatewayTraffic

    $start=Get-Date;$externalConfig=Read-ExternalTargetConfiguration $ExternalConnectivityConfigurationPath;$externalResults=@();$externalTrafficCount=0;$externalTargetCount=0
    if(Test-ExternalTargetConfigurationActive $externalConfig){$local=@($ipAnalyses|ForEach-Object{@($_.Addresses)});$ordinal=0;foreach($target in @($externalConfig.ActiveTargets)){$ordinal++;$relationship=Get-ExternalTargetRelationship $target.IPAddress $local;$result=[PSCustomObject]@{Description=$target.Description;Target=$target.Address;Configuration=$target;Relationship=$relationship;IcmpSummary=$null;TcpResults=@();Conclusion=$null};if($relationship.Eligible){$externalTargetCount++;if($target.ICMPEnabled){$key="ICMP|$($target.Address)|$($externalConfig.IcmpAttempts)|$ordinal";$probeRegistry.External[$key]=Invoke-ExternalIcmpProbe $target.IPAddress $externalConfig.IcmpAttempts;$result.IcmpSummary=$probeRegistry.External[$key];$externalTrafficCount+=$externalConfig.IcmpAttempts};$tcp=@();foreach($port in @($target.TcpPorts)){$key="TCP|$($target.Address)|$port|$($externalConfig.TcpTimeoutMilliseconds)|$ordinal";$probeRegistry.External[$key]=Invoke-ExternalTcpProbe $target.IPAddress $port $externalConfig.TcpTimeoutMilliseconds;$tcp+=$probeRegistry.External[$key];$externalTrafficCount++};$result.TcpResults=@($tcp);$result.Conclusion=Get-ExternalConnectivityInterpretation $result.IcmpSummary $result.TcpResults};$externalResults+=$result}}
    $gatewayPrerequisite=Get-GatewayPrerequisiteStatus @($gatewayProbeResults)
    $externalData=[PSCustomObject]@{Configuration=$externalConfig;Results=@($externalResults);GatewayPrerequisite=$gatewayPrerequisite;GatewayEvidenceReused=$true}
    $externalRaw=Add-RawEvidenceItem $Registry 'network.external-connectivity-inspection' 'external-results' 'Validated V0.4 external workflow' $externalData ($externalResults|Out-String -Width 4096)
    $externalActive=Test-ExternalTargetConfigurationActive $externalConfig;$externalTraffic=[PSCustomObject]@{ModuleId='network.external-connectivity-inspection';GeneratedActiveTraffic=($externalTrafficCount-gt0);TrafficTypes=@('ICMP_ECHO','TCP_CONNECTION_ATTEMPT');AttemptCount=$externalTrafficCount;TargetCount=$externalTargetCount;ConfigurationReference=$ExternalConnectivityConfigurationPath}
    $modules+=New-ExternalConnectivityModuleResult $start (Get-Date) $(if($externalActive){'COMPLETED'}else{'NOT_EXECUTED'}) $externalData @() @($externalRaw.EvidenceReferenceId) $externalTraffic

    $start=Get-Date;$dnsConfig=Read-DNSInspectionConfiguration $DNSInspectionConfigurationPath;$dnsInventory=Get-DNSServerInventory
    $suffixContext=if(@($dnsConfig.ActiveQueries|Where-Object NameForm -EQ 'SHORT_NAME').Count){@(Get-DNSSuffixContext)}else{@()}
    $adapterContext=@($classified|ForEach-Object{[PSCustomObject]@{Name=$_.Name;InterfaceIndex=$_.InterfaceIndex;InterfaceDescription=$_.InterfaceDescription;Status=$_.Status;MediaConnectionState=$_.MediaConnectionState;Category=$_.Category}});$netIf=Get-IPConfigurationSource $Shared.IPSources 'NetIPInterface';$dnsCorrelation=Join-DNSServerInterfaceData $dnsInventory $adapterContext $(if($netIf.Error){@()}else{@($netIf.Records)})
    $queryAnalyses=@();$dnsAttemptCount=0
    if(Test-DNSInspectionConfigurationActive $dnsConfig){$qOrdinal=0;foreach($query in @($dnsConfig.ActiveQueries)){$qOrdinal++;$sequence=0;$default=$null;$direct=@();if($query.RunDefaultResolver){$sequence++;$key="DEFAULT|$($query.QueryName)|A|$qOrdinal";$probeRegistry.DNS[$key]=Convert-DNSQueryResult (Invoke-DefaultDNSQuery $query.QueryName $sequence);$default=$probeRegistry.DNS[$key];$dnsAttemptCount++};if($query.TestConfiguredDnsServers){foreach($server in @($dnsCorrelation.DirectProbeServers)){$sequence++;$key="DIRECT|$($query.AbsoluteQueryName)|A|$($server.ServerText)|$qOrdinal";$probeRegistry.DNS[$key]=Convert-DNSQueryResult (Invoke-DirectDNSQuery $query.AbsoluteQueryName $server.ServerAddress $sequence);$direct+=$probeRegistry.DNS[$key];$dnsAttemptCount++}};$direct=@($direct);$all=@(@($default|Where-Object{$null -ne $_})+$direct);$answer=Get-DNSAnswerSetComparison $all;$chain=Get-DNSRecordChainComparison $all;$comparison=Get-DefaultVsDirectDNSComparison $default $direct;$queryAnalyses+=[PSCustomObject]@{Query=$query;DefaultResult=$default;DirectResults=$direct;Results=$all;AddressComparison=$answer;ChainComparison=$chain;DefaultVsDirect=$comparison;Interpretation=Get-DNSInspectionInterpretation $comparison $answer $chain}}}
    $dnsData=[PSCustomObject]@{Configuration=$dnsConfig;Inventory=$dnsInventory;CorrelatedInventory=$dnsCorrelation;SuffixContext=@($suffixContext);QueryAnalyses=@($queryAnalyses);AcceptedReadOnlyDuplication=$Shared.AcceptedDuplications}
    $dnsRaw=Add-RawEvidenceItem $Registry 'network.dns-inspection' 'dns-results' 'Validated V0.5 DNS workflow' $dnsData (($dnsInventory.RawOutput)+($queryAnalyses|Out-String -Width 4096))
    $dnsActive=Test-DNSInspectionConfigurationActive $dnsConfig;$dnsTraffic=[PSCustomObject]@{ModuleId='network.dns-inspection';GeneratedActiveTraffic=($dnsAttemptCount-gt0);TrafficTypes=@('DNS_QUERY');AttemptCount=$dnsAttemptCount;TargetCount=$dnsAttemptCount;ConfigurationReference=$DNSInspectionConfigurationPath}
    $dnsErrors=@();if($dnsInventory.Error){$dnsErrors+=New-CollectionErrorImpact 'dns-inventory' 'network.dns-inspection' $dnsInventory.Command $(if($queryAnalyses.Count){'PARTIAL_BLOCKER'}else{'BLOCKING'}) (-not $queryAnalyses.Count) @('Configured DNS server inventory','Direct DNS probe plan') @($(if($queryAnalyses.Count){'Default resolver query evidence'})) $dnsInventory.RawErrorRecord}
    $modules+=New-DNSModuleResult $start (Get-Date) $(if($dnsActive){if($dnsErrors.Count){'PARTIAL'}else{'COMPLETED'}}else{'NOT_EXECUTED'}) $dnsData $dnsErrors @($dnsRaw.EvidenceReferenceId) $dnsTraffic

    [PSCustomObject]@{ModuleResults=@($modules);ProbeRegistry=[PSCustomObject]$probeRegistry;ExecutionLog=@($log);AcceptedDuplications=@($Shared.AcceptedDuplications)}
}
