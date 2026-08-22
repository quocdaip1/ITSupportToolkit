[CmdletBinding()]
param()

$projectRoot = Split-Path $PSScriptRoot -Parent
$featureRoot = Join-Path $projectRoot 'src\ExternalConnectivityInspection'
. (Join-Path $projectRoot 'src\GatewayReachabilityInspection\Analysis\Get-GatewayReachabilityInterpretation.ps1')
. (Join-Path $featureRoot 'Configuration\Read-ExternalTargetConfiguration.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-ExternalIcmpProbe.ps1')
. (Join-Path $featureRoot 'Execution\Invoke-ExternalTcpProbe.ps1')
. (Join-Path $featureRoot 'Analysis\Get-GatewayPrerequisiteStatus.ps1')
. (Join-Path $featureRoot 'Analysis\Get-ExternalTargetRelationship.ps1')
. (Join-Path $featureRoot 'Analysis\Get-ExternalConnectivityInterpretation.ps1')
. (Join-Path $featureRoot 'Presentation\Show-ExternalConnectivityInspection.ps1')

$script:Passed = 0
$script:Failed = 0
function Assert-Equal { param([string]$Name, [AllowNull()][object]$Actual, [AllowNull()][object]$Expected) if ($Actual -eq $Expected) { "PASS: $Name"; $script:Passed++ } else { "FAIL: $Name (expected '$Expected', got '$Actual')"; $script:Failed++ } }
function Assert-True { param([string]$Name, [bool]$Condition) Assert-Equal $Name $Condition $true }
function Assert-Contains { param([string]$Name, [string]$Actual, [string]$Expected) Assert-True $Name ($Actual -like "*$Expected*") }

function New-Address { param([string]$Address, [AllowNull()][object]$Prefix) [PSCustomObject]@{ IPAddress = $Address; PrefixLength = $Prefix } }
function Get-Relationship { param([string]$Target, [object[]]$Addresses) Get-ExternalTargetRelationship -Target ([IPAddress]$Target) -LocalAddresses $Addresses }

Assert-Equal 'Target inside local /24' (Get-Relationship '192.168.1.20' @((New-Address '192.168.1.99' 24))).Classification 'ON_LINK_TARGET'
Assert-Equal 'Target outside local /24' (Get-Relationship '192.168.2.20' @((New-Address '192.168.1.99' 24))).Classification 'OFF_LINK_TARGET'
Assert-Equal 'Private off-link target is eligible' (Get-Relationship '10.10.1.20' @((New-Address '10.60.19.50' 24))).Classification 'OFF_LINK_TARGET'
Assert-Equal 'Multiple interfaces target matches one' (Get-Relationship '172.16.2.4' @((New-Address '10.0.0.3' 24), (New-Address '172.16.2.8' 24))).Classification 'ON_LINK_TARGET'
Assert-Equal 'Multiple interfaces target matches none' (Get-Relationship '192.168.9.4' @((New-Address '10.0.0.3' 24), (New-Address '172.16.2.8' 24))).Classification 'OFF_LINK_TARGET'
Assert-Equal 'Missing prefix is ambiguous' (Get-Relationship '192.168.9.4' @((New-Address '10.0.0.3' $null))).Classification 'AMBIGUOUS_TARGET_RELATIONSHIP'
Assert-Equal 'Invalid address evidence is ambiguous' (Get-Relationship '192.168.9.4' @((New-Address 'invalid' 24))).Classification 'AMBIGUOUS_TARGET_RELATIONSHIP'
Assert-Equal 'Invalid prefix text is ambiguous' (Get-Relationship '192.168.9.4' @((New-Address '10.0.0.3' 'invalid'))).Classification 'AMBIGUOUS_TARGET_RELATIONSHIP'
Assert-Equal 'No local address evidence is ambiguous' (Get-Relationship '192.168.9.4' @()).Classification 'AMBIGUOUS_TARGET_RELATIONSHIP'
Assert-Equal 'Valid match wins over incomplete evidence' (Get-Relationship '10.0.0.9' @((New-Address 'invalid' 24), (New-Address '10.0.0.3' 24))).Classification 'ON_LINK_TARGET'
Assert-Equal 'On-link target is not eligible' (Get-Relationship '10.0.0.9' @((New-Address '10.0.0.3' 24))).Eligible $false
Assert-Equal 'Ambiguous target is not eligible' (Get-Relationship '10.0.0.9' @()).Eligible $false
$relationshipSet = @(
    (Get-Relationship '10.0.0.9' @((New-Address '10.0.0.3' 24))),
    (Get-Relationship '192.168.9.4' @()),
    (Get-Relationship '172.16.9.4' @((New-Address '10.0.0.3' 24)))
)
Assert-Equal 'Only off-link targets enter the external probe path' @($relationshipSet | Where-Object Eligible).Count 1

