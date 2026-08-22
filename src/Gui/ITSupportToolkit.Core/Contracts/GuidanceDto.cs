namespace ITSupportToolkit.Core.Contracts;

public sealed record GuidanceDto
{
    public string? SuggestedLayerId { get; init; }
    public string DisplayName { get; init; } = string.Empty;
    public string RecommendationType { get; init; } = string.Empty;
    public string Condition { get; init; } = string.Empty;
    public string Reason { get; init; } = string.Empty;
    public IReadOnlyList<string> EvidenceReferences { get; init; } = [];
    public bool IsRequired { get; init; }
}
