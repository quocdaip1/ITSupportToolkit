using ITSupportToolkit.Core.Abstractions;

namespace ITSupportToolkit.Wpf.ViewModels;

public sealed class MainWindowViewModel
{
    public MainWindowViewModel(IDiagnosticRunProvider provider) => NetworkDiagnostic = new(provider);
    public NetworkDiagnosticViewModel NetworkDiagnostic { get; }
}
