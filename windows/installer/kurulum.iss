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

#ifdef Gelistirici
Source: "gelistirici.txt"; DestDir: "{app}"; Flags: ignoreversion
#endif

[InstallDelete]
Type: files; Name: "{app}\gelistirici.txt"

[Icons]
Name: "{group}\Avukat Ajanda"; Filename: "{app}\AvukatAjanda.exe"
Name: "{autodesktop}\Avukat Ajanda"; Filename: "{app}\AvukatAjanda.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\AvukatAjanda.exe"; Description: "{cm:LaunchProgram,Avukat Ajanda}"; Flags: nowait postinstall

#ifndef Gelistirici
[Code]
// Geliştirici sürümünün üzerine yanlışlıkla genel sürüm kurulmasın.
function InitializeSetup(): Boolean;
begin
  Result := True;
  if FileExists(ExpandConstant('{localappdata}\Programs\Avukat Ajanda\gelistirici.txt')) then
    Result := MsgBox('Bu bilgisayarda size özel geliştirici sürümü kurulu. Genel sürüm onun yerine geçer (kayıtlarınız silinmez). Yine de kurulsun mu?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
end;
#endif
