[CmdletBinding()]param()
$projectRoot=Split-Path $PSScriptRoot -Parent;$root=Join-Path $projectRoot 'src\NetworkDiagnosticSummary'
foreach($file in @('Model\New-RawEvidenceRegistry.ps1','Model\New-LayerSummary.ps1','Model\New-DiagnosticRunResult.ps1','Compatibility\New-AdapterModuleResult.ps1','Compatibility\New-IPConfigurationModuleResult.ps1','Compatibility\New-GatewayModuleResult.ps1','Compatibility\New-ExternalConnectivityModuleResult.ps1','Compatibility\New-DNSModuleResult.ps1','Analysis\Get-AdapterLayerSummary.ps1','Analysis\Get-IPConfigurationLayerSummary.ps1','Analysis\Get-GatewayLayerSummary.ps1','Analysis\Get-ExternalConnectivityLayerSummary.ps1','Analysis\Get-DNSLayerSummary.ps1','Analysis\Get-NetworkCorrelationFindings.ps1','Analysis\Get-FirstMeaningfulDiscrepancy.ps1','Analysis\Get-NextDiagnosticLayer.ps1','Presentation\Show-NetworkDiagnosticSummary.ps1','Presentation\Show-NetworkDiagnosticEvidence.ps1')){. (Join-Path $root $file)}
. (Join-Path $projectRoot 'src\ExternalConnectivityInspection\Configuration\Read-ExternalTargetConfiguration.ps1')
. (Join-Path $projectRoot 'src\DNSInspection\Configuration\Read-DNSInspectionConfiguration.ps1')
. (Join-Path $projectRoot 'src\DNSInspection\Analysis\Get-DNSErrorClassification.ps1')
$script:Passed=0;$script:Failed=0
function Assert-Equal{param([string]$Name,[object]$Actual,[object]$Expected)if($Actual-eq$Expected){"PASS: $Name";$script:Passed++}else{"FAIL: $Name (expected '$Expected', got '$Actual')";$script:Failed++}}
function Assert-True{param([string]$Name,[bool]$Value)Assert-Equal $Name $Value $true}
function Assert-Contains{param([string]$Name,[string]$Actual,[string]$Text)Assert-True $Name ($Actual-like"*$Text*")}
function New-TestModule{param([string]$Id,[string]$Status,[object]$Data,[object[]]$Errors=@())$now=Get-Date;New-V06ModuleResult $Id 'test' 'Display can change' $now $now $Status $Data $Errors @('raw-1')}

$registry=New-RawEvidenceRegistry 'run-test';$runtime=[PSCustomObject]@{Value=1};$raw1=Add-RawEvidenceItem $registry 'network.adapter-inspection' 'adapter' 'command' $runtime 'snapshot' @{Count=1};$raw2=Add-RawEvidenceItem $registry 'network.ip-configuration-inspection' 'ip' 'command2' $null 'snapshot2'
Assert-True 'Evidence IDs are unique' ($raw1.EvidenceReferenceId-ne$raw2.EvidenceReferenceId)
Assert-Contains 'Evidence ID contains source module' $raw1.EvidenceReferenceId 'network.adapter-inspection'
Assert-True 'Runtime object identity preserved' ([object]::ReferenceEquals($raw1.RuntimeObject,$runtime))
Assert-Equal 'Display snapshot preserved without parsing' $raw1.DisplaySnapshot.RawTextSnapshot 'snapshot'
Assert-True 'DTO evidence meaningful without runtime object' (-not[string]::IsNullOrWhiteSpace($raw2.EvidenceReferenceId)-and$null-eq$raw2.RuntimeObject-and$raw2.DisplaySnapshot.RawTextSnapshot-eq'snapshot2')

