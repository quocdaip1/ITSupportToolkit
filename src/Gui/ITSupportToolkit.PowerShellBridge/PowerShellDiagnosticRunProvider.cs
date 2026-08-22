using ITSupportToolkit.Core.Abstractions;
using ITSupportToolkit.Core.Contracts;
using ITSupportToolkit.PowerShellBridge.Errors;

namespace ITSupportToolkit.PowerShellBridge;

/// <summary>
/// Reserved boundary for a later reviewed phase. Phase 1 never registers this provider.
/// </summary>
public sealed class PowerShellDiagnosticRunProvider : IDiagnosticRunProvider
{
    public Task<DiagnosticRunTransportEnvelopeDto> GetDiagnosticRunAsync(
        string scenarioId,
        CancellationToken cancellationToken = default) =>
        Task.FromException<DiagnosticRunTransportEnvelopeDto>(
            new PowerShellBridgeException(
                "Live PowerShell diagnostic execution is unavailable in GUI Foundation Phase 1."));
}
