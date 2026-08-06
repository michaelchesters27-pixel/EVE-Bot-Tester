# EVE Bot Tester

EVE Bot Tester is a private, Windows desktop application that compiles an MQ5 Expert Advisor with MetaEditor, runs the exact resulting EX5 in the official MetaTrader 5 Strategy Tester, reads the official HTML report, and keeps every completed run for later comparison.

![Platform](https://img.shields.io/badge/platform-Windows-2563EB) ![Framework](https://img.shields.io/badge/.NET-8-8B5CF6) ![Storage](https://img.shields.io/badge/storage-local-2DD4BF)

## Version 1 capabilities

- Modern dark WPF interface; no PowerShell or command line is required after installation.
- One-time configuration of a dedicated `terminal64.exe` and its matching `metaeditor64.exe`.
- MQ5 selection, 30/90/180/365-day presets, custom dates, balance, broker gold symbol, and timeframe.
- Automatic MQ5 compilation with a required zero-error compiler log.
- SHA-256 source and executable identity; the tested EX5 is copied to a unique location and verified.
- Official MT5 Strategy Tester automation using real ticks, no optimization, and non-visual mode.
- Automatic report collection and display of net profit, profit factor, win rate, maximum drawdown, trades, average win/loss, expectancy, Sharpe ratio, and recovery factor.
- Balance/equity visualization and closed-trade list derived from the official report's deal data.
- Local run history, official-report opening by double click, and side-by-side comparison.
- Immutable per-run artifacts and atomic JSON persistence under the current user's local application-data folder.
- No website, cloud service, account password, SQLite server, Railway, Netlify, or Supabase.

## Important data note

MT5 HTML reports provide closed-deal balance data but do not expose the chart's intratrade equity samples as a stable structured series. Version 1 reconstructs the balance curve from closed deals and displays the same values for equity at each close. The official report remains the source of truth and is always retained. Headline maximum equity drawdown is read directly from MT5's report, not calculated from the reconstructed curve.

## Safety model

EVE Bot Tester is intentionally strict:

- It requires the user to confirm a dedicated tester installation.
- `terminal64.exe` and `metaeditor64.exe` must exist in the same directory.
- Portable installations under `Program Files` are rejected to avoid elevation and shared state.
- The desktop application refuses to run with Administrator privileges.
- The selected dedicated terminal and MetaEditor must be closed before a run.
- The application never asks for, writes, or stores broker credentials.
- A compiler error stops the run; an older EX5 is never used.
- Each EX5 is staged under a unique run ID and verified by SHA-256.
- Only one automated test may run at a time.

Use a demo account in the dedicated terminal. Do not use a funded live account, enable DLL imports for unknown bots, or test untrusted MQ5 code.

## Install and first run

See the beginner-friendly [Installation Guide](docs/INSTALLATION.md), then complete the [MT5 Setup Guide](docs/SETUP.md).

After setup:

1. Open **EVE Bot Tester** from its published folder or shortcut.
2. Choose an MQ5 Expert Advisor.
3. Choose a period, balance, exact broker symbol, and timeframe.
4. Press **RUN BACKTEST**.
5. Wait while the application displays `Compiling...`, `Launching MT5...`, `Running Strategy Tester...`, `Reading Report...`, and `Completed.`
6. Review Results. Every completed run is automatically saved in Bot History.

## Storage

All mutable application data stays under:

```text
%LOCALAPPDATA%\EVE Bot Tester\
  settings.json
  history.json
  runs\<timestamp_run-id>\
    source\<bot>.mq5
    source\<bot>.ex5
    source\<bot>.log
    logs\...
    tester.ini
    report.htm
    run.json
```

`settings.json` stores only executable paths, the safety confirmation, default symbol, and default balance. It contains no password or account credential.

## Developer build

Prerequisites:

- Windows 10/11;
- Visual Studio 2022 17.8 or newer with **.NET desktop development**, or .NET 8 SDK;
- PowerShell 7.4 for the optional publish script.

```powershell
dotnet restore .\EVE.BotTester.sln
dotnet build .\EVE.BotTester.sln --configuration Release
dotnet test .\EVE.BotTester.sln --configuration Release
.\scripts\Publish-Windows.ps1
```

The publish script creates a self-contained executable under `artifacts\EVE-Bot-Tester-win-x64`. The installed user does not need the .NET runtime or a command line.

## Architecture

```text
EVE.BotTester.Domain          immutable run, metric, trade, settings models
EVE.BotTester.Application     use cases and integration/storage contracts
EVE.BotTester.Infrastructure  MT5 runner, report parser, local JSON stores
EVE.BotTester.Desktop         WPF/MVVM presentation and composition root
EVE.BotTester.Tests           domain, configuration, and parser tests
```

The dependency direction is Desktop → Application/Infrastructure → Application/Domain. Domain has no UI, storage, or MT5 dependency.

## Windows-only integration boundary

The full codebase can be inspected anywhere, but real compilation and testing require Windows plus locally installed MetaTrader 5. A Linux/Codex environment cannot honestly execute `metaeditor64.exe`, `terminal64.exe`, or validate a broker's report variant. Before relying on Version 1, run the tests and one short known-EA backtest on the target Windows machine and manually compare the saved `tester.ini` with `report.htm`.

## Technology and privacy

- .NET 8 WPF
- No telemetry
- No external application dependencies or cloud APIs
- JSON files written atomically for personal, single-user history
- Native .NET process `ArgumentList`; no shell command construction

Historical Strategy Tester results are simulations and do not guarantee future or live trading performance.
