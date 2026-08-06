using EVE.BotTester.Infrastructure;

namespace EVE.BotTester.Tests;

public sealed class Mt5ReportParserTests
{
    [Fact]
    public void ParsesMetricsTradesAndBalanceCurve()
    {
        var path = Path.GetTempFileName();
        try
        {
            File.WriteAllText(path, """
                <html><body><table>
                <tr><td>Total Net Profit:</td><td>250.00</td><td>Gross Profit:</td><td>500.00</td></tr>
                <tr><td>Gross Loss:</td><td>-250.00</td><td>Profit Factor:</td><td>2.00</td></tr>
                <tr><td>Equity Drawdown Maximal:</td><td>125.00 (1.22%)</td><td>Recovery Factor:</td><td>2.00</td></tr>
                <tr><td>Sharpe Ratio:</td><td>1.40</td><td>Total Trades:</td><td>4</td></tr>
                <tr><td>Profit Trades (% of total):</td><td>2 (50.00%)</td><td>Loss Trades (% of total):</td><td>2 (50.00%)</td></tr>
                <tr><th>Time</th><th>Deal</th><th>Symbol</th><th>Type</th><th>Direction</th><th>Volume</th><th>Price</th><th>Profit</th></tr>
                <tr><td>2025.01.02 10:00:00</td><td>10</td><td>XAUUSD</td><td>buy</td><td>out</td><td>0.10</td><td>2650.00</td><td>100.00</td></tr>
                <tr><td>2025.01.03 10:00:00</td><td>11</td><td>XAUUSD</td><td>sell</td><td>out</td><td>0.10</td><td>2660.00</td><td>-50.00</td></tr>
                </table></body></html>
                """);
            var result = new Mt5ReportParser().Parse(path, 10_000m);
            Assert.Equal(250m, result.Metrics.NetProfit);
            Assert.Equal(2m, result.Metrics.ProfitFactor);
            Assert.Equal(50m, result.Metrics.WinRate);
            Assert.Equal(125m, result.Metrics.MaximumDrawdown);
            Assert.Equal(1.22m, result.Metrics.MaximumDrawdownPercent);
            Assert.Equal(250m, result.Metrics.AverageWin);
            Assert.Equal(-125m, result.Metrics.AverageLoss);
            Assert.Equal(62.5m, result.Metrics.Expectancy);
            Assert.Equal(2, result.Trades.Count);
            Assert.Equal(10_050m, result.Curve[^1].Balance);
        }
        finally { File.Delete(path); }
    }

    [Fact]
    public void MissingRequiredMetricFailsClosed()
    {
        var path = Path.GetTempFileName();
        try
        {
            File.WriteAllText(path, "<table><tr><td>Total Trades:</td><td>0</td></tr></table>");
            Assert.Throws<FormatException>(() => new Mt5ReportParser().Parse(path, 10_000m));
        }
        finally { File.Delete(path); }
    }
}
