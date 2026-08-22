function Get-DNSInspectionInterpretation {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$DefaultVsDirect, [Parameter(Mandatory)][object]$AddressComparison, [Parameter(Mandatory)][object]$ChainComparison)
    $interpretation = switch ($DefaultVsDirect.State) {
        'DEFAULT_SUCCESS_ALL_DIRECT_SUCCESS' { 'The default Windows resolver and every directly tested configured DNS server returned final A-address evidence for this query.' }
        'DEFAULT_ERROR_ALL_DIRECT_SUCCESS' { 'Direct configured-server queries returned final A-address evidence while the default Windows resolver path did not. This is a client/default-resolution-path discrepancy candidate.' }
        'DEFAULT_SUCCESS_MIXED_DIRECT' { 'The default Windows resolver returned final A-address evidence, while direct configured-server evidence is mixed.' }
        'DEFAULT_ERROR_ALL_DIRECT_NO_SUCCESS' { 'Final A-address resolution was not confirmed using the tested default and direct query paths.' }
        'DEFAULT_SUCCESS_NO_DIRECT_TESTS' { 'The default Windows resolver returned final A-address evidence; no direct configured-server comparison was performed.' }
        default { 'The tested DNS paths produced the evidence shown. Preserve each path independently.' }
    }
    [PSCustomObject]@{
        Evidence = "Default/direct=$($DefaultVsDirect.State); final-address comparison=$($AddressComparison.State); CNAME-edge comparison=$($ChainComparison.CNAMEComparison.State); TTL comparison=$($ChainComparison.TTLComparison.State)."
        Interpretation = $interpretation
        Limitation = 'One query does not establish correctness for all names, zones, record types, policies, servers, or long-term reliability. Runtime DNS cache/state may influence the evidence.'
        NextTroubleshootingHypothesis = 'Compare default and per-server outcomes, final address sets, CNAME edges, and TTL metadata before investigating client policy, suffix behavior, DNS views, zone data, or upstream resolution.'
    }
}