$tempConfig = Join-Path ([IO.Path]::GetTempPath()) ('itsupport-v04-' + [guid]::NewGuid().ToString() + '.json')
try {
    @'
{"IcmpAttempts":2,"TcpTimeoutMilliseconds":500,"Targets":[{"Description":"enabled","IPAddress":"10.10.1.20","Enabled":true,"ICMPEnabled":true,"TcpPorts":[443,443]},{"Description":"disabled","IPAddress":"203.0.113.10","Enabled":false,"ICMPEnabled":true,"TcpPorts":[443]}]}
'@ | Set-Content -LiteralPath $tempConfig -Encoding UTF8
    $config = Read-ExternalTargetConfiguration $tempConfig
    Assert-Equal 'One enabled target normalized' $config.ActiveTargets.Count 1
    Assert-Equal 'One disabled target normalized' $config.DisabledTargets.Count 1
    Assert-True 'Literal address parsed into IPAddress' ($config.ActiveTargets[0].IPAddress -is [System.Net.IPAddress])
    Assert-Equal 'Normalized address is generated after parsing' $config.ActiveTargets[0].Address '10.10.1.20'
    Assert-Equal 'Description is preserved' $config.ActiveTargets[0].Description 'enabled'
    Assert-Equal 'Duplicate TCP ports normalized' $config.ActiveTargets[0].TcpPorts.Count 1
    Assert-Equal 'Configured ICMP count retained' $config.IcmpAttempts 2
}
finally { if (Test-Path -LiteralPath $tempConfig) { Remove-Item -LiteralPath $tempConfig } }

$invalidConfig = Join-Path ([IO.Path]::GetTempPath()) ('itsupport-v04-' + [guid]::NewGuid().ToString() + '.json')
try {
    '{"Targets":[{"Description":"hostname","IPAddress":"example.com","Enabled":true,"ICMPEnabled":true,"TcpPorts":[]}]}' | Set-Content -LiteralPath $invalidConfig -Encoding UTF8
    $config = Read-ExternalTargetConfiguration $invalidConfig
    Assert-Equal 'Hostname configuration creates no active targets' $config.ActiveTargets.Count 0
    Assert-Equal 'Hostname configuration is retained as invalid' $config.InvalidTargets.Count 1
}
finally { if (Test-Path -LiteralPath $invalidConfig) { Remove-Item -LiteralPath $invalidConfig } }

# Exact approved real-machine JSON contract and the same active-target gate
# used by the entrypoint. This path performs configuration work only.
$approvedConfigPath = Join-Path ([IO.Path]::GetTempPath()) ('itsupport-v04-' + [guid]::NewGuid().ToString() + '.json')
try {
    @'
{"Targets":[{"Enabled":true,"IPAddress":"1.1.1.1","ICMPEnabled":true,"TcpPorts":[443],"Description":"V0.4 real-machine validation target"}]}
'@ | Set-Content -LiteralPath $approvedConfigPath -Encoding UTF8
    $approvedConfig = Read-ExternalTargetConfiguration $approvedConfigPath
    Assert-Equal 'Approved schema has no invalid targets' $approvedConfig.InvalidTargets.Count 0
    Assert-Equal 'Approved schema creates one active target' $approvedConfig.ActiveTargets.Count 1
    Assert-True 'Approved schema produces System.Net.IPAddress' ($approvedConfig.ActiveTargets[0].IPAddress -is [System.Net.IPAddress])
    Assert-Equal 'Approved schema parsed address value' $approvedConfig.ActiveTargets[0].IPAddress.ToString() '1.1.1.1'
    Assert-Equal 'Approved schema preserves Description' $approvedConfig.ActiveTargets[0].Description 'V0.4 real-machine validation target'
    Assert-True 'Loader to entrypoint gate recognizes active configuration' (Test-ExternalTargetConfigurationActive $approvedConfig)
    $entrypointNoActiveMessage = if (-not (Test-ExternalTargetConfigurationActive $approvedConfig)) { 'No active external connectivity configuration was supplied.' } else { '' }
    Assert-Equal 'Valid enabled target does not enter no-active path' $entrypointNoActiveMessage ''
}
finally { if (Test-Path -LiteralPath $approvedConfigPath) { Remove-Item -LiteralPath $approvedConfigPath } }

