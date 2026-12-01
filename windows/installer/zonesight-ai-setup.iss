; ZoneSight AI by Omnix Global — Windows installer (Inno Setup 6)
; SPEC-v4 §9: proper setup wizard like large commercial apps:
;   Welcome -> License (Terms, must accept) -> Install (progress) -> Finish.
;
; Build on Windows:
;   flutter build windows --release
;   ISCC zonesight-ai-setup.iss
; The .exe installer lands in app/windows/installer/Output/.
;
; Branding: wizard art and the icon are derived (resized only, never
; redrawn) from the user's own official ZoneSight AI logo
; (designs/zonesight-logo-official.png). The Omnix Global company logo
; is used inside the app itself.

#define MyAppName "ZoneSight AI"
#define MyAppPublisher "Omnix Global"
#define MyAppVersion "1.0.0"
#define MyAppExeName "zonesight_ai.exe"

[Setup]
AppId={{3F7A2C1E-8B4D-4A6E-9C2F-1D5E8A7B6C01}
AppName={#MyAppName} by {#MyAppPublisher}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\ZoneSight AI
DefaultGroupName=ZoneSight AI
AllowNoIcons=yes
LicenseFile=LICENSE.txt
SetupIconFile=zonesight-icon.ico
WizardImageFile=wizard-image.bmp
WizardSmallImageFile=wizard-small.bmp
Compression=lzma
SolidCompression=yes
WizardStyle=modern
OutputDir=Output
OutputBaseFilename=ZoneSight-AI-Setup-{#MyAppVersion}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\{#MyAppExeName}
VersionInfoVersion={#MyAppVersion}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription=ZoneSight AI by Omnix Global — screenshot-first trading AI

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; The Flutter Windows release build. Build it first:
; flutter build windows --release
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\ZoneSight AI"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,ZoneSight AI}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\ZoneSight AI"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,ZoneSight AI}"; Flags: nowait postinstall skipifsilent
