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

procedure CurStepChanged(CurStep: TSetupStep);
begin
  // Setup deletes what the last one stored before it calls RegisterPreviousData.
  if CurStep = ssInstall then PathEntry := GetPreviousData('PathEntry', '');
end;

procedure RegisterPreviousData(PreviousDataKey: Integer);
begin
  if CompareText(EntryFolder, ExpandConstant('{app}')) <> 0 then RemoveEntry;
  if WizardIsTaskSelected('path') then AddEntry;
  SetPreviousData(PreviousDataKey, 'PathEntry', PathEntry);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep <> usUninstall then exit;
  PathEntry := GetPreviousData('PathEntry', '');
  RemoveEntry;
end;
