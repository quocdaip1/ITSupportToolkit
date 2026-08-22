function Get-GatewayPrerequisiteStatus {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$GatewayProbeResults = @())

    $results = @($GatewayProbeResults)
    if ($results.Count -eq 0) {
        return [PSCustomObject]@{
            Status = 'GATEWAY_NOT_EVALUATED'
            Evidence = 'No usable gateway target was available for prerequisite ICMP evaluation.'
            Interpretation = 'External probes may still be attempted when an eligible external target exists.'
            Limitation = 'Gateway evidence is incomplete, and no particular gateway can be attributed to an external probe.'
        }
    }

    $withReply = @($results | Where-Object { [int]$_.IcmpSummary.SuccessCount -gt 0 }).Count
    $status = if ($withReply -eq $results.Count) { 'GATEWAY_ICMP_CONFIRMED' } elseif ($withReply -eq 0) { 'GATEWAY_EVALUATED_NO_ICMP_REPLY' } else { 'GATEWAY_EVIDENCE_MIXED' }
    [PSCustomObject]@{
        Status = $status
        Evidence = "$withReply of $($results.Count) configured gateway targets returned at least one ICMP reply."
        Interpretation = switch ($status) {
            'GATEWAY_ICMP_CONFIRMED' { 'ICMP replies were observed from every evaluated gateway target.' }
            'GATEWAY_EVALUATED_NO_ICMP_REPLY' { 'No evaluated gateway target returned an ICMP reply. This does not automatically block external testing.' }
            default { 'Gateway ICMP evidence is mixed and each target result remains separate.' }
        }
        Limitation = 'Gateway ICMP evidence does not identify which interface, route, or gateway an external probe uses.'
    }
}
