namespace ITSupportToolkit.PowerShellBridge.Errors;

public sealed class PowerShellBridgeException : Exception
{
    public PowerShellBridgeException(string message) : base(message) { }
    public PowerShellBridgeException(string message, Exception innerException)
        : base(message, innerException) { }
}
