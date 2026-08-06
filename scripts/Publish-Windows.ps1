#requires -Version 7.4
[CmdletBinding()]
param([ValidateSet('win-x64', 'win-arm64')][string]$Runtime = 'win-x64')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$output = Join-Path $root "artifacts\EVE-Bot-Tester-$Runtime"
dotnet test (Join-Path $root 'EVE.BotTester.sln') --configuration Release
dotnet publish (Join-Path $root 'src\EVE.BotTester.Desktop\EVE.BotTester.Desktop.csproj') --configuration Release --runtime $Runtime --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true --output $output
Write-Host "Published EVE Bot Tester to $output" -ForegroundColor Green
