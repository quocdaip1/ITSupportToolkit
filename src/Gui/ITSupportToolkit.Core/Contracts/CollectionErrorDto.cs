namespace ITSupportToolkit.Core.Contracts;

public sealed record CollectionErrorDto
{
    public string ErrorId { get; init; } = string.Empty;
    public string SourceModule { get; init; } = string.Empty;
    public string SourceOperation { get; init; } = string.Empty;
    public string Impact { get; init; } = string.Empty;
    public bool BlocksEvaluation { get; init; }
    public IReadOnlyList<string> AffectedEvidence { get; init; } = [];
    public IReadOnlyList<string> AvailableAlternativeEvidence { get; init; } = [];
    public string PreservedError { get; init; } = string.Empty;
}
