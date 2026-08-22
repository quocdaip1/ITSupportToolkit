[CmdletBinding()]
param()

$projectRoot = Split-Path $PSScriptRoot -Parent
$root = Join-Path $projectRoot 'src\DNSInspection'
. (Join-Path $root 'Configuration\Read-DNSInspectionConfiguration.ps1')
. (Join-Path $root 'Execution\Get-DNSServerInventory.ps1')
. (Join-Path $root 'Execution\Get-DNSSuffixContext.ps1')
. (Join-Path $root 'Execution\Invoke-DefaultDNSQuery.ps1')
. (Join-Path $root 'Analysis\Get-DNSErrorClassification.ps1')
. (Join-Path $root 'Analysis\Convert-DNSQueryResult.ps1')
. (Join-Path $root 'Execution\Invoke-DirectDNSQuery.ps1')
. (Join-Path $root 'Correlation\Join-DNSServerInterfaceData.ps1')
. (Join-Path $root 'Analysis\Get-DNSAnswerSetComparison.ps1')
. (Join-Path $root 'Analysis\Get-DNSRecordChainComparison.ps1')
. (Join-Path $root 'Analysis\Get-DNSServerConsistency.ps1')
. (Join-Path $root 'Analysis\Get-DefaultVsDirectDNSComparison.ps1')
. (Join-Path $root 'Analysis\Get-DNSInspectionInterpretation.ps1')
. (Join-Path $root 'Presentation\Show-DNSInspection.ps1')

$script:Passed=0; $script:Failed=0
function Assert-Equal { param([string]$Name,[AllowNull()][object]$Actual,[AllowNull()][object]$Expected) if($Actual -eq $Expected){"PASS: $Name";$script:Passed++}else{"FAIL: $Name (expected '$Expected', got '$Actual')";$script:Failed++} }
function Assert-True { param([string]$Name,[bool]$Condition) Assert-Equal $Name $Condition $true }
function Assert-Contains { param([string]$Name,[string]$Actual,[string]$Text) Assert-True $Name ($Actual -like "*$Text*") }

# DNS name contract.
$short=ConvertTo-DNSInspectionQueryName 'server01'
Assert-True 'Short name accepted' $short.Valid
Assert-Equal 'Short name classification' $short.NameForm 'SHORT_NAME'
Assert-Equal 'Short name gets no root dot' $short.QueryName 'server01'
Assert-Equal 'Short name has no absolute query name' $short.AbsoluteQueryName $null
$multi=ConvertTo-DNSInspectionQueryName 'server01.company.local'
Assert-Equal 'Multi-label gets one root dot' $multi.AbsoluteQueryName 'server01.company.local.'
Assert-Equal 'Multi-label input preserved' $multi.InputName 'server01.company.local'
$rooted=ConvertTo-DNSInspectionQueryName 'server01.company.local.'
Assert-True 'Exactly one legal root dot accepted' $rooted.Valid
Assert-Equal 'Existing root dot does not double' $rooted.QueryName 'server01.company.local.'
Assert-Equal 'Interior empty label rejected' (ConvertTo-DNSInspectionQueryName 'server01..company.local').Valid $false
Assert-Equal 'Multiple root dots rejected' (ConvertTo-DNSInspectionQueryName 'server01.company.local..').Valid $false

function Write-TestConfig { param([string]$Json) $path=Join-Path ([IO.Path]::GetTempPath()) ('dns-v05-'+[guid]::NewGuid()+'.json'); $Json|Set-Content -LiteralPath $path -Encoding UTF8; return $path }
$exactPath=Write-TestConfig '{"Version":"0.5","Queries":[{"Enabled":true,"Name":"server01.company.local","QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":true,"Description":"production shape"}]}'
try {
    $config=Read-DNSInspectionConfiguration $exactPath
    Assert-Equal 'Exact schema has one active query' $config.ActiveQueries.Count 1
    Assert-Equal 'Exact schema has no invalid query' $config.InvalidQueries.Count 0
    Assert-Equal 'Exact schema preserves Description' $config.ActiveQueries[0].Description 'production shape'
    Assert-Equal 'Exact schema normalizes absolute query' $config.ActiveQueries[0].AbsoluteQueryName 'server01.company.local.'
    Assert-True 'Exact schema passes entrypoint gate' (Test-DNSInspectionConfigurationActive $config)
}
finally { Remove-Item -LiteralPath $exactPath }

