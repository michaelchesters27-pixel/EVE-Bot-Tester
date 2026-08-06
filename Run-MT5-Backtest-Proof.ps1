#requires -Version 7.4

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

trap {
    Write-Host ''
    Write-Host 'PROOF FAILED' -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host 'No successful proof was recorded. Correct the problem and run the script again.' -ForegroundColor Yellow
    Read-Host 'Press Enter to close'
    exit 1
}

function Read-RequiredValue {
    param([Parameter(Mandatory)][string]$Prompt)

    do {
        $value = (Read-Host $Prompt).Trim()
        if ([string]::IsNullOrWhiteSpace($value)) {
            Write-Host 'A value is required.' -ForegroundColor Yellow
        }
    } while ([string]::IsNullOrWhiteSpace($value))

    return $value
}

function Read-ExistingFile {
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [Parameter(Mandatory)][string]$ExpectedNameOrExtension
    )

    while ($true) {
        $enteredPath = Read-RequiredValue $Prompt
        $candidate = $enteredPath.Trim('"')
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            Write-Host "File not found: $candidate" -ForegroundColor Yellow
            continue
        }

        $resolved = (Resolve-Path -LiteralPath $candidate).Path
        $leaf = [System.IO.Path]::GetFileName($resolved)
        $extension = [System.IO.Path]::GetExtension($resolved)
        if (($ExpectedNameOrExtension.StartsWith('.') -and $extension -ine $ExpectedNameOrExtension) -or
            (-not $ExpectedNameOrExtension.StartsWith('.') -and $leaf -ine $ExpectedNameOrExtension)) {
            Write-Host "Expected $ExpectedNameOrExtension, but received: $leaf" -ForegroundColor Yellow
            continue
        }

        return $resolved
    }
}

function Start-SafeProcess {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][string]$WorkingDirectory,
        [Parameter(Mandatory)][string]$StandardOutputPath,
        [Parameter(Mandatory)][string]$StandardErrorPath
    )

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $FilePath
    $startInfo.WorkingDirectory = $WorkingDirectory
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    foreach ($argument in $Arguments) {
        [void]$startInfo.ArgumentList.Add($argument)
    }

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    if (-not $process.Start()) {
        throw "Windows did not start $FilePath."
    }

    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()

    return [pscustomobject]@{
        Process = $process
        StdoutTask = $stdoutTask
        StderrTask = $stderrTask
        StdoutPath = $StandardOutputPath
        StderrPath = $StandardErrorPath
    }
}

function Complete-SafeProcessCapture {
    param([Parameter(Mandatory)]$Capture)

    $Capture.Process.WaitForExit()
    [System.IO.File]::WriteAllText($Capture.StdoutPath, $Capture.StdoutTask.GetAwaiter().GetResult())
    [System.IO.File]::WriteAllText($Capture.StderrPath, $Capture.StderrTask.GetAwaiter().GetResult())
}

