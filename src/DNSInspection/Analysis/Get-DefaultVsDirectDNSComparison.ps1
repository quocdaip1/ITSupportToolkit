function Get-DefaultVsDirectDNSComparison {
    [CmdletBinding()]
    param([AllowNull()][object]$DefaultResult, [AllowEmptyCollection()][object[]]$DirectResults = @())
    $direct = @(Get-DNSServerConsistency -DirectResults @($DirectResults))
    $defaultSuccess = $null -ne $DefaultResult -and $DefaultResult.QueryExecution -eq 'COMPLETED' -and $DefaultResult.ResponseClassification -eq 'SUCCESS_RESPONSE' -and $DefaultResult.FinalAddressStatus -eq 'FINAL_A_PRESENT'
    $state = if ($null -eq $DefaultResult) { 'DEFAULT_NOT_TESTED' }
        elseif ($defaultSuccess -and $direct.State -eq 'ALL_TESTED_SERVERS_QUERY_SUCCEEDED') { 'DEFAULT_SUCCESS_ALL_DIRECT_SUCCESS' }
        elseif (-not $defaultSuccess -and $direct.State -eq 'ALL_TESTED_SERVERS_QUERY_SUCCEEDED') { 'DEFAULT_ERROR_ALL_DIRECT_SUCCESS' }
        elseif ($defaultSuccess -and $direct.State -eq 'MIXED_SERVER_RESULTS') { 'DEFAULT_SUCCESS_MIXED_DIRECT' }
        elseif (-not $defaultSuccess -and $direct.State -eq 'ALL_TESTED_SERVERS_NO_SUCCESS') { 'DEFAULT_ERROR_ALL_DIRECT_NO_SUCCESS' }
        elseif ($defaultSuccess -and $direct.State -eq 'NO_DIRECT_SERVER_TESTS') { 'DEFAULT_SUCCESS_NO_DIRECT_TESTS' }
        else { 'DEFAULT_AND_DIRECT_EVIDENCE_OTHER' }
    [PSCustomObject]@{ State = $state; DefaultSuccess = $defaultSuccess; DirectConsistency = $direct }
}
