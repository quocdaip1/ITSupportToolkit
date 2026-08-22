function New-RawEvidenceRegistry {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RunId)
    [PSCustomObject]@{ RunId = $RunId; Items = [System.Collections.ArrayList]::new(); NextOrdinal = 0 }
}

function Add-RawEvidenceItem {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Registry,
        [Parameter(Mandatory)][string]$SourceModuleId,
        [Parameter(Mandatory)][string]$EvidenceKind,
        [AllowNull()][string]$Command,
        [AllowNull()][object]$RuntimeObject,
        [AllowNull()][string]$RawTextSnapshot,
        [hashtable]$SummaryFields = @{}
    )
    $Registry.NextOrdinal++
    $id = '{0}/{1}/{2}/{3:d4}' -f $Registry.RunId,$SourceModuleId,$EvidenceKind,$Registry.NextOrdinal
    $item = [PSCustomObject]@{
        EvidenceReferenceId = $id; SourceModuleId = $SourceModuleId; EvidenceKind = $EvidenceKind
        Command = $Command; CapturedTimestamp = Get-Date; RuntimeObject = $RuntimeObject
        DisplaySnapshot = [PSCustomObject]@{ Title = $EvidenceKind; SummaryFields = $SummaryFields; RawTextSnapshot = $RawTextSnapshot; ContentType = 'text/plain' }
        SerializationMetadata = [PSCustomObject]@{ SchemaId = 'network-diagnostic-raw-evidence'; SchemaVersion = '0.6.0'; IsSerializable = $true; ContainsRuntimeOnlyFields = ($null -ne $RuntimeObject); PotentiallySensitive = $true }
    }
    [void]$Registry.Items.Add($item)
    return $item
}
