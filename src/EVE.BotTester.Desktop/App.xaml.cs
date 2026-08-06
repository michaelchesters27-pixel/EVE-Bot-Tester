using System.Windows;
using System.Security.Principal;

namespace EVE.BotTester.Desktop;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        var principal = new WindowsPrincipal(WindowsIdentity.GetCurrent());
        if (principal.IsInRole(WindowsBuiltInRole.Administrator))
        {
            MessageBox.Show("EVE Bot Tester must not run as Administrator. Close it and start it normally.", "Safety stop", MessageBoxButton.OK, MessageBoxImage.Stop);
            Shutdown(1);
            return;
        }
        base.OnStartup(e);
    }
}
