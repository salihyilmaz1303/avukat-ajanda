; Avukat Ajanda Windows kurulum betiği (Inno Setup 6)
#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif

[Setup]
AppId={{6E0B7F3C-5A41-4C8B-9E0D-2B7A3F1C8D52}
AppName=Avukat Ajanda
AppVersion={#AppVersion}
AppPublisher=Avukat Ajanda
DefaultDirName={localappdata}\Programs\Avukat Ajanda
DefaultGroupName=Avukat Ajanda
PrivilegesRequired=lowest
OutputDir=..\..
OutputBaseFilename=AvukatAjanda-Kurulum
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\AvukatAjanda.exe
WizardStyle=modern

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Avukat Ajanda"; Filename: "{app}\AvukatAjanda.exe"
Name: "{autodesktop}\Avukat Ajanda"; Filename: "{app}\AvukatAjanda.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\AvukatAjanda.exe"; Description: "{cm:LaunchProgram,Avukat Ajanda}"; Flags: nowait postinstall skipifsilent