$disabledPath=Write-TestConfig '{"Version":"0.5","Queries":[{"Enabled":false,"Name":"example.invalid","QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":true,"Description":"disabled"}]}'
try { $disabled=Read-DNSInspectionConfiguration $disabledPath; Assert-Equal 'Disabled query is not active' $disabled.ActiveQueries.Count 0; Assert-Equal 'Disabled query preserved' $disabled.DisabledQueries.Count 1; Assert-Equal 'Disabled query fails active gate' (Test-DNSInspectionConfigurationActive $disabled) $false }
finally { Remove-Item -LiteralPath $disabledPath }

foreach($case in @(
    @{Name='Short direct query';Json='{"Version":"0.5","Queries":[{"Enabled":true,"Name":"server01","QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":true,"Description":"x"}]}'},
    @{Name='Unsupported query type';Json='{"Version":"0.5","Queries":[{"Enabled":true,"Name":"server01.company.local","QueryType":"AAAA","RunDefaultResolver":true,"TestConfiguredDnsServers":false,"Description":"x"}]}'},
    @{Name='Missing query name';Json='{"Version":"0.5","Queries":[{"Enabled":true,"QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":false,"Description":"x"}]}'},
    @{Name='No enabled path';Json='{"Version":"0.5","Queries":[{"Enabled":true,"Name":"server01.company.local","QueryType":"A","RunDefaultResolver":false,"TestConfiguredDnsServers":false,"Description":"x"}]}' }
)) { $p=Write-TestConfig $case.Json; try{$c=Read-DNSInspectionConfiguration $p;Assert-Equal "$($case.Name) is invalid" $c.InvalidQueries.Count 1;Assert-Equal "$($case.Name) sends no query" $c.ActiveQueries.Count 0}finally{Remove-Item $p} }

$manyPath=Write-TestConfig '{"Version":"0.5","Queries":[{"Enabled":true,"Name":"one.example","QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":false,"Description":"one"},{"Enabled":true,"Name":"two.example","QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":false,"Description":"two"}]}'
try { Assert-Equal 'Multiple queries normalize to count two' (Read-DNSInspectionConfiguration $manyPath).ActiveQueries.Count 2 } finally { Remove-Item $manyPath }
$example=Read-DNSInspectionConfiguration (Join-Path $projectRoot 'config\dns-inspection-queries.example.json')
Assert-Equal 'Example file has zero active queries' $example.ActiveQueries.Count 0

# Exercise the exact loader -> entrypoint path with a command test double. The
# DNS cmdlet is shadowed only inside this test process, so no DNS query is sent.
$entryPath=Write-TestConfig '{"Version":"0.5","Queries":[{"Enabled":true,"Name":"entrypoint.example","QueryType":"A","RunDefaultResolver":true,"TestConfiguredDnsServers":false,"Description":"entrypoint production schema"}]}'
try {
    function global:Resolve-DnsName { param($Name,$Type,[switch]$DnsOnly,[switch]$NoHostsFile,$ErrorAction) [PSCustomObject]@{Type='A';Name=$Name;IPAddress='192.0.2.25';TTL=60} }
    $entryOutput=& (Join-Path $root 'Start-DNSInspection.ps1') -ConfigurationPath $entryPath 6>&1 | Out-String
    Assert-True 'Exact production JSON traverses real entrypoint' ($entryOutput -notlike '*No active DNS inspection query was supplied.*')
    Assert-Contains 'Real entrypoint executes default probe first' $entryOutput 'Probe sequence: 1'
    Assert-Contains 'Real entrypoint receives mocked final A evidence' $entryOutput 'FinalAddressStatus: FINAL_A_PRESENT'
}
finally { Remove-Item -LiteralPath $entryPath; Remove-Item -LiteralPath Function:\global:Resolve-DnsName -ErrorAction SilentlyContinue }

