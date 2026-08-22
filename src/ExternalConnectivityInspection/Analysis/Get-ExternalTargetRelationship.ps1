function Get-ExternalTargetRelationship {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Net.IPAddress]$Target,
        [AllowEmptyCollection()][object[]]$LocalAddresses = @()
    )

    $evaluable = 0
    $unevaluable = 0
    foreach ($local in @($LocalAddresses)) {
        $prefix = 0
        if ($null -eq $local.PrefixLength -or -not [int]::TryParse([string]$local.PrefixLength, [ref]$prefix)) {
            $unevaluable++
            continue
        }

        $comparison = Test-IPv4SameSubnet -Address ([string]$local.IPAddress) -Gateway $Target.ToString() -PrefixLength $prefix
        if ($null -eq $comparison) {
            $unevaluable++
        }
        elseif ($comparison) {
            # A valid match wins even when another interface has incomplete data.
            return [PSCustomObject]@{
                Classification = 'ON_LINK_TARGET'
                Evidence       = "Target $Target belongs to local subnet $($local.IPAddress)/$($local.PrefixLength)."
                Interpretation = 'This target is local-subnet evidence and is not eligible for external-connectivity probing.'
                Limitation     = 'Subnet membership does not prove that the destination is reachable.'
                Eligible       = $false
            }
        }
        else {
            $evaluable++
        }
    }

    if ($evaluable -gt 0 -and $unevaluable -eq 0) {
        return [PSCustomObject]@{
            Classification = 'OFF_LINK_TARGET'
            Evidence       = "Target $Target does not belong to any evaluated local IPv4 subnet."
            Interpretation = 'The target is eligible for the configured external-connectivity probes. Private addressing does not prevent an off-link target from being routed.'
            Limitation     = 'Off-link classification does not identify the route, interface, or gateway Windows will select.'
            Eligible       = $true
        }
    }

    [PSCustomObject]@{
        Classification = 'AMBIGUOUS_TARGET_RELATIONSHIP'
        Evidence       = 'Local IPv4 address or PrefixLength evidence is missing, invalid, or incomplete.'
        Interpretation = 'The target cannot be classified confidently and is not eligible for an external probe.'
        Limitation     = 'Do not claim that this target is external until the local subnet evidence is complete.'
        Eligible       = $false
    }
}
