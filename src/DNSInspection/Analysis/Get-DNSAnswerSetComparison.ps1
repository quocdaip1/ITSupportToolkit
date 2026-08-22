function Get-DNSNormalizedAddressSet {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$ARecords = @())
    return @($ARecords | ForEach-Object { [string]$_.IPAddress } | Where-Object { $_ } | Sort-Object -Unique)
}

function Get-DNSAnswerSetComparison {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Results = @())

    $eligible = @($Results | Where-Object FinalAddressStatus -EQ 'FINAL_A_PRESENT')
    if ($eligible.Count -lt 2) { return [PSCustomObject]@{ Dimension = 'FINAL_ADDRESS_SET_COMPARISON'; State = 'NOT_AVAILABLE'; Sets = @() } }
    $sets = @($eligible | ForEach-Object { [PSCustomObject]@{ Source = if ($_.DnsServer) { $_.DnsServer } else { 'DEFAULT_RESOLVER' }; Values = @(Get-DNSNormalizedAddressSet -ARecords $_.ARecords) } })
    $reference = ($sets[0].Values -join '|')
    $equivalent = @($sets | Where-Object { ($_.Values -join '|') -ne $reference }).Count -eq 0
    [PSCustomObject]@{ Dimension = 'FINAL_ADDRESS_SET_COMPARISON'; State = if ($equivalent) { 'EQUIVALENT' } else { 'DIFFERENT' }; Sets = $sets }
}