$layer=New-LayerSummary ADAPTER 'Changed display' EVIDENCE_CONFIRMED COMPLETED NONE 'summary' @([PSCustomObject]@{Evidence='x'}) @() 'interpret' @('proof') @('limit') @('next') @($raw1.EvidenceReferenceId)
Assert-Equal 'Stable layer ID independent of display' $layer.LayerId 'ADAPTER'
Assert-Equal 'Evidence and execution dimensions independent' $layer.EvidenceState 'EVIDENCE_CONFIRMED'
Assert-Equal 'Execution completed independently' $layer.ExecutionStatus 'COMPLETED'
Assert-Equal 'Layer references stable evidence ID' $layer.RawEvidenceReferences[0] $raw1.EvidenceReferenceId
foreach($count in 0,1,3){$items=@(1..$count|Where-Object{$_-le$count-and$count-ne0});$l=New-LayerSummary DNS 'DNS' NOT_TESTED NOT_EXECUTED -EvidenceItems $items;Assert-Equal "Layer zero/one/many count $count" $l.EvidenceItems.Count $count}

$now=Get-Date;$adapterData=[PSCustomObject]@{ClassifiedAdapters=@([PSCustomObject]@{Category='Physical Wi-Fi';Status='Up'})};$adapterModule=New-TestModule 'network.adapter-inspection' COMPLETED $adapterData
$adapterSummary=Get-AdapterLayerSummary $adapterModule
Assert-Equal 'Operational adapter confirmed' $adapterSummary.EvidenceState 'EVIDENCE_CONFIRMED'
$noAdapter=Get-AdapterLayerSummary (New-TestModule 'network.adapter-inspection' COMPLETED ([PSCustomObject]@{ClassifiedAdapters=@()}))
Assert-Equal 'No adapter tested but not confirmed' $noAdapter.EvidenceState 'TESTED_NOT_CONFIRMED'
$adapterError=Get-AdapterLayerSummary (New-TestModule 'network.adapter-inspection' ERROR $null @([PSCustomObject]@{Impact='BLOCKING'}))
Assert-Equal 'Adapter unavailable differs from zero' $adapterError.EvidenceState 'EVIDENCE_UNAVAILABLE'
Assert-Equal 'Adapter error execution separate' $adapterError.ExecutionStatus 'ERROR'

$validAddress=[PSCustomObject]@{AddressType='Private IPv4';IPAddress='10.0.0.5'}
$ipAnalysis=[PSCustomObject]@{Addresses=@($validAddress)}
$partialSource=[PSCustomObject]@{Name='NetRoute';Error='access';Command='route'}
$ipPartial=Get-IPConfigurationLayerSummary (New-TestModule 'network.ip-configuration-inspection' PARTIAL ([PSCustomObject]@{Analyses=@($ipAnalysis);Sources=@($partialSource)}))
Assert-Equal 'Positive IP plus source error is partial evidence' $ipPartial.EvidenceState 'PARTIAL_EVIDENCE'
Assert-Equal 'IP partial execution preserved' $ipPartial.ExecutionStatus 'PARTIAL'
Assert-True 'IP source error remains visible' ($ipPartial.CollectionErrors.Count-gt0)
$ipMissing=Get-IPConfigurationLayerSummary (New-TestModule 'network.ip-configuration-inspection' COMPLETED ([PSCustomObject]@{Analyses=@([PSCustomObject]@{Addresses=@()});Sources=@()}))
Assert-Equal 'Missing IP differs from not tested' $ipMissing.EvidenceState 'TESTED_NOT_CONFIRMED'

function New-GatewayAnalysis{param([int]$Success)[PSCustomObject]@{IcmpSummary=[PSCustomObject]@{SuccessCount=$Success;AttemptCount=3}}}
$gatewayConfirmed=Get-GatewayLayerSummary (New-TestModule 'network.gateway-reachability-inspection' COMPLETED ([PSCustomObject]@{Analyses=@((New-GatewayAnalysis 3))}))
$gatewayNoReply=Get-GatewayLayerSummary (New-TestModule 'network.gateway-reachability-inspection' COMPLETED ([PSCustomObject]@{Analyses=@((New-GatewayAnalysis 0))}))
$gatewayMixed=Get-GatewayLayerSummary (New-TestModule 'network.gateway-reachability-inspection' COMPLETED ([PSCustomObject]@{Analyses=@((New-GatewayAnalysis 3),(New-GatewayAnalysis 0))}))
Assert-Equal 'Gateway confirmation state' $gatewayConfirmed.EvidenceState 'EVIDENCE_CONFIRMED'
Assert-Equal 'Gateway negative keeps completed execution' $gatewayNoReply.ExecutionStatus 'COMPLETED'
Assert-Equal 'Gateway negative tested not confirmed' $gatewayNoReply.EvidenceState 'TESTED_NOT_CONFIRMED'
Assert-Equal 'Mixed gateways discrepancy' $gatewayMixed.EvidenceState 'DISCREPANCY_OBSERVED'

