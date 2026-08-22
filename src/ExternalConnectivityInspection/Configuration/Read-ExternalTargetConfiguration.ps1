function Read-ExternalTargetConfiguration {
    [CmdletBinding()]
    param([AllowNull()][string]$ConfigurationPath)

    $result = [ordered]@{
        Path                   = $ConfigurationPath
        IcmpAttempts           = 3
        TcpTimeoutMilliseconds = 3000
        ActiveTargets          = @()
        DisabledTargets        = @()
        InvalidTargets         = @()
        Error                  = $null
    }

    if ([string]::IsNullOrWhiteSpace($ConfigurationPath)) {
        return [PSCustomObject]$result
    }

    try {
        $resolvedPath = (Resolve-Path -LiteralPath $ConfigurationPath -ErrorAction Stop).Path
        $configuration = Get-Content -LiteralPath $resolvedPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $result.Path = $resolvedPath

        if ($null -ne $configuration.IcmpAttempts) {
            $result.IcmpAttempts = [int]$configuration.IcmpAttempts
        }
        if ($null -ne $configuration.TcpTimeoutMilliseconds) {
            $result.TcpTimeoutMilliseconds = [int]$configuration.TcpTimeoutMilliseconds
        }
        if ($result.IcmpAttempts -lt 1 -or $result.IcmpAttempts -gt 3) {
            throw 'IcmpAttempts must be between 1 and 3.'
        }
        if ($result.TcpTimeoutMilliseconds -lt 1) {
            throw 'TcpTimeoutMilliseconds must be greater than zero.'
        }

        foreach ($target in @($configuration.Targets | Where-Object { $null -ne $_ })) {
            if (-not [bool]$target.Enabled) {
                $result.DisabledTargets += $target
                continue
            }

            $errors = @()
            $parsedAddress = $null
            if (-not [System.Net.IPAddress]::TryParse([string]$target.IPAddress, [ref]$parsedAddress) -or
                $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
                $errors += 'Address must be a literal IPv4 address.'
            }
            elseif ($parsedAddress.Equals([System.Net.IPAddress]::Any) -or
                $parsedAddress.Equals([System.Net.IPAddress]::Broadcast) -or
                [System.Net.IPAddress]::IsLoopback($parsedAddress) -or
                $parsedAddress.GetAddressBytes()[0] -ge 224 -or
                ($parsedAddress.GetAddressBytes()[0] -eq 169 -and $parsedAddress.GetAddressBytes()[1] -eq 254)) {
                $errors += 'Address must be a usable unicast IPv4 target; unspecified, broadcast, loopback, multicast, and APIPA targets are not accepted.'
            }

            $ports = @($target.TcpPorts)
            if (@($ports | Where-Object { [int]$_ -lt 1 -or [int]$_ -gt 65535 }).Count -gt 0) {
                $errors += 'Every TCP port must be between 1 and 65535.'
            }
            $ports = @($ports | ForEach-Object { [int]$_ } | Select-Object -Unique)
            if (-not [bool]$target.ICMPEnabled -and $ports.Count -eq 0) {
                $errors += 'At least one ICMP or TCP probe must be enabled.'
            }

            if ($errors.Count -gt 0) {
                $result.InvalidTargets += [PSCustomObject]@{ Target = $target; Errors = @($errors) }
                continue
            }

            # Parsing occurs at the trust boundary. Executors receive an
            # IPAddress object, so they cannot accidentally resolve a hostname.
            $result.ActiveTargets += [PSCustomObject]@{
                Description = [string]$target.Description
                IPAddress   = $parsedAddress
                Address     = $parsedAddress.ToString()
                ICMPEnabled = [bool]$target.ICMPEnabled
                TcpPorts    = @($ports)
            }
        }
    }
    catch {
        $result.Error = $_.Exception.Message
        $result.ActiveTargets = @()
    }

    $result.ActiveTargets = @($result.ActiveTargets)
    $result.DisabledTargets = @($result.DisabledTargets)
    $result.InvalidTargets = @($result.InvalidTargets)
    [PSCustomObject]$result
}

function Test-ExternalTargetConfigurationActive {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Configuration)

    # This is the exact entrypoint gate. Keeping it beside the loader permits
    # an integration regression without sending real ICMP or TCP traffic.
    return -not $Configuration.Error -and @($Configuration.ActiveTargets).Count -gt 0
}
