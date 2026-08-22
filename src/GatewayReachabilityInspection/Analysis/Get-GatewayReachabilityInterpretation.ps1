function Test-IPv4SameSubnet {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Address,
        [Parameter(Mandatory)][string]$Gateway,
        [Parameter(Mandatory)][int]$PrefixLength
    )

    if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
        return $null
    }

    $parsedAddress = $null
    $parsedGateway = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsedAddress) -or
        -not [System.Net.IPAddress]::TryParse($Gateway, [ref]$parsedGateway) -or
        $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or
        $parsedGateway.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
        return $null
    }

    $addressBytes = $parsedAddress.GetAddressBytes()
    $gatewayBytes = $parsedGateway.GetAddressBytes()
    for ($octetIndex = 0; $octetIndex -lt 4; $octetIndex++) {
        $bitsInOctet = [Math]::Min([Math]::Max($PrefixLength - ($octetIndex * 8), 0), 8)
        $maskOctet = if ($bitsInOctet -eq 0) { 0 } else { [int](256 - [Math]::Pow(2, 8 - $bitsInOctet)) }
        if (($addressBytes[$octetIndex] -band $maskOctet) -ne ($gatewayBytes[$octetIndex] -band $maskOctet)) {
            return $false
        }
    }

    return $true
}

function Get-GatewaySubnetRelationship {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Gateway,
        [AllowEmptyCollection()][object[]]$InterfaceAddresses = @()
    )

    $evaluatedCount = 0
    $unevaluableCount = 0
    foreach ($record in $InterfaceAddresses) {
        if ($null -eq $record.PrefixLength) {
            $unevaluableCount++
            continue
        }

        $comparison = Test-IPv4SameSubnet -Address ([string]$record.IPAddress) -Gateway $Gateway -PrefixLength ([int]$record.PrefixLength)
        if ($null -eq $comparison) {
            $unevaluableCount++
        }
        elseif ($comparison) {
            return [PSCustomObject]@{
                Classification = 'On-link gateway candidate'
                Evidence       = "Gateway $Gateway belongs to the subnet described by $($record.IPAddress)/$($record.PrefixLength)."
                Interpretation = 'The gateway is an on-link candidate and may use local Layer 2 neighbor resolution.'
                Limitation     = 'Subnet membership does not prove that the gateway exists, responds, or is reachable.'
            }
        }
        else {
            $evaluatedCount++
        }
    }

    if ($evaluatedCount -gt 0 -and $unevaluableCount -eq 0) {
        return [PSCustomObject]@{
            Classification = 'Off-subnet gateway candidate'
            Evidence       = 'The configured gateway does not belong to the inspected interface''s local IPv4 subnet.'
            Interpretation = 'This is unusual for a normal Ethernet/Wi-Fi default-gateway configuration and should be verified.'
            Limitation     = 'Do not automatically declare it invalid because specialized routing configurations may exist.'
        }
    }

    return [PSCustomObject]@{
        Classification = 'Ambiguous / cannot determine'
        Evidence       = 'The available IPv4 address or PrefixLength data is missing, invalid, or insufficient.'
        Interpretation = 'The gateway local-subnet relationship cannot be calculated confidently.'
        Limitation     = 'Missing neighbor evidence cannot be attributed to Layer 2 or VLAN until the local-subnet relationship is established.'
    }
}

function Test-ValidLinkLayerAddress {
    [CmdletBinding()]
    param([AllowNull()][string]$LinkLayerAddress)

    if ([string]::IsNullOrWhiteSpace($LinkLayerAddress)) {
        return $false
    }

    $normalized = $LinkLayerAddress -replace '[-:\.]', ''
    return $normalized -match '^[0-9A-Fa-f]{12,}$' -and $normalized -notmatch '^0+$'
}

function Get-NeighborEvidenceStrength {
    [CmdletBinding()]
    param([AllowNull()][object]$NeighborRecord)

    if ($null -eq $NeighborRecord -or -not (Test-ValidLinkLayerAddress -LinkLayerAddress ([string]$NeighborRecord.LinkLayerAddress))) {
        return 'NEGATIVE_OR_UNUSABLE'
    }

    switch ([string]$NeighborRecord.State) {
        'Reachable' { 'RECENTLY_CONFIRMED' }
        { $_ -in @('Stale', 'Delay', 'Probe') } { 'CACHED_OR_TRANSITIONAL' }
        'Permanent' { 'CONFIGURED_ONLY' }
        { $_ -in @('Incomplete', 'Unreachable') } { 'NEGATIVE_OR_UNUSABLE' }
        default { 'AMBIGUOUS' }
    }
}