function New-ExternalResult{param([bool]$Connected)[PSCustomObject]@{Relationship=[PSCustomObject]@{Eligible=$true};IcmpSummary=$null;TcpResults=@([PSCustomObject]@{Status=if($Connected){'TCP_CONNECTED'}else{'TCP_TIMEOUT'}})}}
$externalConfirmed=Get-ExternalConnectivityLayerSummary (New-TestModule 'network.external-connectivity-inspection' COMPLETED ([PSCustomObject]@{Results=@((New-ExternalResult $true))}))
$externalNo=Get-ExternalConnectivityLayerSummary (New-TestModule 'network.external-connectivity-inspection' COMPLETED ([PSCustomObject]@{Results=@((New-ExternalResult $false))}))
$externalMixed=Get-ExternalConnectivityLayerSummary (New-TestModule 'network.external-connectivity-inspection' COMPLETED ([PSCustomObject]@{Results=@((New-ExternalResult $true),(New-ExternalResult $false))}))
Assert-Equal 'External confirmed' $externalConfirmed.EvidenceState 'EVIDENCE_CONFIRMED'
Assert-Equal 'External not confirmed' $externalNo.EvidenceState 'TESTED_NOT_CONFIRMED'
Assert-Equal 'External mixed targets preserved' $externalMixed.EvidenceState 'DISCREPANCY_OBSERVED'
$externalNotTested=Get-ExternalConnectivityLayerSummary (New-TestModule 'network.external-connectivity-inspection' NOT_EXECUTED ([PSCustomObject]@{Results=@()}))
Assert-Equal 'External not tested distinct' $externalNotTested.EvidenceState 'NOT_TESTED'

function New-DNSResult{param([string]$Final,[string]$Classification='SUCCESS')[PSCustomObject]@{FinalAddressStatus=$Final;ResponseClassification=$Classification}}
function New-DNSAnalysis{param([object[]]$Results,[string]$Consistency='ALL_TESTED_SERVERS_QUERY_SUCCEEDED',[string]$AddressState='EQUIVALENT',[string]$CNAMEState='EQUIVALENT')[PSCustomObject]@{Results=@($Results);DefaultVsDirect=[PSCustomObject]@{DirectConsistency=[PSCustomObject]@{State=$Consistency}};AddressComparison=[PSCustomObject]@{State=$AddressState};ChainComparison=[PSCustomObject]@{CNAMEComparison=[PSCustomObject]@{State=$CNAMEState}};Interpretation='POISON PROSE: produced final IPv4 evidence and DNS_NAME_ERROR'}}
$dnsConfirmed=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' COMPLETED ([PSCustomObject]@{QueryAnalyses=@((New-DNSAnalysis @((New-DNSResult 'FINAL_A_PRESENT'))))}))
$dnsNo=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' COMPLETED ([PSCustomObject]@{QueryAnalyses=@((New-DNSAnalysis @((New-DNSResult 'NOT_AVAILABLE'))))}))
$dnsMixed=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' COMPLETED ([PSCustomObject]@{QueryAnalyses=@((New-DNSAnalysis @((New-DNSResult 'FINAL_A_PRESENT'),(New-DNSResult 'NOT_AVAILABLE')) 'MIXED_SERVER_RESULTS'))}))
Assert-Equal 'DNS confirmed' $dnsConfirmed.EvidenceState 'EVIDENCE_CONFIRMED'
Assert-Equal 'DNS tested not confirmed' $dnsNo.EvidenceState 'TESTED_NOT_CONFIRMED'
Assert-Equal 'Mixed DNS evidence discrepancy' $dnsMixed.EvidenceState 'DISCREPANCY_OBSERVED'
$dnsNot=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' NOT_EXECUTED ([PSCustomObject]@{QueryAnalyses=@()}))
Assert-Equal 'DNS disabled not tested' $dnsNot.EvidenceState 'NOT_TESTED'
Assert-Contains 'DNS confirmed uses positive final-A proof wording' ($dnsConfirmed.WhatThisProves -join ' ') 'produced final IPv4 evidence'
Assert-True 'DNS confirmed proof agrees with state' ($dnsConfirmed.EvidenceState-eq'EVIDENCE_CONFIRMED'-and($dnsConfirmed.WhatThisProves-join' ')-like'*final IPv4 evidence*')

