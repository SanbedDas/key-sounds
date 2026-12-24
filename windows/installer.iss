; Inno Setup: installs for the current user only, so it needs no administrator password.
#define V GetVersionNumbersString("..\target\release\key-sounds.exe")
[Setup]
AppId=KeySounds
AppName=Key Sounds
AppVersion={#V}
AppPublisher=Key Sounds
DefaultDirName={localappdata}\Programs\Key Sounds
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
UninstallDisplayIcon={app}\Key Sounds.exe
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=KeySounds-Setup
CloseApplications=force
[Files]
Source: "..\target\release\key-sounds.exe"; DestDir: "{app}"; DestName: "Key Sounds.exe"; Flags: ignoreversion
[Icons]
Name: "{userprograms}\Key Sounds"; Filename: "{app}\Key Sounds.exe"
[Run]
Filename: "{app}\Key Sounds.exe"; Description: "Start Key Sounds"; Flags: nowait postinstall skipifsilent
[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im ""Key Sounds.exe"""; Flags: runhidden; RunOnceId: "stop"
[UninstallDelete]
Type: filesandordirs; Name: "{userappdata}\Key Sounds"
[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "Key Sounds"; Flags: uninsdeletevalue
