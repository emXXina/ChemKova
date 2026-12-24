# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Says whether what runs here is under a memory cap, and which. In Claude Code,
type this in the prompt to see whether the session was started with the cap:

  ! powershell -NoProfile -File C:/Users/Pauline/Desktop/ChemKova/apps/chemkova/tool/memory-cap-status.ps1
#>

. (Join-Path $PSScriptRoot 'memory-job.ps1')
$perProcess, $total = [MemoryJob]::CurrentLimits()
if ($perProcess -eq 0 -and $total -eq 0) {
    Write-Host 'No memory cap here.'
} else {
    $parts = @()
    if ($perProcess -gt 0) { $parts += "$($perProcess / 1GB) GB for each process" }
    if ($total -gt 0) { $parts += "$($total / 1GB) GB for all together" }
    Write-Host "Memory cap on: $($parts -join ', ')."
}
