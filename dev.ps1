<#
.SYNOPSIS
    Day-to-day development commands for The Lord Nelson guild addon.

.DESCRIPTION
    With no switches, opens the browser demo (demo\index.html): a copy of the in-game window with
    made-up guild data and a control panel to simulate guild activity. Use it to check layout and
    behaviour before trying a change in game.

.PARAMETER Test
    Run the test suite (npm test): syntax-check every Lua file, check the TOC and version, and run
    the logic tests in a Lua VM. Installs the test dependencies first if they're missing.

.PARAMETER Build
    Package the addon into dist\TheLordNelson-<version>.zip (build.ps1).

.PARAMETER Install
    Copy the TheLordNelson folder into a WoW AddOns folder, replacing what's there. Give the folder
    with -AddOnsPath, or set the TLN_ADDONS environment variable once.

.PARAMETER AddOnsPath
    The game's Interface\AddOns folder, for -Install.

.PARAMETER Tab
    With no other switch: open the demo on this tab (home, events, groups, roster, professions,
    loot, recruitment, blacklist or settings).

.EXAMPLE
    .\dev.ps1
    Opens the demo.

.EXAMPLE
    .\dev.ps1 -Test
    What to run before a commit.

.EXAMPLE
    .\dev.ps1 -Install -AddOnsPath 'D:\Games\WoW Forever\_retail_\Interface\AddOns'
    Copies the addon into the game, ready for /reload.
#>
param(
    [switch]$Test,
    [switch]$Build,
    [switch]$Install,
    [string]$AddOnsPath = $env:TLN_ADDONS,
    [string]$Tab = ''
)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

if ($Test) {
    if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { throw 'Node.js (npm) is needed for the tests. Install the LTS version from nodejs.org.' }
    if (-not (Test-Path (Join-Path $PSScriptRoot 'node_modules'))) {
        Write-Host 'Installing test dependencies...' -ForegroundColor Cyan
        & npm ci --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
    & npm test
    exit $LASTEXITCODE
}

if ($Build) {
    & (Join-Path $PSScriptRoot 'build.ps1')
    exit $LASTEXITCODE
}

if ($Install) {
    if (-not $AddOnsPath) { throw 'Give the AddOns folder with -AddOnsPath, or set $env:TLN_ADDONS.' }
    if (-not (Test-Path $AddOnsPath)) { throw "AddOns folder not found: $AddOnsPath" }
    $target = Join-Path $AddOnsPath 'TheLordNelson'
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Copy-Item (Join-Path $PSScriptRoot 'TheLordNelson') $target -Recurse
    Write-Host "Copied to $target. Type /reload in game to load it." -ForegroundColor Green
    exit 0
}

$demo = Join-Path $PSScriptRoot 'demo\index.html'
$url = ([Uri]$demo).AbsoluteUri
if ($Tab) { $url += "#$Tab" }
Write-Host "Opening the demo: $url" -ForegroundColor Cyan
Start-Process $url
