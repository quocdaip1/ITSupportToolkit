using ITSupportToolkit.Core.Validation;
using ITSupportToolkit.Wpf.MockData;
using ITSupportToolkit.Wpf.Presentation;

var failures = new List<string>();
void Check(bool condition, string name)
{
    Console.WriteLine($"{(condition ? "PASS" : "FAIL")} {name}");
    if (!condition) failures.Add(name);
}

var provider = new MockDiagnosticRunProvider();
var scenarios = new[] { "confirmed", "dns-evidence-gap", "collection-limitation", "mixed-evidence", "not-tested" };
foreach (var scenario in scenarios)
{
    var envelope = await provider.GetDiagnosticRunAsync(scenario);
    Check(DiagnosticRunContractValidator.Validate(envelope).Count == 0, $"{scenario}: contract validates");
    Check(envelope.Payload.IsDemonstrationData, $"{scenario}: marked as demonstration data");
    Check(envelope.Payload.DemonstrationNotice == "Demonstration data — no live diagnostic was executed.", $"{scenario}: exact demonstration notice");
    Check(envelope.Payload.LayerSummaries.Count == 5, $"{scenario}: five layers load");
    Check(envelope.Payload.LayerSummaries.All(layer => !string.IsNullOrWhiteSpace(layer.EvidenceState) && !string.IsNullOrWhiteSpace(layer.ExecutionStatus)), $"{scenario}: evidence and execution states are separate fields");
    Check(!envelope.Payload.Safety.UnderlyingDiagnosticRunGeneratedTraffic, $"{scenario}: no traffic represented");
}

var dnsGap = await provider.GetDiagnosticRunAsync("dns-evidence-gap");
var dns = dnsGap.Payload.LayerSummaries.Single(layer => layer.LayerId == "DNS");
Check(dns.EvidenceState == "TESTED_NOT_CONFIRMED" && dns.ExecutionStatus == "COMPLETED", "tested-not-confirmed remains distinct from completed execution");
Check(StatusPresentation.FormatExecutionStatus("COMPLETED") != "Network healthy", "completed is not presented as network health");
Check(StatusPresentation.FormatEvidenceState("FUTURE_VALUE").Contains("FUTURE_VALUE"), "unknown evidence status remains visible");

var repositoryRoot = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "..", ".."));
var guiRoot = Path.Combine(repositoryRoot, "src", "Gui");
var sourceFiles = Directory.GetFiles(guiRoot, "*", SearchOption.AllDirectories)
    .Where(path => path.EndsWith(".cs", StringComparison.OrdinalIgnoreCase) || path.EndsWith(".xaml", StringComparison.OrdinalIgnoreCase) || path.EndsWith(".csproj", StringComparison.OrdinalIgnoreCase)).ToArray();
var source = string.Join("\n", sourceFiles.Select(File.ReadAllText));
Check(!source.Contains("Process" + ".Start", StringComparison.Ordinal), "no process-start API exists");
Check(!source.Contains("System.Management" + ".Automation", StringComparison.Ordinal), "no in-process PowerShell automation reference exists");
Check(!source.Contains("powershell" + ".exe", StringComparison.OrdinalIgnoreCase), "no PowerShell executable invocation exists");

var wpfProject = File.ReadAllText(Path.Combine(guiRoot, "ITSupportToolkit.Wpf", "ITSupportToolkit.Wpf.csproj"));
Check(!wpfProject.Contains("ITSupportToolkit.PowerShellBridge", StringComparison.Ordinal), "WPF has no bridge project reference");
var appSource = File.ReadAllText(Path.Combine(guiRoot, "ITSupportToolkit.Wpf", "App.xaml.cs"));
Check(appSource.Contains("new MockDiagnosticRunProvider()", StringComparison.Ordinal), "WPF composition root registers mock provider");
Check(!appSource.Contains("PowerShellDiagnosticRunProvider", StringComparison.Ordinal), "WPF composition root does not register live provider");
var viewSource = File.ReadAllText(Path.Combine(guiRoot, "ITSupportToolkit.Wpf", "Views", "NetworkDiagnosticView.xaml"));
Check(viewSource.Contains("DEMONSTRATION DATA", StringComparison.Ordinal), "demonstration banner is present");
Check(!new[] { "Reset adapter", "Flush DNS", "Renew IP", "Network reset", "Magic fix" }.Any(term => viewSource.Contains(term, StringComparison.OrdinalIgnoreCase)), "no repair controls exist");

const int expectedChecks = 41;
Console.WriteLine($"GUI verification: {expectedChecks - failures.Count}/{expectedChecks} passed");
return failures.Count == 0 ? 0 : 1;
