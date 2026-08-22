namespace ITSupportToolkit.Wpf.Presentation;

public sealed record LearningContent
{
    public string Concept { get; init; } = string.Empty;
    public string Purpose { get; init; } = string.Empty;
    public string Command { get; init; } = string.Empty;
    public string ImportantParameters { get; init; } = string.Empty;
    public string ExpectedResult { get; init; } = string.Empty;
    public string FailureInterpretation { get; init; } = string.Empty;
    public string Reasoning { get; init; } = string.Empty;
    public string CommonMistake { get; init; } = string.Empty;
    public string NextConcept { get; init; } = string.Empty;
}
