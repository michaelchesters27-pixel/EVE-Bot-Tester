using EVE.BotTester.Domain;
using EVE.BotTester.Infrastructure;

namespace EVE.BotTester.Tests;

public sealed class Mt5RunnerTests
{
    [Fact]
    public void ConfigurationRequestsOfficialNonVisualRealTickTest()
    {
        var request = new BacktestRequest("bot.mq5", "XAUUSD.a", "H1", new DateOnly(2025, 1, 1), new DateOnly(2025, 1, 31), 10_000m);
        var result = Mt5Runner.BuildTesterConfiguration(request, @"EVE.BotTester\abc\bot.ex5", @"C:\Runs\report.htm");
        Assert.Contains("Expert=EVE.BotTester\\abc\\bot.ex5", result);
        Assert.Contains("Symbol=XAUUSD.a", result);
        Assert.Contains("Model=4", result);
        Assert.Contains("Optimization=0", result);
        Assert.Contains("Visual=0", result);
        Assert.Contains("ShutdownTerminal=1", result);
        Assert.DoesNotContain("Password", result, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("Login", result, StringComparison.OrdinalIgnoreCase);
    }
}