$dnsNameError=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' COMPLETED ([PSCustomObject]@{QueryAnalyses=@((New-DNSAnalysis @((New-DNSResult 'NOT_AVAILABLE' 'DNS_NAME_ERROR'),(New-DNSResult 'NOT_AVAILABLE' 'DNS_NAME_ERROR')) 'ALL_TESTED_SERVERS_QUERY_FAILED' 'NOT_AVAILABLE' 'NOT_AVAILABLE'))}))
Assert-Equal 'DNS name error is tested not confirmed' $dnsNameError.EvidenceState 'TESTED_NOT_CONFIRMED'
Assert-Contains 'DNS name error preserves structured name-error wording' ($dnsNameError.WhatThisProves -join ' ') 'structured DNS name-error evidence'
Assert-True 'DNS name error does not claim final IPv4 evidence' (($dnsNameError.WhatThisProves -join ' ') -notlike '*produced final IPv4 evidence*')
Assert-Contains 'DNS name error does not prove server down' ($dnsNameError.WhatThisDoesNotProve -join ' ') 'DNS server, network, or Internet is down'

$dnsUnknownError=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' COMPLETED ([PSCustomObject]@{QueryAnalyses=@((New-DNSAnalysis @((New-DNSResult 'NOT_AVAILABLE' 'DNS_QUERY_ERROR')) 'ALL_TESTED_SERVERS_QUERY_FAILED' 'NOT_AVAILABLE' 'NOT_AVAILABLE'))}))
Assert-Contains 'Unknown DNS query error uses conservative attempted wording' ($dnsUnknownError.WhatThisProves -join ' ') 'query was attempted'
Assert-True 'Unknown DNS query error does not become name error' ((@($dnsUnknownError.WhatThisProves)+@($dnsUnknownError.Interpretation)-join ' ') -notlike '*structured DNS name-error evidence*')
Assert-Contains 'Unknown DNS query error preserves exact-type limitation' ($dnsUnknownError.WhatThisDoesNotProve -join ' ') 'exact DNS failure type'

Assert-True 'DNS not tested has no positive DNS proof' (($dnsNot.WhatThisProves -join ' ') -notlike '*final IPv4 evidence*')
Assert-Contains 'DNS not tested explicitly states no collection' ($dnsNot.WhatThisProves -join ' ') 'No DNS resolution evidence was collected'
Assert-Contains 'DNS discrepancy uses mixed evidence wording' ($dnsMixed.WhatThisProves -join ' ') 'Mixed DNS evidence'
Assert-True 'DNS discrepancy does not claim all paths succeeded or failed' (($dnsMixed.WhatThisDoesNotProve -join ' ') -like '*All tested DNS paths succeeded*' -and ($dnsMixed.WhatThisDoesNotProve -join ' ') -like '*All tested DNS paths failed*')

