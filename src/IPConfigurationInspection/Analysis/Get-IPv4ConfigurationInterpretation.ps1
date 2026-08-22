function Test-IPv4Address {
    [CmdletBinding()]
    param([AllowNull()][string]$Address)

    $parsedAddress = $null
    return [System.Net.IPAddress]::TryParse($Address, [ref]$parsedAddress) -and
        $parsedAddress.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork
}

function Get-IPv4AddressType {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Address)

    $parsedAddress = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsedAddress) -or
        $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
        return 'Invalid IPv4'
    }

    $bytes = $parsedAddress.GetAddressBytes()
    if ($bytes[0] -eq 169 -and $bytes[1] -eq 254) {
        return 'APIPA'
    }

    if ($bytes[0] -eq 10 -or
        ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31) -or
        ($bytes[0] -eq 192 -and $bytes[1] -eq 168)) {
        return 'Private IPv4'
    }

    return 'Other IPv4'
}

function Test-UsableIPv4Gateway {
    [CmdletBinding()]
    param([AllowNull()][string]$NextHop)

    return (Test-IPv4Address -Address $NextHop) -and $NextHop -ne '0.0.0.0'
}

function Get-DefaultRouteFinding {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Routes = @())

    $routeEvidence = foreach ($route in $Routes) {
        $nextHop = [string]$route.NextHop
        [PSCustomObject]@{
            NextHop         = $nextHop
            RouteMetric     = $route.RouteMetric
            InterfaceMetric = $route.InterfaceMetric
            Protocol        = $route.Protocol
            Usable          = Test-UsableIPv4Gateway -NextHop $nextHop
        }
    }

    $usableRoutes = @($routeEvidence | Where-Object Usable -EQ $true)
    $finding = switch ($usableRoutes.Count) {
        0 { 'Missing Default Gateway' }
        1 { 'Gateway configured' }
        default { 'Multiple Default Gateways detected' }
    }

    [PSCustomObject]@{
        Finding       = $finding
        Routes        = @($routeEvidence)
        UsableRoutes  = $usableRoutes
        Interpretation = switch ($finding) {
            'Missing Default Gateway' {
                'No usable IPv4 default gateway is configured for this interface. Local-subnet communication may still be possible. Some isolated networks intentionally have no gateway.'
            }
            'Gateway configured' {
                'One usable IPv4 default gateway is configured. Configured does not mean reachable; V0.2 does not test it.'
            }
            default {
                'More than one usable IPv4 default route is configured. V0.2 preserves every route and does not determine which gateway Windows would use for a destination.'
            }
        }
    }
}

function Get-DhcpFinding {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$InterfaceRecords = @(),
        [AllowEmptyCollection()][object[]]$CimRecords = @()
    )

    $netDhcpValues = @($InterfaceRecords | ForEach-Object { [string]$_.Dhcp } | Where-Object { $_ } | Select-Object -Unique)
    $cimDhcpValues = @($CimRecords | ForEach-Object { if ($null -ne $_.DHCPEnabled) { [bool]$_.DHCPEnabled } } | Select-Object -Unique)
    $netEnabled = $netDhcpValues -contains 'Enabled'
    $netDisabled = $netDhcpValues -contains 'Disabled'
    $cimEnabled = $cimDhcpValues -contains $true
    $cimDisabled = $cimDhcpValues -contains $false

    $conflict = ($netEnabled -and $cimDisabled) -or ($netDisabled -and $cimEnabled) -or
        ($netEnabled -and $netDisabled) -or ($cimEnabled -and $cimDisabled)

    if ($conflict) {
        $state = 'Conflicting DHCP data'
        $interpretation = 'The PowerShell and CIM DHCP evidence conflicts. V0.2 preserves both sources and does not guess which state is current.'
    }
    elseif ($netEnabled -or $cimEnabled) {
        $state = 'DHCP enabled'
        $interpretation = 'The interface is configured to obtain IPv4 settings through DHCP. Enabled does not prove that DHCP negotiation succeeded.'
    }
    elseif ($netDisabled -or $cimDisabled) {
        $state = 'DHCP disabled'
        $interpretation = 'DHCP is disabled for this interface. Its IPv4 settings may be static or managed another way; this is not automatically an error.'
    }
    else {
        $state = 'DHCP state unavailable'
        $interpretation = 'The available sources do not provide enough evidence to determine the DHCP state.'
    }

    $leaseRecords = foreach ($record in $CimRecords) {
        [PSCustomObject]@{
            DHCPEnabled     = $record.DHCPEnabled
            DHCPServer      = $record.DHCPServer
            LeaseObtained   = $record.DHCPLeaseObtained
            LeaseExpiration = $record.DHCPLeaseExpires
        }
    }

    [PSCustomObject]@{
        State          = $state
        NetDhcpValues  = $netDhcpValues
        CimDhcpValues  = $cimDhcpValues
        LeaseRecords   = @($leaseRecords)
        Interpretation = $interpretation
    }
}

