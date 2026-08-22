function Join-DNSServerInterfaceData {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Inventory,
        [AllowEmptyCollection()][object[]]$Adapters = @(),
        [AllowEmptyCollection()][object[]]$IPInterfaces = @()
    )

    $interfaces = @()
    $associations = @()
    $collectionOrder = 0
    foreach ($record in @($Inventory.Records)) {
        $collectionOrder++
        $index = [int]$record.InterfaceIndex
        $adapter = $Adapters | Where-Object { [int]$_.InterfaceIndex -eq $index } | Select-Object -First 1
        $interfaceRecords = @($IPInterfaces | Where-Object { [int]$_.InterfaceIndex -eq $index })
        $connectionStates = @($interfaceRecords | ForEach-Object { [string]$_.ConnectionState } | Where-Object { $_ } | Select-Object -Unique)
        $operational = $null -ne $adapter -and [string]$adapter.Status -eq 'Up' -and (
            [string]$adapter.MediaConnectionState -eq 'Connected' -or $connectionStates -contains 'Connected'
        )

        $interfaces += [PSCustomObject]@{
            InterfaceAlias       = [string]$record.InterfaceAlias
            InterfaceIndex       = $index
            InterfaceDescription = if ($adapter) { [string]$adapter.InterfaceDescription } else { $null }
            AdapterCategory      = if ($adapter) { [string]$adapter.Category } else { 'Unknown / Unclassified' }
            AdapterStatus        = if ($adapter) { [string]$adapter.Status } else { 'Unavailable' }
            ConnectionState      = @($connectionStates)
            ServerAddresses      = @($record.ServerAddresses | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
            CollectionOrder      = $collectionOrder
            ContextClassification = if ($operational) { 'ACTIVE_CONTEXT' } else { 'CONTEXT_ONLY' }
            RawRecord            = $record
        }

        $serverOrder = 0
        foreach ($server in @($record.ServerAddresses | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })) {
            $serverOrder++
            $parsed = $null
            $isIPv4Literal = [System.Net.IPAddress]::TryParse([string]$server, [ref]$parsed) -and $parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork
            $associations += [PSCustomObject]@{
                InterfaceAlias       = [string]$record.InterfaceAlias
                InterfaceIndex       = $index
                InterfaceDescription = if ($adapter) { [string]$adapter.InterfaceDescription } else { $null }
                AdapterCategory      = if ($adapter) { [string]$adapter.Category } else { 'Unknown / Unclassified' }
                AdapterStatus        = if ($adapter) { [string]$adapter.Status } else { 'Unavailable' }
                ConnectionState      = @($connectionStates)
                ServerAddress        = [string]$server
                ParsedServerAddress  = if ($isIPv4Literal) { $parsed } else { $null }
                IsIPv4Literal        = $isIPv4Literal
                ServerOrder          = $serverOrder
                CollectionOrder      = $collectionOrder
                ContextClassification = if ($operational) { 'ACTIVE_CONTEXT' } else { 'CONTEXT_ONLY' }
                ContextReason        = if ($operational) { 'Adapter status and connection-state evidence indicate an operational interface context.' } else { 'Available evidence does not establish an operational interface context.' }
                RawRecord            = $record
            }
        }
    }
    $interfaces = @($interfaces); $associations = @($associations)

    $plans = @()
    foreach ($group in @($associations | Where-Object IsIPv4Literal | Group-Object { $_.ParsedServerAddress.ToString().ToLowerInvariant() })) {
        $all = @($group.Group)
        $active = @($all | Where-Object ContextClassification -EQ 'ACTIVE_CONTEXT')
        if ($active.Count) {
            $first = $active | Sort-Object CollectionOrder, ServerOrder, ServerAddress | Select-Object -First 1
            $plans += [PSCustomObject]@{ ServerAddress = $first.ParsedServerAddress; ServerText = $first.ParsedServerAddress.ToString(); Associations = $all; SortCollectionOrder = $first.CollectionOrder; SortServerOrder = $first.ServerOrder }
        }
    }
    $plans = @($plans | Sort-Object SortCollectionOrder, SortServerOrder, ServerText)
    [PSCustomObject]@{ Interfaces = $interfaces; Associations = $associations; DirectProbeServers = $plans; InventoryError = $Inventory.Error }
}
