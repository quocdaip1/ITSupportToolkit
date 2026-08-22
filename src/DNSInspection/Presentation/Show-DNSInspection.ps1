function Show-DNSInspection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Configuration,
        [Parameter(Mandatory)][object]$Inventory,
        [Parameter(Mandatory)][object]$CorrelatedInventory,
        [AllowEmptyCollection()][object[]]$QueryAnalyses = @(),
        [AllowEmptyCollection()][object[]]$SuffixContext = @()
    )

    $active = Test-DNSInspectionConfigurationActive -Configuration $Configuration
    Write-Host 'DNS Inspection V0.5'
    Write-Host 'System configuration change: None'
    Write-Host "Active network probe: $(if ($active) { 'Yes, active DNS queries are configured' } else { 'No' })"
    Write-Host "DNS query traffic: $(if ($active) { 'Yes' } else { 'No' })"
    Write-Host "Active DNS query traffic: $(if ($active) { 'Yes' } else { 'No' })"
    Write-Host 'Admin required: Normally no'
    Write-Host 'Risk: Low'
    Write-Host 'Rollback: Not applicable'
    Write-Host 'No DNS configuration is intentionally changed.'
    Write-Host 'Runtime DNS cache/state may change naturally as Windows resolves names.'

    Write-Host "`nPurpose: Inventory configured IPv4 DNS servers per Windows interface."
    Write-Host "Command: $($Inventory.Command)"
    if ($Inventory.Error) { Write-Host "Collection error: $($Inventory.Error)" }
    Write-Host "Raw output:`n$($Inventory.RawOutput)"
    foreach ($interface in @($CorrelatedInventory.Interfaces)) {
        Write-Host "Interface $($interface.InterfaceAlias) [$($interface.InterfaceIndex)] | $($interface.AdapterCategory) | $($interface.ContextClassification) | configured IPv4 DNS servers: $(@($interface.ServerAddresses) -join ', ')"
    }
    foreach ($association in @($CorrelatedInventory.Associations)) {
        Write-Host "Interface $($association.InterfaceAlias) [$($association.InterfaceIndex)] | $($association.AdapterCategory) | $($association.ContextClassification) | server order $($association.ServerOrder): $($association.ServerAddress)"
    }

    if (-not $active) {
        Write-Host 'No active DNS inspection query was supplied.'
        Write-Host 'No DNS queries were sent.'
        return
    }

    foreach ($source in @($SuffixContext)) {
        Write-Host "`nShort-name context command: $($source.Command)"
        Write-Host "Raw output:`n$($source.RawOutput)"
        if ($source.Error) { Write-Host "Collection error: $($source.Error)" }
    }

    foreach ($analysis in @($QueryAnalyses)) {
        Write-Host "`nQuery: $($analysis.Query.Description)"
        Write-Host "InputName: $($analysis.Query.InputName)"
        Write-Host "QueryName: $($analysis.Query.QueryName)"
        foreach ($result in @($analysis.Results | Sort-Object ProbeSequence)) {
            Write-Host "`nProbe sequence: $($result.ProbeSequence)"
            Write-Host "Probe kind: $($result.ProbeKind)"
            if ($result.DnsServer) { Write-Host "Configured DNS server target: $($result.DnsServer)" }
            Write-Host "Command: $($result.ExactCommand)"
            Write-Host "Start: $($result.StartTimestamp)"
            Write-Host "End: $($result.EndTimestamp)"
            Write-Host "QueryExecution: $($result.QueryExecution)"
            Write-Host "ResponseClassification: $($result.ResponseClassification)"
            Write-Host "FinalAddressStatus: $($result.FinalAddressStatus)"
            Write-Host "Raw output:`n$($result.RawOutput)"
            if ($result.RawErrorRecord) { Write-Host "Raw error:`n$($result.RawErrorRecord | Out-String -Width 4096)" }
            if ($result.ErrorEvidence) {
                Write-Host "Error evidence: $($result.ErrorEvidence.Interpretation)"
                Write-Host "Error limitation: $($result.ErrorEvidence.Limitation)"
                Write-Host "Next troubleshooting hypothesis: $($result.ErrorEvidence.NextTroubleshootingHypothesis)"
            }
            Write-Host 'Windows networking and routing selected the path for this DNS query.'
            Write-Host 'V0.5 does not verify which interface, route, or gateway carried the traffic.'
        }
        Write-Host "`nEvidence: $($analysis.Interpretation.Evidence)"
        Write-Host "Interpretation: $($analysis.Interpretation.Interpretation)"
        Write-Host "Limitation: $($analysis.Interpretation.Limitation)"
        Write-Host "Next troubleshooting hypothesis: $($analysis.Interpretation.NextTroubleshootingHypothesis)"
        Write-Host 'DNS probes are performed sequentially, not simultaneously.'
        Write-Host 'Earlier DNS queries may naturally affect runtime DNS cache/state.'
        Write-Host 'This ordering does not make the comparison cache-free.'
    }
}
