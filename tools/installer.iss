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
UninstallDisplayName=Bloodsnap
WizardStyle=modern
ChangesEnvironment=yes
OutputDir=..\dist
OutputBaseFilename=Bloodsnap-Setup-v{#Version}

[Tasks]
Name: startup; Description: "Start Bloodsnap when I sign in"
Name: path; Description: "Add the bsnap command to PATH, for people and agents"

[Files]
Source: "..\bloodsnap.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\bsnap.exe"; DestDir: "{app}"; Flags: ignoreversion

[UninstallDelete]
Type: filesandordirs; Name: "{app}\.bloodsnap-update"

[Icons]
Name: "{autoprograms}\Bloodsnap"; Filename: "{app}\bloodsnap.exe"

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Bloodsnap"; ValueData: """{app}\bloodsnap.exe"""; Tasks: startup; Flags: uninsdeletevalue

[Run]
Filename: "{app}\bloodsnap.exe"; Description: "Start Bloodsnap"; Flags: nowait postinstall skipifsilent

[Code]
const
  // Not Inno's own previous data: that is one for all folders, and each uninstaller deletes it.
  OwnKey = 'Software\Bloodsnap';

var
  // The exact text that setup added to PATH, with its semicolon.
  PathEntry: String;

function ReadPath(var Path: String): Boolean;
begin
  Path := '';
  Result := RegQueryStringValue(HKCU, 'Environment', 'Path', Path) or not RegValueExists(HKCU, 'Environment', 'Path');
end;

function FindFolder(Path, Folder: String): Integer;
begin
  Result := Pos(';' + Lowercase(Folder) + ';', ';' + Lowercase(Path) + ';');
end;

function EntryFolder: String;
begin
  Result := PathEntry;
  if Copy(Result, 1, 1) = ';' then Delete(Result, 1, 1);
end;

procedure RemoveEntry;
var
  Path: String;
  At: Integer;
  Done: Boolean;
begin
  if (PathEntry = '') or not ReadPath(Path) then exit;
  At := FindFolder(Path, EntryFolder);
  Done := True;
  if At > 0 then begin
    if (At > 1) and (Copy(PathEntry, 1, 1) = ';') then At := At - 1;
    Delete(Path, At, Length(EntryFolder) + 1);
    if Path = '' then
      Done := RegDeleteValue(HKCU, 'Environment', 'Path')
    else
      Done := RegWriteStringValue(HKCU, 'Environment', 'Path', Path);
  end;
  if Done then PathEntry := '';
end;

procedure AddEntry;
var
  Path, Entry: String;
begin
  Entry := ExpandConstant('{app}');
  if not ReadPath(Path) or (FindFolder(Path, Entry) > 0) then exit;
  if (Path <> '') and (Copy(Path, Length(Path), 1) <> ';') then Entry := ';' + Entry;
  if RegWriteStringValue(HKCU, 'Environment', 'Path', Path + Entry) then PathEntry := Entry;
end;

procedure LoadEntry;
begin
  if not RegQueryStringValue(HKCU, OwnKey, 'PathEntry', PathEntry) then PathEntry := '';
end;

procedure SaveEntry;
begin
  if PathEntry <> '' then
    RegWriteStringValue(HKCU, OwnKey, 'PathEntry', PathEntry)
  else begin
    RegDeleteValue(HKCU, OwnKey, 'PathEntry');
    RegDeleteKeyIfEmpty(HKCU, OwnKey);
  end;
end;

function IsEntryOurs: Boolean;
begin
  Result := CompareText(EntryFolder, ExpandConstant('{app}')) = 0;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep <> ssPostInstall then exit;
  LoadEntry;
  if not WizardIsTaskSelected('path') or not IsEntryOurs then RemoveEntry;
  if WizardIsTaskSelected('path') then AddEntry;
  SaveEntry;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep <> usUninstall then exit;
  LoadEntry;
  if not IsEntryOurs then exit;
  RemoveEntry;
  SaveEntry;
end;
