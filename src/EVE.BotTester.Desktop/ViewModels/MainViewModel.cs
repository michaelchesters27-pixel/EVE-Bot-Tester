using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Globalization;
using System.Windows;
using EVE.BotTester.Application;
using EVE.BotTester.Domain;
using Microsoft.Win32;

namespace EVE.BotTester.Desktop.ViewModels;

public sealed class MainViewModel : ObservableObject
{
    private readonly BacktestService service;
    private readonly ISettingsStore settingsStore;
    private CancellationTokenSource? runCancellation;
    private string page = "Run";
    private string expertPath = "";
    private BacktestPeriod period = BacktestPeriod.Days30;
    private DateTime? customFrom = DateTime.Today.AddDays(-30), customTo = DateTime.Today;
    private string balance = "10000", symbol = "XAUUSD", timeframe = "H1";
    private bool isRunning;
    private string status = "Ready", error = "";
    private double progressValue;
    private BacktestRun? currentRun, selectedHistory, compareLeft, compareRight;
    private string terminalPath = "", metaEditorPath = "";
    private bool dedicatedConfirmed;

    public MainViewModel(BacktestService service, ISettingsStore settingsStore)
    {
        this.service = service; this.settingsStore = settingsStore;
        BrowseExpertCommand = new RelayCommand(BrowseExpert);
        BrowseTerminalCommand = new RelayCommand(() => TerminalPath = BrowseExecutable("terminal64.exe", TerminalPath));
        BrowseMetaEditorCommand = new RelayCommand(() => MetaEditorPath = BrowseExecutable("metaeditor64.exe", MetaEditorPath));
        RunCommand = new AsyncRelayCommand(RunAsync, () => !IsRunning);
        CancelCommand = new RelayCommand(() => runCancellation?.Cancel(), () => IsRunning);
        SaveSettingsCommand = new AsyncRelayCommand(SaveSettingsAsync);
        OpenReportCommand = new RelayCommand(OpenSelectedReport, () => (SelectedHistory ?? CurrentRun) is not null);
        ShowRunCommand = new RelayCommand(() => Page = "Run");
        ShowResultsCommand = new RelayCommand(() => Page = "Results");
        ShowHistoryCommand = new RelayCommand(() => Page = "History");
        ShowCompareCommand = new RelayCommand(() => Page = "Compare");
        ShowSettingsCommand = new RelayCommand(() => Page = "Settings");
    }

    public ObservableCollection<BacktestRun> History { get; } = [];
    public IReadOnlyList<BacktestPeriod> Periods { get; } = Enum.GetValues<BacktestPeriod>();
    public IReadOnlyList<string> Timeframes { get; } = ["M1", "M5", "M15", "M30", "H1", "H4", "D1"];
    public string Page { get => page; set { if (Set(ref page, value)) RaisePageVisibility(); } }
    public Visibility RunVisibility => Page == "Run" ? Visibility.Visible : Visibility.Collapsed;
    public Visibility ResultsVisibility => Page == "Results" ? Visibility.Visible : Visibility.Collapsed;
    public Visibility HistoryVisibility => Page == "History" ? Visibility.Visible : Visibility.Collapsed;
    public Visibility CompareVisibility => Page == "Compare" ? Visibility.Visible : Visibility.Collapsed;
    public Visibility SettingsVisibility => Page == "Settings" ? Visibility.Visible : Visibility.Collapsed;
    public string ExpertPath { get => expertPath; set => Set(ref expertPath, value); }
    public BacktestPeriod Period { get => period; set { if (Set(ref period, value)) Raise(nameof(CustomDatesVisibility)); } }
    public Visibility CustomDatesVisibility => Period == BacktestPeriod.Custom ? Visibility.Visible : Visibility.Collapsed;
    public DateTime? CustomFrom { get => customFrom; set => Set(ref customFrom, value); }
    public DateTime? CustomTo { get => customTo; set => Set(ref customTo, value); }
    public string Balance { get => balance; set => Set(ref balance, value); }
    public string Symbol { get => symbol; set => Set(ref symbol, value); }
    public string Timeframe { get => timeframe; set => Set(ref timeframe, value); }
    public bool IsRunning { get => isRunning; private set { if (Set(ref isRunning, value)) { RunCommand.Refresh(); CancelCommand.Refresh(); } } }
    public string Status { get => status; private set => Set(ref status, value); }
    public string Error { get => error; private set { Set(ref error, value); Raise(nameof(ErrorVisibility)); } }
    public Visibility ErrorVisibility => string.IsNullOrWhiteSpace(Error) ? Visibility.Collapsed : Visibility.Visible;
    public double ProgressValue { get => progressValue; private set => Set(ref progressValue, value); }
    public BacktestRun? CurrentRun { get => currentRun; private set { Set(ref currentRun, value); OpenReportCommand.Refresh(); } }
    public BacktestRun? SelectedHistory { get => selectedHistory; set { Set(ref selectedHistory, value); OpenReportCommand.Refresh(); } }
    public BacktestRun? CompareLeft { get => compareLeft; set { if (Set(ref compareLeft, value)) RaiseComparison(); } }
    public BacktestRun? CompareRight { get => compareRight; set { if (Set(ref compareRight, value)) RaiseComparison(); } }
    public decimal? CompareProfitDifference => CompareLeft is null || CompareRight is null ? null : CompareRight.Metrics.NetProfit - CompareLeft.Metrics.NetProfit;
    public decimal? CompareDrawdownDifference => CompareLeft is null || CompareRight is null ? null : CompareRight.Metrics.MaximumDrawdown - CompareLeft.Metrics.MaximumDrawdown;
    public decimal? CompareWinRateDifference => CompareLeft is null || CompareRight is null ? null : CompareRight.Metrics.WinRate - CompareLeft.Metrics.WinRate;
    public string TerminalPath { get => terminalPath; set => Set(ref terminalPath, value); }
    public string MetaEditorPath { get => metaEditorPath; set => Set(ref metaEditorPath, value); }
    public bool DedicatedConfirmed { get => dedicatedConfirmed; set => Set(ref dedicatedConfirmed, value); }

