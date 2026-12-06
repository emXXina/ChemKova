# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Builds the Windows release and writes dist\chemkova-<version>-windows-x64.zip
at the repository root, holding one folder of the same name with
chemkova.exe and everything it needs, the Visual C++ runtime included.
Output also goes to build\windows-release.log.

  .\tool\build-windows-release.ps1

It refuses uncommitted changes, so the zip is exactly the tagged commit.
#>

$ErrorActionPreference = 'Stop'
$app = Split-Path -Parent $PSScriptRoot
$repo = Split-Path -Parent (Split-Path -Parent $app)
Set-Location $app

$changes = git -C $repo status --porcelain
if ($changes) {
    Write-Host 'Commit or stash these changes first, so the zip is the tagged commit:'
    Write-Host ($changes -join "`n")
    exit 1
}

$version = (Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
$name = "chemkova-$version-windows-x64"
$dist = Join-Path $repo 'dist'
$staging = Join-Path $dist $name
$zip = Join-Path $dist "$name.zip"
$logPath = Join-Path $app 'build\windows-release.log'
New-Item -ItemType Directory -Force -Path (Split-Path $logPath), $dist | Out-Null

& flutter build windows --release 2>&1 | Tee-Object -FilePath $logPath
if ($LASTEXITCODE -ne 0) {
    Write-Host "flutter build failed; see $logPath"
    exit 1
}

$release = Join-Path $app 'build\windows\x64\runner\Release'
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    if (-not (Test-Path (Join-Path $release $dll))) {
        Write-Host "$dll is missing from $release, so ChemKova wouldn't start on PCs without the Visual C++ Redistributable."
        exit 1
    }
}

if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }
if (Test-Path $zip) { Remove-Item -Force $zip }
Copy-Item -Recurse $release $staging
Compress-Archive -Path $staging -DestinationPath $zip
Remove-Item -Recurse -Force $staging

Write-Host "Wrote $zip"
