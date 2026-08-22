namespace ITSupportToolkit.Core.Contracts;

public sealed record LayerSummaryDto
{
    public string LayerId { get; init; } = string.Empty;
    public string DisplayName { get; init; } = string.Empty;
    public string EvidenceState { get; init; } = string.Empty;
    public string ExecutionStatus { get; init; } = string.Empty;
    public string DiagnosticAttentionLevel { get; init; } = string.Empty;
    public string Summary { get; init; } = string.Empty;
    public IReadOnlyList<string> EvidenceItems { get; init; } = [];
    public IReadOnlyList<string> MissingEvidenceItems { get; init; } = [];
    public string Interpretation { get; init; } = string.Empty;
    public IReadOnlyList<string> WhatThisProves { get; init; } = [];
    public IReadOnlyList<string> WhatThisDoesNotProve { get; init; } = [];
    public IReadOnlyList<string> NextHypotheses { get; init; } = [];
    public IReadOnlyList<string> RawEvidenceReferences { get; init; } = [];
    public IReadOnlyList<CollectionErrorDto> CollectionErrors { get; init; } = [];
}
