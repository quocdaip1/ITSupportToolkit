function Show-NetworkAdapterGroup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,

        [AllowEmptyCollection()]
        [object[]]$Adapters = @()
    )

    Write-Output "`n[$Title]"
    if ($Adapters.Count -eq 0) {
        Write-Output 'No adapters found in this group.'
        return
    }

    # Keep the main table limited to the fields required for V0.1.
    Write-Output ($Adapters |
        Format-Table Name, InterfaceDescription, Status, MacAddress, LinkSpeed, ifIndex -AutoSize |
        Out-String -Width 4096)

    foreach ($adapter in $Adapters) {
        Write-Output "Classification: $($adapter.Name) -> $($adapter.Category)"
        Write-Output "Reason: $($adapter.ClassificationReason)"
        if ($adapter.ClassificationMessage) {
            Write-Output $adapter.ClassificationMessage
        }
        if ($adapter.Interpretation) {
            Write-Output "Interpretation: $($adapter.Interpretation)"
        }
        Write-Output ''
    }
}

function Show-NetworkAdapterInspection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Inspection
    )

    Write-Output 'NETWORK ADAPTER INSPECTION V0.1'
    Write-Output 'Purpose: Inspect adapter presence, type, and interface/link state.'
    Write-Output "Command: $($Inspection.Command)"
    Write-Output 'Parameter: -IncludeHidden includes adapters such as WAN Miniports that the default view may hide.'
    Write-Output 'Parameter: -ErrorAction Stop makes command errors visible to this diagnostic workflow.'
    Write-Output 'System change: None'
    Write-Output 'Risk: Read only'
    Write-Output 'Admin required: Normally no'
    Write-Output 'Rollback: Not applicable because no system change is made.'

    foreach ($category in @(
        'Physical Ethernet',
        'Physical Wi-Fi',
        'Virtual / Tunnel / WAN Miniport',
        'Unknown / Unclassified'
    )) {
        $group = @($Inspection.ClassifiedAdapters | Where-Object Category -EQ $category)
        Show-NetworkAdapterGroup -Title $category -Adapters $group
    }

    Write-Output '[Important limitation]'
    Write-Output 'Status = Up does NOT verify valid IP configuration, DHCP success, gateway reachability, DNS resolution, or Internet connectivity.'
    Write-Output 'Expected result: The intended physical adapter is present and its link state matches how the user is connected.'
    Write-Output 'Failure meaning: Missing, disabled, or disconnected intended adapters require further evidence before any repair is proposed.'
    Write-Output 'Validation: Re-run this read-only inspection after an authorized physical or configuration change.'
    Write-Output 'Next step: Form a hypothesis from the adapter evidence. IP and connectivity diagnostics are outside V0.1.'
    Write-Output "`n[Raw command output]"
    Write-Output $Inspection.RawOutput
}
