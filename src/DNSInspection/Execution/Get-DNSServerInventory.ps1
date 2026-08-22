function Get-DNSServerInventory {
    [CmdletBinding()]
    param()

    $command = 'Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop'
    try {
        $records = @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop)
        [PSCustomObject]@{ Command = $command; Records = $records; RawOutput = ($records | Out-String -Width 4096); Error = $null; RawErrorRecord = $null }
    }
    catch {
        [PSCustomObject]@{ Command = $command; Records = @(); RawOutput = ''; Error = $_.Exception.Message; RawErrorRecord = $_ }
    }
}
