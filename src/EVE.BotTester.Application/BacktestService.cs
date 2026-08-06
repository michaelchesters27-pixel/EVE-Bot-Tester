using EVE.BotTester.Domain;

namespace EVE.BotTester.Application;

public sealed class BacktestService(IMt5Runner runner, IRunRepository repository, ISettingsStore settingsStore)
{
    public async Task<BacktestRun> RunAsync(BacktestRequest request, IProgress<RunProgress> progress, CancellationToken cancellationToken)
    {
        Validate(request);
        var settings = await settingsStore.LoadAsync(cancellationToken);
        if (!settings.DedicatedInstallationConfirmed)
            throw new InvalidOperationException("Confirm a dedicated MT5 tester installation in Settings before running a backtest.");

        var run = await runner.RunAsync(request, settings, progress, cancellationToken);
        await repository.SaveAsync(run, cancellationToken);
        return run;
    }

    public Task<IReadOnlyList<BacktestRun>> GetHistoryAsync(CancellationToken cancellationToken = default) => repository.GetAllAsync(cancellationToken);

    public static void Validate(BacktestRequest request)
    {
        if (!File.Exists(request.ExpertPath) || !request.ExpertPath.EndsWith(".mq5", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Choose an existing MQ5 Expert Advisor.");
        if (request.From >= request.To) throw new ArgumentException("The From date must be before the To date.");
        if (request.StartingBalance <= 0) throw new ArgumentException("Starting balance must be greater than zero.");
        if (!System.Text.RegularExpressions.Regex.IsMatch(request.Symbol, "^[A-Za-z0-9._-]{1,32}$"))
            throw new ArgumentException("The broker symbol contains unsupported characters.");
        string[] frames = ["M1", "M5", "M15", "M30", "H1", "H4", "D1"];
        if (!frames.Contains(request.Timeframe, StringComparer.Ordinal)) throw new ArgumentException("Choose a supported timeframe.");
    }
}
