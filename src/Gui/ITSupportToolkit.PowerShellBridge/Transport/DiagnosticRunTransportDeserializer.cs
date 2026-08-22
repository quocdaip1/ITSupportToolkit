using System.Text.Json;
using ITSupportToolkit.Core.Contracts;
using ITSupportToolkit.Core.Validation;
using ITSupportToolkit.PowerShellBridge.Errors;

namespace ITSupportToolkit.PowerShellBridge.Transport;

public sealed class DiagnosticRunTransportDeserializer
{
    private static readonly JsonSerializerOptions Options = new()
    {
        PropertyNameCaseInsensitive = true
    };

    public DiagnosticRunTransportEnvelopeDto Deserialize(string json)
    {
        try
        {
            var envelope = JsonSerializer.Deserialize<DiagnosticRunTransportEnvelopeDto>(json, Options);
            var errors = DiagnosticRunContractValidator.Validate(envelope);
            if (envelope is null || errors.Count > 0)
                throw new PowerShellBridgeException(string.Join(Environment.NewLine, errors));
            return envelope;
        }
        catch (JsonException exception)
        {
            throw new PowerShellBridgeException("The structured diagnostic transport document is invalid JSON.", exception);
        }
    }
}