function New-InventoryRecord { param([string]$Alias,[int]$Index,[string[]]$Servers) [PSCustomObject]@{InterfaceAlias=$Alias;InterfaceIndex=$Index;ServerAddresses=$Servers} }
function New-Adapter { param([int]$Index,[string]$Category,[string]$Status='Up',[string]$Media='Connected') [PSCustomObject]@{InterfaceIndex=$Index;InterfaceDescription=$Category;Category=$Category;Status=$Status;MediaConnectionState=$Media} }
function New-IPInterface { param([int]$Index,[string]$State='Connected') [PSCustomObject]@{InterfaceIndex=$Index;ConnectionState=$State} }
$inventory=[PSCustomObject]@{Records=@((New-InventoryRecord 'Ethernet' 12 @('10.0.0.53','10.0.0.54')));Error=$null;Command='test';RawOutput='raw'}
$joined=Join-DNSServerInterfaceData $inventory @((New-Adapter 12 'Physical Ethernet')) @((New-IPInterface 12))
Assert-Equal 'Inventory preserves two server associations' $joined.Associations.Count 2
Assert-Equal 'Inventory preserves first server order' $joined.Associations[0].ServerOrder 1
Assert-Equal 'Inventory preserves second server order' $joined.Associations[1].ServerOrder 2
Assert-Equal 'Connected physical association active' $joined.Associations[0].ContextClassification 'ACTIVE_CONTEXT'
Assert-Equal 'Two active servers enter plan' $joined.DirectProbeServers.Count 2
$zeroServerInventory=[PSCustomObject]@{Records=@((New-InventoryRecord 'Ethernet' 12 @()));Error=$null}
$zeroJoined=Join-DNSServerInterfaceData $zeroServerInventory @((New-Adapter 12 'Physical Ethernet')) @((New-IPInterface 12))
Assert-Equal 'Interface with zero servers remains visible' $zeroJoined.Interfaces.Count 1
Assert-Equal 'Zero configured servers produces zero associations' $zeroJoined.Associations.Count 0
Assert-Equal 'Zero configured servers produces zero direct plans' $zeroJoined.DirectProbeServers.Count 0
$failedInventory=[PSCustomObject]@{Records=@();Error='Access denied'}
$failedJoined=Join-DNSServerInterfaceData $failedInventory @() @()
Assert-Equal 'Collection failure remains distinct evidence' $failedJoined.InventoryError 'Access denied'

$vpnInventory=[PSCustomObject]@{Records=@((New-InventoryRecord 'VPN' 44 @('10.20.0.53')));Error=$null}
$vpnJoined=Join-DNSServerInterfaceData $vpnInventory @((New-Adapter 44 'Virtual / Tunnel / WAN Miniport')) @((New-IPInterface 44))
Assert-Equal 'Active VPN or tunnel context can enter plan' $vpnJoined.DirectProbeServers.Count 1
Assert-Equal 'Active VPN association classification' $vpnJoined.Associations[0].ContextClassification 'ACTIVE_CONTEXT'

$inactive=Join-DNSServerInterfaceData $vpnInventory @((New-Adapter 44 'Virtual / Tunnel / WAN Miniport' 'Disconnected' 'Disconnected')) @((New-IPInterface 44 'Disconnected'))
Assert-Equal 'Inactive interface is context only' $inactive.Associations[0].ContextClassification 'CONTEXT_ONLY'
Assert-Equal 'Context-only server not probed' $inactive.DirectProbeServers.Count 0

$duplicateInventory=[PSCustomObject]@{Records=@((New-InventoryRecord 'Ethernet' 12 @('127.0.0.1','10.0.0.53','10.0.0.53')),(New-InventoryRecord 'VPN' 44 @('10.0.0.53')));Error=$null}
$duplicateJoined=Join-DNSServerInterfaceData $duplicateInventory @((New-Adapter 12 'Physical Ethernet'),(New-Adapter 44 'Virtual / Tunnel / WAN Miniport')) @((New-IPInterface 12),(New-IPInterface 44))
Assert-Equal 'Duplicate server on physical and VPN probed once' @($duplicateJoined.DirectProbeServers|Where-Object ServerText -EQ '10.0.0.53').Count 1
Assert-Equal 'All duplicate associations preserved' @($duplicateJoined.Associations|Where-Object ServerAddress -EQ '10.0.0.53').Count 3
Assert-Equal 'Loopback is not automatically rejected' @($duplicateJoined.DirectProbeServers|Where-Object ServerText -EQ '127.0.0.1').Count 1
$badServerInventory=[PSCustomObject]@{Records=@((New-InventoryRecord 'VPN' 44 @('dns.example','2001:db8::53')));Error=$null}
$badJoined=Join-DNSServerInterfaceData $badServerInventory @((New-Adapter 44 'Virtual / Tunnel / WAN Miniport')) @((New-IPInterface 44))
Assert-Equal 'Hostname DNS server stays evidence but not plan' $badJoined.DirectProbeServers.Count 0
Assert-Equal 'Hostname and IPv6 associations preserved' $badJoined.Associations.Count 2