$dnsPartial=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' COMPLETED ([PSCustomObject]@{QueryAnalyses=@((New-DNSAnalysis @((New-DNSResult 'FINAL_A_PRESENT'),(New-DNSResult 'NOT_AVAILABLE' 'DNS_QUERY_ERROR'))))}))
Assert-Equal 'DNS partial evidence state' $dnsPartial.EvidenceState 'PARTIAL_EVIDENCE'
$dnsUnavailable=Get-DNSLayerSummary (New-TestModule 'network.dns-inspection' ERROR ([PSCustomObject]@{QueryAnalyses=@()}))
Assert-Equal 'DNS unavailable state' $dnsUnavailable.EvidenceState 'EVIDENCE_UNAVAILABLE'
Assert-True 'Only confirmed state emits produced-final-IPv4 phrase' (@(@($dnsNameError,$dnsUnknownError,$dnsNot,$dnsMixed,$dnsPartial,$dnsUnavailable)|Where-Object{($_.WhatThisProves-join' ')-like'*produced final IPv4 evidence*'}).Count -eq 0)
Assert-True 'DNS summaries ignore poisoned V0.5 interpretation prose' (@(@($dnsNameError,$dnsUnknownError,$dnsMixed)|Where-Object{($_.WhatThisProves-join' ')-like'*POISON PROSE*'}).Count -eq 0)

$allConfirmed=@($adapterSummary,(New-LayerSummary IP_CONFIGURATION 'IP' EVIDENCE_CONFIRMED COMPLETED),(New-LayerSummary GATEWAY 'Gateway' EVIDENCE_CONFIRMED COMPLETED),(New-LayerSummary EXTERNAL_CONNECTIVITY 'External' EVIDENCE_CONFIRMED COMPLETED),$dnsConfirmed)
$noFindings=Get-NetworkCorrelationFindings $allConfirmed;$none=Get-FirstMeaningfulDiscrepancy $allConfirmed $noFindings
Assert-Equal 'All confirmed has no meaningful discrepancy' $none.Kind 'NONE_OBSERVED'
Assert-Equal 'First discrepancy never asserts root cause' $none.IsRootCauseEstablished $false
$mixedLayers=@($adapterSummary,(New-LayerSummary IP_CONFIGURATION 'IP' EVIDENCE_CONFIRMED COMPLETED),$gatewayNoReply,$externalConfirmed,$dnsNot)
$mixedFindings=Get-NetworkCorrelationFindings $mixedLayers;$mixedFirst=Get-FirstMeaningfulDiscrepancy $mixedLayers $mixedFindings
Assert-Equal 'Gateway unconfirmed external confirmed becomes mixed' $mixedFirst.Kind 'MIXED_CROSS_LAYER_EVIDENCE'
Assert-Equal 'Higher-layer positive evidence preserved' $mixedLayers[3].EvidenceState 'EVIDENCE_CONFIRMED'
$linearLayers=@($adapterSummary,$ipMissing,(New-LayerSummary GATEWAY 'Gateway' NOT_TESTED NOT_EXECUTED),(New-LayerSummary EXTERNAL_CONNECTIVITY 'External' NOT_TESTED NOT_EXECUTED),$dnsNot)
$linear=Get-FirstMeaningfulDiscrepancy $linearLayers (Get-NetworkCorrelationFindings $linearLayers)
Assert-Equal 'Linear gap selects IP layer' $linear.LayerId 'IP_CONFIGURATION'
Assert-Equal 'Linear discrepancy kind' $linear.Kind 'LINEAR_EVIDENCE_GAP'
$blocking=New-CollectionErrorImpact 'e1' 'module' 'operation' BLOCKING $true @('evidence') @() 'raw'
$blockedLayer=New-LayerSummary ADAPTER 'Adapter' EVIDENCE_UNAVAILABLE ERROR BLOCKED -CollectionErrors @($blocking)
$blockFirst=Get-FirstMeaningfulDiscrepancy @($blockedLayer) @()
Assert-Equal 'Blocking error creates collection blocker' $blockFirst.Kind 'COLLECTION_BLOCKER'
$nonblocking=New-CollectionErrorImpact 'e2' 'dns' 'inventory' NON_BLOCKING $false @('inventory') @('default evidence') 'raw'
$nonblockingLayer=New-LayerSummary DNS 'DNS' EVIDENCE_CONFIRMED PARTIAL REVIEW -CollectionErrors @($nonblocking)
$nonblockFirst=Get-FirstMeaningfulDiscrepancy @($nonblockingLayer) @()
Assert-Equal 'Nonblocking error ignored as run blocker' $nonblockFirst.Kind 'NONE_OBSERVED'

