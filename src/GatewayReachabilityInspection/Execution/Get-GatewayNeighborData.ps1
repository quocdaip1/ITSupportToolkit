function Get-GatewayNeighborData {
    [CmdletBinding()]
    param()

    $commandText = 'Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop'
    try {
        $records = @(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop)
        [PSCustomObject]@{
            Command   = $commandText
            WasRun    = $true
            Records   = $records
            RawOutput = ($records |
                Select-Object InterfaceIndex, IPAddress, LinkLayerAddress, State |
                Format-Table -AutoSize | Out-String -Width 4096)
            Error     = $null
        }
    }
    catch {
        [PSCustomObject]@{
            Command   = $commandText
            WasRun    = $true
            Records   = @()
            RawOutput = ''
            Error     = $_.Exception.Message
        }
    }
}
