function Invoke-NetworkDiagnosticRun {
    [CmdletBinding()] param([string]$ExternalConnectivityConfigurationPath,[string]$DNSInspectionConfigurationPath)
    $started=Get-Date;$runId=[guid]::NewGuid().ToString();$registry=New-RawEvidenceRegistry $runId
    $shared=Get-SharedNetworkEvidence
    $workflow=Invoke-ValidatedModuleWorkflows $shared $registry $ExternalConnectivityConfigurationPath $DNSInspectionConfigurationPath
    $modules=@($workflow.ModuleResults)
    $adapter=Get-AdapterLayerSummary ($modules|Where-Object ModuleId -EQ 'network.adapter-inspection'|Select-Object -First 1)
    $ip=Get-IPConfigurationLayerSummary ($modules|Where-Object ModuleId -EQ 'network.ip-configuration-inspection'|Select-Object -First 1)
    $gateway=Get-GatewayLayerSummary ($modules|Where-Object ModuleId -EQ 'network.gateway-reachability-inspection'|Select-Object -First 1)
    $external=Get-ExternalConnectivityLayerSummary ($modules|Where-Object ModuleId -EQ 'network.external-connectivity-inspection'|Select-Object -First 1)
    $dns=Get-DNSLayerSummary ($modules|Where-Object ModuleId -EQ 'network.dns-inspection'|Select-Object -First 1)
    $layers=@($adapter,$ip,$gateway,$external,$dns)
    $findings=@(Get-NetworkCorrelationFindings $layers);$first=Get-FirstMeaningfulDiscrepancy $layers $findings;$guidance=Get-NextDiagnosticLayer $layers $first
    $traffic=@($modules|Where-Object{$_.Traffic-and$_.Traffic.GeneratedActiveTraffic}|ForEach-Object{$_.Traffic})
    $safety=[PSCustomObject]@{SystemConfigurationChange='None';CorrelationLayerAddsActiveProbe=$false;UnderlyingDiagnosticRunGeneratedTraffic=($traffic.Count-gt0);TrafficGeneratingModules=@($traffic);Risk='Low';Rollback='Not applicable'}
    $ended=Get-Date;$hostContext=[PSCustomObject]@{ComputerName=$env:COMPUTERNAME;PowerShellVersion=$PSVersionTable.PSVersion.ToString();PSEdition=$PSVersionTable.PSEdition;ProcessArchitecture=if([Environment]::Is64BitProcess){'64-bit'}else{'32-bit'};Is64BitProcess=[Environment]::Is64BitProcess}
    New-DiagnosticRunResult $runId $started $ended $hostContext $modules $layers $findings $first $guidance $safety $registry @($workflow.ExecutionLog)
}
