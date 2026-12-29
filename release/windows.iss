#ifndef NetCareVersion
  #error "Pass the release version as /DNetCareVersion"
#endif

[Setup]
AppId=RAR.NetCare.PRO.Windows
AppName=RAR NetCare PRO
AppVersion={#NetCareVersion}
AppPublisher=RAR
DefaultDirName={localappdata}\Programs\RAR NetCare PRO
DefaultGroupName=RAR NetCare PRO
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
MinVersion=10.0
OutputDir=..\dist
OutputBaseFilename=RAR-NetCare-PRO-{#NetCareVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\RAR NetCare PRO.exe

[Files]
Source: "..\package\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
; The app adds this itself (Settings > Start with Windows); remove it on uninstall.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "RAR NetCare PRO"; Flags: dontcreatekey uninsdeletevalue

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Icons]
Name: "{group}\RAR NetCare PRO"; Filename: "{app}\RAR NetCare PRO.exe"
Name: "{userdesktop}\RAR NetCare PRO"; Filename: "{app}\RAR NetCare PRO.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\RAR NetCare PRO.exe"; Description: "{cm:LaunchProgram,RAR NetCare PRO}"; Flags: nowait postinstall skipifsilent
