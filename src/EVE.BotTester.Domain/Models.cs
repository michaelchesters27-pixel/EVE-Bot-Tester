namespace EVE.BotTester.Domain;

public enum BacktestPeriod { Days30, Days90, Days180, Days365, Custom }
public enum RunStage { Idle, Compiling, Launching, Testing, ReadingReport, Completed, Failed }

public sealed record AppSettings(
    string TerminalPath = "",
    string MetaEditorPath = "",
    bool DedicatedInstallationConfirmed = false,
    string DefaultSymbol = "XAUUSD",
    decimal DefaultBalance = 10_000m);

public sealed record BacktestRequest(
    string ExpertPath,
    string Symbol,
    string Timeframe,
    DateOnly From,
    DateOnly To,
    decimal StartingBalance);

public sealed record EquityPoint(DateTime Time, decimal Balance, decimal Equity);

public sealed record TradeRecord(
    string Ticket,
    DateTime Time,
    string Type,
    decimal Volume,
    decimal Price,
    decimal Profit);

public sealed record BacktestMetrics(
    decimal NetProfit,
    decimal? ProfitFactor,
    decimal WinRate,
    decimal MaximumDrawdown,
    decimal? MaximumDrawdownPercent,
    int TotalTrades,
    decimal AverageWin,
    decimal AverageLoss,
    decimal Expectancy,
    decimal? SharpeRatio,
    decimal? RecoveryFactor);

public sealed record BacktestRun(
    Guid Id,
    DateTime CreatedUtc,
    string BotName,
    string SourcePath,
    string SourceSha256,
    string Ex5Sha256,
    BacktestRequest Request,
    BacktestMetrics Metrics,
    IReadOnlyList<EquityPoint> Curve,
    IReadOnlyList<TradeRecord> Trades,
    string ArtifactDirectory,
    string ReportPath,
    string TerminalVersion,
    string MetaEditorVersion);

public sealed record RunProgress(RunStage Stage, string Message, double Percent);

public static class PeriodCalculator
{
    public static (DateOnly From, DateOnly To) Calculate(BacktestPeriod period, DateOnly today, DateOnly? customFrom = null, DateOnly? customTo = null) => period switch
    {
        BacktestPeriod.Days30 => (today.AddDays(-30), today),
        BacktestPeriod.Days90 => (today.AddDays(-90), today),
        BacktestPeriod.Days180 => (today.AddDays(-180), today),
        BacktestPeriod.Days365 => (today.AddDays(-365), today),
        BacktestPeriod.Custom when customFrom is not null && customTo is not null && customFrom < customTo => (customFrom.Value, customTo.Value),
        BacktestPeriod.Custom => throw new ArgumentException("Custom dates are required and From must be before To."),
        _ => throw new ArgumentOutOfRangeException(nameof(period))
    };
}