    public RelayCommand BrowseExpertCommand { get; }
    public RelayCommand BrowseTerminalCommand { get; }
    public RelayCommand BrowseMetaEditorCommand { get; }
    public AsyncRelayCommand RunCommand { get; }
    public RelayCommand CancelCommand { get; }
    public AsyncRelayCommand SaveSettingsCommand { get; }
    public RelayCommand OpenReportCommand { get; }
    public RelayCommand ShowRunCommand { get; }
    public RelayCommand ShowResultsCommand { get; }
    public RelayCommand ShowHistoryCommand { get; }
    public RelayCommand ShowCompareCommand { get; }
    public RelayCommand ShowSettingsCommand { get; }

    public async Task InitializeAsync()
    {
        var settings = await settingsStore.LoadAsync();
        TerminalPath = settings.TerminalPath; MetaEditorPath = settings.MetaEditorPath; DedicatedConfirmed = settings.DedicatedInstallationConfirmed;
        Symbol = settings.DefaultSymbol; Balance = settings.DefaultBalance.ToString(CultureInfo.InvariantCulture);
        foreach (var item in await service.GetHistoryAsync()) History.Add(item);
        CompareLeft = History.ElementAtOrDefault(0); CompareRight = History.ElementAtOrDefault(1);
        if (!DedicatedConfirmed) Page = "Settings";
    }

    private async Task RunAsync()
    {
        Error = ""; IsRunning = true; ProgressValue = 0; runCancellation = new CancellationTokenSource();
        try
        {
            if (!decimal.TryParse(Balance, NumberStyles.Number, CultureInfo.InvariantCulture, out var parsedBalance)) throw new ArgumentException("Enter a valid starting balance using a period for decimals.");
            var dates = PeriodCalculator.Calculate(Period, DateOnly.FromDateTime(DateTime.Today),
                CustomFrom is null ? null : DateOnly.FromDateTime(CustomFrom.Value), CustomTo is null ? null : DateOnly.FromDateTime(CustomTo.Value));
            var request = new BacktestRequest(ExpertPath, Symbol, Timeframe, dates.From, dates.To, parsedBalance);
            var progress = new Progress<RunProgress>(value => { Status = value.Message; ProgressValue = value.Percent; });
            var completedRun = await service.RunAsync(request, progress, runCancellation.Token);
            CurrentRun = completedRun;
            History.Insert(0, completedRun); CompareLeft ??= completedRun;
            Page = "Results";
        }
        catch (OperationCanceledException) { Error = "Backtest cancelled."; Status = "Cancelled"; }
        catch (Exception exception) { Error = exception.Message; Status = "Failed"; }
        finally { IsRunning = false; runCancellation?.Dispose(); runCancellation = null; }
    }

    private async Task SaveSettingsAsync()
    {
        Error = "";
        try
        {
            if (!decimal.TryParse(Balance, NumberStyles.Number, CultureInfo.InvariantCulture, out var parsedBalance) || parsedBalance <= 0) parsedBalance = 10_000;
            var settings = new AppSettings(TerminalPath, MetaEditorPath, DedicatedConfirmed, Symbol, parsedBalance);
            EVE.BotTester.Infrastructure.Mt5Runner.ValidateInstallation(settings);
            await settingsStore.SaveAsync(settings); Status = "Settings saved"; Page = "Run";
        }
        catch (Exception exception) { Error = exception.Message; }
    }

    private void BrowseExpert()
    {
        var dialog = new OpenFileDialog { Filter = "MQL5 Expert Advisor (*.mq5)|*.mq5", CheckFileExists = true };
        if (dialog.ShowDialog() == true) ExpertPath = dialog.FileName;
    }
    private static string BrowseExecutable(string expectedName, string current)
    {
        var dialog = new OpenFileDialog { Filter = $"{expectedName}|{expectedName}", FileName = expectedName, CheckFileExists = true };
        if (File.Exists(current)) dialog.InitialDirectory = Path.GetDirectoryName(current) ?? "";
        return dialog.ShowDialog() == true ? dialog.FileName : current;
    }
    private void OpenSelectedReport()
    {
        var run = SelectedHistory ?? CurrentRun;
        if (run is null || !File.Exists(run.ReportPath)) { Error = "The saved report file is missing."; return; }
        Process.Start(new ProcessStartInfo(run.ReportPath) { UseShellExecute = true });
    }
    private void RaisePageVisibility()
    {
        Raise(nameof(RunVisibility)); Raise(nameof(ResultsVisibility)); Raise(nameof(HistoryVisibility)); Raise(nameof(CompareVisibility)); Raise(nameof(SettingsVisibility));
    }
    private void RaiseComparison()
    {
        Raise(nameof(CompareProfitDifference)); Raise(nameof(CompareDrawdownDifference)); Raise(nameof(CompareWinRateDifference));
    }
}
