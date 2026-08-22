function Get-AdapterPropertyValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Adapter,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $property = $Adapter.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }

    return $property.Value
}

function ConvertTo-NullableBoolean {
    [CmdletBinding()]
    param([AllowNull()][object]$Value)

    if ($Value -is [bool]) {
        return $Value
    }

    if ($null -eq $Value) {
        return $null
    }

    if ([string]$Value -match '^(?i:true|false)$') {
        return [System.Convert]::ToBoolean([string]$Value)
    }

    return $null
}

function Get-NetworkAdapterCategory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object]$Adapter
    )

    process {
        $name = [string](Get-AdapterPropertyValue -Adapter $Adapter -Name 'Name')
        $description = [string](Get-AdapterPropertyValue -Adapter $Adapter -Name 'InterfaceDescription')
        $mediaType = [string](Get-AdapterPropertyValue -Adapter $Adapter -Name 'MediaType')
        $physicalMediaType = [string](Get-AdapterPropertyValue -Adapter $Adapter -Name 'PhysicalMediaType')
        $hardwareInterface = ConvertTo-NullableBoolean (Get-AdapterPropertyValue -Adapter $Adapter -Name 'HardwareInterface')
        $virtual = ConvertTo-NullableBoolean (Get-AdapterPropertyValue -Adapter $Adapter -Name 'Virtual')

        $identityText = "$name $description"
        $mediaText = "$mediaType $physicalMediaType"

        # WAN Miniport is an explicit Windows adapter identity, so it is safe to
        # classify even when generic hardware properties are incomplete.
        if ($identityText -match '(?i)WAN\s+Miniport') {
            return [PSCustomObject]@{
                Category = 'Virtual / Tunnel / WAN Miniport'
                Reason   = 'The adapter name or description explicitly identifies a WAN Miniport.'
                Message  = $null
            }
        }

        $knownVirtualIdentity = $identityText -match '(?i)(vEthernet|Hyper-V\s+Virtual|VMware\s+Network\s+Adapter|VirtualBox.*(Host-Only|Adapter)|WireGuard\s+Tunnel|TAP-Windows|OpenVPN|Cisco\s+(AnyConnect|Secure\s+Client)|Fortinet.*VPN|Palo\s+Alto.*Virtual)'
        $virtualEvidence = ($virtual -eq $true) -or ($hardwareInterface -eq $false) -or $knownVirtualIdentity

        $wifiMediaEvidence = $mediaText -match '(?i)(802\.11|Wireless\s+LAN)'
        $ethernetMediaEvidence = $mediaText -match '(?i)(802\.3|Ethernet)'
        $wifiIdentityEvidence = $identityText -match '(?i)(Wi-?Fi|Wireless|WLAN|802\.11)'
        $ethernetIdentityEvidence = $identityText -match '(?i)Ethernet'

        # A physical category requires HardwareInterface=True plus media or
        # identity evidence. A generic name alone is never enough.
        $physicalWifiEvidence = ($hardwareInterface -eq $true) -and ($wifiMediaEvidence -or $wifiIdentityEvidence)
        $physicalEthernetEvidence = ($hardwareInterface -eq $true) -and ($ethernetMediaEvidence -or $ethernetIdentityEvidence)

        # Conflicting evidence is reported honestly instead of silently choosing
        # whichever rule happened to run first.
        if ($virtualEvidence -and ($physicalWifiEvidence -or $physicalEthernetEvidence)) {
            return [PSCustomObject]@{
                Category = 'Unknown / Unclassified'
                Reason   = 'The adapter has conflicting virtual and physical properties.'
                Message  = 'Not enough evidence to confidently classify this adapter.'
            }
        }

        if ($virtualEvidence) {
            return [PSCustomObject]@{
                Category = 'Virtual / Tunnel / WAN Miniport'
                Reason   = 'The adapter has a clear virtual or tunnel property or identity.'
                Message  = $null
            }
        }

        if ($physicalWifiEvidence -and $physicalEthernetEvidence) {
            return [PSCustomObject]@{
                Category = 'Unknown / Unclassified'
                Reason   = 'The physical media properties are ambiguous.'
                Message  = 'Not enough evidence to confidently classify this adapter.'
            }
        }

        if ($physicalWifiEvidence) {
            return [PSCustomObject]@{
                Category = 'Physical Wi-Fi'
                Reason   = 'HardwareInterface is True and the media or identity indicates Wi-Fi.'
                Message  = $null
            }
        }

        if ($physicalEthernetEvidence) {
            return [PSCustomObject]@{
                Category = 'Physical Ethernet'
                Reason   = 'HardwareInterface is True and the media or identity indicates Ethernet.'
                Message  = $null
            }
        }

        # Lack of physical evidence is not evidence that an adapter is virtual.
        return [PSCustomObject]@{
            Category = 'Unknown / Unclassified'
            Reason   = 'No category has enough clear supporting evidence.'
            Message  = 'Not enough evidence to confidently classify this adapter.'
        }
    }
}
