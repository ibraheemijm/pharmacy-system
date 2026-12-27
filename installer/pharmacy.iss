; Inno Setup script (P9-02). Built in CI by .github/workflows/windows.yml:
;   iscc /DAppVersion=0.1.0 /DSourceDir=<Release folder> installer\pharmacy.iss
; Per-user install (no administrator rights needed). The database lives in the
; user's Documents folder, NOT in the install folder, so updating or
; uninstalling never touches pharmacy data.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{8F3C1B52-6D5E-4C7A-9E4B-2A1D7B9C0F31}
AppName=Pharmacy System
AppVersion={#AppVersion}
AppPublisher=Hogan3D
DefaultDirName={localappdata}\Programs\PharmacySystem
DefaultGroupName=Pharmacy System
PrivilegesRequired=lowest
OutputDir=output
OutputBaseFilename=PharmacySystem-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\pharmacy_system.exe
CloseApplications=yes
RestartApplications=no

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: checkedonce

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion createallsubdirs

[Icons]
Name: "{group}\Pharmacy System"; Filename: "{app}\pharmacy_system.exe"
Name: "{autodesktop}\Pharmacy System"; Filename: "{app}\pharmacy_system.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pharmacy_system.exe"; Description: "Launch Pharmacy System"; Flags: nowait postinstall skipifsilent
