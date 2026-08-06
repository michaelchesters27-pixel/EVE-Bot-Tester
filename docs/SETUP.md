# Dedicated MetaTrader 5 Setup Guide

EVE Bot Tester must not automate the terminal used for normal or live trading.

## 1. Prepare a dedicated terminal

1. Obtain MetaTrader 5 from the broker whose XAUUSD environment you intend to test.
2. Create a dedicated installation/copy in a user-writable directory such as `C:\MT5-Backtest`.
3. Do **not** use `C:\Program Files`; EVE Bot Tester uses MT5 portable mode so all tester state remains isolated with this installation.
4. Open that terminal once.
5. Connect it to a safe broker demo account through MT5's own UI. EVE Bot Tester never asks for a login or password.
6. In Market Watch, locate the exact broker gold symbol. It may be `XAUUSD`, `XAUUSD.a`, `GOLD`, or another broker-specific name.
7. Open the symbol and allow history to download. For final validation, MT5 must have real-tick history for the requested range.
8. Close MetaTrader and MetaEditor.

Do not place a funded live account in this installation. Do not attach the test EA to a chart.

## 2. Configure EVE Bot Tester once

1. Start `EVE.BotTester.Desktop.exe` normally, not as Administrator.
2. The first launch opens **Settings**.
3. For **Dedicated MT5 Terminal**, browse to `C:\MT5-Backtest\terminal64.exe`.
4. For **MetaEditor**, choose `metaeditor64.exe` from the same directory.
5. Read and select the dedicated-installation confirmation.
6. Press **SAVE SETTINGS**.

The paths are stored locally and are not requested again. They can be changed from Settings at any time.

## 3. Run the first backtest

1. Press **New Backtest**.
2. Press **Browse** and choose one MQ5 EA.
3. Choose **30 Days** for a fast initial check.
4. Keep or edit the starting balance.
5. Enter the exact broker gold symbol.
6. Choose a timeframe.
7. Press **RUN BACKTEST**.
8. Leave the dedicated terminal alone while the run is active. EVE Bot Tester will compile, start MT5, wait for the official Strategy Tester, collect the report, and close that terminal.

On the first test, MT5 may spend extra time downloading tick history. A completed result opens automatically. Double-click any saved row in **Bot History** to open its original official report.

## Troubleshooting

### Settings reject Program Files

Create a genuinely separate, user-writable installation such as `C:\MT5-Backtest`. Do not run EVE Bot Tester as Administrator to bypass this protection.

### “Close the dedicated terminal”

Close the selected MT5 or MetaEditor normally and retry. Automation is deliberately refused while that installation is already open.

### Compilation failed

Open the run's `logs\compile.log`. Fix errors in the EA or its includes. A compiler warning is retained but does not block a zero-error build. No older EX5 is used.

The selected MQ5 is copied into the run directory before compilation. Standard includes from the dedicated terminal work. EAs depending on private files beside the original MQ5 must make those dependencies available through the terminal's standard MQL5 include/library locations.

### MT5 opens but no report appears

- Confirm the symbol name and suffix.
- Confirm the dedicated terminal is already connected to its demo broker.
- Run one short test manually in that dedicated terminal to initialize history and local tester agents.
- Check the saved `tester.ini` and files under the run's `logs` folder.
- Ensure the selected EA supports the chosen timeframe and has usable default input values.

### Report parsing failed

Version 1 expects an English MT5 Strategy Tester report because metric names are part of the report format. Set the dedicated MT5 terminal language to English, restart it, close it, and retry. The original report and logs remain saved even if parsing fails.

### No trades or no curve

A valid test can produce zero trades. The curve is derived from closed deal rows in the HTML report, so it is empty when there are no closing deals. Open the official report to inspect journal errors, inputs, and tester conditions.

### History is missing

History is stored in `%LOCALAPPDATA%\EVE Bot Tester\history.json`. Run artifacts are in its `runs` directory. Restore both from the same backup so report paths remain valid.

## Security checklist

- Use a dedicated demo terminal only.
- Test only MQ5 source you trust.
- Keep DLL imports and WebRequest permissions off unless required and reviewed.
- Never copy credentials into `tester.ini` or application data.
- Review logs and `run.json` before sharing; they contain local paths and environment details.
- Backtests do not guarantee live results.
