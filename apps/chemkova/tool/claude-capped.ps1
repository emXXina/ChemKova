# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Starts Claude Code with a hard limit on memory: 4 GB for each process it
starts, and 9 GB for all of them together, counted across every Claude Code
started this way, in the main clone and in the worktrees alike. Whatever
Claude Code runs, a test, the app or a build, then fails at the limit
instead of freezing the PC.

A function in the PowerShell profile makes "claude" start it this way:

  function claude { powershell -NoProfile -File C:\Users\Pauline\Desktop\ChemKova\apps\chemkova\tool\claude-capped.ps1 @args }

Typing claude.exe instead starts it without the limit.
#>

. (Join-Path $PSScriptRoot 'memory-job.ps1')
[void][MemoryJob]::Enter('ChemKovaClaudeCode', 4GB, 9GB, $false)
Write-Host 'Memory cap on: 4 GB for each process, 9 GB for all together.'
& (Join-Path $env:USERPROFILE '.local\bin\claude.exe') @args
exit $LASTEXITCODE