function New-RawA { param([string]$IP,[int]$TTL=300,[string]$Name='host.example.') [PSCustomObject]@{Type='A';Name=$Name;IPAddress=$IP;TTL=$TTL} }
function New-RawCNAME { param([string]$Name,[string]$TargetHost,[int]$TTL=300) [PSCustomObject]@{Type='CNAME';Name=$Name;NameHost=$TargetHost;TTL=$TTL} }
function New-Execution { param([object[]]$Records,[string]$Kind='DEFAULT_RESOLVER',[int]$Sequence=1,[string]$Server=$null) [PSCustomObject]@{ProbeSequence=$Sequence;ProbeKind=$Kind;QueryName='host.example.';DnsServer=$Server;StartTimestamp=Get-Date;EndTimestamp=Get-Date;ExactCommand='test';RawRecords=@($Records);RawOutput='raw';RawErrorRecord=$null} }
$raw=@((New-RawCNAME 'host.example.' 'target.example.' 60),(New-RawA '10.0.0.8' 120 'target.example.'))
$converted=Convert-DNSQueryResult (New-Execution $raw)
Assert-Equal 'Completed result execution dimension' $converted.QueryExecution 'COMPLETED'
Assert-Equal 'Completed result response dimension' $converted.ResponseClassification 'SUCCESS_RESPONSE'
Assert-Equal 'Final A dimension present' $converted.FinalAddressStatus 'FINAL_A_PRESENT'
Assert-Equal 'CNAME preserved' $converted.CNAMERecords.Count 1
Assert-Equal 'A record preserved' $converted.ARecords.Count 1
Assert-True 'RawRecords reference order preserved' ([object]::ReferenceEquals($converted.RawRecords[0],$raw[0]))
$cnameOnly=Convert-DNSQueryResult (New-Execution @((New-RawCNAME 'host.example.' 'target.example.')))
Assert-Equal 'CNAME-only query completed' $cnameOnly.QueryExecution 'COMPLETED'
Assert-Equal 'CNAME-only response success evidence' $cnameOnly.ResponseClassification 'SUCCESS_RESPONSE'
Assert-Equal 'CNAME-only has no final A' $cnameOnly.FinalAddressStatus 'NO_FINAL_A'
$empty=Convert-DNSQueryResult (New-Execution @())
Assert-Equal 'Empty normal output remains completed' $empty.QueryExecution 'COMPLETED'
Assert-Equal 'Empty normal output response ambiguous' $empty.ResponseClassification 'UNKNOWN_OR_NOT_AVAILABLE'

$script:ProbeCalls=@()
$query=[PSCustomObject]@{QueryName='host.example.';AbsoluteQueryName='host.example.';RunDefaultResolver=$true;TestConfiguredDnsServers=$true}
$servers=@([PSCustomObject]@{ServerAddress=[IPAddress]'10.0.0.53'},[PSCustomObject]@{ServerAddress=[IPAddress]'10.0.0.54'})
$sequence=Invoke-DNSQueryProbeSequence $query $servers {param($name)$script:ProbeCalls+='DEFAULT';New-RawA '10.0.0.8'} {param($name,$server)$script:ProbeCalls+="DIRECT:$server";New-RawA '10.0.0.8'}
Assert-Equal 'Default resolver runs once' @($script:ProbeCalls|Where-Object {$_ -eq 'DEFAULT'}).Count 1
Assert-Equal 'Default probe runs first' $script:ProbeCalls[0] 'DEFAULT'
Assert-Equal 'First direct sequence follows default' $sequence.DirectResults[0].ProbeSequence 2
Assert-Equal 'Second direct sequence is stable' $sequence.DirectResults[1].ProbeSequence 3
Assert-Equal 'Zero direct servers remains stable array' (Invoke-DNSQueryProbeSequence $query @() {param($n)New-RawA '10.0.0.8'} {param($n,$s)New-RawA '10.0.0.8'}).DirectResults.Count 0
Assert-Equal 'One direct server remains stable array' (Invoke-DNSQueryProbeSequence $query @($servers[0]) {param($n)New-RawA '10.0.0.8'} {param($n,$s)New-RawA '10.0.0.8'}).DirectResults.Count 1
Assert-Equal 'Many direct servers remains stable array' $sequence.DirectResults.Count 2

