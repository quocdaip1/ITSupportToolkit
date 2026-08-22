function Show-ExternalConnectivityInspection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Configuration,
        [AllowEmptyCollection()][object[]]$Results = @(),
        [AllowNull()][object]$GatewayPrerequisite,
        [switch]$NoActiveConfiguration
    )

    Write-Host 'External Connectivity Inspection V0.4'
    Write-Host 'System configuration change: None'
    Write-Host 'Active network probe: Yes'
    Write-Host 'External network traffic: Yes'
    Write-Host 'Admin required: Normally no'
    Write-Host 'Risk: Low'
    Write-Host 'Rollback: Not applicable'
    Write-Host 'Potential traffic: V0.3 prerequisite gateway ICMP probes; up to 3 ICMP Echo requests per enabled OFF_LINK_TARGET; one TCP connection attempt per configured target/port.'

    if ($NoActiveConfiguration) {
        Write-Host 'No active external connectivity configuration was supplied.'
        Write-Host 'No external probes were sent.'
        if ($Configuration.Error) { Write-Host "Configuration error: $($Configuration.Error)" }
        return
    }

    if ($GatewayPrerequisite) {
        Write-Host "`nGateway prerequisite: $($GatewayPrerequisite.Status)"
        Write-Host "Evidence: $($GatewayPrerequisite.Evidence)"
        Write-Host "Interpretation: $($GatewayPrerequisite.Interpretation)"
        Write-Host "Limitation: $($GatewayPrerequisite.Limitation)"
    }

    foreach ($result in @($Results)) {
        Write-Host "`nTarget: $($result.Description) [$($result.Target)]"
        Write-Host "Relationship: $($result.Relationship.Classification)"
        Write-Host "Evidence: $($result.Relationship.Evidence)"
        Write-Host "Interpretation: $($result.Relationship.Interpretation)"
        Write-Host "Limitation: $($result.Relationship.Limitation)"

        if (-not $result.Relationship.Eligible) {
            Write-Host 'No external probes were sent to this target.'
            continue
        }

        if ($result.IcmpSummary) {
            Write-Host "ICMP: $($result.IcmpSummary.SuccessCount)/$($result.IcmpSummary.AttemptCount) replies; $($result.IcmpSummary.PacketLossPercent)% observed loss"
            foreach ($attempt in @($result.IcmpSummary.Attempts)) {
                Write-Host "Command: $($attempt.ExactCommand)"
                Write-Host "Raw output:`n$($attempt.RawOutput)"
                if ($attempt.ErrorMessage) { Write-Host "Error: $($attempt.ErrorMessage)" }
            }
        }
        else { Write-Host 'ICMP: Disabled for this target.' }

        foreach ($tcp in @($result.TcpResults)) {
            Write-Host "TCP $($tcp.Port): $($tcp.Status)"
            Write-Host "Operation: $($tcp.ExactOperation)"
            Write-Host "Evidence: $(Get-ExternalTcpResultExplanation -TcpResult $tcp)"
            if ($tcp.ErrorMessage) { Write-Host "Error: $($tcp.ErrorMessage)" }
        }

        Write-Host "Evidence: $($result.Conclusion.Evidence)"
        Write-Host "Interpretation: $($result.Conclusion.Interpretation)"
        Write-Host "Limitation: $($result.Conclusion.Limitation)"
        Write-Host "Next troubleshooting hypothesis: $($result.Conclusion.NextTroubleshootingHypothesis)"
        Write-Host 'Windows routing selected the path for this external probe.'
        Write-Host 'V0.4 does not verify which interface, route, or gateway carried the traffic.'
    }
}
