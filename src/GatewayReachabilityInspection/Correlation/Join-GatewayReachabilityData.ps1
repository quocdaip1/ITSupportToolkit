function Get-GatewayProbeTargets {
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$IPConfigurationAnalyses)

    $targetsByKey = @{}
    foreach ($analysis in $IPConfigurationAnalyses) {
        foreach ($route in @($analysis.DefaultRouteFinding.UsableRoutes)) {
            $nextHop = [string]$route.NextHop
            $key = "$($analysis.InterfaceIndex)|$nextHop"
            if (-not $targetsByKey.ContainsKey($key)) {
                $targetsByKey[$key] = [PSCustomObject]@{
                    Key                  = $key
                    InterfaceAlias       = $analysis.InterfaceAlias
                    InterfaceDescription = $analysis.InterfaceDescription
                    InterfaceIndex       = [int]$analysis.InterfaceIndex
                    AdapterCategory      = $analysis.AdapterCategory
                    Gateway              = $nextHop
                    InterfaceAddresses   = @($analysis.Addresses)
                    Routes               = [System.Collections.ArrayList]::new()
                }
            }

            [void]$targetsByKey[$key].Routes.Add($route)
        }
    }

    return @($targetsByKey.Values)
}

function Join-GatewayReachabilityData {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Targets,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$ProbeResults,
        [Parameter(Mandatory)][object]$NeighborData
    )

    foreach ($target in $Targets) {
        $probe = $ProbeResults | Where-Object Key -EQ $target.Key | Select-Object -First 1
        $neighbors = @($NeighborData.Records | Where-Object {
            [int]$_.InterfaceIndex -eq [int]$target.InterfaceIndex -and
            [string]$_.IPAddress -eq [string]$target.Gateway
        })

        [PSCustomObject]@{
            Key                  = $target.Key
            InterfaceAlias       = $target.InterfaceAlias
            InterfaceDescription = $target.InterfaceDescription
            InterfaceIndex       = $target.InterfaceIndex
            AdapterCategory      = $target.AdapterCategory
            Gateway              = $target.Gateway
            InterfaceAddresses   = @($target.InterfaceAddresses)
            Routes               = @($target.Routes)
            IcmpSummary          = $probe.IcmpSummary
            NeighborRecords      = $neighbors
            NeighborQueryError   = $NeighborData.Error
        }
    }
}
