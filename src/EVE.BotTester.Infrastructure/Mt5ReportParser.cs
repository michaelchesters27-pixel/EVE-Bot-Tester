using System.Globalization;
using System.Net;
using System.Text.RegularExpressions;
using EVE.BotTester.Application;
using EVE.BotTester.Domain;

namespace EVE.BotTester.Infrastructure;

public sealed partial class Mt5ReportParser : IReportParser
{
    public ParsedReport Parse(string reportPath, decimal startingBalance)
    {
        if (!File.Exists(reportPath)) throw new FileNotFoundException("MT5 report was not found.", reportPath);
        var html = File.ReadAllText(reportPath);
        var rows = RowRegex().Matches(html).Select(ParseCells).Where(row => row.Count > 0).ToList();
        var values = ReadLabelValues(rows);

        var netProfit = RequiredDecimal(values, "Total Net Profit");
        var totalTrades = RequiredInt(values, "Total Trades");
        var profitTrades = ReadLeadingInt(Required(values, "Profit Trades (% of total)"));
        var maximumDrawdownText = Find(values, "Equity Drawdown Maximal", "Balance Drawdown Maximal");
        var (drawdown, drawdownPercent) = ReadAmountAndPercent(maximumDrawdownText);
        var grossProfit = OptionalDecimal(values, "Gross Profit") ?? 0;
        var grossLoss = OptionalDecimal(values, "Gross Loss") ?? 0;
        var lossTrades = ReadLeadingInt(Find(values, "Loss Trades (% of total)", "Loss trades (% of total)"));
        var averageWin = profitTrades == 0 ? 0 : grossProfit / profitTrades;
        var averageLoss = lossTrades == 0 ? 0 : grossLoss / lossTrades;
        var expectancy = totalTrades == 0 ? 0 : netProfit / totalTrades;

        var metrics = new BacktestMetrics(
            netProfit,
            OptionalDecimal(values, "Profit Factor"),
            totalTrades == 0 ? 0 : decimal.Round((decimal)profitTrades / totalTrades * 100, 2),
            drawdown,
            drawdownPercent,
            totalTrades,
            averageWin,
            averageLoss,
            expectancy,
            OptionalDecimal(values, "Sharpe Ratio"),
            OptionalDecimal(values, "Recovery Factor"));

        var trades = ParseDeals(rows);
        var curve = BuildCurve(trades, startingBalance);
        return new ParsedReport(metrics, curve, trades);
    }

