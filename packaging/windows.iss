#define Product "橘白"
#define Version "2.4.0"
[Setup]
AppId={{67AF0DD8-57C9-45ED-9DB2-90E35947B685}
AppName={#Product}
AppVersion={#Version}
AppVerName={#Product} {#Version}
AppPublisher=JuBai
AppPublisherURL=https://github.com/lizhenyu1165/JuBai
AppSupportURL=https://github.com/lizhenyu1165/JuBai/issues
AppUpdatesURL=https://github.com/lizhenyu1165/JuBai/releases
VersionInfoVersion={#Version}.0
VersionInfoDescription=JuBai · 橘白
DefaultDirName={localappdata}\Programs\JuBai
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile=..\windows\src\Switch.ico
UninstallDisplayIcon={app}\橘白.exe
AppMutex=Local\CodexLocalSwitch-1
CloseApplications=no
RestartApplications=no
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
OutputDir=..\dist
OutputBaseFilename=JuBai-{#Version}-Windows-x64-Setup

[Languages]
#if FileExists(AddBackslash(CompilerPath) + "Languages\ChineseSimplified.isl")
Name: "zhcn"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\windows\build\橘白.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\橘白"; Filename: "{app}\橘白.exe"
Name: "{userdesktop}\橘白"; Filename: "{app}\橘白.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\橘白.exe"; Description: "{cm:LaunchProgram,{#Product}}"; Flags: nowait postinstall skipifsilent
