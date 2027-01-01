; Saaty Desktop - per-user Inno Setup installer (#38).
;
; The app identity is not repeated here. The release workflow reads
; kSaatyWindowsAppUserModelId and kSaatyWindowsToastActivatorClsid from
; lib/platform/desktop/flutter_windows_toast_presenter.dart and passes them in,
; so the Start Menu shortcut can never disagree with the toast registration the
; app performs at startup (#30).
;
; Compile:
;   ISCC.exe /DAppVersion=1.5.2 /DSourceDir=<Flutter Release folder> ^
;            /DOutputDir=<dist folder> /DAppUserModelId=com.saaty.app.desktop ^
;            /DToastActivatorClsid=<guid> installer\saaty.iss
;
; Inno Setup 6.1 or newer is required: the AppUserModelToastActivatorCLSID
; parameter on an [Icons] entry was added in 6.1.
;
; This file is deliberately ASCII-only. If you add Arabic text, save it as
; UTF-8 with BOM first, or ISCC will mangle it.

#ifndef AppVersion
  #error AppVersion is required: /DAppVersion=<x.y.z>
#endif
#ifndef SourceDir
  #error SourceDir is required: /DSourceDir=<path to the Flutter Release folder>
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif
#ifndef AppUserModelId
  #error AppUserModelId is required: /DAppUserModelId=<AUMID from the Dart constants>
#endif
#ifndef ToastActivatorClsid
  #error ToastActivatorClsid is required: /DToastActivatorClsid=<CLSID from the Dart constants>
#endif

[Setup]
; Fixed for the life of Windows v1. Changing it forks the install: an upgraded
; user would end up with two entries in Apps & features instead of one.
AppId={{7C4A9E52-3B6D-4F81-9A2C-5E8D1B7F3A64}
AppName=Saaty
AppVersion={#AppVersion}
AppVerName=Saaty {#AppVersion}
AppPublisher=Saaty
AppPublisherURL=https://github.com/ahmed-elbasyony123/Saaty
AppSupportURL=https://github.com/ahmed-elbasyony123/Saaty/issues
AppUpdatesURL=https://github.com/ahmed-elbasyony123/Saaty/releases
; Per user, no UAC prompt, matching the %APPDATA%\Saaty\Saaty data folder the
; app writes on both the installer and the portable build.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\Saaty
UsePreviousAppDir=yes
DisableDirPage=yes
DisableProgramGroupPage=yes
DefaultGroupName=Saaty
OutputDir={#OutputDir}
OutputBaseFilename=Saaty-Windows-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\saaty.exe
UninstallDisplayName=Saaty
WizardImageFile=assets\wizard_side.bmp
WizardSmallImageFile=assets\wizard_small.bmp
WizardImageStretch=yes
WizardSizePercent=115,110
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
MinVersion=10.0
; Inno Setup 6.3 renamed the architecture identifiers: "x64" is deprecated
; and silently substituted with "x64os". x64os is spelled out because it is
; the exact behaviour the installer had - an x64 OS only, not the ARM64
; emulation "x64compatible" would newly allow.
ArchitecturesAllowed=x64os
; Restart Manager closes whatever still holds a file in {app}. Saaty hides to
; the tray on WM_CLOSE, so PrepareToInstall stops it explicitly first; this
; stays on as the safety net for anything else holding the folder.
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
; Inno Setup ships no official Arabic translation, so the wizard is English.
; Adding one means dropping an Arabic .isl into installer\ and listing it here.

[Messages]
WelcomeLabel1=Welcome to Saaty
WelcomeLabel2=This will install Saaty {#AppVersion} for Windows Desktop on your computer.%n%nFocus Timer, Hourly Journal, Goals, Streaks, and Flip Clock - synced seamlessly across your devices.%n%nIf you are upgrading, your existing journals, goals, and settings will be preserved automatically.
FinishedHeadingLabel=Saaty is Ready
FinishedLabel=Saaty {#AppVersion} has been installed on your computer. Click Finish to launch and start your next focus session.
ClickNext=Click Next to continue, or Cancel to exit Setup.

[Tasks]
Name: "desktopicon"; Description: "Create a Desktop shortcut"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
Name: "startup"; Description: "Start Saaty automatically with Windows (minimized to tray)"; GroupDescription: "Startup:"; Flags: unchecked

[Files]
; The whole Flutter Release folder: saaty.exe, flutter_windows.dll, the plugin
; DLLs, sqlite3.dll, the app-local MSVC runtime, data\flutter_assets (fonts and
; sounds) and data\icudtl.dat.
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Old builds leave stale files behind (renamed assets, dropped DLLs). Drop the
; generated payload before copying so an upgrade is never a mix of two builds.
; This section runs on install/upgrade only; uninstall data cleanup is handled
; in [Code] by CurUninstallStepChanged, with an opt-in checkbox to keep data.
Type: filesandordirs; Name: "{app}\data"

[Icons]
; The AppUserModelID and the Toast Activator CLSID must match the constants the
; app registers its toasts with, or clicking a reminder activates nothing.
Name: "{group}\Saaty"; Filename: "{app}\saaty.exe"; WorkingDir: "{app}"; AppUserModelID: "{#AppUserModelId}"; AppUserModelToastActivatorCLSID: "{#ToastActivatorClsid}"
Name: "{group}\{cm:UninstallProgram,Saaty}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Saaty"; Filename: "{app}\saaty.exe"; WorkingDir: "{app}"; Tasks: desktopicon; AppUserModelID: "{#AppUserModelId}"; AppUserModelToastActivatorCLSID: "{#ToastActivatorClsid}"

[Registry]
; saaty:// per user, so OAuth callbacks and room links work before the app has
; ever run. The runner also registers this at startup; uninsdeletekey keeps
; uninstall clean.
Root: HKA; Subkey: "Software\Classes\saaty"; ValueType: string; ValueName: ""; ValueData: "URL:Saaty Protocol"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\saaty"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\saaty\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\saaty.exe,0"
Root: HKA; Subkey: "Software\Classes\saaty\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\saaty.exe"" ""%1"""
; Opt-in launch at startup, unchecked by default, starting in the tray. The
; value name matches the one the app's own Settings toggle writes through
; launch_at_startup, so the two can never become duplicate entries.
Root: HKA; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Saaty"; ValueData: """{app}\saaty.exe"" --minimized"; Flags: uninsdeletevalue; Tasks: startup

[Run]
; Checked by default on the last page.
Filename: "{app}\saaty.exe"; Description: "{cm:LaunchProgram,Saaty}"; Flags: nowait postinstall skipifsilent

[Code]
const
  SingleInstanceMutexName = 'Local\Saaty.Desktop.SingleInstance.v1';
  SYNCHRONIZE = $00100000;

function OpenMutexW(dwDesiredAccess: Cardinal; bInheritHandle: Boolean;
  lpName: String): THandle;
  external 'OpenMutexW@kernel32.dll stdcall';
function CloseHandleW(hObject: THandle): Boolean;
  external 'CloseHandle@kernel32.dll stdcall';

function IsSaatyRunning(): Boolean;
var
  Mutex: THandle;
begin
  // The runner creates this mutex before its first window exists, so it is the
  // one reliable "is Saaty alive" signal, tray-hidden or not.
  Mutex := OpenMutexW(SYNCHRONIZE, False, SingleInstanceMutexName);
  Result := Mutex <> 0;
  if Result then
    CloseHandleW(Mutex);
end;

function StopRunningSaaty(): Boolean;
var
  ResultCode: Integer;
  Attempt: Integer;
begin
  // Saaty hides to the tray on WM_CLOSE, so Restart Manager cannot close it and
  // CloseApplications alone would stall an upgrade on a tray-hidden instance.
  // Ending the process is safe for the SQLite database (journal/WAL recovery)
  // and is the only shutdown path the app offers today.
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM saaty.exe /T', '',
    SW_HIDE, ewWaitUntilTerminated, ResultCode);
  for Attempt := 1 to 50 do
  begin
    if not IsSaatyRunning() then
    begin
      Result := True;
      Exit;
    end;
    Sleep(200);
  end;
  Result := not IsSaatyRunning();
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  NeedsRestart := False;
  // Runs before Setup's own in-use check, so a clean stop here means Restart
  // Manager has nothing left to complain about.
  if IsSaatyRunning() then
  begin
    if not StopRunningSaaty() then
      Result := 'Saaty is still running. Quit it from the tray and run this installer again.';
  end;
end;

var
  KeepUserData: Boolean;

procedure InitializeWizard();
begin
  // Apply Saaty's warm paper header + teal accent typography across the modern wizard.
  WizardForm.Font.Name := 'Segoe UI';
  WizardForm.WelcomeLabel1.Font.Name := 'Segoe UI';
  WizardForm.WelcomeLabel1.Font.Size := 16;
  WizardForm.WelcomeLabel1.Font.Style := [fsBold];
  WizardForm.WelcomeLabel1.Font.Color := $006E760F; // #0F766E in BGR
  WizardForm.FinishedHeadingLabel.Font.Name := 'Segoe UI';
  WizardForm.FinishedHeadingLabel.Font.Size := 16;
  WizardForm.FinishedHeadingLabel.Font.Style := [fsBold];
  WizardForm.FinishedHeadingLabel.Font.Color := $006E760F; // #0F766E in BGR
  WizardForm.MainPanel.Color := $00F1F5F6; // #F6F5F1 warm paper in BGR
  WizardForm.PageNameLabel.Font.Name := 'Segoe UI';
  WizardForm.PageNameLabel.Font.Style := [fsBold];
  WizardForm.PageNameLabel.Font.Color := $0020120B; // #0B1220 ink primary in BGR
  WizardForm.PageDescriptionLabel.Font.Color := $006E594B; // #4B596E ink tertiary in BGR
  WizardForm.WelcomePage.Color := clWhite;
  WizardForm.FinishedPage.Color := clWhite;
end;

function InitializeUninstall(): Boolean;
var
  Form: TSetupForm;
  TitleLabel: TNewStaticText;
  PromptLabel: TNewStaticText;
  NoteLabel: TNewStaticText;
  KeepCheck: TNewCheckBox;
  ContinueButton: TNewButton;
  CancelButton: TNewButton;
begin
  KeepUserData := False;
  Result := True;

  if not UninstallSilent() then
  begin
#if VER >= EncodeVer(6, 6)
    Form := CreateCustomForm(460, 196, False, True);
#else
    Form := CreateCustomForm();
    Form.ClientWidth := ScaleX(460);
    Form.ClientHeight := ScaleY(196);
    Form.KeepSizeY := True;
#endif
    try
      Form.Caption := 'Uninstall Saaty';
      Form.Position := poScreenCenter;
      Form.Color := clWhite;
      Form.Font.Name := 'Segoe UI';

      TitleLabel := TNewStaticText.Create(Form);
      TitleLabel.Parent := Form;
      TitleLabel.Left := ScaleX(22);
      TitleLabel.Top := ScaleY(18);
      TitleLabel.Width := ScaleX(416);
      TitleLabel.Font.Size := 12;
      TitleLabel.Font.Style := [fsBold];
      TitleLabel.Font.Color := $006E760F; // #0F766E in BGR
      TitleLabel.Caption := 'Uninstall Saaty';

      PromptLabel := TNewStaticText.Create(Form);
      PromptLabel.Parent := Form;
      PromptLabel.Left := ScaleX(22);
      PromptLabel.Top := ScaleY(48);
      PromptLabel.Width := ScaleX(416);
      PromptLabel.WordWrap := True;
      PromptLabel.Font.Color := $0020120B; // #0B1220 in BGR
      PromptLabel.Caption := 'Removing Saaty will also delete local app data on this PC (database, settings, cache, and sign-in session).';

      NoteLabel := TNewStaticText.Create(Form);
      NoteLabel.Parent := Form;
      NoteLabel.Left := ScaleX(22);
      NoteLabel.Top := ScaleY(86);
      NoteLabel.Width := ScaleX(416);
      NoteLabel.WordWrap := True;
      NoteLabel.Font.Color := $006E594B; // #4B596E in BGR
      NoteLabel.Caption := 'Synced cloud data stays safe in your account. Unsynced guest data will be lost.';

      KeepCheck := TNewCheckBox.Create(Form);
      KeepCheck.Parent := Form;
      KeepCheck.Left := ScaleX(22);
      KeepCheck.Top := ScaleY(120);
      KeepCheck.Width := ScaleX(416);
      KeepCheck.Caption := 'Keep my Saaty data (journals, goals, settings)';
      KeepCheck.Checked := False;

      ContinueButton := TNewButton.Create(Form);
      ContinueButton.Parent := Form;
      ContinueButton.Left := ScaleX(234);
      ContinueButton.Top := ScaleY(152);
      ContinueButton.Width := ScaleX(96);
      ContinueButton.Height := ScaleY(30);
      ContinueButton.Caption := 'Continue';
      ContinueButton.ModalResult := mrOk;
      ContinueButton.Default := True;

      CancelButton := TNewButton.Create(Form);
      CancelButton.Parent := Form;
      CancelButton.Left := ScaleX(342);
      CancelButton.Top := ScaleY(152);
      CancelButton.Width := ScaleX(96);
      CancelButton.Height := ScaleY(30);
      CancelButton.Caption := 'Cancel';
      CancelButton.ModalResult := mrCancel;
      CancelButton.Cancel := True;

      if Form.ShowModal() <> mrOk then
      begin
        Result := False;
        Exit;
      end;

      KeepUserData := KeepCheck.Checked;
    finally
      Form.Free;
    end;
  end;

  if IsSaatyRunning() then
  begin
    if not StopRunningSaaty() then
    begin
      if not UninstallSilent() then
        MsgBox('Saaty is still running. Quit it from the tray and run the uninstaller again.',
          mbError, MB_OK);
      Result := False;
      Exit;
    end;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if (CurUninstallStep = usPostUninstall) and (not KeepUserData) then
  begin
    DelTree(ExpandConstant('{userappdata}\Saaty'), True, True, True);
    DelTree(ExpandConstant('{localappdata}\Saaty'), True, True, True);
  end;
end;
