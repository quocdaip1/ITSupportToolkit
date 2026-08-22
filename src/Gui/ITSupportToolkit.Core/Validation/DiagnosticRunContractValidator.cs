using ITSupportToolkit.Core.Contracts;

namespace ITSupportToolkit.Core.Validation;

public static class DiagnosticRunContractValidator
{
    public static IReadOnlyList<string> Validate(DiagnosticRunTransportEnvelopeDto? envelope)
    {
        var errors = new List<string>();
        if (envelope is null)
        {
            return ["The transport envelope is missing."];
        }

        if (envelope.TransportContractName != DiagnosticRunTransportEnvelopeDto.ExpectedContractName)
            errors.Add($"Unsupported transport contract name: {envelope.TransportContractName}");
        if (envelope.TransportContractVersion != DiagnosticRunTransportEnvelopeDto.CurrentTransportVersion)
            errors.Add($"Unsupported transport contract version: {envelope.TransportContractVersion}");
        if (envelope.SourceContractVersion != DiagnosticRunTransportEnvelopeDto.ExpectedSourceVersion)
            errors.Add($"Unsupported source contract version: {envelope.SourceContractVersion}");
        if (string.IsNullOrWhiteSpace(envelope.Payload.RunId))
            errors.Add("RunId is required.");
        if (!envelope.Payload.IsDemonstrationData &&
            string.IsNullOrWhiteSpace(envelope.Payload.DemonstrationNotice))
            errors.Add("A non-demonstration payload requires an explicit source notice.");

        foreach (var layer in envelope.Payload.LayerSummaries)
        {
            if (string.IsNullOrWhiteSpace(layer.LayerId)) errors.Add("Every layer requires LayerId.");
            if (string.IsNullOrWhiteSpace(layer.EvidenceState)) errors.Add($"{layer.LayerId}: EvidenceState is required.");
            if (string.IsNullOrWhiteSpace(layer.ExecutionStatus)) errors.Add($"{layer.LayerId}: ExecutionStatus is required.");
        }

        return errors;
    }
}
