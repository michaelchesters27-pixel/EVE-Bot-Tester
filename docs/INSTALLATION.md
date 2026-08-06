# Installation Guide

## Option A — Use a published Version 1 build

1. Download the `EVE-Bot-Tester-win-x64` release ZIP from this repository's GitHub Releases page.
2. Right-click the ZIP, choose **Properties**, select **Unblock** if Windows shows that option, and press **OK**.
3. Extract the complete ZIP to a folder such as `C:\Apps\EVE Bot Tester`.
4. Double-click `EVE.BotTester.Desktop.exe`.
5. Optional: right-click the executable, choose **Show more options → Send to → Desktop (create shortcut)**.

The release is self-contained. It does not require a separate .NET installation and does not need Administrator access.

An unsigned personal build can show a Microsoft Defender SmartScreen prompt. Verify that the ZIP came from your own repository/release before choosing **More info → Run anyway**. Code signing can be added later if the application is distributed beyond personal use.

## Option B — Build it yourself

1. Install Visual Studio 2022 and select the **.NET desktop development** workload.
2. Clone or download this repository.
3. Open `EVE.BotTester.sln`.
4. Select `Release` and `x64`/`Any CPU`.
5. Build the solution and run all tests.
6. Publish `EVE.BotTester.Desktop` as a self-contained `win-x64` application, or run `scripts\Publish-Windows.ps1` in PowerShell 7.

## Updating

1. Close EVE Bot Tester.
2. Back up `%LOCALAPPDATA%\EVE Bot Tester` if desired.
3. Replace the application files with the new release.
4. Do not delete the local application-data folder; it contains settings, history, exact EX5 files, and reports.

## Uninstalling

1. Close EVE Bot Tester and the dedicated MT5 terminal.
2. Delete the application folder/shortcut.
3. To remove all saved history too, delete `%LOCALAPPDATA%\EVE Bot Tester`.
4. The dedicated MT5 installation is separate and must be removed separately if no longer wanted.
