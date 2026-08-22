namespace ITSupportToolkit.Core.Contracts;

public sealed record DiagnosticRunTransportEnvelopeDto
{
    public const string ExpectedContractName = "ITSupportToolkit.NetworkDiagnosticRun";
    public const string CurrentTransportVersion = "1.0.0";
    public const string ExpectedSourceVersion = "0.6.0";

    public string TransportContractName { get; init; } = ExpectedContractName;
    public string TransportContractVersion { get; init; } = CurrentTransportVersion;
    public string SourceContractVersion { get; init; } = ExpectedSourceVersion;
    public DateTimeOffset ExportedAtUtc { get; init; }
    public DiagnosticRunDto Payload { get; init; } = new();
    public IReadOnlyList<string> TransportWarnings { get; init; } = [];
}
