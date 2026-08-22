using System.Collections.ObjectModel;
using System.Windows.Input;
using ITSupportToolkit.Core.Abstractions;
using ITSupportToolkit.Core.Contracts;
using ITSupportToolkit.Wpf.Presentation;

namespace ITSupportToolkit.Wpf.ViewModels;

public sealed class NetworkDiagnosticViewModel : ObservableObject
{
    private readonly IDiagnosticRunProvider _provider;
    private string _selectedScenario = "confirmed";
    private LayerSummaryViewModel? _selectedLayer;
    private DiagnosticRunDto? _run;
    private string _errorMessage = string.Empty;
    public NetworkDiagnosticViewModel(IDiagnosticRunProvider provider) { _provider = provider; LoadScenarioCommand = new AsyncRelayCommand(LoadScenarioAsync); _ = LoadScenarioAsync(); }
    public IReadOnlyList<string> Scenarios { get; } = ["confirmed", "dns-evidence-gap", "collection-limitation", "mixed-evidence", "not-tested"];
    public ObservableCollection<LayerSummaryViewModel> Layers { get; } = [];
    public ICommand LoadScenarioCommand { get; }
    public string SelectedScenario { get => _selectedScenario; set => SetProperty(ref _selectedScenario, value); }
    public LayerSummaryViewModel? SelectedLayer { get => _selectedLayer; set { if (!SetProperty(ref _selectedLayer, value)) return; Learning = LearningContentProvider.Load(value?.DisplayName); OnPropertyChanged(nameof(SelectedRawEvidence)); OnPropertyChanged(nameof(SelectedCommand)); OnPropertyChanged(nameof(RawSnapshot)); OnPropertyChanged(nameof(RawEvidenceReferenceId)); OnPropertyChanged(nameof(RawSourceModule)); OnPropertyChanged(nameof(RawEvidenceKind)); OnPropertyChanged(nameof(RawCapturedTimestamp)); } }
    public DiagnosticRunDto? Run { get => _run; private set { if (!SetProperty(ref _run, value)) return; OnPropertyChanged(nameof(RunTimestamp)); OnPropertyChanged(nameof(DiscrepancyText)); OnPropertyChanged(nameof(GuidanceText)); OnPropertyChanged(nameof(GuidanceCondition)); OnPropertyChanged(nameof(GuidanceReason)); OnPropertyChanged(nameof(SafetyText)); OnPropertyChanged(nameof(ConfigurationChange)); OnPropertyChanged(nameof(TrafficGenerated)); OnPropertyChanged(nameof(RiskText)); } }
    public string ErrorMessage { get => _errorMessage; private set => SetProperty(ref _errorMessage, value); }
    public string RunTimestamp => Run?.StartTimestamp.ToString("yyyy-MM-dd HH:mm:ss 'UTC'") ?? "—";
    public string DiscrepancyText => Run?.FirstMeaningfulDiscrepancy?.Interpretation ?? "No meaningful discrepancy is represented in this scenario.";
    public string GuidanceText => Run is null ? "—" : $"{Run.Guidance.Condition}: {Run.Guidance.Reason}";
    public string SafetyText => Run is null ? "—" : $"Change: {Run.Safety.SystemConfigurationChange} · Traffic generated: {Run.Safety.UnderlyingDiagnosticRunGeneratedTraffic} · Risk: {Run.Safety.Risk}";
    public string GuidanceCondition => Run?.Guidance.Condition ?? "—";
    public string GuidanceReason => Run?.Guidance.Reason ?? "—";
    public string ConfigurationChange => Run?.Safety.SystemConfigurationChange ?? "—";
    public string TrafficGenerated => Run is null ? "—" : Run.Safety.UnderlyingDiagnosticRunGeneratedTraffic ? "Yes" : "No";
    public string RiskText => Run?.Safety.Risk ?? "—";
    public RawEvidenceDto? SelectedRawEvidence => Run?.RawEvidence.FirstOrDefault(item => SelectedLayer?.RawEvidenceReferences.Contains(item.EvidenceReferenceId) == true);
    public string SelectedCommand => SelectedRawEvidence?.Command ?? "No command is present in this structured evidence item.";
    public string RawSnapshot => SelectedRawEvidence?.DisplaySnapshot.RawTextSnapshot ?? "No raw snapshot is available for this reference.";
    public string RawEvidenceReferenceId => SelectedRawEvidence?.EvidenceReferenceId ?? SelectedLayer?.RawEvidenceReferences.FirstOrDefault() ?? "No evidence reference is available.";
    public string RawSourceModule => SelectedRawEvidence?.SourceModuleId ?? "Not available";
    public string RawEvidenceKind => SelectedRawEvidence?.EvidenceKind ?? "Not available";
    public string RawCapturedTimestamp => SelectedRawEvidence?.CapturedTimestamp.ToString("yyyy-MM-dd HH:mm:ss.fff 'UTC'") ?? "Not available";
    private LearningContent _learning = new();
    public LearningContent Learning { get => _learning; private set => SetProperty(ref _learning, value); }
    private async Task LoadScenarioAsync()
    {
        try { ErrorMessage = string.Empty; var envelope = await _provider.GetDiagnosticRunAsync(SelectedScenario); Run = envelope.Payload; Layers.Clear(); foreach (var layer in Run.LayerSummaries) Layers.Add(new(layer)); SelectedLayer = Layers.FirstOrDefault(); }
        catch (Exception exception) { ErrorMessage = exception.Message; }
    }
}