foreach ($negativeCase in @(
    @{ Name = 'Hostname in IPAddress'; Value = 'example.com' },
    @{ Name = 'Malformed IPv4'; Value = '999.1.2.3' },
    @{ Name = 'Missing IPAddress'; Value = $null },
    @{ Name = 'IPv6'; Value = '2001:db8::1' }
)) {
    $negativePath = Join-Path ([IO.Path]::GetTempPath()) ('itsupport-v04-' + [guid]::NewGuid().ToString() + '.json')
    try {
        $addressProperty = if ($null -eq $negativeCase.Value) { '' } else { ',"IPAddress":"' + $negativeCase.Value + '"' }
        ('{"Targets":[{"Enabled":true,"ICMPEnabled":true,"TcpPorts":[443],"Description":"negative"' + $addressProperty + '}]}') | Set-Content -LiteralPath $negativePath -Encoding UTF8
        $negativeConfig = Read-ExternalTargetConfiguration $negativePath
        Assert-Equal "$($negativeCase.Name) is invalid" $negativeConfig.InvalidTargets.Count 1
        Assert-Equal "$($negativeCase.Name) creates no active target" $negativeConfig.ActiveTargets.Count 0
        Assert-Equal "$($negativeCase.Name) cannot pass entrypoint gate" (Test-ExternalTargetConfigurationActive $negativeConfig) $false
    }
    finally { if (Test-Path -LiteralPath $negativePath) { Remove-Item -LiteralPath $negativePath } }
}

$example = Read-ExternalTargetConfiguration (Join-Path $projectRoot 'config\external-connectivity-targets.example.json')
Assert-Equal 'Example has zero active targets' $example.ActiveTargets.Count 0
Assert-True 'Example contains disabled documentation target' ($example.DisabledTargets.Count -gt 0)
$noConfigOutput = (Show-ExternalConnectivityInspection -Configuration ([PSCustomObject]@{ Error = $null }) -NoActiveConfiguration 6>&1 | Out-String)
Assert-Contains 'No-config output states no active configuration' $noConfigOutput 'No active external connectivity configuration was supplied.'
Assert-Contains 'No-config output states no probes sent' $noConfigOutput 'No external probes were sent.'

# PowerShell 5.1 collection-shape regression.
$zero = @($null | Where-Object { $_ })
$one = @([PSCustomObject]@{ Target = 'one' })
$many = @([PSCustomObject]@{ Target = 'one' }, [PSCustomObject]@{ Target = 'two' })
Assert-Equal 'Zero output normalizes to array count zero' $zero.Count 0
Assert-Equal 'Scalar PSCustomObject normalizes to array count one' $one.Count 1
Assert-Equal 'Many outputs preserve array count' $many.Count 2

function New-FakeTcpClient {
    param([bool]$WaitResult, [AllowNull()][System.Exception]$EndException)
    $script:FakeWaitDisposed = $false
    $script:FakeClientDisposed = $false
    $script:FakeTargetType = $null
    $script:FakeWaitResult = $WaitResult
    $script:FakeEndException = $EndException
    $wait = [PSCustomObject]@{}
    $wait | Add-Member ScriptMethod WaitOne { param($milliseconds, $exitContext) return $script:FakeWaitResult }
    $wait | Add-Member ScriptMethod Dispose { $script:FakeWaitDisposed = $true }
    $async = [PSCustomObject]@{ AsyncWaitHandle = $wait }
    $script:FakeAsync = $async
    $client = [PSCustomObject]@{}
    $client | Add-Member ScriptMethod BeginConnect { param($address, $port, $callback, $state) $script:FakeTargetType = $address.GetType().FullName; return $script:FakeAsync }
    $client | Add-Member ScriptMethod EndConnect { param($asyncResult) if ($script:FakeEndException) { throw $script:FakeEndException } }
    $client | Add-Member ScriptMethod Dispose { $script:FakeClientDisposed = $true }
    return $client
}

