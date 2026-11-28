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
            Invoke-Flutter @('run', '-d', 'windows') | Out-Null
        }
    }
} finally {
    $log.Close()
    [Console]::OutputEncoding = $previousEncoding
}

Write-Host ''
Write-Host "Log written to $logPath"
