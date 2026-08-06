using System.Text.Json;
using EVE.BotTester.Application;
using EVE.BotTester.Domain;

namespace EVE.BotTester.Infrastructure;

public sealed class JsonSettingsStore(string dataDirectory) : ISettingsStore
{
    private readonly string path = Path.Combine(dataDirectory, "settings.json");
    private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = true };

    public async Task<AppSettings> LoadAsync(CancellationToken cancellationToken = default)
    {
        if (!File.Exists(path)) return new AppSettings();
        await using var stream = File.OpenRead(path);
        return await JsonSerializer.DeserializeAsync<AppSettings>(stream, JsonOptions, cancellationToken) ?? new AppSettings();
    }

    public async Task SaveAsync(AppSettings settings, CancellationToken cancellationToken = default)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var temporary = path + ".tmp";
        await using (var stream = File.Create(temporary))
            await JsonSerializer.SerializeAsync(stream, settings, JsonOptions, cancellationToken);
        File.Move(temporary, path, true);
    }
}

public sealed class JsonRunRepository(string dataDirectory) : IRunRepository
{
    private readonly string path = Path.Combine(dataDirectory, "history.json");
    private readonly SemaphoreSlim gate = new(1, 1);
    private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = true };

    public async Task<IReadOnlyList<BacktestRun>> GetAllAsync(CancellationToken cancellationToken = default)
    {
        await gate.WaitAsync(cancellationToken);
        try { return await ReadUnsafeAsync(cancellationToken); }
        finally { gate.Release(); }
    }

    public async Task SaveAsync(BacktestRun run, CancellationToken cancellationToken = default)
    {
        await gate.WaitAsync(cancellationToken);
        try
        {
            var runs = (await ReadUnsafeAsync(cancellationToken)).ToList();
            runs.RemoveAll(item => item.Id == run.Id);
            runs.Add(run);
            runs.Sort((left, right) => right.CreatedUtc.CompareTo(left.CreatedUtc));
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var temporary = path + ".tmp";
            await using (var stream = File.Create(temporary))
                await JsonSerializer.SerializeAsync(stream, runs, JsonOptions, cancellationToken);
            File.Move(temporary, path, true);
        }
        finally { gate.Release(); }
    }

    private async Task<IReadOnlyList<BacktestRun>> ReadUnsafeAsync(CancellationToken cancellationToken)
    {
        if (!File.Exists(path)) return [];
        await using var stream = File.OpenRead(path);
        return await JsonSerializer.DeserializeAsync<List<BacktestRun>>(stream, JsonOptions, cancellationToken) ?? [];
    }
}
