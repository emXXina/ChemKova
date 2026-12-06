# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Prepares a release: sets the version, writes the notice that tells older
copies about it, then commits and tags, asking first. The work is done by
tool\release.dart; docs\releasing.md has the steps after it.

  .\tool\release.ps1          suggests the version to release
  .\tool\release.ps1 0.1.1    releases that version
#>
param([string]$Version)

$app = Split-Path -Parent $PSScriptRoot
Set-Location $app

# UTF-8 both ways while it runs, so umlauts typed into the notice reach Dart
# as typed rather than in the console's code page (850 on German Windows).
$encoding = New-Object System.Text.UTF8Encoding($false)
$previousInput = [Console]::InputEncoding
$previousOutput = [Console]::OutputEncoding
[Console]::InputEncoding = $encoding
[Console]::OutputEncoding = $encoding

try {
    if ($Version) {
        & dart run tool/release.dart $Version
    } else {
        & dart run tool/release.dart
    }
    $code = $LASTEXITCODE
} finally {
    [Console]::InputEncoding = $previousInput
    [Console]::OutputEncoding = $previousOutput
}
exit $code
