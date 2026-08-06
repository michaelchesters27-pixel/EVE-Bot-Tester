using EVE.BotTester.Domain;

namespace EVE.BotTester.Tests;

public sealed class PeriodCalculatorTests
{
    [Theory]
    [InlineData(BacktestPeriod.Days30, 30)]
    [InlineData(BacktestPeriod.Days90, 90)]
    [InlineData(BacktestPeriod.Days180, 180)]
    [InlineData(BacktestPeriod.Days365, 365)]
    public void PresetsEndTodayAndSubtractExpectedDays(BacktestPeriod period, int days)
    {
        var today = new DateOnly(2026, 8, 6);
        var result = PeriodCalculator.Calculate(period, today);
        Assert.Equal(today, result.To);
        Assert.Equal(today.AddDays(-days), result.From);
    }

    [Fact]
    public void CustomPeriodUsesProvidedDates()
    {
        var from = new DateOnly(2025, 1, 1); var to = new DateOnly(2025, 2, 1);
        Assert.Equal((from, to), PeriodCalculator.Calculate(BacktestPeriod.Custom, DateOnly.MinValue, from, to));
    }

    [Fact]
    public void CustomPeriodRejectsReversedDates() =>
        Assert.Throws<ArgumentException>(() => PeriodCalculator.Calculate(BacktestPeriod.Custom, DateOnly.MinValue, new DateOnly(2025, 2, 1), new DateOnly(2025, 1, 1)));
}
