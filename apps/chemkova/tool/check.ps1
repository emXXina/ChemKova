# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Runs flutter analyze, flutter test, the frame benchmark and flutter run for
the ChemKova app. Everything is shown here and also written to
build\check.log, where Claude Code can read it from WSL.

  .\tool\check.ps1               analyze, test, benchmark, then start the app
  .\tool\check.ps1 -NoRun        analyze, test and benchmark only
  .\tool\check.ps1 -NoBenchmark  without the benchmark, which takes a minute

The benchmark (benchmark\frames.dart) times what the editor does per frame
and fails when a frame is over its budget or much slower than in the run
before, which benchmark\history.csv keeps.

The tests run through capped.ps1, where no process can take more than 3 GB
of memory, as a test caught in an endless loop took all the PC had and
crashed Windows. A watchdog beside them and the benchmark stops any of
their processes over 3 GB as well.
#>
param([switch]$NoRun, [switch]$NoBenchmark)

$app = Split-Path -Parent $PSScriptRoot
Set-Location $app
$logPath = Join-Path $app 'build\check.log'
New-Item -ItemType Directory -Force -Path (Split-Path $logPath) | Out-Null

# UTF-8 without a byte order mark, which the file cmdlets of Windows
# PowerShell 5.1 can't write. AutoFlush keeps the log readable while the app
# is still running.
$encoding = New-Object System.Text.UTF8Encoding($false)
$log = New-Object System.IO.StreamWriter($logPath, $false, $encoding)
$log.AutoFlush = $true

# Flutter writes UTF-8, but PowerShell decodes program output with the
# console's code page (850 on German Windows), which garbles characters
# like the degree sign. Restored at the end.
$previousEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = $encoding

function Write-Both([string]$line) {
    Write-Host $line
    $log.WriteLine($line)
}

function Invoke-Flutter([string[]]$arguments, [switch]$Capped) {
    Write-Both ''
    Write-Both "=== flutter $($arguments -join ' ') ==="
    # 2>&1 puts error output into the log as well.
    if ($Capped) {
        & powershell -NoProfile -File (Join-Path $PSScriptRoot 'capped.ps1') flutter @arguments 2>&1 |
            ForEach-Object { Write-Both "$_" }
    } else {
        & flutter @arguments 2>&1 | ForEach-Object { Write-Both "$_" }
    }
    $code = $LASTEXITCODE
    Write-Both "=== exit code $code ==="
    return $code
}

# Worktrees made by Claude Code in WSL point to their git folder through a
# /mnt/c/... path in their .git file, which Windows git can't follow, so
# it's translated here. Passed to git alone, as Flutter runs git too.
function Get-GitArguments {
    $repo = Split-Path -Parent (Split-Path -Parent $app)
    $dotGit = Join-Path $repo '.git'
    if (-not (Test-Path $dotGit -PathType Leaf)) { return @() }
    $gitDir = ((Get-Content $dotGit -Raw) -replace '^gitdir:\s*', '').Trim()
    if ($gitDir -notmatch '^/mnt/([a-zA-Z])/(.*)$') { return @() }
    $windowsDir = $Matches[1].ToUpper() + ':\' + ($Matches[2] -replace '/', '\')
    return @('--git-dir', $windowsDir, '--work-tree', $repo)
}

# Compiled, so it runs at the speed of a release build.
function Invoke-Benchmark {
    Write-Both ''
    Write-Both '=== frame benchmark ==='
    & dart compile exe benchmark\frames.dart -o build\frames.exe 2>&1 |
        ForEach-Object { Write-Both "$_" }
    if ($LASTEXITCODE -ne 0) {
        Write-Both "=== exit code $LASTEXITCODE ==="
        return $LASTEXITCODE
    }
    & build\frames.exe --history=benchmark\history.csv 2>&1 |
        ForEach-Object { Write-Both "$_" }
    $code = $LASTEXITCODE
    Write-Both "=== exit code $code ==="
    return $code
}

# Looks every 5 seconds, which is often enough: a runaway test takes minutes
# to fill the memory. PrivatePageCount is what the process has asked for,
# whether or not it's in RAM just now.
function Start-MemoryWatchdog {
    Start-Job -ScriptBlock {
        $filter = "Name='flutter_tester.exe' OR Name='dart.exe' OR " +
            "Name='dartvm.exe' OR Name='dartaotruntime.exe' OR Name='frames.exe'"
        while ($true) {
            Get-CimInstance Win32_Process -Filter $filter |
                Where-Object { $_.PrivatePageCount -gt 3GB } |
                ForEach-Object {
                    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
                    $megabytes = [int]($_.PrivatePageCount / 1MB)
                    "Watchdog: stopped $($_.Name) ($($_.ProcessId)) at $megabytes MB of memory."
                }
            Start-Sleep -Seconds 5
        }
    }
}

# Says what the watchdog stopped, and whether it stopped anything.
function Stop-MemoryWatchdog($watchdog) {
    $stopped = @(Receive-Job $watchdog)
    Stop-Job $watchdog
    Remove-Job $watchdog -Force
    $stopped | ForEach-Object { Write-Both "$_" }
    return $stopped.Count -gt 0
}

function Get-Result([int]$code) {
    if ($code -eq 0) { 'passed' } else { 'FAILED' }
}

try {
    Write-Both "ChemKova check, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    $analyze = Invoke-Flutter @('analyze')
    $watchdog = Start-MemoryWatchdog
    try {
        $test = Invoke-Flutter @('test') -Capped
        $summary = "analyze $(Get-Result $analyze), test $(Get-Result $test)"
        # Only on code that works, as times of failing code say nothing.
        if (-not $NoBenchmark -and $analyze -eq 0 -and $test -eq 0) {
            $benchmark = Invoke-Benchmark
            $summary += ", benchmark $(Get-Result $benchmark)"
        }
    } finally {
        Write-Both ''
        if (Stop-MemoryWatchdog $watchdog) {
            $summary += ', and the watchdog stopped a process that took too much memory'
        }
    }
    Write-Both ''
    Write-Both "Summary: $summary"

    if (-not $NoRun) {
        if ($analyze -ne 0 -or $test -ne 0) {
            Write-Both 'Not starting the app, because analyze or test failed.'
        } else {
            Write-Both 'Starting the app. Press q in this window to quit it.'
            # Shown in the app, as the build between releases it is.
            $git = Get-GitArguments
            $commit = git @git rev-parse --short HEAD 2>$null
            $defines = @()
            if ($LASTEXITCODE -eq 0 -and $commit) {
                $changes = git @git status --porcelain --untracked-files=no 2>$null
                $changed = if ($changes) { 'true' } else { 'false' }
                $defines = @("--dart-define=CHEMKOVA_COMMIT=$commit", "--dart-define=CHEMKOVA_CHANGED=$changed")
            } else {
                Write-Both "git couldn't read the commit here, so the app shows none."
            }
            Invoke-Flutter (@('run', '-d', 'windows') + $defines) | Out-Null
        }
    }
} finally {
    $log.Close()
    [Console]::OutputEncoding = $previousEncoding
}

Write-Host ''
Write-Host "Log written to $logPath"