$errorOne=Invoke-DefaultDNSQuery 'host.example.' 1 {param($n)throw 'localized message one'}
$errorTwo=Invoke-DefaultDNSQuery 'host.example.' 1 {param($n)throw 'localized message two'}
$classifiedOne=Convert-DNSQueryResult $errorOne; $classifiedTwo=Convert-DNSQueryResult $errorTwo
Assert-Equal 'Unknown error uses conservative classification' $classifiedOne.ResponseClassification 'DNS_QUERY_ERROR'
Assert-Equal 'Localized text does not change classification' $classifiedTwo.ResponseClassification $classifiedOne.ResponseClassification
Assert-True 'Exception type preserved' (-not [string]::IsNullOrWhiteSpace($classifiedOne.ErrorEvidence.ExceptionType))
Assert-True 'FullyQualifiedErrorId preserved' ($null -ne $classifiedOne.ErrorEvidence.FullyQualifiedErrorId)
Assert-True 'CategoryInfo preserved' ($null -ne $classifiedOne.ErrorEvidence.CategoryInfo)
Assert-True 'Raw error preserved' ($null -ne $classifiedOne.RawErrorRecord)
Assert-Equal 'Initial semantic mapping remains unverified' $classifiedOne.ErrorEvidence.MappingVerified $false

function New-StructuredDNSErrorRecord {
    param([string]$FullyQualifiedErrorId,[string]$Message='fixture message')
    $exception=New-Object System.ComponentModel.Win32Exception $Message
    return New-Object System.Management.Automation.ErrorRecord $exception,$FullyQualifiedErrorId,([System.Management.Automation.ErrorCategory]::ResourceUnavailable),'v05-error-fixture.invalid'
}
$verifiedFqid='DNS_ERROR_RCODE_NAME_ERROR,Microsoft.DnsClient.Commands.ResolveDnsName'
$verifiedError=New-StructuredDNSErrorRecord $verifiedFqid 'localized fixture text alpha'
$verifiedEvidence=Get-DNSErrorClassification $verifiedError
Assert-Equal 'Exact verified FQID maps to name error' $verifiedEvidence.Classification 'DNS_NAME_ERROR'
Assert-True 'Exact verified mapping is marked verified' $verifiedEvidence.MappingVerified
Assert-Equal 'Verified mapping preserves full FQID' $verifiedEvidence.FullyQualifiedErrorId $verifiedFqid
Assert-Equal 'Verified mapping preserves exception type' $verifiedEvidence.ExceptionType 'System.ComponentModel.Win32Exception'
Assert-Equal 'Verified mapping preserves category' ([string]$verifiedEvidence.CategoryInfo.Category) 'ResourceUnavailable'
Assert-Equal 'Verified mapping preserves reason' $verifiedEvidence.CategoryInfo.Reason 'Win32Exception'
Assert-Equal 'Verified mapping preserves target type' $verifiedEvidence.TargetType 'String'
Assert-True 'Verified mapping preserves raw ErrorRecord identity' ([object]::ReferenceEquals($verifiedEvidence.RawErrorRecord,$verifiedError))
Assert-Contains 'Verified mapping interpretation is conservative' $verifiedEvidence.Interpretation 'Structured DNS name-error evidence'
Assert-Contains 'Verified mapping limitation avoids outage conclusion' $verifiedEvidence.Limitation 'does not mean the DNS server, network, or Internet is down'
$localizedVerified=Get-DNSErrorClassification (New-StructuredDNSErrorRecord $verifiedFqid 'texte localise completement different')
Assert-Equal 'Localized message cannot change verified FQID mapping' $localizedVerified.Classification 'DNS_NAME_ERROR'
$unknownMessage=Get-DNSErrorClassification (New-StructuredDNSErrorRecord 'UNVERIFIED_ID,Microsoft.DnsClient.Commands.ResolveDnsName' 'DNS name does not exist')
Assert-Equal 'English name-error text with unknown FQID remains generic' $unknownMessage.Classification 'DNS_QUERY_ERROR'
$similarFqid=Get-DNSErrorClassification (New-StructuredDNSErrorRecord 'DNS_ERROR_RCODE_NAME_ERROR_SIMILAR,Microsoft.DnsClient.Commands.ResolveDnsName' 'same')
Assert-Equal 'Similar non-identical FQID remains generic' $similarFqid.Classification 'DNS_QUERY_ERROR'
$verifiedExecution=New-Execution @()
$verifiedExecution.RawErrorRecord=$verifiedError
$verifiedConverted=Convert-DNSQueryResult $verifiedExecution
Assert-Equal 'Verified name error keeps execution ERROR' $verifiedConverted.QueryExecution 'ERROR'
Assert-Equal 'Verified name error changes response only' $verifiedConverted.ResponseClassification 'DNS_NAME_ERROR'
Assert-Equal 'Verified name error keeps final address unavailable' $verifiedConverted.FinalAddressStatus 'NOT_AVAILABLE'
Assert-True 'Converted result preserves raw ErrorRecord' ([object]::ReferenceEquals($verifiedConverted.RawErrorRecord,$verifiedError))

