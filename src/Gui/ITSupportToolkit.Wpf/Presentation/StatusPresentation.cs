namespace ITSupportToolkit.Wpf.Presentation;

public static class StatusPresentation
{
    public static string FormatEvidenceState(string value) => value switch
    {
        "EVIDENCE_CONFIRMED" => "Evidence confirmed", "PARTIAL_EVIDENCE" => "Partial evidence", "DISCREPANCY_OBSERVED" => "Discrepancy observed",
        "TESTED_NOT_CONFIRMED" => "Tested; not confirmed", "NOT_TESTED" => "Not tested", "EVIDENCE_UNAVAILABLE" => "Evidence unavailable", _ => $"Unknown: {value}"
    };
    public static string FormatExecutionStatus(string value) => value switch
    {
        "COMPLETED" => "Collection completed", "PARTIAL" => "Collection partially completed", "ERROR" => "Collection error", "NOT_EXECUTED" => "Not executed", _ => $"Unknown: {value}"
    };

    public static string EvidenceGlyph(string value) => value switch
    {
        "EVIDENCE_CONFIRMED" => "✓",
        "PARTIAL_EVIDENCE" => "◐",
        "DISCREPANCY_OBSERVED" => "◆",
        "TESTED_NOT_CONFIRMED" => "?",
        "NOT_TESTED" => "○",
        "EVIDENCE_UNAVAILABLE" => "!",
        _ => "…"
    };

    public static string ExecutionGlyph(string value) => value switch
    {
        "COMPLETED" => "✓",
        "PARTIAL" => "◐",
        "ERROR" => "!",
        "NOT_EXECUTED" => "○",
        _ => "…"
    };
}