function Copy-RecentTerminalLogs {
    param(
        [Parameter(Mandatory)][string]$TerminalRoot,
        [Parameter(Mandatory)][datetime]$RunStartedUtc,
        [Parameter(Mandatory)][string]$Destination
    )

    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    $logRoots = @(
        (Join-Path $TerminalRoot 'logs'),
        (Join-Path $TerminalRoot 'MQL5\Logs'),
        (Join-Path $TerminalRoot 'Tester\logs')
    )
    $agentRoot = Join-Path $TerminalRoot 'Tester'
    if (Test-Path -LiteralPath $agentRoot -PathType Container) {
        $logRoots += Get-ChildItem -LiteralPath $agentRoot -Directory -Filter 'Agent-*' -ErrorAction SilentlyContinue |
            ForEach-Object { Join-Path $_.FullName 'logs' }
    }

    $index = 0
    foreach ($root in ($logRoots | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        Get-ChildItem -LiteralPath $root -File -Filter '*.log' -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTimeUtc -ge $RunStartedUtc.AddMinutes(-1) } |
            ForEach-Object {
                $index++
                $safeRoot = ($root.Substring($TerminalRoot.Length).TrimStart('\') -replace '[^A-Za-z0-9._-]', '_')
                $destinationName = '{0:D3}_{1}_{2}' -f $index, $safeRoot, $_.Name
                Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $Destination $destinationName) -Force
            }
    }
}

function Write-HashManifest {
    param(
        [Parameter(Mandatory)][string]$Mq5Path,
        [Parameter(Mandatory)][string]$Ex5Path,
        [Parameter(Mandatory)][string]$ManifestPath
    )

    $manifest = [ordered]@{
        Algorithm = 'SHA256'
        MQ5 = [ordered]@{
            File = [System.IO.Path]::GetFileName($Mq5Path)
            SHA256 = (Get-FileHash -LiteralPath $Mq5Path -Algorithm SHA256).Hash
        }
        EX5 = [ordered]@{
            File = [System.IO.Path]::GetFileName($Ex5Path)
            SHA256 = (Get-FileHash -LiteralPath $Ex5Path -Algorithm SHA256).Hash
        }
    }
    $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $ManifestPath -Encoding utf8NoBOM
    return $manifest
}

if (-not $IsWindows) {
    throw 'This proof must be run on your own Windows computer. MT5 cannot be tested in the Codex cloud environment.'
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Safety stop: do not run this proof as Administrator. Close this window and open a normal PowerShell 7 window.'
}

Write-Host ''
Write-Host 'MT5 Strategy Tester automation proof' -ForegroundColor Cyan
Write-Host '====================================' -ForegroundColor Cyan
Write-Host 'This runs only on this Windows PC. It does not use a website or any cloud service.'
Write-Host 'Use a dedicated MT5 installation with no funded live account and no open terminal process.' -ForegroundColor Yellow
Write-Host 'The proof never asks for or stores a broker password.'
Write-Host ''

$terminalPath = Read-ExistingFile '1/8 Enter the full path to the DEDICATED terminal64.exe' 'terminal64.exe'
$metaEditorPath = Read-ExistingFile '2/8 Enter the full path to metaeditor64.exe from that same installation' 'metaeditor64.exe'
$mq5SourcePath = Read-ExistingFile '3/8 Enter the full path to the MQ5 Expert Advisor' '.mq5'

$terminalRoot = Split-Path -Parent $terminalPath
$metaEditorRoot = Split-Path -Parent $metaEditorPath
if ($terminalRoot -ine $metaEditorRoot) {
    throw "Safety stop: terminal64.exe and metaeditor64.exe must be from the same dedicated installation. Terminal: $terminalRoot; MetaEditor: $metaEditorRoot"
}
if ($terminalRoot -match '(?i)\\Program Files( \(x86\))?\\') {
    throw 'Safety stop: portable-mode test data cannot safely be written under Program Files without elevation. Make a dedicated MT5 copy in a user-writable folder such as C:\MT5-Backtest.'
}

$expectedConfirmation = 'I CONFIRM DEDICATED TEST TERMINAL'
Write-Host ''
Write-Host "Selected terminal: $terminalPath" -ForegroundColor Yellow
Write-Host 'Confirm that this is a dedicated backtesting installation, is not your normal live terminal, and has no funded live account.' -ForegroundColor Yellow
$confirmation = Read-Host "Type exactly: $expectedConfirmation"
if ($confirmation -cne $expectedConfirmation) {
    throw 'Safety stop: dedicated-terminal confirmation was not provided.'
}

$sameTerminalProcesses = Get-Process -Name 'terminal64' -ErrorAction SilentlyContinue | Where-Object {
    try { $_.Path -ieq $terminalPath } catch { $false }
}
if ($sameTerminalProcesses) {
    throw 'Safety stop: the selected dedicated terminal is already running. Close it normally and run this proof again.'
}
$sameMetaEditorProcesses = Get-Process -Name 'metaeditor64' -ErrorAction SilentlyContinue | Where-Object {
    try { $_.Path -ieq $metaEditorPath } catch { $false }
}
if ($sameMetaEditorProcesses) {
    throw 'Safety stop: the selected MetaEditor is already running. Close it normally so this proof can observe the compiler process and log reliably.'
}

while ($true) {
    $symbol = Read-RequiredValue '4/8 Enter the exact broker gold symbol (for example XAUUSD or XAUUSD.a)'
    if ($symbol -cmatch '^[A-Za-z0-9._-]{1,32}$') { break }
    Write-Host 'Use only letters, numbers, dot, underscore, or hyphen (maximum 32 characters).' -ForegroundColor Yellow
}

$validTimeframes = @('M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'M10', 'M12', 'M15', 'M20', 'M30', 'H1', 'H2', 'H3', 'H4', 'H6', 'H8', 'H12', 'D1', 'W1', 'MN1')
while ($true) {
    $timeframe = (Read-RequiredValue "5/8 Enter timeframe ($($validTimeframes -join ', '))").ToUpperInvariant()
    if ($timeframe -cin $validTimeframes) { break }
    Write-Host 'Unsupported timeframe.' -ForegroundColor Yellow
}

$dateFormat = 'yyyy-MM-dd'
$invariantCulture = [Globalization.CultureInfo]::InvariantCulture
while ($true) {
    $startDateText = Read-RequiredValue "6/8 Enter start date ($dateFormat)"
    $startDate = [datetime]::MinValue
    if ([datetime]::TryParseExact($startDateText, $dateFormat, $invariantCulture, [Globalization.DateTimeStyles]::None, [ref]$startDate)) { break }
    Write-Host "Invalid date. Example: 2025-01-01" -ForegroundColor Yellow
}
while ($true) {
    $endDateText = Read-RequiredValue "7/8 Enter end date ($dateFormat)"
    $endDate = [datetime]::MinValue
    if ([datetime]::TryParseExact($endDateText, $dateFormat, $invariantCulture, [Globalization.DateTimeStyles]::None, [ref]$endDate) -and $endDate -gt $startDate) { break }
    Write-Host 'The end date must be valid and later than the start date.' -ForegroundColor Yellow
}
while ($true) {
    $balanceText = Read-RequiredValue '8/8 Enter starting balance in USD (for example 10000)'
    $balance = [decimal]::Zero
    if ([decimal]::TryParse($balanceText, [Globalization.NumberStyles]::Number, $invariantCulture, [ref]$balance) -and $balance -gt 0) { break }
    Write-Host 'Enter a positive number without a currency symbol, using a period for decimals.' -ForegroundColor Yellow
}

$runStartedUtc = [datetime]::UtcNow
$runId = '{0}_{1}' -f $runStartedUtc.ToString('yyyyMMddTHHmmssfffZ'), ([guid]::NewGuid().ToString('N').Substring(0, 8))
$runsRoot = Join-Path $PSScriptRoot 'proof-runs'
$runRoot = Join-Path $runsRoot $runId
$sourceDirectory = Join-Path $runRoot 'source'
$artifactsDirectory = Join-Path $runRoot 'artifacts'
$collectedLogsDirectory = Join-Path $artifactsDirectory 'terminal-logs'
New-Item -ItemType Directory -Path $sourceDirectory, $artifactsDirectory -Force | Out-Null

$transcriptPath = Join-Path $artifactsDirectory 'proof-transcript.log'
$transcriptStarted = $false
$terminalStarted = $false
$success = $false
$failureMessage = $null

try {
    Start-Transcript -LiteralPath $transcriptPath -Force | Out-Null
    $transcriptStarted = $true
    Write-Host "`nRun folder: $runRoot" -ForegroundColor Cyan

    $sourceLeaf = [System.IO.Path]::GetFileName($mq5SourcePath)
    $runMq5Path = Join-Path $sourceDirectory $sourceLeaf
    Copy-Item -LiteralPath $mq5SourcePath -Destination $runMq5Path
    $runEx5Path = [System.IO.Path]::ChangeExtension($runMq5Path, '.ex5')
    if (Test-Path -LiteralPath $runEx5Path) {
        throw 'Internal safety check failed: a stale EX5 already exists in the unique run folder.'
    }

    $metaEditorInfo = [Diagnostics.FileVersionInfo]::GetVersionInfo($metaEditorPath)
    $terminalInfo = [Diagnostics.FileVersionInfo]::GetVersionInfo($terminalPath)
    $diagnosticsPath = Join-Path $artifactsDirectory 'diagnostics.json'
    $diagnostics = [ordered]@{
        RunId = $runId
        RunStartedUtc = $runStartedUtc.ToString('o')
        ComputerName = $env:COMPUTERNAME
        PowerShellVersion = $PSVersionTable.PSVersion.ToString()
        IsAdministrator = $false
        PortableMode = $true
        TerminalPath = $terminalPath
        TerminalFileVersion = $terminalInfo.FileVersion
        MetaEditorPath = $metaEditorPath
        MetaEditorFileVersion = $metaEditorInfo.FileVersion
        OriginalMq5Path = $mq5SourcePath
        CopiedMq5Path = $runMq5Path
        Symbol = $symbol
        Timeframe = $timeframe
        StartDate = $startDateText
        EndDate = $endDateText
        StartingBalanceUSD = $balance.ToString($invariantCulture)
        TesterModel = '4 - Every tick based on real ticks'
        Optimization = $false
        VisualMode = $false
    }
    $diagnostics | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $diagnosticsPath -Encoding utf8NoBOM

    Write-Host '`nCompiling the copied MQ5 with MetaEditor...' -ForegroundColor Cyan
    $compilerStdout = Join-Path $artifactsDirectory 'metaeditor.stdout.log'
    $compilerStderr = Join-Path $artifactsDirectory 'metaeditor.stderr.log'
    $compileStartedUtc = [datetime]::UtcNow
    $compilerCapture = Start-SafeProcess -FilePath $metaEditorPath -Arguments @("/compile:$runMq5Path", '/log') -WorkingDirectory $terminalRoot -StandardOutputPath $compilerStdout -StandardErrorPath $compilerStderr
    Complete-SafeProcessCapture -Capture $compilerCapture

    $generatedCompilerLog = [System.IO.Path]::ChangeExtension($runMq5Path, '.log')
    $preservedCompilerLog = Join-Path $artifactsDirectory 'compile.log'
    if (-not (Test-Path -LiteralPath $generatedCompilerLog -PathType Leaf)) {
        throw "MetaEditor did not create the required compilation log: $generatedCompilerLog"
    }
    Copy-Item -LiteralPath $generatedCompilerLog -Destination $preservedCompilerLog -Force
    $compileLogText = Get-Content -LiteralPath $preservedCompilerLog -Raw
    $errorMatch = [regex]::Match($compileLogText, '(?im)(\d+)\s+errors?\b')
    if (-not $errorMatch.Success) {
        throw 'Could not find the compiler error count in compile.log. The proof will not assume compilation succeeded.'
    }
    if ([int]$errorMatch.Groups[1].Value -ne 0) {
        throw "Compilation failed with $($errorMatch.Groups[1].Value) error(s). No tester was launched. Read artifacts\compile.log."
    }
    if (-not (Test-Path -LiteralPath $runEx5Path -PathType Leaf)) {
        throw 'Compilation reported zero errors but did not produce the expected EX5. No tester was launched.'
    }
    $ex5Info = Get-Item -LiteralPath $runEx5Path
    if ($ex5Info.Length -le 0 -or $ex5Info.LastWriteTimeUtc -lt $compileStartedUtc.AddSeconds(-2)) {
        throw 'The generated EX5 is empty or was not freshly produced by this compilation. No tester was launched.'
    }

    $hashManifestPath = Join-Path $artifactsDirectory 'sha256.json'
    $hashManifest = Write-HashManifest -Mq5Path $runMq5Path -Ex5Path $runEx5Path -ManifestPath $hashManifestPath
    Write-Host "MQ5 SHA-256: $($hashManifest.MQ5.SHA256)"
    Write-Host "EX5 SHA-256: $($hashManifest.EX5.SHA256)"

    $stagedExpertDirectory = Join-Path $terminalRoot "MQL5\Experts\EVEProof\$runId"
    New-Item -ItemType Directory -Path $stagedExpertDirectory -Force | Out-Null
    $stagedExpertPath = Join-Path $stagedExpertDirectory $ex5Info.Name
    Copy-Item -LiteralPath $runEx5Path -Destination $stagedExpertPath
    if ((Get-FileHash -LiteralPath $stagedExpertPath -Algorithm SHA256).Hash -cne $hashManifest.EX5.SHA256) {
        throw 'The staged tester EX5 hash differs from the freshly compiled EX5. No tester was launched.'
    }

    $reportPath = Join-Path $artifactsDirectory 'strategy-tester-report.htm'
    $testerConfigPath = Join-Path $artifactsDirectory 'tester.ini'
    $expertConfigPath = "EVEProof\$runId\$($ex5Info.Name)"
    $iniLines = @(
        '[Tester]'
        "Expert=$expertConfigPath"
        "Symbol=$symbol"
        "Period=$timeframe"
        'Model=4'
        'ExecutionMode=-1'
        'Optimization=0'
        "FromDate=$($startDate.ToString('yyyy.MM.dd', $invariantCulture))"
        "ToDate=$($endDate.ToString('yyyy.MM.dd', $invariantCulture))"
        'ForwardMode=0'
        "Deposit=$($balance.ToString($invariantCulture))"
        'Currency=USD'
        "Report=$reportPath"
        'ReplaceReport=1'
        'ShutdownTerminal=1'
        'Visual=0'
    )
    [System.IO.File]::WriteAllLines($testerConfigPath, $iniLines, [Text.UTF8Encoding]::new($false))

    Write-Host '`nLaunching the official MT5 Strategy Tester in non-visual mode...' -ForegroundColor Cyan
    Write-Host 'The first real-tick test may take time while MT5 downloads broker history.'
    $terminalStdout = Join-Path $artifactsDirectory 'terminal.stdout.log'
    $terminalStderr = Join-Path $artifactsDirectory 'terminal.stderr.log'
    $terminalCapture = Start-SafeProcess -FilePath $terminalPath -Arguments @('/portable', "/config:$testerConfigPath") -WorkingDirectory $terminalRoot -StandardOutputPath $terminalStdout -StandardErrorPath $terminalStderr
    $terminalStarted = $true
    $timeout = [timespan]::FromHours(2)
    if (-not $terminalCapture.Process.WaitForExit([int]$timeout.TotalMilliseconds)) {
        try { $terminalCapture.Process.Kill($true) } catch { }
        Complete-SafeProcessCapture -Capture $terminalCapture
        throw 'The Strategy Tester did not finish within two hours and was stopped. Review the collected logs.'
    }
    Complete-SafeProcessCapture -Capture $terminalCapture

    Copy-RecentTerminalLogs -TerminalRoot $terminalRoot -RunStartedUtc $runStartedUtc -Destination $collectedLogsDirectory
    if (-not (Test-Path -LiteralPath $reportPath -PathType Leaf)) {
        throw "MT5 exited but did not create the requested HTML report: $reportPath"
    }
    if ((Get-Item -LiteralPath $reportPath).Length -le 0) {
        throw 'MT5 created an empty HTML report. Review the tester and terminal logs.'
    }

    $completion = [ordered]@{
        Status = 'Succeeded'
        CompletedUtc = [datetime]::UtcNow.ToString('o')
        Report = $reportPath
        ReportSHA256 = (Get-FileHash -LiteralPath $reportPath -Algorithm SHA256).Hash
        MQ5SHA256 = $hashManifest.MQ5.SHA256
        EX5SHA256 = $hashManifest.EX5.SHA256
    }
    $completion | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $artifactsDirectory 'result.json') -Encoding utf8NoBOM
    $success = $true

    Write-Host ''
    Write-Host 'PROOF SUCCEEDED' -ForegroundColor Green
    Write-Host 'MetaEditor compiled a fresh EX5 and MT5 created the requested Strategy Tester HTML report.'
    Write-Host "Open the report: $reportPath" -ForegroundColor Green
    Write-Host "All proof artifacts: $runRoot"
}
catch {
    $failureMessage = $_.Exception.Message
    if ($terminalStarted) {
        try { Copy-RecentTerminalLogs -TerminalRoot $terminalRoot -RunStartedUtc $runStartedUtc -Destination $collectedLogsDirectory } catch { }
    }
    $failure = [ordered]@{
        Status = 'Failed'
        FailedUtc = [datetime]::UtcNow.ToString('o')
        Message = $failureMessage
    }
    $failure | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $artifactsDirectory 'result.json') -Encoding utf8NoBOM
    Write-Host ''
    Write-Host 'PROOF FAILED' -ForegroundColor Red
    Write-Host $failureMessage -ForegroundColor Red
    Write-Host "Preserved diagnostics: $runRoot" -ForegroundColor Yellow
}
finally {
    if ($transcriptStarted) { Stop-Transcript | Out-Null }
}

Write-Host ''
Read-Host 'Press Enter to close'
if (-not $success) { exit 1 }
