function Get-DNSSuffixContext {
    [CmdletBinding()]
    param()

    $sources = @(
        @{ Name = 'DnsClient'; Command = 'Get-DnsClient -ErrorAction Stop'; Query = { Get-DnsClient -ErrorAction Stop } },
        @{ Name = 'DnsClientGlobalSetting'; Command = 'Get-DnsClientGlobalSetting -ErrorAction Stop'; Query = { Get-DnsClientGlobalSetting -ErrorAction Stop } }
    )
    $results = foreach ($source in $sources) {
        try { $records = @(& $source.Query); [PSCustomObject]@{ Name = $source.Name; Command = $source.Command; Records = $records; RawOutput = ($records | Out-String -Width 4096); Error = $null; RawErrorRecord = $null } }
        catch { [PSCustomObject]@{ Name = $source.Name; Command = $source.Command; Records = @(); RawOutput = ''; Error = $_.Exception.Message; RawErrorRecord = $_ } }
    }
    return @($results)
}
