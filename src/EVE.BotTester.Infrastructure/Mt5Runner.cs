using System.Diagnostics;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using EVE.BotTester.Application;
using EVE.BotTester.Domain;

namespace EVE.BotTester.Infrastructure;

public sealed class Mt5Runner(IReportParser parser, string dataDirectory) : IMt5Runner
{
    private static readonly SemaphoreSlim RunLock = new(1, 1);

    public async Task<BacktestRun> RunAsync(BacktestRequest request, AppSettings settings, IProgress<RunProgress> progress, CancellationToken cancellationToken)
    {
        await RunLock.WaitAsync(cancellationToken);
        try { return await RunExclusiveAsync(request, settings, progress, cancellationToken); }
        finally { RunLock.Release(); }
    }

    private async Task<BacktestRun> RunExclusiveAsync(BacktestRequest request, AppSettings settings, IProgress<RunProgress> progress, CancellationToken cancellationToken)
    {
        ValidateInstallation(settings);
        var terminalRoot = Path.GetDirectoryName(settings.TerminalPath)!;
        EnsureNotRunning(settings.TerminalPath, "terminal64");
        EnsureNotRunning(settings.MetaEditorPath, "metaeditor64");

        var id = Guid.NewGuid();
        var created = DateTime.UtcNow;
        var runDirectory = Path.Combine(dataDirectory, "runs", $"{created:yyyyMMddTHHmmssZ}_{id:N}");
        var sourceDirectory = Path.Combine(runDirectory, "source");
        var logsDirectory = Path.Combine(runDirectory, "logs");
        Directory.CreateDirectory(sourceDirectory);
        Directory.CreateDirectory(logsDirectory);

        var mq5 = Path.Combine(sourceDirectory, Path.GetFileName(request.ExpertPath));
        File.Copy(request.ExpertPath, mq5, false);
        var ex5 = Path.ChangeExtension(mq5, ".ex5");
        var compilerLog = Path.ChangeExtension(mq5, ".log");
        var sourceHash = Hash(mq5);

        progress.Report(new RunProgress(RunStage.Compiling, "Compiling...", 15));
        var compileStart = DateTime.UtcNow;
        var compileResult = await ExecuteAsync(settings.MetaEditorPath, ["/compile:" + mq5, "/log"], terminalRoot, TimeSpan.FromMinutes(5), cancellationToken);
        await File.WriteAllTextAsync(Path.Combine(logsDirectory, "metaeditor.stdout.log"), compileResult.Stdout, cancellationToken);
        await File.WriteAllTextAsync(Path.Combine(logsDirectory, "metaeditor.stderr.log"), compileResult.Stderr, cancellationToken);
        if (!File.Exists(compilerLog)) throw new InvalidOperationException("MetaEditor did not create a compiler log.");
        File.Copy(compilerLog, Path.Combine(logsDirectory, "compile.log"));
        var logText = await File.ReadAllTextAsync(compilerLog, cancellationToken);
        var errors = Regex.Match(logText, @"(?im)(\d+)\s+errors?\b");
        if (!errors.Success || errors.Groups[1].Value != "0") throw new InvalidOperationException("MQ5 compilation failed. Open compile.log for details.");
        if (!File.Exists(ex5) || new FileInfo(ex5).Length == 0 || File.GetLastWriteTimeUtc(ex5) < compileStart.AddSeconds(-2))
            throw new InvalidOperationException("MetaEditor did not produce a fresh EX5. The tester was not launched.");
        var ex5Hash = Hash(ex5);

        var expertRelative = Path.Combine("EVE.BotTester", id.ToString("N"), Path.GetFileName(ex5));
        var staged = Path.Combine(terminalRoot, "MQL5", "Experts", expertRelative);
        Directory.CreateDirectory(Path.GetDirectoryName(staged)!);
        File.Copy(ex5, staged, false);
        if (!Hash(staged).Equals(ex5Hash, StringComparison.Ordinal)) throw new InvalidOperationException("Staged EX5 verification failed.");

        var reportPath = Path.Combine(runDirectory, "report.htm");
        var iniPath = Path.Combine(runDirectory, "tester.ini");
        var ini = BuildTesterConfiguration(request, expertRelative, reportPath);
        await File.WriteAllTextAsync(iniPath, ini, new UTF8Encoding(false), cancellationToken);

        progress.Report(new RunProgress(RunStage.Launching, "Launching MT5...", 30));
        progress.Report(new RunProgress(RunStage.Testing, "Running Strategy Tester...", 50));
        var terminalResult = await ExecuteAsync(settings.TerminalPath, ["/portable", "/config:" + iniPath], terminalRoot, TimeSpan.FromHours(4), cancellationToken);
        await File.WriteAllTextAsync(Path.Combine(logsDirectory, "terminal.stdout.log"), terminalResult.Stdout, cancellationToken);
        await File.WriteAllTextAsync(Path.Combine(logsDirectory, "terminal.stderr.log"), terminalResult.Stderr, cancellationToken);
        CopyRecentLogs(terminalRoot, logsDirectory, created);
        if (!File.Exists(reportPath) || new FileInfo(reportPath).Length == 0) throw new InvalidOperationException("MT5 did not create the requested HTML report. Check the run logs.");

        progress.Report(new RunProgress(RunStage.ReadingReport, "Reading Report...", 85));
        var parsed = parser.Parse(reportPath, request.StartingBalance);
        var terminalVersion = FileVersionInfo.GetVersionInfo(settings.TerminalPath).FileVersion ?? "Unknown";
        var editorVersion = FileVersionInfo.GetVersionInfo(settings.MetaEditorPath).FileVersion ?? "Unknown";
        var run = new BacktestRun(id, created, Path.GetFileNameWithoutExtension(mq5), request.ExpertPath, sourceHash, ex5Hash,
            request, parsed.Metrics, parsed.Curve, parsed.Trades, runDirectory, reportPath, terminalVersion, editorVersion);
        await File.WriteAllTextAsync(Path.Combine(runDirectory, "run.json"), JsonSerializer.Serialize(run, new JsonSerializerOptions { WriteIndented = true }), cancellationToken);
        progress.Report(new RunProgress(RunStage.Completed, "Completed.", 100));
        return run;
    }

