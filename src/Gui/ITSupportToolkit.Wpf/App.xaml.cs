using System.Windows;
using ITSupportToolkit.Core.Abstractions;
using ITSupportToolkit.Wpf.MockData;
using ITSupportToolkit.Wpf.ViewModels;

namespace ITSupportToolkit.Wpf;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        IDiagnosticRunProvider provider = new MockDiagnosticRunProvider();
        new MainWindow { DataContext = new MainWindowViewModel(provider) }.Show();
    }
}