$script:ContinuationCalls=@()
$continued=Invoke-DNSQueryProbeSequence $query $servers {param($name)$script:ContinuationCalls+='DEFAULT_ERROR';throw 'default failed'} {param($name,$server)$script:ContinuationCalls+="DIRECT:$server";New-RawA '10.0.0.8'}
Assert-Equal 'Default failure is preserved' $continued.DefaultResult.QueryExecution 'ERROR'
Assert-Equal 'Default failure does not stop first direct server' $continued.DirectResults[0].QueryExecution 'COMPLETED'
Assert-Equal 'Default failure does not stop second direct server' $continued.DirectResults[1].QueryExecution 'COMPLETED'
Assert-Equal 'All direct probes run after default failure' @($script:ContinuationCalls|Where-Object {$_ -like 'DIRECT:*'}).Count 2

$a1=Convert-DNSQueryResult (New-Execution @((New-RawA '10.0.0.8'),(New-RawA '10.0.0.9')) 'DIRECT_CONFIGURED_SERVER' 1 '10.0.0.53')
$a2raw=@((New-RawA '10.0.0.9'),(New-RawA '10.0.0.8'),(New-RawA '10.0.0.8'))
$a2=Convert-DNSQueryResult (New-Execution $a2raw 'DIRECT_CONFIGURED_SERVER' 2 '10.0.0.54')
$beforeOrder=@($a2.ARecords|ForEach-Object IPAddress) -join ','
Assert-Equal 'Answer sets ignore order and duplicates' (Get-DNSAnswerSetComparison @($a1,$a2)).State 'EQUIVALENT'
Assert-Equal 'Answer sorting does not mutate original order' (@($a2.ARecords|ForEach-Object IPAddress) -join ',') $beforeOrder
$a3=Convert-DNSQueryResult (New-Execution @((New-RawA '10.0.0.8')) 'DIRECT_CONFIGURED_SERVER' 3 '10.0.0.55')
Assert-Equal 'Partial answer set differs' (Get-DNSAnswerSetComparison @($a1,$a3)).State 'DIFFERENT'
Assert-Equal 'One answer set is not comparable' (Get-DNSAnswerSetComparison @($a1)).State 'NOT_AVAILABLE'

$chain1=Convert-DNSQueryResult (New-Execution @((New-RawCNAME 'a.example.' 'b.example.' 300),(New-RawCNAME 'b.example.' 'c.example.' 200),(New-RawA '10.0.0.8' 100 'c.example.')) 'DIRECT_CONFIGURED_SERVER' 1 '10.0.0.53')
$chain2raw=@((New-RawCNAME 'B.EXAMPLE' 'C.EXAMPLE.' 999),(New-RawCNAME 'A.EXAMPLE.' 'B.EXAMPLE' 888),(New-RawA '10.0.0.8' 777 'c.example.'))
$chain2=Convert-DNSQueryResult (New-Execution $chain2raw 'DIRECT_CONFIGURED_SERVER' 2 '10.0.0.54')
$chainOrder=@($chain2.CNAMERecords|ForEach-Object Name)-join ','
$chainCompare=Get-DNSRecordChainComparison @($chain1,$chain2)
Assert-Equal 'CNAME edge sets ignore order and case' $chainCompare.CNAMEComparison.State 'EQUIVALENT'
Assert-Equal 'TTL metadata differs independently' $chainCompare.TTLComparison.State 'DIFFERENT'
Assert-Equal 'CNAME comparison does not mutate raw order' (@($chain2.CNAMERecords|ForEach-Object Name)-join ',') $chainOrder
$directA=Convert-DNSQueryResult (New-Execution @((New-RawA '10.0.0.8')) 'DIRECT_CONFIGURED_SERVER' 3 '10.0.0.55')
Assert-Equal 'Direct A and CNAME chain have different edges' (Get-DNSRecordChainComparison @($chain1,$directA)).CNAMEComparison.State 'DIFFERENT'
Assert-Equal 'Direct A and CNAME chain final addresses equivalent' (Get-DNSAnswerSetComparison @($chain1,$directA)).State 'EQUIVALENT'

