using ITSupportToolkit.Core.Contracts;
using ITSupportToolkit.Wpf.Presentation;

namespace ITSupportToolkit.Wpf.ViewModels;

public sealed class LayerSummaryViewModel(LayerSummaryDto source)
{
    public LayerSummaryDto Source { get; } = source;
    public string DisplayName => Source.DisplayName;
    public string LayerGlyph => Source.LayerId switch
    {
        "ADAPTER" => "▣",
        "IP_CONFIGURATION" => "#",
        "GATEWAY" => "⇄",
        "EXTERNAL_CONNECTIVITY" => "◎",
        "DNS" => "Aa",
        _ => "·"
    };
    public string EvidenceState => Source.EvidenceState;
    public string ExecutionStatus => Source.ExecutionStatus;
    public string EvidenceStateLabel => StatusPresentation.FormatEvidenceState(Source.EvidenceState);
    public string ExecutionStatusLabel => StatusPresentation.FormatExecutionStatus(Source.ExecutionStatus);
    public string EvidenceGlyph => StatusPresentation.EvidenceGlyph(Source.EvidenceState);
    public string ExecutionGlyph => StatusPresentation.ExecutionGlyph(Source.ExecutionStatus);
    public string Summary => Source.Summary;
    public string Interpretation => Source.Interpretation;
    public IReadOnlyList<string> EvidenceItems => Source.EvidenceItems;
    public IReadOnlyList<string> MissingEvidenceItems => Source.MissingEvidenceItems;
    public IReadOnlyList<string> WhatThisProves => Source.WhatThisProves;
    public IReadOnlyList<string> WhatThisDoesNotProve => Source.WhatThisDoesNotProve;
    public IReadOnlyList<string> NextHypotheses => Source.NextHypotheses;
    public IReadOnlyList<string> RawEvidenceReferences => Source.RawEvidenceReferences;
    public IReadOnlyList<CollectionErrorDto> CollectionErrors => Source.CollectionErrors;
}
