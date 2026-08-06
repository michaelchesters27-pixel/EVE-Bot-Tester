# MT5 Backtest Automation — Phase 0 Proof

This repository contains a small, interactive PowerShell proof that checks whether **your own Windows installation** of MetaEditor and the official MetaTrader 5 Strategy Tester can be controlled automatically.

It does not build the final desktop application. It does not use a website, Railway, Netlify, Supabase, SQLite, Twelve Data, or any cloud backtester. **Codex cannot run this proof in its Linux cloud environment. You must run it on the Windows computer where MetaTrader 5 is installed.**

## Safety rules

Before starting:

1. Make a **dedicated copy/installation of MetaTrader 5 for backtesting** in a user-writable directory such as `C:\MT5-Backtest`.
2. Do not select the terminal you normally use for live trading.
3. Do not use a funded live account in the dedicated terminal. A broker demo account is preferable.
4. Close the dedicated terminal before starting the script.
   Close MetaEditor too, so the proof can monitor a fresh compiler process.
5. Do not run PowerShell as Administrator.
6. The script never asks for or saves a broker password.

The script deliberately stops if:

- it is running as Administrator;
- the selected terminal is under `Program Files`, where portable operation normally requires elevation;
- MetaEditor and MT5 are not in the same directory;
- you do not type the dedicated-terminal confirmation exactly;
- that dedicated terminal is already running;
- the selected MetaEditor is already running;
- compilation reports any error;
- a fresh EX5 is not produced;
- the staged EX5 hash does not match the compiled EX5;
- MT5 does not create a nonempty HTML report.

## Prerequisites

- Windows 10 or Windows 11.
- [PowerShell 7.4 or newer](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows).
- A dedicated MetaTrader 5 installation containing both `terminal64.exe` and `metaeditor64.exe`.
- A broker/demo connection in that terminal with the actual gold symbol visible in Market Watch.
- An MQ5 Expert Advisor that can compile in that MetaEditor installation.

The proof compiles a copy of the selected MQ5 in an isolated run folder. Standard includes from the terminal's `MQL5\Include` directory work normally. If the EA uses private files beside the original MQ5 or unusual external dependencies, copy/adapt those dependencies for this proof or begin with a self-contained known EA. The compiler log will identify missing includes.

## Download and run

### If downloading from GitHub

1. On the repository page, press **Code**.
2. Press **Download ZIP**.
3. Extract the ZIP to a normal folder, for example `C:\EVE-Bot-Tester`.
4. Open the extracted folder.
5. Right-click empty space in the folder and choose **Open in Terminal**.
6. Make sure the terminal tab says PowerShell 7. PowerShell 7 uses the command `pwsh`.
7. Run:

   ```powershell
   pwsh -NoProfile -File .\Run-MT5-Backtest-Proof.ps1
   ```

If Windows says scripts are disabled, use this process-only command; it does not change the machine-wide policy:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\Run-MT5-Backtest-Proof.ps1
```

Do not open the terminal “as Administrator.”

## What the script asks for

Have these values ready:

1. Full path to the **dedicated** `terminal64.exe`.
2. Full path to `metaeditor64.exe` in that same directory.
3. Full path to one `.mq5` Expert Advisor.
4. The broker's exact gold symbol, such as `XAUUSD`, `XAUUSD.a`, or `GOLD`.
5. One timeframe, such as `H1`.
6. Start date in `yyyy-MM-dd` form, such as `2025-01-01`.
7. End date in the same form, such as `2025-01-31`.
8. Starting balance in USD, such as `10000`.

You must then type:

```text
I CONFIRM DEDICATED TEST TERMINAL
```

This is an intentional guard against accidentally launching automation against a normal live terminal.

## What the proof does

For exactly one EA and one test, the script:

1. Creates a unique folder under `proof-runs`.
2. Copies the selected MQ5 into that folder.
3. invokes `metaeditor64.exe` directly with structured process arguments;
4. preserves the compiler log;
5. requires an explicit `0 errors` compiler result and a newly created EX5;
6. calculates SHA-256 hashes for the copied MQ5 and fresh EX5;
7. copies that exact EX5 into a unique path in the dedicated portable terminal;
8. verifies the copied EX5 hash;
9. creates a Strategy Tester INI file;
10. invokes `terminal64.exe` directly with `/portable` and `/config` arguments;
11. requests **Every tick based on real ticks**, no optimization, and non-visual operation;
12. waits up to two hours while MT5 tests or downloads broker history;
13. requests and validates an official HTML Strategy Tester report;
14. collects recent terminal/tester logs and diagnostic details;
15. prints `PROOF SUCCEEDED` or `PROOF FAILED`.

The script does not parse or compare report statistics yet. Phase 0 only proves compilation, tester launch, and report generation.

## Generated files

Each execution creates a structure similar to:

```text
proof-runs\20260806T142355123Z_ab12cd34\
  source\
    SelectedBot.mq5
    SelectedBot.ex5
    SelectedBot.log
  artifacts\
    compile.log
    diagnostics.json
    metaeditor.stdout.log
    metaeditor.stderr.log
    proof-transcript.log
    result.json
    sha256.json
    strategy-tester-report.htm
    terminal.stdout.log
    terminal.stderr.log
    tester.ini
    terminal-logs\
      ...recent MT5 and tester logs...