Assert-Equal 'No direct tests aggregate' (Get-DNSServerConsistency @()).State 'NO_DIRECT_SERVER_TESTS'
Assert-Equal 'All direct successful aggregate' (Get-DNSServerConsistency @($a1,$a2)).State 'ALL_TESTED_SERVERS_QUERY_SUCCEEDED'
Assert-Equal 'Mixed direct aggregate' (Get-DNSServerConsistency @($a1,$classifiedOne)).State 'MIXED_SERVER_RESULTS'
Assert-Equal 'All direct no success aggregate' (Get-DNSServerConsistency @($classifiedOne,$classifiedTwo)).State 'ALL_TESTED_SERVERS_NO_SUCCESS'
Assert-Equal 'Default error and direct success matrix' (Get-DefaultVsDirectDNSComparison $classifiedOne @($a1,$a2)).State 'DEFAULT_ERROR_ALL_DIRECT_SUCCESS'
Assert-Equal 'Default success and mixed direct matrix' (Get-DefaultVsDirectDNSComparison $a1 @($a2,$classifiedOne)).State 'DEFAULT_SUCCESS_MIXED_DIRECT'

$noActiveOutput=Show-DNSInspection $disabled ([PSCustomObject]@{Command='inventory';RawOutput='';Error=$null}) ([PSCustomObject]@{Associations=@()}) 6>&1 | Out-String
Assert-Contains 'No-active exact query message' $noActiveOutput 'No active DNS inspection query was supplied.'
Assert-Contains 'No-active exact traffic message' $noActiveOutput 'No DNS queries were sent.'
Assert-Contains 'No-active safety says no traffic' $noActiveOutput 'Active DNS query traffic: No'

$sourceText=(Get-ChildItem $root -Filter '*.ps1' -Recurse|Get-Content)-join "`n"
foreach($phrase in @('DNS PASS','DNS FAIL','DNS HEALTHY','DNS DOWN','Internet down','Network healthy','Both DNS servers work')){Assert-Equal "Production excludes wording: $phrase" ($sourceText -cmatch [regex]::Escape($phrase)) $false}
foreach($command in @('ipconfig /flushdns','ipconfig /registerdns','Clear-DnsClientCache','Set-DnsClientServerAddress','Set-DnsClient','Restart-Service Dnscache','Stop-Service Dnscache','Start-Service Dnscache','nslookup','netsh','Invoke-WebRequest','Invoke-RestMethod','curl','wget','tracert','pathping')){Assert-Equal "Production excludes command: $command" ($sourceText -match [regex]::Escape($command)) $false}
Assert-Contains 'Production has sequential cache limitation' $sourceText 'DNS probes are performed sequentially, not simultaneously.'
Assert-Contains 'Production has routing limitation' $sourceText 'V0.5 does not verify which interface, route, or gateway carried the traffic.'
Assert-Contains 'Production contains exact verified name-error FQID' $sourceText $verifiedFqid
Assert-Equal 'Production contains no SERVFAIL semantic mapping' ($sourceText -match "'DNS_SERVER_FAILURE'") $false
Assert-Equal 'Production contains no REFUSED semantic mapping' ($sourceText -match "'DNS_REFUSED'") $false
Assert-Equal 'Production contains no TIMEOUT semantic mapping' ($sourceText -match "'DNS_TIMEOUT'") $false

Write-Output "`nTests passed: $script:Passed"
Write-Output "Tests failed: $script:Failed"
if($script:Failed){throw "$script:Failed test(s) failed."}
