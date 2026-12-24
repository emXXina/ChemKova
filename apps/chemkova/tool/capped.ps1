# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Runs a command with a hard limit of 3 GB of memory for each process it
starts, and says so when one reached it. Every flutter test and dart test in
this clone runs through it, single test files and throwaway probes above all:

  powershell -NoProfile -File tool\capped.ps1 flutter test test\editor\editor_test.dart

A test caught in an endless loop then fails at 3 GB instead of freezing the
PC. Whatever the command leaves running is stopped when it ends.
#>

if ($args.Count -eq 0) {
    Write-Host 'Usage: capped.ps1 <command> [arguments]'
    exit 2
}
. (Join-Path $PSScriptRoot 'memory-job.ps1')
$limit = 3GB
$job = [MemoryJob]::Enter($null, $limit, 0, $true)

$command = $args[0]
$rest = @($args | Select-Object -Skip 1)
& $command @rest
$code = $LASTEXITCODE

$peak = [MemoryJob]::PeakProcessMemory($job)
if ($peak -ge 0.9 * $limit) {
    Write-Host ''
    Write-Host "Memory cap: a process reached the limit of $($limit / 1GB) GB and couldn't take more. Find out why before running this again."
    if ($code -eq 0) { $code = 1 }
}
exit $code
