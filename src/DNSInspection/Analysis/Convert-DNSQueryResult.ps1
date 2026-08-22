function Convert-DNSQueryResult {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$ExecutionResult)

    $rawRecords = @($ExecutionResult.RawRecords)
    if ($null -ne $ExecutionResult.RawErrorRecord) {
        $errorEvidence = Get-DNSErrorClassification -ErrorRecord $ExecutionResult.RawErrorRecord
        return [PSCustomObject]@{
            ProbeSequence = $ExecutionResult.ProbeSequence; ProbeKind = $ExecutionResult.ProbeKind; QueryName = $ExecutionResult.QueryName; DnsServer = $ExecutionResult.DnsServer
            StartTimestamp = $ExecutionResult.StartTimestamp; EndTimestamp = $ExecutionResult.EndTimestamp; ExactCommand = $ExecutionResult.ExactCommand
            QueryExecution = 'ERROR'; ResponseClassification = $errorEvidence.Classification; FinalAddressStatus = 'NOT_AVAILABLE'
            ARecords = @(); CNAMERecords = @(); RawRecords = $rawRecords; RawOutput = $ExecutionResult.RawOutput; RawErrorRecord = $ExecutionResult.RawErrorRecord; ErrorEvidence = $errorEvidence
        }
    }

    $aRecords = @()
    $cnames = @()
    foreach ($record in $rawRecords) {
        $type = [string]$record.Type
        if ($type -eq 'A') {
            $parsed = $null
            if ([System.Net.IPAddress]::TryParse([string]$record.IPAddress, [ref]$parsed) -and $parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                $aRecords += [PSCustomObject]@{ Name = [string]$record.Name; IPAddress = $parsed.ToString(); TTL = $record.TTL; RawRecord = $record }
            }
        }
        elseif ($type -eq 'CNAME') {
            $cnames += [PSCustomObject]@{ Name = [string]$record.Name; NameHost = [string]$record.NameHost; TTL = $record.TTL; RawRecord = $record }
        }
    }
    $aRecords = @($aRecords); $cnames = @($cnames)
    [PSCustomObject]@{
        ProbeSequence = $ExecutionResult.ProbeSequence; ProbeKind = $ExecutionResult.ProbeKind; QueryName = $ExecutionResult.QueryName; DnsServer = $ExecutionResult.DnsServer
        StartTimestamp = $ExecutionResult.StartTimestamp; EndTimestamp = $ExecutionResult.EndTimestamp; ExactCommand = $ExecutionResult.ExactCommand
        QueryExecution = 'COMPLETED'; ResponseClassification = if ($rawRecords.Count) { 'SUCCESS_RESPONSE' } else { 'UNKNOWN_OR_NOT_AVAILABLE' }
        FinalAddressStatus = if ($aRecords.Count) { 'FINAL_A_PRESENT' } else { 'NO_FINAL_A' }
        ARecords = $aRecords; CNAMERecords = $cnames; RawRecords = $rawRecords; RawOutput = $ExecutionResult.RawOutput; RawErrorRecord = $null; ErrorEvidence = $null
    }
}
