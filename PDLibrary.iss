#define MyAppName "Pipes & Drums Library"
#define MyAppVersion "1.16.0"
#define Year GetDateTimeString('yyyy', '', '');
#define MyAppPublisher "KED Software"

[Setup]
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
;AppPublisherURL=https://www.ked.co.za
AppContact=Customer Support Department
AppCopyright=Copyright (C) (#Year) {#MyAppPublisher}
AppSupportPhone=+27 21 532 2351
;AppSupportURL=https://www.ked.co.za
DefaultDirName={commonpf}\KED\PDLibrary
DefaultGroupName="KED\PDLibrary"
DisableProgramGroupPage=yes
DisableWelcomePage=no
OutputDir=..\Installations
OutputBaseFilename=PDLibrarySetup_x-x-x_(32)
SolidCompression=yes
SourceDir=InstallationFiles
SetupIconFile="PDLibrary_icon.ico"
UninstallDisplayIcon={app}\PDLibrary.exe
UninstallDisplayName={#MyAppName}
Uninstallable=True
;WizardImageFile="Supplementary Files\Side Splash only - InterMet Logo + fade2.bmp"
;WizardSmallImageFile="Supplementary Files\Banner - InterMet Logo Top Right.bmp"

[Files]
Source: "PDLibrary.exe"; DestDir: "{app}"
Source: "pdfium.dll"; DestDir: "{app}"
;Source: "sk4d.dll"; DestDir: "{app}"

[Run]
Filename: "{app}\PDLibrary.exe"; Description: "Launch application"; Flags: postinstall nowait

[Icons]
Name: "{group}\PDLibrary"; Filename: "{app}\PDLibrary.exe"; Comment: "Pipes & Drums Library";
Name: "{commondesktop}\PDLibrary"; Filename: "{app}\PDLibrary.exe"; Comment: "Pipes & Drums Library";
