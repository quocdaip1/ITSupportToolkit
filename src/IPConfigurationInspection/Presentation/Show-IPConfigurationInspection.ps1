function Show-IPConfigurationInspection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Analyses,
        [Parameter(Mandatory)][object[]]$Sources,
        [Parameter(Mandatory)][string]$AdapterCommand,
        [Parameter(Mandatory)][string]$AdapterRawOutput
    )

    Write-Output 'IP CONFIGURATION INSPECTION V0.2'
    Write-Output 'Purpose: Inspect the structure of IPv4 configuration on connected physical Ethernet and Wi-Fi adapters.'
    Write-Output 'System change: None'
    Write-Output 'Risk: Read only'
    Write-Output 'Admin required: Normally no'
    Write-Output 'Rollback: Not applicable because no system change is made.'
    Write-Output 'Important: Configured does not mean reachable. V0.2 performs no connectivity or name-resolution tests.'
    Write-Output "`n[Commands]"
    Write-Output $AdapterCommand
    foreach ($source in $Sources) {
        Write-Output $source.Command
    }

    if ($Analyses.Count -gt 1) {
        Write-Output "`n[Multiple connected physical adapters detected]"
        Write-Output 'Windows reports more than one connected physical network interface. V0.2 keeps each configuration separate and does not determine the path used for a destination.'
    }

    if ($Analyses.Count -eq 0) {
        Write-Output "`nNo connected physical Ethernet or Wi-Fi adapter was available for IPv4 inspection."
    }

    foreach ($analysis in $Analyses) {
        Write-Output "`n[$($analysis.AdapterCategory): $($analysis.InterfaceAlias)]"
        Write-Output "InterfaceDescription: $($analysis.InterfaceDescription)"
        Write-Output "InterfaceIndex: $($analysis.InterfaceIndex)"
        Write-Output "Adapter status: $($analysis.AdapterStatus)"
        Write-Output "IP connection state: $($analysis.ConnectionStates -join ', ')"
        Write-Output "IPv4 finding: $($analysis.AddressFinding)"
        Write-Output $analysis.AddressLimitation

        if ($analysis.Addresses.Count -gt 0) {
            Write-Output ($analysis.Addresses |
                Select-Object IPAddress, PrefixLength, SubnetMask, AddressState, PrefixOrigin, SuffixOrigin, SkipAsSource, AddressType |
                Format-Table -AutoSize | Out-String -Width 4096)
            foreach ($address in $analysis.Addresses) {
                Write-Output "$($address.IPAddress): $($address.Interpretation)"
            }
        }

        Write-Output "`nDefault gateway finding: $($analysis.DefaultRouteFinding.Finding)"
        if ($analysis.DefaultRouteFinding.Routes.Count -gt 0) {
            Write-Output ($analysis.DefaultRouteFinding.Routes |
                Format-Table NextHop, RouteMetric, InterfaceMetric, Protocol, Usable -AutoSize |
                Out-String -Width 4096)
        }
        Write-Output $analysis.DefaultRouteFinding.Interpretation

        Write-Output "`nDHCP: $($analysis.DhcpFinding.State)"
        Write-Output $analysis.DhcpFinding.Interpretation
        if ($analysis.DhcpFinding.LeaseRecords.Count -gt 0) {
            Write-Output ($analysis.DhcpFinding.LeaseRecords |
                Format-Table DHCPEnabled, DHCPServer, LeaseObtained, LeaseExpiration -AutoSize |
                Out-String -Width 4096)
        }

        Write-Output "`nDNS servers: $($analysis.DnsServers -join ', ')"
        Write-Output $analysis.DnsInterpretation
        Write-Output 'Limitation: This report does not verify the subnet, VLAN, address uniqueness, routes, servers, local network, or Internet connectivity.'
    }

    Write-Output "`n[Raw Get-NetAdapter output]"
    Write-Output $AdapterRawOutput
    foreach ($source in $Sources) {
        Write-Output "`n[Raw $($source.Name) output]"
        if ($source.Error) {
            Write-Output "Collection error: $($source.Error)"
        }
        else {
            Write-Output $source.RawOutput
        }
    }
}
