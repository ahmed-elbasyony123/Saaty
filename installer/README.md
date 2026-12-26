# Saaty Windows installer

`saaty.iss` builds `Saaty-Windows-Setup.exe`: a per-user Inno Setup installer
that needs no administrator rights and installs into
`%LOCALAPPDATA%\Programs\Saaty`.

The release workflow builds it; this file is how you do it by hand.

## Requirements

- Inno Setup **6.1 or newer**. `AppUserModelToastActivatorCLSID` on an
  `[Icons]` entry was added in 6.1, and the script needs it to stamp the
  Start Menu shortcut so toast clicks reach the app.
- A finished `flutter build windows --release` in `build/windows/x64/runner/Release`.

## Build it

```powershell
# 1. Package the Flutter output: MSVC runtime, identity, portable zip.
./scripts/package_windows.ps1 -OutputDir dist

# 2. Compile the installer with the values the script printed.
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" `
  /DAppVersion=1.5.2 `
  /DSourceDir="<repo>\build\windows\x64\runner\Release" `
  /DOutputDir="<repo>\dist" `
  /DAppUserModelId=com.saaty.app.desktop `
  /DToastActivatorClsid=c1f0a5c8-4d2e-4f7a-9b3d-6e8a1c2b5d40 `
  installer\saaty.iss
```

The two identity values are not invented here: `package_windows.ps1` reads them
out of `lib/platform/desktop/flutter_windows_toast_presenter.dart`, which is the
same file the app registers its toasts from. If that constant moves or is
renamed, packaging fails instead of shipping a shortcut that disagrees with the
app.

## What the installer does

- Installs the whole Flutter `Release` folder to `{localappdata}\Programs\Saaty`,
  including `sqlite3.dll`, the app-local MSVC runtime and
  `data\flutter_assets` (Cairo fonts and the reminder sounds).
- Registers `saaty://` under `HKCU\Software\Classes\saaty` with
  `uninsdeletekey`, so OAuth callbacks and room links work before the app has
  ever run. The runner also registers this at startup.
- Creates a Start Menu shortcut stamped with `com.saaty.app.desktop` and the
  Toast Activator CLSID, plus an optional Desktop shortcut (unchecked).
- Offers launch-at-startup (unchecked, passes `--minimized`) and launches the
  app after install (checked).
- Stops a running Saaty before upgrading. `CloseApplications=yes` alone is not
  enough: the app hides to the tray on `WM_CLOSE`, so `PrepareToInstall` ends
  the process explicitly (it checks the runner's single-instance mutex first)
  and waits for it to exit.
- Upgrades never touch `%APPDATA%\Saaty\Saaty\`, which holds the SQLite
  database, the Clerk session, settings, and secure-storage files. On
  uninstall, the uninstaller deletes `%APPDATA%\Saaty\` and
  `%LOCALAPPDATA%\Saaty\` unless the user opts into the unchecked-by-default
  "Keep my Saaty data" checkbox.

## What is not verified

Everything below needs a real Windows machine and has not been run:

- that the SmartScreen prompt appears as expected on an unsigned build;
- that the shortcut's AUMID and CLSID really make a toast click reach the app;
- that an upgrade over a tray-hidden instance completes without a stuck dialog;
- that the protocol registration survives an upgrade and disappears on
  uninstall;
- that the portable zip launches on a machine without the VC++ redistributable.

The script is ASCII-only on purpose. If you add Arabic text, save it as UTF-8
with a BOM first or ISCC will mangle it. Inno Setup ships no official Arabic
translation, so the wizard is English.
