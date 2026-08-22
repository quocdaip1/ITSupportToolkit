namespace ITSupportToolkit.Core.Contracts;

public sealed record DisplaySnapshotDto
{
    public string Title { get; init; } = string.Empty;
    public IReadOnlyDictionary<string, string> SummaryFields { get; init; } =
        new Dictionary<string, string>();
    public string RawTextSnapshot { get; init; } = string.Empty;
    public string ContentType { get; init; } = "text/plain";
}
