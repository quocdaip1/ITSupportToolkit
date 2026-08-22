function Invoke-DefaultDNSQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$QueryName,
        [Parameter(Mandatory)][int]$ProbeSequence,
        [scriptblock]$Resolver = { param($Name) Resolve-DnsName -Name $Name -Type A -DnsOnly -NoHostsFile -ErrorAction Stop }
    )

    $command = "Resolve-DnsName -Name '$QueryName' -Type A -DnsOnly -NoHostsFile -ErrorAction Stop"
    $start = Get-Date
    try {
        $records = @(& $Resolver $QueryName)
        [PSCustomObject]@{ ProbeSequence = $ProbeSequence; ProbeKind = 'DEFAULT_RESOLVER'; QueryName = $QueryName; DnsServer = $null; StartTimestamp = $start; EndTimestamp = Get-Date; ExactCommand = $command; RawRecords = $records; RawOutput = ($records | Out-String -Width 4096); RawErrorRecord = $null }
    }
    catch {
        [PSCustomObject]@{ ProbeSequence = $ProbeSequence; ProbeKind = 'DEFAULT_RESOLVER'; QueryName = $QueryName; DnsServer = $null; StartTimestamp = $start; EndTimestamp = Get-Date; ExactCommand = $command; RawRecords = @(); RawOutput = ''; RawErrorRecord = $_ }
    }
}