function Get-IPv4ConfigurationAnalysis {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$CorrelatedAdapter)

    # Preserve every address. Enumeration order is presentation detail and must
    # never select a primary, real, or active IPv4 address.
    $addressFindings = foreach ($record in $CorrelatedAdapter.AddressRecords) {
        $address = [string]$record.IPAddress
        $prefixLength = $record.PrefixLength
        $addressType = Get-IPv4AddressType -Address $address
        $subnetMask = $null

        if ($null -ne $prefixLength -and [int]$prefixLength -ge 0 -and [int]$prefixLength -le 32) {
            $subnetMask = Convert-PrefixLengthToSubnetMask -PrefixLength ([int]$prefixLength)
        }

        $interpretation = switch ($addressType) {
            'Private IPv4' {
                'Private IPv4 address detected. The IPv4 address is syntactically valid and belongs to an RFC1918 private address range. This does NOT verify that the address, subnet, VLAN, or network configuration is correct for the actual environment. Valid format != correct network configuration.'
            }
            'APIPA' {
                'APIPA address detected. The address belongs to 169.254.0.0/16. This commonly appears when DHCP does not provide a normal lease, but V0.2 does not contact a DHCP server and does not prove the cause.'
            }
            'Invalid IPv4' {
                'The value is not a syntactically valid IPv4 address. The raw record is preserved for investigation.'
            }
            default {
                'A syntactically valid non-RFC1918, non-APIPA IPv4 address is configured. V0.2 does not verify that it is correct or reachable.'
            }
        }

        [PSCustomObject]@{
            IPAddress      = $address
            PrefixLength   = $prefixLength
            SubnetMask     = $subnetMask
            AddressState   = $record.AddressState
            PrefixOrigin   = $record.PrefixOrigin
            SuffixOrigin   = $record.SuffixOrigin
            SkipAsSource   = $record.SkipAsSource
            AddressType    = $addressType
            Interpretation = $interpretation
        }
    }

    $validAddresses = @($addressFindings | Where-Object AddressType -NE 'Invalid IPv4')
    $routeFinding = Get-DefaultRouteFinding -Routes $CorrelatedAdapter.DefaultRouteRecords
    $dhcpFinding = Get-DhcpFinding -InterfaceRecords $CorrelatedAdapter.InterfaceRecords -CimRecords $CorrelatedAdapter.CimRecords
    $dnsServers = @($CorrelatedAdapter.DnsRecords | ForEach-Object { @($_.ServerAddresses) } | Where-Object { $_ })
    $connectionStates = @($CorrelatedAdapter.InterfaceRecords | ForEach-Object { [string]$_.ConnectionState } | Where-Object { $_ } | Select-Object -Unique)

    [PSCustomObject]@{
        InterfaceAlias         = $CorrelatedAdapter.InterfaceAlias
        InterfaceDescription   = $CorrelatedAdapter.InterfaceDescription
        InterfaceIndex         = $CorrelatedAdapter.InterfaceIndex
        AdapterCategory        = $CorrelatedAdapter.AdapterCategory
        AdapterStatus          = $CorrelatedAdapter.AdapterStatus
        ConnectionStates       = $connectionStates
        Addresses              = @($addressFindings)
        AddressFinding         = if ($validAddresses.Count -eq 0) { 'Missing IPv4 address' } elseif ($validAddresses.Count -gt 1) { 'Multiple IPv4 addresses detected on this interface.' } else { 'One IPv4 address detected' }
        AddressLimitation      = if ($validAddresses.Count -gt 1) { 'V0.2 does not select a primary, real, preferred, or active address. SkipAsSource is evidence only; source-address selection for a destination is not determined.' } else { 'Configured does not mean reachable or correct for the actual network.' }
        DefaultRouteFinding    = $routeFinding
        DhcpFinding            = $dhcpFinding
        DnsServers             = $dnsServers
        DnsInterpretation      = if ($dnsServers.Count -eq 0) { 'No IPv4 DNS servers were returned for this interface.' } else { 'DNS server addresses are configured. Configured does not mean DNS is working.' }
    }
}