```

The script also stages the freshly compiled EX5 under:

```text
<dedicated MT5 folder>\MQL5\Experts\EVEProof\<unique run id>\
```

That unique location prevents an old EX5 from being silently reused.

## How to decide whether Phase 0 passed

Phase 0 passes only when the script prints `PROOF SUCCEEDED` and the generated `strategy-tester-report.htm` opens as an MT5 Strategy Tester report for the selected EA, symbol, dates, timeframe, and deposit.

Manually inspect the report after the first run. Confirm:

- the Expert name is the selected bot;
- the symbol is the broker's gold symbol;
- the period and dates are correct;
- the initial deposit is correct;
- the modeling mode is based on real ticks;
- the report includes the expected Strategy Tester statistics.

Keep the whole successful run directory. It is the evidence needed before implementing the desktop application.

## Troubleshooting

### “PowerShell 7.4 or newer is required”

Install current PowerShell 7 from Microsoft's official instructions, open a new terminal, and run `pwsh --version`. Windows PowerShell 5.1 is not sufficient because this proof uses .NET's structured `ArgumentList` API instead of building a shell command string.

### The script refuses to run as Administrator

Close the elevated window. Open Windows Terminal or PowerShell normally. The proof neither needs nor permits administrator privileges.

### The script rejects a terminal under Program Files

Do not bypass the check. Make a dedicated MT5 copy or installation in a user-writable directory such as `C:\MT5-Backtest`. Start that dedicated terminal once normally, connect only to the intended demo/test environment, allow XAUUSD history to load, close it, and rerun the proof.

### The script says the selected terminal is already running

Close that dedicated MT5 instance normally and wait a few seconds. The proof refuses to attach to an existing instance because MT5 could otherwise route the configuration to unexpected state.

### MetaEditor does not create `compile.log`

Open `metaeditor.stdout.log` and `metaeditor.stderr.log`, then try compiling the copied MQ5 manually in the selected MetaEditor. Confirm that `metaeditor64.exe` belongs to the same installation as `terminal64.exe`. Some broker-packaged or older builds may behave differently; preserve the failed run folder as Phase 0 evidence.

### Compilation reports errors

Open `artifacts\compile.log`. Fix the MQ5 error and run the proof again. If it reports missing includes, the EA probably relies on adjacent/private files that were not part of the single-file proof. The tester is never launched after a compiler error, and no older EX5 is used.

Warnings alone do not stop the proof, but should still be reviewed.

### MT5 opens but no test runs

Check:

- `artifacts\tester.ini`;
- files under `artifacts\terminal-logs`;
- the exact symbol spelling and suffix;
- whether the EA appears under `MQL5\Experts\EVEProof` in the dedicated terminal;
- whether the terminal has a valid demo/broker connection;
- whether the requested timeframe and date history are available.

Run the same test once manually in that dedicated terminal to force initial symbol/history downloads, close MT5, and retry the script.

### MT5 asks for a login or has no market history

The script intentionally does not accept credentials. Open the dedicated terminal yourself and connect it to a safe demo/test account using MT5's normal UI. Select the gold symbol, allow history to download, then close MT5 before rerunning the proof. Never place a password in `tester.ini`.

### The exact gold symbol is unknown

Open the dedicated MT5 terminal, open Market Watch, choose **Symbols**, and find the broker's gold instrument. Use its exact name, including any suffix. Close MT5 before starting the script.

### The test exceeds two hours

The script stops the process and marks the proof failed. Start with a short date range, such as one week or one month. Confirm real-tick history is already downloaded. Inspect collected logs for network, history, or tester-agent errors.

### MT5 exits but the HTML report is missing

Inspect `result.json`, `tester.ini`, and the collected logs. Confirm that the selected MT5 build supports the documented `Report`, `ReplaceReport`, and `ShutdownTerminal` tester configuration options. Preserve the run folder; this is exactly the installed-build behavior Phase 0 is intended to discover.

### The HTML report opens but shows the wrong settings

Treat the proof as failed even if the script reached `PROOF SUCCEEDED`. Preserve the folder and compare `tester.ini` with the report. Do not proceed to the desktop application until the installed MT5 build is proven to honor every required setting.

## Security notes

- MQ5/EX5 programs are executable trading software. Test only code you trust.
- Keep DLL imports and WebRequest permissions disabled unless the EA explicitly needs them and you understand the risk.
- Do not attach the proof EA to a live chart.
- Do not commit generated terminal data, reports, logs, EX5 binaries, or account material. The included `.gitignore` excludes them.
- `diagnostics.json` records local file paths and the computer name for troubleshooting. Review it before sharing a run folder.

## Official MT5 references

- [Starting MetaEditor from the command line](https://www.metatrader5.com/en/metaeditor/help/working/start)
- [Compiling MQL programs](https://www.metatrader5.com/en/metaeditor/help/development/compile)
- [Starting MetaTrader 5 with command-line parameters](https://www.metatrader5.com/en/terminal/help/start_advanced/start)
- [MetaTrader 5 configuration files](https://www.metatrader5.com/en/terminal/help/start_advanced/start_conf_file)
- [Strategy Tester report](https://www.metatrader5.com/en/terminal/help/algotrading/testing_report)
- [Tick-generation/testing modes](https://www.metatrader5.com/en/terminal/help/algotrading/tick_generation)
