unit Configuration;

interface

uses
  System.IniFiles;

const
  DEFAULT_LIBRARY_NAME = 'My library';

var
  progConfig : TIniFile;
  sAppDataDir : String;

function LibraryGuid: string;
function LibraryName: string;

implementation

uses
  System.SysUtils, System.IOUtils,
  FMX.Forms,
  Constants;

//***************************************************************************
//
// OPERATION : Return this library's GUID, creating it on first use.
//
//             Stored in config.ini under [Library] Guid. It identifies the
//             installation (e.g. as the originator of an export package),
//             not anything inside the database. A GUID from the old
//             [Export] LibraryId key is adopted, and that key removed.
//
// I/P       : None
//
// O/P       : string - GUID text, e.g. {8F3A...}.
//
//***************************************************************************
function LibraryGuid: string;
begin
  Result := Trim(progConfig.ReadString('Library', 'Guid', ''));
  if Result = '' then
  begin
    Result := Trim(progConfig.ReadString('Export', 'LibraryId', ''));
    if Result = '' then
    begin
      Result := TGUID.NewGuid.ToString;
    end; // if
    progConfig.WriteString('Library', 'Guid', Result);
    progConfig.DeleteKey('Export', 'LibraryId');
  end; // if
end; // LibraryGuid

//***************************************************************************
//
// OPERATION : Return this library's display name, as set on the Settings
//             form.
//
// I/P       : None
//
// O/P       : string - [Library] Name, or DEFAULT_LIBRARY_NAME when unset.
//
//***************************************************************************
function LibraryName: string;
begin
  Result := Trim(progConfig.ReadString('Library', 'Name', ''));
  if Result = '' then
  begin
    Result := DEFAULT_LIBRARY_NAME;
  end; // if
end; // LibraryName

initialization
  // Get the directory where all application data is to be kept
  sAppDataDir := TPath.GetPublicPath + PathDelim + ORIGINATOR + PathDelim + PROGRAM_NAME + PathDelim;
  // Ensure that this folder is valid
  if (not DirectoryExists(sAppDataDir)) then
    ForceDirectories(sAppDataDir);
  progConfig := TIniFile.Create(sAppDataDir + 'config.ini');
  LibraryGuid;

end.