$conditional=Get-NextDiagnosticLayer $allConfirmed $none
Assert-Equal 'DNS confirmed guidance is conditional' $conditional.RecommendationType 'CONDITIONAL_IF_ISSUE_PERSISTS'
Assert-Equal 'Conditional guidance condition' $conditional.Condition 'IF_REPORTED_ISSUE_PERSISTS'
Assert-Equal 'Conditional guidance is not required' $conditional.IsRequired $false
$mixedGuidance=Get-NextDiagnosticLayer $mixedLayers $mixedFirst
Assert-Equal 'Mixed evidence gets review guidance' $mixedGuidance.RecommendationType 'REVIEW_MIXED_EVIDENCE'
$blockGuidance=Get-NextDiagnosticLayer @($blockedLayer) $blockFirst
Assert-Equal 'Blocker gets collection guidance' $blockGuidance.RecommendationType 'REVIEW_COLLECTION_LIMITATION'
$inspectionOnly=@($adapterSummary,(New-LayerSummary IP_CONFIGURATION 'IP' EVIDENCE_CONFIRMED COMPLETED),(New-LayerSummary GATEWAY 'Gateway' NOT_TESTED NOT_EXECUTED),(New-LayerSummary EXTERNAL_CONNECTIVITY 'External' NOT_TESTED NOT_EXECUTED),(New-LayerSummary DNS 'DNS' NOT_TESTED NOT_EXECUTED))
$inspectFirst=Get-FirstMeaningfulDiscrepancy $inspectionOnly (Get-NetworkCorrelationFindings $inspectionOnly);$inspectGuide=Get-NextDiagnosticLayer $inspectionOnly $inspectFirst
Assert-Equal 'Inspection-only can have no follow-up' $inspectGuide.RecommendationType 'NO_FOLLOW_UP_IDENTIFIED'

$module=New-TestModule 'network.adapter-inspection' COMPLETED $adapterData;$safety=[PSCustomObject]@{CorrelationLayerAddsActiveProbe=$false;UnderlyingDiagnosticRunGeneratedTraffic=$false;TrafficGeneratingModules=@()};$run=New-DiagnosticRunResult 'id' $now $now ([PSCustomObject]@{}) @($module) $allConfirmed @() $none $conditional $safety $registry @()
Assert-Equal 'Contract version stable' $run.ContractVersion '0.6.0'
Assert-Equal 'Run ID stable' $run.RunId 'id'
Assert-True 'Run duration nonnegative' ($run.DurationMilliseconds-ge0)
Assert-Equal 'Stable module ID' $run.ModuleResults[0].ModuleId 'network.adapter-inspection'
Assert-Equal 'Module and contract versions separate' $run.ModuleResults[0].ContractVersion '0.6.0'
Assert-Equal 'Correlation adds no probe' $run.Safety.CorrelationLayerAddsActiveProbe $false
$summaryText=Show-NetworkDiagnosticSummary $run|Out-String
Assert-Contains 'Conditional console guidance wording' $summaryText 'If the reported issue still exists'
Assert-True 'Compact summary omits raw snapshot' ($summaryText-notlike'*snapshot2*')
$dto=[PSCustomObject]@{ContractVersion=$run.ContractVersion;RunId=$run.RunId;Layers=@($run.LayerSummaries|ForEach-Object{[PSCustomObject]@{LayerId=$_.LayerId;EvidenceState=$_.EvidenceState;RawEvidenceReferences=@($_.RawEvidenceReferences)}});Evidence=@($run.RawEvidenceRegistry.Items|ForEach-Object{[PSCustomObject]@{EvidenceReferenceId=$_.EvidenceReferenceId;DisplaySnapshot=$_.DisplaySnapshot}});Findings=@($run.CorrelationFindings);Guidance=$run.ConditionalNextGuidance}
Assert-True 'DTO-like shape serializes without runtime objects' ((ConvertTo-Json $dto -Depth 8).Length-gt0)

