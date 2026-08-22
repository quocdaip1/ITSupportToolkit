function Show-GatewayReachabilityInspection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Analyses,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$IPConfigurationAnalyses,
        [Parameter(Mandatory)][object]$NeighborData,
        [AllowNull()][string]$RouteCollectionError
    )

    Write-Output 'GATEWAY REACHABILITY INSPECTION V0.3'
    Write-Output 'Purpose: Collect conservative ICMP and neighbor evidence for configured usable IPv4 default gateways.'
    Write-Output 'System configuration change: None'
    Write-Output 'Active network probe: Yes'
    Write-Output 'Network traffic: 3 ICMP Echo requests per unique gateway target'
    Write-Output 'Runtime neighbor cache/state may update naturally as Windows performs normal network communication.'
    Write-Output 'Admin required: Normally no'
    Write-Output 'Risk: Low'
    Write-Output 'Rollback: Not applicable'
    Write-Output 'Important: Test-Connection is not directly bound to InterfaceIndex. Windows routing selects the sending interface.'

    if ($RouteCollectionError) {
        Write-Output "`n[Default route collection error]"
        Write-Output $RouteCollectionError
        Write-Output 'Gateway targets cannot be determined safely, so no ICMP probe was started.'
    }

    foreach ($interface in $IPConfigurationAnalyses) {
        if (@($interface.DefaultRouteFinding.UsableRoutes).Count -eq 0) {
            Write-Output "`n[$($interface.InterfaceAlias), InterfaceIndex $($interface.InterfaceIndex)]"
            Write-Output 'Gateway reachability cannot be tested because no usable IPv4 default gateway is configured for this interface.'
        }
    }

    foreach ($analysis in $Analyses) {
        Write-Output "`n[$($analysis.InterfaceAlias) -> $($analysis.Gateway)]"
        Write-Output "InterfaceDescription: $($analysis.InterfaceDescription)"
        Write-Output "InterfaceIndex: $($analysis.InterfaceIndex)"
        Write-Output "Adapter category: $($analysis.AdapterCategory)"

        Write-Output "`nGateway route evidence:"
        Write-Output ($analysis.Routes |
            Format-Table NextHop, RouteMetric, InterfaceMetric, Protocol -AutoSize |
            Out-String -Width 4096)

        Write-Output "Subnet relationship: $($analysis.SubnetRelationship.Classification)"
        Write-Output "Evidence: $($analysis.SubnetRelationship.Evidence)"
        Write-Output "Interpretation: $($analysis.SubnetRelationship.Interpretation)"
        Write-Output "Limitation: $($analysis.SubnetRelationship.Limitation)"

        Write-Output "`nICMP attempts:"
        Write-Output ($analysis.IcmpSummary.Attempts |
            Select-Object AttemptNumber, Succeeded, ResponseTimeMilliseconds, ReplyAddress, ErrorMessage |
            Format-Table -AutoSize | Out-String -Width 4096)
        Write-Output "Success count: $($analysis.IcmpSummary.SuccessCount)/$($analysis.IcmpSummary.AttemptCount)"
        Write-Output "Packet loss: $($analysis.IcmpSummary.PacketLossPercent)%"

        Write-Output "`nNeighbor evidence:"
        if ($analysis.NeighborQueryError) {
            Write-Output "Collection error: $($analysis.NeighborQueryError)"
        }
        elseif ($analysis.NeighborEvidence.Count -eq 0) {
            Write-Output 'No matching neighbor record was found.'
        }
        else {
            Write-Output ($analysis.NeighborEvidence |
                Format-Table IPAddress, LinkLayerAddress, State, InterfaceIndex, Strength -AutoSize |
                Out-String -Width 4096)
        }

        Write-Output "Evidence: $($analysis.Interpretation.Evidence)"
        Write-Output "Interpretation: $($analysis.Interpretation.Interpretation)"
        Write-Output "Limitation: $($analysis.Interpretation.Limitation)"
        Write-Output "Next troubleshooting hypothesis: $($analysis.Interpretation.NextHypothesis)"

        Write-Output "`n[Raw ICMP evidence for $($analysis.Gateway)]"
        foreach ($attempt in $analysis.IcmpSummary.Attempts) {
            Write-Output "Command: $($attempt.Command)"
            if ($attempt.ErrorMessage) {
                Write-Output "Error: $($attempt.ErrorMessage)"
            }
            else {
                Write-Output $attempt.RawOutput
            }
        }
    }

    Write-Output "`n[Neighbor command]"
    if ($NeighborData.WasRun) {
        Write-Output $NeighborData.Command
        Write-Output '[Raw Get-NetNeighbor output]'
        if ($NeighborData.Error) {
            Write-Output "Collection error: $($NeighborData.Error)"
        }
        else {
            Write-Output $NeighborData.RawOutput
        }
    }
    else {
        Write-Output 'Not run because there was no usable gateway target.'
    }

    Write-Output 'Final limitation: This feature tests only configured gateway ICMP response and neighbor evidence at one moment. It does not establish complete network health.'
}
