function Get-NetworkAdapterData {
    [CmdletBinding()]
    param()

    # Keep this text identical to the command below so the technician can see
    # exactly what Windows is being asked to run.
    $commandText = 'Get-NetAdapter -IncludeHidden -ErrorAction Stop'

    try {
        # Get-NetAdapter is read-only. IncludeHidden is needed to include WAN
        # Miniports and other adapters that Windows may omit from the default view.
        $adapters = @(Get-NetAdapter -IncludeHidden -ErrorAction Stop)

        # Produce the normal PowerShell representation before classification.
        # This preserves evidence for learning and debugging.
        $rawOutput = $adapters | Out-String -Width 4096

        [PSCustomObject]@{
            Command   = $commandText
            Adapters  = $adapters
            RawOutput = $rawOutput
        }
    }
    catch {
        # Do not hide important errors. Add context and retain the original error.
        throw "Network adapter inspection failed while running '$commandText'. $($_.Exception.Message)"
    }
}
