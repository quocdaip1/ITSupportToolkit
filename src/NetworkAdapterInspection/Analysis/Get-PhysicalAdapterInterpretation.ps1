function Get-PhysicalAdapterInterpretation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Physical Ethernet', 'Physical Wi-Fi')]
        [string]$Category,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Status
    )

    switch ($Status) {
        'Up' {
            return @(
                'Windows reports that this adapter is operational at the interface/link level.'
                'Status = Up does NOT verify: valid IP configuration, DHCP success, gateway reachability, DNS resolution, or Internet connectivity.'
                'Next diagnostic: Inspect IP configuration (not included in V0.1).'
            ) -join ' '
        }
        'Disconnected' {
            if ($Category -eq 'Physical Ethernet') {
                return 'Windows detects the Ethernet adapter, but no active link is reported. Check whether this is the intended adapter, then inspect the cable, dock, and switch port. No repair is performed.'
            }

            return 'Windows detects the Wi-Fi adapter, but no active wireless link is reported. Check whether this is the intended adapter and whether the user selected the expected SSID. No repair is performed.'
        }
        'Disabled' {
            return 'Windows detects the adapter, but it is disabled. V0.1 reports this state only and does not enable or modify the adapter.'
        }
        default {
            return "Windows reports adapter status '$Status'. V0.1 does not guess the cause of an unrecognized state; investigate it further without assuming Internet connectivity."
        }
    }
}