function Invoke-FakeTcpCase {
    param([bool]$WaitResult, [AllowNull()][System.Exception]$Exception)
    $script:CurrentFakeClient = New-FakeTcpClient $WaitResult $Exception
    Invoke-ExternalTcpProbe -Target ([IPAddress]'192.0.2.10') -Port 443 -TimeoutMilliseconds 10 -TcpClientFactory { $script:CurrentFakeClient }
}

$connected = Invoke-FakeTcpCase $true $null
Assert-Equal 'TCP connected classification' $connected.Status 'TCP_CONNECTED'
Assert-Equal 'TCP executor uses literal IPAddress object' $script:FakeTargetType 'System.Net.IPAddress'
Assert-True 'Wait handle cleanup after success' $script:FakeWaitDisposed
Assert-True 'TcpClient cleanup after success' $script:FakeClientDisposed

$timeout = Invoke-FakeTcpCase $false $null
Assert-Equal 'TCP timeout classification' $timeout.Status 'TCP_TIMEOUT'
Assert-True 'Wait handle cleanup after timeout' $script:FakeWaitDisposed
Assert-True 'TcpClient cleanup after timeout' $script:FakeClientDisposed

$socketCases = @(
    @{ Code = [Net.Sockets.SocketError]::ConnectionRefused; Status = 'TCP_CONNECTION_REFUSED' },
    @{ Code = [Net.Sockets.SocketError]::TimedOut; Status = 'TCP_TIMEOUT' },
    @{ Code = [Net.Sockets.SocketError]::NetworkUnreachable; Status = 'TCP_NETWORK_UNREACHABLE' },
    @{ Code = [Net.Sockets.SocketError]::HostUnreachable; Status = 'TCP_HOST_UNREACHABLE' },
    @{ Code = [Net.Sockets.SocketError]::ConnectionReset; Status = 'TCP_OTHER_SOCKET_ERROR' }
)
foreach ($case in $socketCases) {
    $exception = New-Object Net.Sockets.SocketException ([int]$case.Code)
    $result = Invoke-FakeTcpCase $true $exception
    Assert-Equal "Socket classification $($case.Code)" $result.Status $case.Status
    Assert-Equal "Socket code preserved $($case.Code)" $result.SocketErrorCode ([string]$case.Code)
    Assert-True "Wait handle cleanup after $($case.Code)" $script:FakeWaitDisposed
    Assert-True "TcpClient cleanup after $($case.Code)" $script:FakeClientDisposed
}
$other = Invoke-FakeTcpCase $true ([InvalidOperationException]::new('test'))
Assert-Equal 'Non-socket exception classification' $other.Status 'TCP_OTHER_ERROR'
Assert-True 'Cleanup after non-socket exception' ($script:FakeWaitDisposed -and $script:FakeClientDisposed)

$hostnameRejected = $false
try { Invoke-ExternalTcpProbe -Target 'example.com' -Port 443 -TcpClientFactory { throw 'must not run' } | Out-Null } catch { $hostnameRejected = $true }
Assert-True 'Hostname cannot reach TCP executor' $hostnameRejected