function Get-GatewayReachabilityInterpretation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$IcmpSummary,
        [AllowEmptyCollection()][object[]]$NeighborEvidence = @(),
        [Parameter(Mandatory)][object]$SubnetRelationship,
        [AllowNull()][string]$NeighborQueryError
    )

    $icmpSucceeded = [int]$IcmpSummary.SuccessCount -gt 0
    $strengths = @($NeighborEvidence | ForEach-Object { $_.Strength } | Select-Object -Unique)
    if ($strengths.Count -eq 0) {
        $strengths = if ($NeighborQueryError) { @('AMBIGUOUS') } else { @('NEGATIVE_OR_UNUSABLE') }
    }
    $strengthText = $strengths -join ', '

    if ($icmpSucceeded) {
        if ($strengths.Count -gt 1) {
            $interpretation = "ICMP reachability is confirmed. Multiple neighbor evidence strengths were observed and preserved: $strengthText."
        }
        else {
            $interpretation = switch ($strengths[0]) {
                'RECENTLY_CONFIRMED' { 'There is evidence of recent Layer 2 neighbor confirmation and ICMP reachability.' }
                'CACHED_OR_TRANSITIONAL' { 'ICMP reachability is confirmed, while the neighbor mapping is cached or transitional and is not independent proof of recent neighbor confirmation.' }
                'CONFIGURED_ONLY' { 'ICMP reachability is confirmed. The neighbor mapping is statically configured and does not prove recent ARP resolution.' }
                'NEGATIVE_OR_UNUSABLE' { 'The gateway replied to ICMP, but no usable positive neighbor evidence was available.' }
                default { 'The gateway replied to ICMP. A neighbor record exists, but its state cannot be interpreted confidently.' }
            }
        }

        return [PSCustomObject]@{
            Evidence       = "$($IcmpSummary.SuccessCount) of $($IcmpSummary.AttemptCount) ICMP attempts succeeded. Neighbor evidence: $strengthText."
            Interpretation = $interpretation
            Limitation     = 'ICMP success at this moment does not verify Internet connectivity, DNS, applications, long-term packet loss, route quality, or complete network health.'
            NextHypothesis = 'Preserve the successful gateway response. V0.3 stops before testing any service beyond the gateway.'
        }
    }

    if ($strengths.Count -gt 1) {
        $interpretation = "ICMP did not respond. Multiple neighbor evidence strengths were observed and preserved: $strengthText. Do not conclude the gateway is down."
    }
    else {
        $interpretation = switch ($strengths[0]) {
            'RECENTLY_CONFIRMED' { 'Recent Layer 2 neighbor confirmation exists, but ICMP Echo did not receive a reply. Do not conclude the gateway is down.' }
            'CACHED_OR_TRANSITIONAL' { 'A cached or transitional Layer 2 mapping exists, but ICMP did not respond. Do not conclude the gateway is down.' }
            'CONFIGURED_ONLY' { 'A statically configured neighbor mapping exists, but ICMP did not respond. The static mapping does not prove that the gateway is currently present or reachable.' }
            'AMBIGUOUS' { 'ICMP did not respond and the neighbor state cannot be interpreted confidently. Do not conclude the gateway is down.' }
            default {
                switch ($SubnetRelationship.Classification) {
                    'On-link gateway candidate' { 'No ICMP response and negative, incomplete, or missing usable neighbor-resolution evidence were found. Because the gateway is on-link, prioritize local link, subnet/gateway, VLAN, switch/AP path, Layer 2 adjacency, and gateway-presence investigation.' }
                    'Off-subnet gateway candidate' { 'No ICMP response or usable neighbor evidence was found, but the gateway is off-subnet. Verify addressing and the intended routing design before making a Layer 2 or VLAN conclusion.' }
                    default { 'No ICMP response or usable neighbor evidence was found, and the local-subnet relationship is ambiguous. Do not attribute this result to Layer 2 or VLAN until valid address and prefix evidence is available.' }
                }
            }
        }
    }

    [PSCustomObject]@{
        Evidence       = "0 of $($IcmpSummary.AttemptCount) ICMP attempts succeeded. Neighbor evidence: $strengthText."
        Interpretation = $interpretation
        Limitation     = 'Ping failure does not prove the gateway is down. ICMP may be blocked, cached evidence may be stale, and the interface used by Test-Connection is selected by Windows routing.'
        NextHypothesis = if ($SubnetRelationship.Classification -eq 'On-link gateway candidate') { 'Use the evidence strength to decide whether local Layer 2, addressing, VLAN, switch/AP path, or gateway presence should be investigated next.' } else { 'Verify the address, prefix, gateway, and intended routing design before prioritizing Layer 2 investigation.' }
    }
}

function Add-GatewayReachabilityAnalysis {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$CorrelatedResult)

    $relationship = Get-GatewaySubnetRelationship -Gateway $CorrelatedResult.Gateway -InterfaceAddresses $CorrelatedResult.InterfaceAddresses
    $neighborEvidence = foreach ($record in $CorrelatedResult.NeighborRecords) {
        [PSCustomObject]@{
            IPAddress        = $record.IPAddress
            LinkLayerAddress = $record.LinkLayerAddress
            State            = $record.State
            InterfaceIndex   = $record.InterfaceIndex
            Strength         = Get-NeighborEvidenceStrength -NeighborRecord $record
        }
    }

    $interpretation = Get-GatewayReachabilityInterpretation `
        -IcmpSummary $CorrelatedResult.IcmpSummary `
        -NeighborEvidence @($neighborEvidence) `
        -SubnetRelationship $relationship `
        -NeighborQueryError $CorrelatedResult.NeighborQueryError

    [PSCustomObject]@{
        InterfaceAlias       = $CorrelatedResult.InterfaceAlias
        InterfaceDescription = $CorrelatedResult.InterfaceDescription
        InterfaceIndex       = $CorrelatedResult.InterfaceIndex
        AdapterCategory      = $CorrelatedResult.AdapterCategory
        Gateway              = $CorrelatedResult.Gateway
        InterfaceAddresses   = @($CorrelatedResult.InterfaceAddresses)
        Routes               = @($CorrelatedResult.Routes)
        SubnetRelationship   = $relationship
        IcmpSummary          = $CorrelatedResult.IcmpSummary
        NeighborEvidence     = @($neighborEvidence)
        NeighborQueryError   = $CorrelatedResult.NeighborQueryError
        Interpretation       = $interpretation
    }
}
