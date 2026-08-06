using System.Windows;
using System.Windows.Input;
using EVE.BotTester.Application;
using EVE.BotTester.Desktop.ViewModels;
using EVE.BotTester.Infrastructure;

namespace EVE.BotTester.Desktop;

public partial class MainWindow : Window
{
    private readonly MainViewModel viewModel;

    public MainWindow()
    {
        InitializeComponent();
        var dataDirectory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EVE Bot Tester");
        var settings = new JsonSettingsStore(dataDirectory);
        var repository = new JsonRunRepository(dataDirectory);
        var parser = new Mt5ReportParser();
        var runner = new Mt5Runner(parser, dataDirectory);
        viewModel = new MainViewModel(new BacktestService(runner, repository, settings), settings);
        DataContext = viewModel;
        Loaded += async (_, _) => await viewModel.InitializeAsync();
    }

    private void HistoryDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (viewModel.OpenReportCommand.CanExecute(null)) viewModel.OpenReportCommand.Execute(null);
    }
}
