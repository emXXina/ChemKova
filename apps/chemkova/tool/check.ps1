# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Runs flutter analyze, flutter test and flutter run for the ChemKova app.
Everything is shown here and also written to build\check.log, where Claude
Code can read it from WSL.

  .\tool\check.ps1          analyze, test, then start the app
  .\tool\check.ps1 -NoRun   analyze and test only
#>
param([switch]$NoRun)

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

function Invoke-Flutter([string[]]$arguments) {
    Write-Both ''
    Write-Both "=== flutter $($arguments -join ' ') ==="
    # 2>&1 puts error output into the log as well.
    & flutter @arguments 2>&1 | ForEach-Object { Write-Both "$_" }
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

function Get-Result([int]$code) {
    if ($code -eq 0) { 'passed' } else { 'FAILED' }
}

try {
    Write-Both "ChemKova check, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    $analyze = Invoke-Flutter @('analyze')
    $test = Invoke-Flutter @('test')
    Write-Both ''
    Write-Both "Summary: analyze $(Get-Result $analyze), test $(Get-Result $test)"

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
