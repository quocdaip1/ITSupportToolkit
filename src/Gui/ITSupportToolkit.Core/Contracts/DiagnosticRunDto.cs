namespace ITSupportToolkit.Core.Contracts;

public sealed record DiagnosticRunDto
{
    public string RunId { get; init; } = string.Empty;
    public DateTimeOffset StartTimestamp { get; init; }
    public DateTimeOffset EndTimestamp { get; init; }
    public long DurationMilliseconds { get; init; }
    public string HostDisplayName { get; init; } = string.Empty;
    public bool IsDemonstrationData { get; init; }
    public string DemonstrationNotice { get; init; } = string.Empty;
    public IReadOnlyList<LayerSummaryDto> LayerSummaries { get; init; } = [];
    public DiscrepancyDto? FirstMeaningfulDiscrepancy { get; init; }
    public GuidanceDto Guidance { get; init; } = new();
    public SafetyDto Safety { get; init; } = new();
    public IReadOnlyList<RawEvidenceDto> RawEvidence { get; init; } = [];
}
