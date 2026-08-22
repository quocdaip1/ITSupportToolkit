function Convert-PrefixLengthToSubnetMask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength
    )

    $octets = for ($octetIndex = 0; $octetIndex -lt 4; $octetIndex++) {
        # Work one octet at a time to avoid signed 32-bit shift behavior.
        $bitsInOctet = [Math]::Min([Math]::Max($PrefixLength - ($octetIndex * 8), 0), 8)
        if ($bitsInOctet -eq 0) {
            0
        }
        else {
            [int](256 - [Math]::Pow(2, 8 - $bitsInOctet))
        }
    }

    return ($octets -join '.')
}
