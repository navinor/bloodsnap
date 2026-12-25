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
OutputDir=..\dist
OutputBaseFilename=Bloodsnap-Setup-v{#Version}

[Tasks]
Name: startup; Description: "Start Bloodsnap when I sign in"

[Files]
Source: "..\bloodsnap.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Bloodsnap"; Filename: "{app}\bloodsnap.exe"

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Bloodsnap"; ValueData: """{app}\bloodsnap.exe"""; Tasks: startup; Flags: uninsdeletevalue

[Run]
Filename: "{app}\bloodsnap.exe"; Description: "Start Bloodsnap"; Flags: nowait postinstall skipifsilent
