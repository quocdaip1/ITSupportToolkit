function Get-ExternalConnectivityInterpretation {
    [CmdletBinding()]
    param(
        [AllowNull()][object]$IcmpSummary,
        [AllowEmptyCollection()][object[]]$TcpResults = @()
    )

    $tcpResults = @($TcpResults)
    $icmpState = if ($null -eq $IcmpSummary) { 'DISABLED' } elseif ([int]$IcmpSummary.SuccessCount -gt 0) { 'PASS' } else { 'FAIL' }
    $tcpPassed = @($tcpResults | Where-Object Status -EQ 'TCP_CONNECTED').Count
    $tcpFailed = $tcpResults.Count - $tcpPassed
    $tcpState = if ($tcpResults.Count -eq 0) { 'DISABLED' } elseif ($tcpPassed -eq $tcpResults.Count) { 'PASS' } elseif ($tcpPassed -eq 0) { 'FAIL' } else { 'MIXED' }

    $evidence = "ICMP=$icmpState; TCP=$tcpState; TCP connected=$tcpPassed; TCP not connected=$tcpFailed."
    $interpretation = if ($tcpState -eq 'MIXED') {
        'TCP results differ by port. Preserve each port result because one port outcome does not represent every service on the target.'
    }
    elseif ($icmpState -eq 'PASS' -and $tcpState -eq 'PASS') {
        'The target replied to ICMP and accepted every configured TCP connection attempt at the time tested.'
    }
    elseif ($icmpState -eq 'FAIL' -and $tcpState -eq 'PASS') {
        'TCP communication succeeded even though ICMP did not reply. ICMP may be filtered or handled differently.'
    }
    elseif ($icmpState -eq 'PASS' -and $tcpState -eq 'FAIL') {
        'ICMP communication succeeded, while the configured TCP ports did not accept a connection. The target itself is not proven unreachable.'
    }
    elseif ($icmpState -eq 'FAIL' -and $tcpState -eq 'FAIL') {
        'Neither configured protocol produced positive evidence. This result alone cannot isolate filtering, routing, target availability, WAN, or another path cause.'
    }
    elseif ($icmpState -eq 'DISABLED' -and $tcpState -eq 'PASS') {
        'ICMP was disabled. The configured TCP connection attempt or attempts succeeded.'
    }
    elseif ($icmpState -eq 'DISABLED' -and $tcpState -eq 'FAIL') {
        'ICMP was disabled and no configured TCP port accepted a connection. This does not prove the target is unreachable.'
    }
    else {
        'The enabled probes produced the evidence shown. Disabled protocols provide no evidence.'
    }

    [PSCustomObject]@{
        Evidence = $evidence
        Interpretation = $interpretation
        Limitation = 'One destination, protocol, or TCP port result cannot represent all destinations or services. A TCP connection does not verify DNS, TLS, HTTP, website behavior, application behavior, or other ports.'
        NextTroubleshootingHypothesis = 'Compare protocol and port-specific results, then verify policy, routing, and destination service expectations outside V0.4.'
    }
}

function Get-ExternalTcpResultExplanation {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$TcpResult)

    switch ($TcpResult.Status) {
        'TCP_CONNECTED' { 'A TCP connection was established to this target and port at the time tested.' }
        'TCP_CONNECTION_REFUSED' { 'A network response rejected the TCP connection or the destination port did not accept it. This does not mean the target is unreachable.' }
        'TCP_TIMEOUT' { 'No TCP connection was established before the configured timeout. This does not identify whether the cause is filtering, routing, target availability, WAN, or another path issue.' }
        'TCP_NETWORK_UNREACHABLE' { 'Windows reported that the network was unreachable for this attempt. Additional route and path investigation is required outside V0.4.' }
        'TCP_HOST_UNREACHABLE' { 'Windows reported that the host was unreachable for this attempt. This single protocol result does not establish the target state for every protocol.' }
        'TCP_OTHER_SOCKET_ERROR' { 'A different socket error occurred. Preserve the SocketErrorCode and message for the next hypothesis.' }
        default { 'A non-socket exception occurred. Preserve the exception type and message for debugging.' }
    }
}
