namespace ITSupportToolkit.PowerShellBridge;

public sealed record PowerShellProcessOptions
{
    public TimeSpan Timeout { get; init; } = TimeSpan.FromMinutes(2);
    public bool LiveExecutionEnabled { get; init; }
    public string RequiredHost { get; init; } = "Windows PowerShell 5.1 isolated process";
}
