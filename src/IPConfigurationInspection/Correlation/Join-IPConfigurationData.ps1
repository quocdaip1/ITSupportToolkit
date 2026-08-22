function Get-IPConfigurationSource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Sources,
        [Parameter(Mandatory)][string]$Name
    )

    return $Sources | Where-Object Name -EQ $Name | Select-Object -First 1
}

function Join-IPConfigurationData {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$ConnectedPhysicalAdapters,
        [Parameter(Mandatory)][object[]]$Sources
    )

    $addressSource = Get-IPConfigurationSource -Sources $Sources -Name 'NetIPAddress'
    $interfaceSource = Get-IPConfigurationSource -Sources $Sources -Name 'NetIPInterface'
    $routeSource = Get-IPConfigurationSource -Sources $Sources -Name 'NetRoute'
    $dnsSource = Get-IPConfigurationSource -Sources $Sources -Name 'DnsClientServerAddress'
    $cimSource = Get-IPConfigurationSource -Sources $Sources -Name 'CimNetworkAdapterConfiguration'

    foreach ($adapter in $ConnectedPhysicalAdapters) {
        $interfaceIndex = [int]$adapter.InterfaceIndex

        # InterfaceIndex is the stable join key shared by the networking cmdlets
        # and CIM. Never correlate records by display name alone.
        $addresses = @($addressSource.Records | Where-Object { [int]$_.InterfaceIndex -eq $interfaceIndex })
        $interfaces = @($interfaceSource.Records | Where-Object { [int]$_.InterfaceIndex -eq $interfaceIndex })
        $routes = @($routeSource.Records | Where-Object { [int]$_.InterfaceIndex -eq $interfaceIndex })
        $dnsRecords = @($dnsSource.Records | Where-Object { [int]$_.InterfaceIndex -eq $interfaceIndex })
        $cimRecords = @($cimSource.Records | Where-Object { [int]$_.InterfaceIndex -eq $interfaceIndex })

        [PSCustomObject]@{
            InterfaceAlias       = $adapter.Name
            InterfaceDescription = $adapter.InterfaceDescription
            InterfaceIndex       = $interfaceIndex
            AdapterCategory      = $adapter.Category
            AdapterStatus        = [string]$adapter.Status
            AddressRecords       = $addresses
            InterfaceRecords     = $interfaces
            DefaultRouteRecords  = $routes
            DnsRecords           = $dnsRecords
            CimRecords           = $cimRecords
        }
    }
}
