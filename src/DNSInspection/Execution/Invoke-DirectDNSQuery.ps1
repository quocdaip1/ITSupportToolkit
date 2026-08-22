function Invoke-DirectDNSQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$QueryName,
        [Parameter(Mandatory)][System.Net.IPAddress]$DnsServer,
        [Parameter(Mandatory)][int]$ProbeSequence,
        [scriptblock]$Resolver = { param($Name, $Server) Resolve-DnsName -Name $Name -Type A -Server $Server.ToString() -DnsOnly -NoHostsFile -ErrorAction Stop }
    )

    if ($DnsServer.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { throw 'DnsServer must be a literal IPv4 System.Net.IPAddress.' }
    $serverText = $DnsServer.ToString()
    $command = "Resolve-DnsName -Name '$QueryName' -Type A -Server '$serverText' -DnsOnly -NoHostsFile -ErrorAction Stop"
    $start = Get-Date
    try {
        $records = @(& $Resolver $QueryName $DnsServer)
        [PSCustomObject]@{ ProbeSequence = $ProbeSequence; ProbeKind = 'DIRECT_CONFIGURED_SERVER'; QueryName = $QueryName; DnsServer = $serverText; StartTimestamp = $start; EndTimestamp = Get-Date; ExactCommand = $command; RawRecords = $records; RawOutput = ($records | Out-String -Width 4096); RawErrorRecord = $null }
    }
    catch {
        [PSCustomObject]@{ ProbeSequence = $ProbeSequence; ProbeKind = 'DIRECT_CONFIGURED_SERVER'; QueryName = $QueryName; DnsServer = $serverText; StartTimestamp = $start; EndTimestamp = Get-Date; ExactCommand = $command; RawRecords = @(); RawOutput = ''; RawErrorRecord = $_ }
    }
}

function Invoke-DNSQueryProbeSequence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Query,
        [AllowEmptyCollection()][object[]]$DirectProbeServers = @(),
        [scriptblock]$DefaultResolver = { param($Name) Resolve-DnsName -Name $Name -Type A -DnsOnly -NoHostsFile -ErrorAction Stop },
        [scriptblock]$DirectResolver = { param($Name, $Server) Resolve-DnsName -Name $Name -Type A -Server $Server.ToString() -DnsOnly -NoHostsFile -ErrorAction Stop }
    )

    $sequence = 0
    $defaultResult = $null
    $directResults = @()
    if ($Query.RunDefaultResolver) {
        $sequence++
        $defaultResult = Convert-DNSQueryResult -ExecutionResult (Invoke-DefaultDNSQuery -QueryName $Query.QueryName -ProbeSequence $sequence -Resolver $DefaultResolver)
    }
    if ($Query.TestConfiguredDnsServers) {
        foreach ($server in @($DirectProbeServers)) {
            $sequence++
            $directResults += Convert-DNSQueryResult -ExecutionResult (Invoke-DirectDNSQuery -QueryName $Query.AbsoluteQueryName -DnsServer $server.ServerAddress -ProbeSequence $sequence -Resolver $DirectResolver)
        }
    }
    $directResults = @($directResults)
    [PSCustomObject]@{ DefaultResult = $defaultResult; DirectResults = $directResults; Results = @(@($defaultResult | Where-Object { $null -ne $_ }) + $directResults) }
}
