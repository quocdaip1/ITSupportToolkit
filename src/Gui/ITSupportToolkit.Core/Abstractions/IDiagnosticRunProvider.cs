using ITSupportToolkit.Core.Contracts;

namespace ITSupportToolkit.Core.Abstractions;

public interface IDiagnosticRunProvider
{
    Task<DiagnosticRunTransportEnvelopeDto> GetDiagnosticRunAsync(
        string scenarioId,
        CancellationToken cancellationToken = default);
}
