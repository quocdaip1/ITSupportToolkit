function ConvertTo-NormalizedAbsoluteDNSName {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    return (($Name.TrimEnd('.')).ToLowerInvariant() + '.')
}

function Get-DNSNormalizedCNAMEEdgeSet {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$CNAMERecords = @())
    return @($CNAMERecords | ForEach-Object { '{0}->{1}' -f (ConvertTo-NormalizedAbsoluteDNSName $_.Name), (ConvertTo-NormalizedAbsoluteDNSName $_.NameHost) } | Sort-Object -Unique)
}

function Get-DNSTTLMetadataSet {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$ARecords = @(), [AllowEmptyCollection()][object[]]$CNAMERecords = @())
    $items = @()
    foreach ($record in @($ARecords)) { $items += "A|$(([string]$record.Name).ToLowerInvariant())|$($record.IPAddress)|$($record.TTL)" }
    foreach ($record in @($CNAMERecords)) { $items += "CNAME|$(([string]$record.Name).ToLowerInvariant())|$(([string]$record.NameHost).ToLowerInvariant())|$($record.TTL)" }
    return @($items | Sort-Object -Unique)
}

function Get-DNSRecordChainComparison {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Results = @())
    $results = @($Results | Where-Object QueryExecution -EQ 'COMPLETED')
    if ($results.Count -lt 2) {
        return [PSCustomObject]@{
            CNAMEComparison = [PSCustomObject]@{ Dimension = 'CNAME_EDGE_SET_COMPARISON'; State = 'NOT_AVAILABLE'; Sets = @() }
            TTLComparison = [PSCustomObject]@{ Dimension = 'TTL_METADATA_COMPARISON'; State = 'NOT_AVAILABLE'; Sets = @() }
        }
    }
    $edgeSets = @($results | ForEach-Object { [PSCustomObject]@{ Source = if ($_.DnsServer) { $_.DnsServer } else { 'DEFAULT_RESOLVER' }; Values = @(Get-DNSNormalizedCNAMEEdgeSet $_.CNAMERecords) } })
    $ttlSets = @($results | ForEach-Object { [PSCustomObject]@{ Source = if ($_.DnsServer) { $_.DnsServer } else { 'DEFAULT_RESOLVER' }; Values = @(Get-DNSTTLMetadataSet $_.ARecords $_.CNAMERecords) } })
    $edgeReference = $edgeSets[0].Values -join '|'; $ttlReference = $ttlSets[0].Values -join '|'
    [PSCustomObject]@{
        CNAMEComparison = [PSCustomObject]@{ Dimension = 'CNAME_EDGE_SET_COMPARISON'; State = if (@($edgeSets | Where-Object { ($_.Values -join '|') -ne $edgeReference }).Count) { 'DIFFERENT' } else { 'EQUIVALENT' }; Sets = $edgeSets }
        TTLComparison = [PSCustomObject]@{ Dimension = 'TTL_METADATA_COMPARISON'; State = if (@($ttlSets | Where-Object { ($_.Values -join '|') -ne $ttlReference }).Count) { 'DIFFERENT' } else { 'EQUIVALENT' }; Sets = $ttlSets }
    }
}