function New-Icmp { param([int]$Success) [PSCustomObject]@{ AttemptCount = 3; SuccessCount = $Success; FailureCount = 3 - $Success; PacketLossPercent = if ($Success) { 0 } else { 100 }; Attempts = @() } }
function New-Tcp { param([string]$Status, [int]$Port = 443) [PSCustomObject]@{ Status = $Status; Port = $Port } }
$matrix = @(
    @{ Name='ICMP pass TCP pass'; Icmp=(New-Icmp 3); Tcp=@((New-Tcp 'TCP_CONNECTED')); Text='accepted' },
    @{ Name='ICMP fail TCP pass'; Icmp=(New-Icmp 0); Tcp=@((New-Tcp 'TCP_CONNECTED')); Text='even though ICMP' },
    @{ Name='ICMP pass TCP fail'; Icmp=(New-Icmp 3); Tcp=@((New-Tcp 'TCP_TIMEOUT')); Text='not proven unreachable' },
    @{ Name='ICMP fail TCP fail'; Icmp=(New-Icmp 0); Tcp=@((New-Tcp 'TCP_TIMEOUT')); Text='cannot isolate' },
    @{ Name='ICMP disabled TCP pass'; Icmp=$null; Tcp=@((New-Tcp 'TCP_CONNECTED')); Text='ICMP was disabled' },
    @{ Name='ICMP disabled TCP fail'; Icmp=$null; Tcp=@((New-Tcp 'TCP_TIMEOUT')); Text='does not prove' },
    @{ Name='Mixed TCP ports'; Icmp=(New-Icmp 3); Tcp=@((New-Tcp 'TCP_CONNECTED' 80),(New-Tcp 'TCP_CONNECTION_REFUSED' 443)); Text='differ by port' }
)
foreach ($case in $matrix) { $finding = Get-ExternalConnectivityInterpretation $case.Icmp $case.Tcp; Assert-Contains $case.Name $finding.Interpretation $case.Text; Assert-True "$($case.Name) has all conclusion fields" (-not [string]::IsNullOrWhiteSpace($finding.Evidence) -and -not [string]::IsNullOrWhiteSpace($finding.Limitation) -and -not [string]::IsNullOrWhiteSpace($finding.NextTroubleshootingHypothesis)) }
$mixedTargetResults = @(
    (Get-ExternalConnectivityInterpretation (New-Icmp 3) @((New-Tcp 'TCP_CONNECTED'))),
    (Get-ExternalConnectivityInterpretation (New-Icmp 0) @((New-Tcp 'TCP_TIMEOUT')))
)
Assert-Equal 'Mixed target results remain two separate conclusions' $mixedTargetResults.Count 2
Assert-True 'Mixed target conclusions preserve different evidence' ($mixedTargetResults[0].Evidence -ne $mixedTargetResults[1].Evidence)

Assert-Equal 'No gateway evidence status' (Get-GatewayPrerequisiteStatus @()).Status 'GATEWAY_NOT_EVALUATED'
Assert-Equal 'Gateway confirmed status' (Get-GatewayPrerequisiteStatus @([PSCustomObject]@{ IcmpSummary = (New-Icmp 3) })).Status 'GATEWAY_ICMP_CONFIRMED'
Assert-Equal 'Gateway no reply status' (Get-GatewayPrerequisiteStatus @([PSCustomObject]@{ IcmpSummary = (New-Icmp 0) })).Status 'GATEWAY_EVALUATED_NO_ICMP_REPLY'
Assert-Equal 'Gateway mixed status' (Get-GatewayPrerequisiteStatus @([PSCustomObject]@{ IcmpSummary = (New-Icmp 3) }, [PSCustomObject]@{ IcmpSummary = (New-Icmp 0) })).Status 'GATEWAY_EVIDENCE_MIXED'

$sourceFiles = Get-ChildItem -LiteralPath $featureRoot -Filter '*.ps1' -Recurse
$sourceText = ($sourceFiles | Get-Content) -join "`n"
foreach ($phrase in @('Internet working','Internet down','Network healthy','Network down')) { Assert-Equal "Production omits prohibited conclusion: $phrase" ($sourceText -match [regex]::Escape($phrase)) $false }
foreach ($command in @('Resolve-DnsName','nslookup','Invoke-WebRequest','Invoke-RestMethod','curl','wget','tracert','pathping','Find-NetRoute','Clear-NetNeighbor','Remove-NetNeighbor','New-NetRoute','Remove-NetRoute','Set-NetRoute','netsh','ipconfig /release','ipconfig /renew','Restart-NetAdapter','Disable-NetAdapter','Enable-NetAdapter','Set-NetIPInterface','New-NetIPAddress','Remove-NetIPAddress','Set-DnsClientServerAddress','Set-NetFirewallRule','New-NetFirewallRule','Remove-NetFirewallRule')) { Assert-Equal "Production excludes command: $command" ($sourceText -match [regex]::Escape($command)) $false }
Assert-Contains 'Routing limitation line one is present' $sourceText 'Windows routing selected the path for this external probe.'
Assert-Contains 'Routing limitation line two is present' $sourceText 'V0.4 does not verify which interface, route, or gateway carried the traffic.'
Assert-Equal 'Production has no hard-coded active public IPv4 target' ($sourceText -match "(?:8\.8\.8\.8|1\.1\.1\.1|9\.9\.9\.9)") $false

Write-Output "`nTests passed: $script:Passed"
Write-Output "Tests failed: $script:Failed"
if ($script:Failed -gt 0) { throw "$script:Failed test(s) failed." }