    public static string BuildTesterConfiguration(BacktestRequest request, string expertRelative, string reportPath) => string.Join(Environment.NewLine,
        "[Tester]", $"Expert={expertRelative}", $"Symbol={request.Symbol}", $"Period={request.Timeframe}", "Model=4", "ExecutionMode=-1",
        "Optimization=0", $"FromDate={request.From:yyyy.MM.dd}", $"ToDate={request.To:yyyy.MM.dd}", "ForwardMode=0",
        $"Deposit={request.StartingBalance.ToString(CultureInfo.InvariantCulture)}", "Currency=USD", $"Report={reportPath}", "ReplaceReport=1", "ShutdownTerminal=1", "Visual=0", "");

    public static void ValidateInstallation(AppSettings settings)
    {
        if (!settings.DedicatedInstallationConfirmed) throw new InvalidOperationException("Dedicated tester installation is not confirmed.");
        if (!File.Exists(settings.TerminalPath) || !Path.GetFileName(settings.TerminalPath).Equals("terminal64.exe", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Choose a valid terminal64.exe in Settings.");
        if (!File.Exists(settings.MetaEditorPath) || !Path.GetFileName(settings.MetaEditorPath).Equals("metaeditor64.exe", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Choose a valid metaeditor64.exe in Settings.");
        if (!Path.GetDirectoryName(settings.TerminalPath)!.Equals(Path.GetDirectoryName(settings.MetaEditorPath), StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Terminal and MetaEditor must belong to the same dedicated installation.");
        if (settings.TerminalPath.Contains("\\Program Files\\", StringComparison.OrdinalIgnoreCase) || settings.TerminalPath.Contains("\\Program Files (x86)\\", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("The dedicated portable MT5 installation must be in a user-writable folder, not Program Files.");
    }

    private static async Task<ProcessResult> ExecuteAsync(string file, IReadOnlyList<string> arguments, string workingDirectory, TimeSpan timeout, CancellationToken cancellationToken)
    {
        var info = new ProcessStartInfo(file) { WorkingDirectory = workingDirectory, UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var argument in arguments) info.ArgumentList.Add(argument);
        using var process = new Process { StartInfo = info };
        if (!process.Start()) throw new InvalidOperationException($"Windows could not start {Path.GetFileName(file)}.");
        var stdout = process.StandardOutput.ReadToEndAsync(cancellationToken);
        var stderr = process.StandardError.ReadToEndAsync(cancellationToken);
        using var timeoutSource = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutSource.CancelAfter(timeout);
        try { await process.WaitForExitAsync(timeoutSource.Token); }
        catch (OperationCanceledException)
        {
            try { process.Kill(true); } catch (InvalidOperationException) { }
            if (cancellationToken.IsCancellationRequested) throw;
            throw new TimeoutException($"{Path.GetFileName(file)} exceeded the {timeout.TotalMinutes:N0}-minute timeout.");
        }
        return new ProcessResult(process.ExitCode, await stdout, await stderr);
    }

    private static void EnsureNotRunning(string path, string processName)
    {
        foreach (var process in Process.GetProcessesByName(processName))
        {
            using (process)
            {
                try { if (process.MainModule?.FileName.Equals(path, StringComparison.OrdinalIgnoreCase) == true) throw new InvalidOperationException($"Close the dedicated {processName} before running a test."); }
                catch (System.ComponentModel.Win32Exception) { }
            }
        }
    }

    private static string Hash(string path)
    {
        using var stream = File.OpenRead(path);
        return Convert.ToHexString(SHA256.HashData(stream));
    }

    private static void CopyRecentLogs(string terminalRoot, string destination, DateTime started)
    {
        string[] roots = [Path.Combine(terminalRoot, "logs"), Path.Combine(terminalRoot, "MQL5", "Logs"), Path.Combine(terminalRoot, "Tester")];
        var index = 0;
        foreach (var root in roots.Where(Directory.Exists))
        foreach (var file in Directory.EnumerateFiles(root, "*.log", SearchOption.AllDirectories).Where(file => File.GetLastWriteTimeUtc(file) >= started.AddMinutes(-1)))
        {
            try { File.Copy(file, Path.Combine(destination, $"{++index:D3}_{Path.GetFileName(file)}"), true); } catch (IOException) { }
        }
    }

    private sealed record ProcessResult(int ExitCode, string Stdout, string Stderr);
}