    private static Dictionary<string, string> ReadLabelValues(IEnumerable<List<string>> rows)
    {
        var result = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var row in rows)
        {
            for (var index = 0; index + 1 < row.Count; index += 2)
            {
                var label = row[index].Trim().TrimEnd(':');
                if (label.Length > 0 && !result.ContainsKey(label)) result[label] = row[index + 1].Trim();
            }
        }
        return result;
    }

    private static IReadOnlyList<TradeRecord> ParseDeals(IReadOnlyList<List<string>> rows)
    {
        var headerIndex = -1;
        Dictionary<string, int>? columns = null;
        for (var i = 0; i < rows.Count; i++)
        {
            if (!rows[i].Contains("Deal", StringComparer.OrdinalIgnoreCase) ||
                !rows[i].Contains("Profit", StringComparer.OrdinalIgnoreCase)) continue;
            headerIndex = i;
            columns = rows[i].Select((name, index) => (name, index))
                .GroupBy(item => item.name, StringComparer.OrdinalIgnoreCase)
                .ToDictionary(group => group.Key, group => group.First().index, StringComparer.OrdinalIgnoreCase);
            break;
        }
        if (headerIndex < 0 || columns is null) return [];

        var result = new List<TradeRecord>();
        for (var i = headerIndex + 1; i < rows.Count; i++)
        {
            var row = rows[i];
            if (!TryCell(row, columns, "Time", out var timeText) || !TryDate(timeText, out var time)) continue;
            if (!TryCell(row, columns, "Profit", out var profitText) || !TryDecimal(profitText, out var profit)) continue;
            if (TryCell(row, columns, "Direction", out var direction) &&
                !direction.Equals("out", StringComparison.OrdinalIgnoreCase) &&
                !direction.Equals("out by", StringComparison.OrdinalIgnoreCase)) continue;
            result.Add(new TradeRecord(
                Cell(row, columns, "Deal"), time, Cell(row, columns, "Type"),
                DecimalCell(row, columns, "Volume"), DecimalCell(row, columns, "Price"), profit));
        }
        return result;
    }

    private static IReadOnlyList<EquityPoint> BuildCurve(IReadOnlyList<TradeRecord> trades, decimal startingBalance)
    {
        var balance = startingBalance;
        var points = new List<EquityPoint>();
        if (trades.Count > 0) points.Add(new EquityPoint(trades[0].Time.AddTicks(-1), balance, balance));
        foreach (var trade in trades.OrderBy(item => item.Time))
        {
            balance += trade.Profit;
            points.Add(new EquityPoint(trade.Time, balance, balance));
        }
        return points;
    }

    private static List<string> ParseCells(Match rowMatch) => CellRegex().Matches(rowMatch.Groups[1].Value)
        .Select(match => CleanText(match.Groups[1].Value)).Where(text => text.Length > 0).ToList();
    private static string CleanText(string value) => WebUtility.HtmlDecode(TagRegex().Replace(value, " ")).Replace('\u00a0', ' ').Trim();
    private static string Required(IReadOnlyDictionary<string, string> values, string key) =>
        values.TryGetValue(key, out var value) ? value : throw new FormatException($"Required MT5 report field '{key}' was not found. Ensure MT5 uses English.");
    private static string Find(IReadOnlyDictionary<string, string> values, params string[] keys) =>
        keys.Select(key => values.TryGetValue(key, out var value) ? value : null).FirstOrDefault(value => value is not null)
        ?? throw new FormatException($"None of the required MT5 report fields were found: {string.Join(", ", keys)}.");
    private static decimal RequiredDecimal(IReadOnlyDictionary<string, string> values, string key) =>
        TryDecimal(Required(values, key), out var value) ? value : throw new FormatException($"MT5 report field '{key}' is not numeric.");
    private static decimal? OptionalDecimal(IReadOnlyDictionary<string, string> values, string key) =>
        values.TryGetValue(key, out var text) && TryDecimal(text, out var value) ? value : null;
    private static int RequiredInt(IReadOnlyDictionary<string, string> values, string key) => ReadLeadingInt(Required(values, key));
    private static int ReadLeadingInt(string value) => int.TryParse(NumberRegex().Match(value).Value.Replace(" ", ""), NumberStyles.Integer, CultureInfo.InvariantCulture, out var result) ? result : 0;
    private static (decimal Amount, decimal? Percent) ReadAmountAndPercent(string value)
    {
        var matches = DecimalRegex().Matches(value);
        if (matches.Count == 0 || !TryDecimal(matches[0].Value, out var amount)) throw new FormatException("Maximum drawdown is not numeric.");
        decimal? percent = matches.Count > 1 && TryDecimal(matches[1].Value, out var parsed) ? parsed : null;
        return (amount, percent);
    }
    internal static bool TryDecimal(string text, out decimal value)
    {
        var cleaned = text.Replace("%", "").Replace(" ", "").Replace("\u00a0", "");
        return decimal.TryParse(cleaned, NumberStyles.Float | NumberStyles.AllowThousands | NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out value);
    }
    private static bool TryDate(string text, out DateTime value) =>
        DateTime.TryParseExact(text, ["yyyy.MM.dd HH:mm:ss", "yyyy.MM.dd HH:mm"], CultureInfo.InvariantCulture, DateTimeStyles.AssumeLocal, out value);
    private static bool TryCell(IReadOnlyList<string> row, IReadOnlyDictionary<string, int> columns, string key, out string value)
    {
        value = "";
        return columns.TryGetValue(key, out var index) && index < row.Count && (value = row[index]) is not null;
    }
    private static string Cell(IReadOnlyList<string> row, IReadOnlyDictionary<string, int> columns, string key) => TryCell(row, columns, key, out var value) ? value : "";
    private static decimal DecimalCell(IReadOnlyList<string> row, IReadOnlyDictionary<string, int> columns, string key) => TryCell(row, columns, key, out var value) && TryDecimal(value, out var result) ? result : 0;

    [GeneratedRegex("<tr[^>]*>(.*?)</tr>", RegexOptions.IgnoreCase | RegexOptions.Singleline)] private static partial Regex RowRegex();
    [GeneratedRegex("<t[dh][^>]*>(.*?)</t[dh]>", RegexOptions.IgnoreCase | RegexOptions.Singleline)] private static partial Regex CellRegex();
    [GeneratedRegex("<[^>]+>", RegexOptions.Singleline)] private static partial Regex TagRegex();
    [GeneratedRegex("[-+]?\\d[\\d ]*")] private static partial Regex NumberRegex();
    [GeneratedRegex("[-+]?\\d[\\d ]*(?:\\.\\d+)?")] private static partial Regex DecimalRegex();
}
