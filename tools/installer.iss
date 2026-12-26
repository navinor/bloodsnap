[Setup]
AppId={{A66502A4-062D-4F41-8663-2F6023244950}
AppName=Bloodsnap
AppVersion={#Version}
AppPublisher=Bloodsnap contributors
AppPublisherURL=https://github.com/navinor/bloodsnap
AppMutex=BloodsnapInstance
DefaultDirName={autopf}\Bloodsnap
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0.22000
LicenseFile=..\LICENSE
SetupIconFile=..\assets\bloodsnap.ico
UninstallDisplayIcon={app}\bloodsnap.exe
WizardStyle=modern
ChangesEnvironment=yes
OutputDir=..\dist
OutputBaseFilename=Bloodsnap-Setup-v{#Version}

[Tasks]
Name: startup; Description: "Start Bloodsnap when I sign in"
Name: path; Description: "Add the bsnap command to PATH, for terminals and AI agents"

[Files]
Source: "..\bloodsnap.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\bsnap.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Bloodsnap"; Filename: "{app}\bloodsnap.exe"

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Bloodsnap"; ValueData: """{app}\bloodsnap.exe"""; Tasks: startup; Flags: uninsdeletevalue

[Run]
Filename: "{app}\bloodsnap.exe"; Description: "Start Bloodsnap"; Flags: nowait postinstall skipifsilent

[Code]
function FindApp(Path: String): Integer;
begin
  Result := Pos(';' + Lowercase(ExpandConstant('{app}')) + ';', ';' + Lowercase(Path) + ';');
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Path: String;
begin
  if (CurStep <> ssPostInstall) or not WizardIsTaskSelected('path') then exit;
  RegQueryStringValue(HKCU, 'Environment', 'Path', Path);
  if FindApp(Path) > 0 then exit;
  if Path <> '' then Path := Path + ';';
  RegWriteStringValue(HKCU, 'Environment', 'Path', Path + ExpandConstant('{app}'));
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Path: String;
  At: Integer;
begin
  if (CurUninstallStep <> usUninstall) or not RegQueryStringValue(HKCU, 'Environment', 'Path', Path) then exit;
  At := FindApp(Path);
  if At = 0 then exit;
  if At > 1 then At := At - 1;
  Delete(Path, At, Length(ExpandConstant('{app}')) + 1);
  RegWriteStringValue(HKCU, 'Environment', 'Path', Path);
end;
