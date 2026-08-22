function Get-DNSServerConsistency {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$DirectResults = @())
    $results = @($DirectResults)
    if (-not $results.Count) { return [PSCustomObject]@{ State = 'NO_DIRECT_SERVER_TESTS'; SuccessfulCount = 0; TestedCount = 0 } }
    $success = @($results | Where-Object { $_.QueryExecution -eq 'COMPLETED' -and $_.ResponseClassification -eq 'SUCCESS_RESPONSE' -and $_.FinalAddressStatus -eq 'FINAL_A_PRESENT' }).Count
    $state = if ($success -eq $results.Count) { 'ALL_TESTED_SERVERS_QUERY_SUCCEEDED' } elseif ($success -eq 0) { 'ALL_TESTED_SERVERS_NO_SUCCESS' } else { 'MIXED_SERVER_RESULTS' }
    [PSCustomObject]@{ State = $state; SuccessfulCount = $success; TestedCount = $results.Count }
}
