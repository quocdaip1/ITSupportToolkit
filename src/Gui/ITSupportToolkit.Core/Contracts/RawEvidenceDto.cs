namespace ITSupportToolkit.Core.Contracts;

public sealed record RawEvidenceDto
{
    public string EvidenceReferenceId { get; init; } = string.Empty;
    public string SourceModuleId { get; init; } = string.Empty;
    public string EvidenceKind { get; init; } = string.Empty;
    public string? Command { get; init; }
    public DateTimeOffset CapturedTimestamp { get; init; }
    public DisplaySnapshotDto DisplaySnapshot { get; init; } = new();
    public string SchemaId { get; init; } = string.Empty;
    public string SchemaVersion { get; init; } = string.Empty;
    public bool IsSerializable { get; init; }
    public bool ContainsRuntimeOnlyFields { get; init; }
    public bool PotentiallySensitive { get; init; }
}
