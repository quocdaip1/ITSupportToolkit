namespace ITSupportToolkit.Core.Contracts;

public sealed record DiscrepancyDto
{
    public string Kind { get; init; } = string.Empty;
    public string? LayerId { get; init; }
    public string DisplayName { get; init; } = string.Empty;
    public string Interpretation { get; init; } = string.Empty;
    public IReadOnlyList<string> EvidenceReferences { get; init; } = [];
}