$orchestrationText=(Get-Content (Join-Path $root 'Orchestration\Invoke-ValidatedModuleWorkflows.ps1') -Raw)
Assert-Equal 'Gateway active executor appears once in orchestration' ([regex]::Matches($orchestrationText,'Invoke-GatewayIcmpProbe').Count) 1
Assert-Contains 'Gateway validated attempt count remains three' $orchestrationText 'Invoke-GatewayIcmpProbe $target.Gateway 3'
Assert-Contains 'V0.4 marks gateway evidence reused' $orchestrationText 'GatewayEvidenceReused=$true'
Assert-Contains 'Read-only duplicate collection recorded' (Get-Content (Join-Path $root 'Orchestration\Get-SharedNetworkEvidence.ps1') -Raw) 'READ_ONLY_COLLECTION_DUPLICATION'
$nonOrchestrationText=(Get-ChildItem (Join-Path $root 'Analysis'),(Join-Path $root 'Presentation'),(Join-Path $root 'Model'),(Join-Path $root 'Compatibility') -Filter '*.ps1' -Recurse|Get-Content)-join"`n"
foreach($active in @('Test-Connection','Resolve-DnsName','TcpClient.BeginConnect','Get-NetNeighbor')){Assert-Equal "Correlation source excludes active call: $active" ($nonOrchestrationText-match[regex]::Escape($active)) $false}
$allSource=(Get-ChildItem $root -Filter '*.ps1' -Recurse|Get-Content)-join"`n"
foreach($phrase in @('Network healthy','Internet healthy','Network failed','Internet failed','Everything OK','Everything is working')){Assert-Equal "Source excludes global wording: $phrase" ($allSource-match[regex]::Escape($phrase)) $false}
foreach($command in @('ipconfig /renew','ipconfig /release','ipconfig /flushdns','Clear-DnsClientCache','Set-DnsClientServerAddress','Set-NetIPAddress','New-NetIPAddress','Remove-NetIPAddress','Disable-NetAdapter','Enable-NetAdapter')){Assert-Equal "Source excludes repair command: $command" ($allSource-match[regex]::Escape($command)) $false}
Assert-Equal 'Source contains no regex console parsing' ($allSource-match 'RawOutput.*-match|regex.*RawOutput') $false

$externalExample=Read-ExternalTargetConfiguration (Join-Path $projectRoot 'config\external-connectivity-targets.example.json');Assert-Equal 'Exact V0.4 example loader preserved' $externalExample.ActiveTargets.Count 0
$dnsExample=Read-DNSInspectionConfiguration (Join-Path $projectRoot 'config\dns-inspection-queries.example.json');Assert-Equal 'Exact V0.5 example loader preserved' $dnsExample.ActiveQueries.Count 0
$verified=New-Object System.Management.Automation.ErrorRecord (New-Object ComponentModel.Win32Exception 'x'),'DNS_ERROR_RCODE_NAME_ERROR,Microsoft.DnsClient.Commands.ResolveDnsName',([Management.Automation.ErrorCategory]::ResourceUnavailable),'x'
Assert-Equal 'Verified DNS mapping preserved' (Get-DNSErrorClassification $verified).Classification 'DNS_NAME_ERROR'
$unknown=New-Object System.Management.Automation.ErrorRecord (New-Object ComponentModel.Win32Exception 'x'),'UNKNOWN',([Management.Automation.ErrorCategory]::ResourceUnavailable),'x'
Assert-Equal 'Unknown DNS mapping remains generic' (Get-DNSErrorClassification $unknown).Classification 'DNS_QUERY_ERROR'

Write-Output "`nTests passed: $script:Passed";Write-Output "Tests failed: $script:Failed";if($script:Failed){throw "$script:Failed test(s) failed."}
