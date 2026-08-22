namespace ITSupportToolkit.Core.Contracts;

public sealed record SafetyDto
{
    public string SystemConfigurationChange { get; init; } = "None";
    public bool CorrelationLayerAddsActiveProbe { get; init; }
    public bool UnderlyingDiagnosticRunGeneratedTraffic { get; init; }
    public IReadOnlyList<string> TrafficGeneratingModules { get; init; } = [];
    public string Risk { get; init; } = "None";
    public string Rollback { get; init; } = "Not applicable";
    public string Notice { get; init; } = string.Empty;
}
