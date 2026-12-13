# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Builds the Windows release and writes dist\chemkova-<version>-windows-x64.zip
at the repository root, holding chemkova.exe and everything it needs at its root, the Visual C++ runtime included,
with ChemKova's LICENSE, the third-party notices Flutter collects, Material
Icons' license, and the Visual C++ runtime's terms from windows\visual-cpp-runtime-license.txt.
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

$vcLicense = Join-Path $app 'windows\visual-cpp-runtime-license.txt'
if (-not (Test-Path $vcLicense)) {
    Write-Host "$vcLicense is missing: it holds the terms the Visual C++ runtime DLLs are shipped under."
    exit 1
}

$version = (Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
$name = "chemkova-$version-windows-x64"
$dist = Join-Path $repo 'dist'
$staging = Join-Path $dist $name
$zip = Join-Path $dist "$name.zip"
$logPath = Join-Path $app 'build\windows-release.log'
New-Item -ItemType Directory -Force -Path (Split-Path $logPath), $dist | Out-Null

# Only the commit tagged with the version is the official release; any
# other build says in the app that it's one between releases.
$commit = git -C $repo rev-parse --short HEAD
$tags = @(git -C $repo tag --points-at HEAD)
$official = if ($tags -contains "v$version") { 'true' } else { 'false' }
if ($official -eq 'false') {
    Write-Host "HEAD isn't tagged v$version, so this build says it's not an official release."
}

& flutter build windows --release "--dart-define=CHEMKOVA_OFFICIAL=$official" "--dart-define=CHEMKOVA_COMMIT=$commit" 2>&1 | Tee-Object -FilePath $logPath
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
Copy-Item (Join-Path $repo 'LICENSE') $staging
Copy-Item $vcLicense $staging
Copy-Item (Join-Path $app 'assets\licenses\material-icons-license.txt') $staging

# Flutter keeps the notices gzipped in NOTICES.Z, where only the app reads them.
$noticesIn = [IO.File]::OpenRead((Join-Path $release 'data\flutter_assets\NOTICES.Z'))
$noticesOut = [IO.File]::Create((Join-Path $staging 'THIRD-PARTY-NOTICES.txt'))
try {
    $gzip = New-Object IO.Compression.GZipStream($noticesIn, [IO.Compression.CompressionMode]::Decompress)
    $gzip.CopyTo($noticesOut)
} finally {
    $noticesOut.Dispose()
    $noticesIn.Dispose()
}

# The files go at the zip's root, as Explorer's Extract All makes a folder
# named after the zip itself; a folder inside would be a second one.
Compress-Archive -Path (Join-Path $staging '*') -DestinationPath $zip
Remove-Item -Recurse -Force $staging

Write-Host "Wrote $zip"
