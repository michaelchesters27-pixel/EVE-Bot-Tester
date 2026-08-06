using EVE.BotTester.Domain;

namespace EVE.BotTester.Application;

public interface ISettingsStore
{
    Task<AppSettings> LoadAsync(CancellationToken cancellationToken = default);
    Task SaveAsync(AppSettings settings, CancellationToken cancellationToken = default);
}

public interface IRunRepository
{
    Task<IReadOnlyList<BacktestRun>> GetAllAsync(CancellationToken cancellationToken = default);
    Task SaveAsync(BacktestRun run, CancellationToken cancellationToken = default);
}

public interface IMt5Runner
{
    Task<BacktestRun> RunAsync(BacktestRequest request, AppSettings settings, IProgress<RunProgress> progress, CancellationToken cancellationToken);
}

public interface IReportParser
{
    ParsedReport Parse(string reportPath, decimal startingBalance);
}

public sealed record ParsedReport(BacktestMetrics Metrics, IReadOnlyList<EquityPoint> Curve, IReadOnlyList<TradeRecord> Trades);
