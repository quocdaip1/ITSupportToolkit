function Invoke-IPConfigurationReadOnlyQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Command,
        [Parameter(Mandatory)][scriptblock]$Query,
        [string[]]$RawProperties
    )

    try {
        $records = @(& $Query)
        $rawOutput = if ($RawProperties.Count -gt 0) {
            $records | Select-Object -Property $RawProperties | Format-List | Out-String -Width 4096
        }
        else {
            $records | Out-String -Width 4096
        }

        [PSCustomObject]@{
            Name      = $Name
            Command   = $Command
            Records   = $records
            RawOutput = $rawOutput
            Error     = $null
        }
    }
    catch {
        # An unavailable source remains visible instead of being converted into
        # empty configuration data, which would create a false diagnosis.
        [PSCustomObject]@{
            Name      = $Name
            Command   = $Command
            Records   = @()
            RawOutput = ''
            Error     = $_.Exception.Message
        }
    }
}

function Get-IPConfigurationData {
    [CmdletBinding()]
    param()

    @(
        Invoke-IPConfigurationReadOnlyQuery `
            -Name 'NetIPAddress' `
            -Command "Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop" `
            -Query { Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop }

        Invoke-IPConfigurationReadOnlyQuery `
            -Name 'NetIPInterface' `
            -Command "Get-NetIPInterface -AddressFamily IPv4 -ErrorAction Stop" `
            -Query { Get-NetIPInterface -AddressFamily IPv4 -ErrorAction Stop }

        Invoke-IPConfigurationReadOnlyQuery `
            -Name 'NetRoute' `
            -Command "Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop" `
            -Query { Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop }

        Invoke-IPConfigurationReadOnlyQuery `
            -Name 'DnsClientServerAddress' `
            -Command "Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop" `
            -Query { Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop }

        Invoke-IPConfigurationReadOnlyQuery `
            -Name 'CimNetworkAdapterConfiguration' `
            -Command "Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = True' -ErrorAction Stop" `
            -Query { Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = True' -ErrorAction Stop } `
            -RawProperties @(
                'Index',
                'InterfaceIndex',
                'Description',
                'DHCPEnabled',
                'DHCPServer',
                'DHCPLeaseObtained',
                'DHCPLeaseExpires'
            )
    )
}
