<#
.SYNOPSIS
  Packages the Windows build produced by `flutter build windows --release`.

.DESCRIPTION
  Runs on the windows-latest runner and on a developer machine. It:
    * reads the locked app identity from the Dart constants, so the installer
      and the app's toast registration cannot drift apart,
    * copies the app-local MSVC C++ runtime next to saaty.exe,
    * verifies the exe identity, sqlite3.dll and the bundled assets,
    * writes Saaty-Windows-Portable.zip.

  Values the release workflow consumes are written to $env:GITHUB_OUTPUT when
  it is set.

.PARAMETER ReleaseDir
  The Flutter Release folder. Discovered under build/windows when omitted.

.PARAMETER OutputDir
  Where the portable archive is written. Relative paths are from the repo root.

.PARAMETER IdentitySource
  The Dart file that holds the locked AppUserModelID and Toast Activator CLSID.
#>
[CmdletBinding()]
param(
  [string]$ReleaseDir,
  [string]$OutputDir = 'dist',
  [string]$IdentitySource = 'lib/platform/desktop/flutter_windows_toast_presenter.dart'
)

$ErrorActionPreference = 'Stop'

if (-not $IdentitySource) {
  $IdentitySource = 'lib/platform/desktop/flutter_windows_toast_presenter.dart'
}

function Set-StepOutput {
  param([string]$Name, [string]$Value)
  Write-Host ("{0}={1}" -f $Name, $Value)
  if ($env:GITHUB_OUTPUT) {
    "$Name=$Value" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8
  }
}

function Read-DartStringConstant {
  param([string]$Source, [string]$Name, [string]$Path)
  # Matches `const String <Name> = '<value>';`, including a declaration that
  # wraps onto a second line.
  $pattern = "(?m)^const\s+String\s+$([regex]::Escape($Name))\s*=\s*'([^']*)'\s*;"
  $match = [regex]::Match($Source, $pattern)
  if (-not $match.Success) {
    throw "Could not read $Name from $Path; the installer identity would drift from the app."
  }
  return $match.Groups[1].Value
}

# --- release folder -------------------------------------------------------
if (-not $ReleaseDir) {
  $candidates = @(
    'build/windows/x64/runner/Release',
    'build/windows/runner/Release'
  ) | Where-Object { Test-Path (Join-Path $_ 'saaty.exe') }
  if (-not $candidates) {
    throw 'No Flutter Windows Release folder with saaty.exe found under build/windows.'
  }
  $ReleaseDir = @($candidates)[0]
}
if (-not (Test-Path $ReleaseDir)) { throw "Release folder not found: $ReleaseDir" }
$ReleaseDir = (Resolve-Path $ReleaseDir).Path
Write-Host "Release folder: $ReleaseDir"

# --- locked identity ------------------------------------------------------
if (-not (Test-Path $IdentitySource)) { throw "Identity source not found: $IdentitySource" }
$identityText = Get-Content -Path $IdentitySource -Raw
$appUserModelId = Read-DartStringConstant -Source $identityText -Name 'kSaatyWindowsAppUserModelId' -Path $IdentitySource
$toastClsid = Read-DartStringConstant -Source $identityText -Name 'kSaatyWindowsToastActivatorClsid' -Path $IdentitySource
if ($appUserModelId -notmatch '^[A-Za-z0-9.\-]+$') {
  throw "Unexpected AppUserModelID in $IdentitySource : '$appUserModelId'"
}
[void][guid]::Parse($toastClsid)
Set-StepOutput 'app_user_model_id' $appUserModelId
Set-StepOutput 'toast_activator_clsid' $toastClsid

# --- app-local MSVC runtime ----------------------------------------------
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { throw 'vswhere.exe not found; cannot locate the MSVC runtime.' }
$vsInstall = & $vswhere -latest -products * -property installationPath
if (-not $vsInstall) { throw 'No Visual Studio installation found by vswhere.' }

$redistRoot = Join-Path $vsInstall 'VC\Redist\MSVC'
if (-not (Test-Path $redistRoot)) { throw "MSVC redistributable folder not found: $redistRoot" }
$crtDir = Get-ChildItem -Path $redistRoot -Directory |
  Sort-Object Name -Descending |
  ForEach-Object {
    Get-ChildItem -Path (Join-Path $_.FullName 'x64') -Directory -Filter 'Microsoft.VC14*.CRT' -ErrorAction SilentlyContinue
  } |
  Select-Object -First 1
if (-not $crtDir) { throw "No x64 Microsoft.VC14x.CRT folder under $redistRoot" }

$copied = @()
foreach ($pattern in @('vcruntime140*.dll', 'msvcp140*.dll')) {
  foreach ($file in Get-ChildItem -Path $crtDir.FullName -Filter $pattern -File) {
    Copy-Item -Path $file.FullName -Destination $ReleaseDir -Force
    $copied += $file.Name
  }
}
if (-not $copied) { throw "No MSVC runtime DLLs matched vcruntime140*.dll or msvcp140*.dll in $($crtDir.FullName)" }
Write-Host ("App-local MSVC runtime: {0}" -f ($copied -join ', '))

# --- verification ---------------------------------------------------------
$exe = Join-Path $ReleaseDir 'saaty.exe'
if (-not (Test-Path $exe)) { throw "saaty.exe is missing from $ReleaseDir" }
$versionInfo = (Get-Item $exe).VersionInfo
if ($versionInfo.CompanyName -ne 'Saaty') {
  throw "CompanyName is '$($versionInfo.CompanyName)', expected 'Saaty'"
}
if ($versionInfo.ProductName -ne 'Saaty') {
  throw "ProductName is '$($versionInfo.ProductName)', expected 'Saaty'"
}

foreach ($name in @('sqlite3.dll', 'vcruntime140.dll', 'msvcp140.dll')) {
  if (-not (Test-Path (Join-Path $ReleaseDir $name))) {
    throw "$name is missing from the release folder"
  }
}
$assetsDir = Join-Path $ReleaseDir 'data\flutter_assets'
if (-not (Test-Path $assetsDir)) { throw 'data\flutter_assets is missing from the release folder' }
foreach ($asset in @('assets\sounds', 'assets\fonts\OFL.txt')) {
  if (-not (Test-Path (Join-Path $assetsDir $asset))) {
    throw "The bundled asset $asset is missing from data\flutter_assets"
  }
}

# --- portable archive -----------------------------------------------------
$distDir = Join-Path (Get-Location).Path $OutputDir
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
$zipPath = Join-Path $distDir 'Saaty-Windows-Portable.zip'
if (Test-Path $zipPath) { Remove-Item -Path $zipPath -Force }
try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop } catch { }
[System.IO.Compression.ZipFile]::CreateFromDirectory(
  $ReleaseDir,
  $zipPath,
  [System.IO.Compression.CompressionLevel]::Optimal,
  $false)
if (-not (Test-Path $zipPath)) { throw 'The portable archive was not created' }
Write-Host ("Portable archive: {0} ({1:N1} MB)" -f $zipPath, ((Get-Item $zipPath).Length / 1MB))

Set-StepOutput 'release_dir' $ReleaseDir
Set-StepOutput 'portable_zip' $zipPath
