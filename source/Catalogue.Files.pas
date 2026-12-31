{*******************************************************************************
  Unit: Catalogue.Files

  Keeps scores.path / scores.fileHash, and audio.path / audio.fileHash, in
  step with the files on disk. A catalogue row is checked when its file is
  about to be used, not when a manage form merely lists the catalogue.

  Rules, applied in this order:
  1. If the stored path points at a file whose hash differs from the stored
     hash, the file was replaced. The stored hash is updated.
  2. If the stored path does not point at a file, the configured folder is
     searched for a file with the stored hash. If one is found, the stored
     path is updated.

  A file that was both replaced and moved cannot be recovered: the old path
  is gone and the old hash is nowhere in the folder. A hash that happens to
  match another catalogue row is not treated as an error here.
*******************************************************************************}
unit Catalogue.Files;

interface

// Check one score and return the PDF to use. False when the row is missing
// or the file cannot be found.
function EnsureScoreFile(const AScoreId: Int64; out AFullPath: string): Boolean;

// Check one audio row and return the file to use. False when the row is
// missing or the file cannot be found.
function EnsureAudioFile(const AAudioId: Int64; out AFullPath: string): Boolean;

// Find the score whose stored path resolves to AFullPath. The file itself
// need not exist. Returns -1 when no row matches.
function FindScoreIdByStoredFullPath(const AFullPath: string): Int64;

// Check every score and audio row. Used before export and import, which
// identify files by the stored hash.
procedure CheckCatalogueFiles;

implementation

uses
  System.SysUtils, System.IOUtils,
  Data.DB,
  FireDAC.Stan.Param, FireDAC.Comp.Client,
  Configuration, Data,
  Hash_Ops;

//***************************************************************************
//
// OPERATION : Turn a stored catalogue path into a full path.
//
// I/P       : ARoot : string - Configured Score or Audio folder.
//
//             AStored : string - path as stored in the catalogue.
//
// O/P       : string - Absolute path, or blank when AStored is blank.
//
//***************************************************************************
function FullStoredPath(const ARoot, AStored: string): string;
var
  stored: string;

begin
  Result := '';
  stored := Trim(AStored);
  if stored = '' then
  begin
    Exit;
  end; // if

  if TPath.IsRelativePath(stored) then
  begin
    Result := TPath.Combine(ARoot, stored);
  end // if
  else
  begin
    Result := stored;
  end; // else
end; // FullStoredPath

//***************************************************************************
//
// OPERATION : Hash a file, returning blank when it cannot be read.
//
// I/P       : AFullPath : string - File to hash.
//
// O/P       : string - SHA-256 hex, or blank on failure.
//
//***************************************************************************
function HashOrBlank(const AFullPath: string): string;
begin
  Result := '';
  try
    Result := HashFile(AFullPath);
  except
    Result := '';
  end; // try
end; // HashOrBlank

//***************************************************************************
//
// OPERATION : Search a folder tree for a file with the given hash.
//
// I/P       : ARoot : string - Folder to search, including subfolders.
//
//             AMask : string - File mask, e.g. '*.pdf'.
//
//             AHash : string - Hash to find.
//
//             ARelative : string - Receives the path relative to ARoot.
//
// O/P       : Boolean - True when a matching file was found.
//
//***************************************************************************
function FindByHashInFolder(const ARoot, AMask, AHash: string;
  out ARelative: string): Boolean;
var
  files: TArray<string>;
  fullBase: string;
  candidate: string;
  i: Integer;

begin
  Result := False;
  ARelative := '';
  if (AHash = '') or (not TDirectory.Exists(ARoot)) then
  begin
    Exit;
  end; // if

  try
    files := TDirectory.GetFiles(ARoot, AMask, TSearchOption.soAllDirectories);
  except
    Exit;
  end; // try

  fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(
    ExcludeTrailingPathDelimiter(ARoot)));
  for i := 0 to High(files) do
  begin
    if not SameText(HashOrBlank(files[i]), AHash) then
    begin
      Continue;
    end; // if

    candidate := TPath.GetFullPath(files[i]);
    if not candidate.StartsWith(fullBase, True) then
    begin
      Continue;
    end; // if
    ARelative := candidate.Substring(fullBase.Length);
    Result := True;
    Exit;
  end; // for
end; // FindByHashInFolder

//***************************************************************************
//
// OPERATION : Apply the path and hash rules to one catalogue row.
//
// I/P       : ATable : string - 'scores' or 'audio'.
//
//             AId : Int64 - Row id.
//
//             ARoot : string - Configured folder for that table.
//
//             AMask : string - Search mask when the stored path is missing.
//
//             AFullPath : string - Receives the file to use.
//
// O/P       : Boolean - True when the file is available.
//
//***************************************************************************
function EnsureCatalogueFile(const ATable: string; const AId: Int64;
  const ARoot, AMask: string; out AFullPath: string): Boolean;
var
  q: TFDQuery;
  storedPath: string;
  storedHash: string;
  fullPath: string;
  actualHash: string;
  relativePath: string;

begin
  Result := False;
  AFullPath := '';
  if AId <= 0 then
  begin
    Exit;
  end; // if

  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text := 'SELECT path, fileHash FROM ' + ATable + ' WHERE id = :id';
    q.ParamByName('id').AsLargeInt := AId;
    q.Open;
    if q.IsEmpty then
    begin
      Exit;
    end; // if
    storedPath := Trim(q.FieldByName('path').AsString);
    storedHash := Trim(q.FieldByName('fileHash').AsString);
    q.Close;

    fullPath := FullStoredPath(ARoot, storedPath);
    if (fullPath <> '') and TFile.Exists(fullPath) then
    begin
      actualHash := HashOrBlank(fullPath);
      if (actualHash <> '') and (not SameText(actualHash, storedHash)) then
      begin
        q.SQL.Text := 'UPDATE ' + ATable +
          ' SET fileHash = :fileHash WHERE id = :id';
        q.ParamByName('fileHash').AsString := actualHash;
        q.ParamByName('id').AsLargeInt := AId;
        q.ExecSQL;
      end; // if
      AFullPath := fullPath;
      Result := True;
      Exit;
    end; // if

    if not FindByHashInFolder(ARoot, AMask, storedHash, relativePath) then
    begin
      Exit;
    end; // if

    q.SQL.Text := 'UPDATE ' + ATable + ' SET path = :path WHERE id = :id';
    q.ParamByName('path').AsString := relativePath;
    q.ParamByName('id').AsLargeInt := AId;
    q.ExecSQL;

    AFullPath := FullStoredPath(ARoot, relativePath);
    Result := TFile.Exists(AFullPath);
    if not Result then
    begin
      AFullPath := '';
    end; // if
  finally
    q.Free;
  end; // try
end; // EnsureCatalogueFile

//***************************************************************************
//
// OPERATION : Check every row of one catalogue table.
//
// I/P       : ATable : string - 'scores' or 'audio'.
//
//             ARoot : string - Configured folder for that table.
//
//             AMask : string - Search mask when a stored path is missing.
//
// O/P       : None
//
//***************************************************************************
procedure CheckCatalogueTable(const ATable, ARoot, AMask: string);
var
  q: TFDQuery;
  ids: TArray<Int64>;
  n: Integer;
  i: Integer;
  fullPath: string;

begin
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text := 'SELECT id FROM ' + ATable;
    q.Open;
    n := 0;
    while not q.Eof do
    begin
      SetLength(ids, n + 1);
      ids[n] := q.FieldByName('id').AsLargeInt;
      Inc(n);
      q.Next;
    end; // while
  finally
    q.Free;
  end; // try

  for i := 0 to High(ids) do
  begin
    EnsureCatalogueFile(ATable, ids[i], ARoot, AMask, fullPath);
  end; // for
end; // CheckCatalogueTable

//***************************************************************************
//
// OPERATION : Check one score row and return the PDF to use.
//
// I/P       : AScoreId : Int64 - scores.id.
//
//             AFullPath : string - Receives the absolute PDF path.
//
// O/P       : Boolean - True when the PDF is available.
//
//***************************************************************************
function EnsureScoreFile(const AScoreId: Int64; out AFullPath: string): Boolean;
begin
  Result := EnsureCatalogueFile('scores', AScoreId,
    progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath),
    '*.pdf', AFullPath);
end; // EnsureScoreFile

//***************************************************************************
//
// OPERATION : Check one audio row and return the file to use.
//
// I/P       : AAudioId : Int64 - audio.id.
//
//             AFullPath : string - Receives the absolute audio path.
//
// O/P       : Boolean - True when the file is available.
//
//***************************************************************************
function EnsureAudioFile(const AAudioId: Int64; out AFullPath: string): Boolean;
begin
  Result := EnsureCatalogueFile('audio', AAudioId,
    progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath),
    '*.mp3', AFullPath);
end; // EnsureAudioFile

//***************************************************************************
//
// OPERATION : Find the score whose stored path resolves to a given full
//             path. Used when restoring a session whose PDF is no longer
//             at the remembered path, so the row can then be repaired.
//
// I/P       : AFullPath : string - Absolute PDF path that was remembered.
//
// O/P       : Int64 - scores.id, or -1 when no stored path matches.
//
//***************************************************************************
function FindScoreIdByStoredFullPath(const AFullPath: string): Int64;
var
  q: TFDQuery;
  rootDir: string;
  want: string;
  storedPath: string;
  fullPath: string;

begin
  Result := -1;
  if Trim(AFullPath) = '' then
  begin
    Exit;
  end; // if

  try
    want := TPath.GetFullPath(AFullPath);
  except
    Exit;
  end; // try
  want := want.Replace('/', TPath.DirectorySeparatorChar);

  rootDir := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text := 'SELECT id, path FROM scores';
    q.Open;
    while not q.Eof do
    begin
      storedPath := Trim(q.FieldByName('path').AsString);
      fullPath := FullStoredPath(rootDir, storedPath);
      if fullPath <> '' then
      begin
        try
          fullPath := TPath.GetFullPath(fullPath);
        except
          fullPath := '';
        end; // try
      end; // if
      if (fullPath <> '') and
         SameText(fullPath.Replace('/', TPath.DirectorySeparatorChar),
           want) then
      begin
        Result := q.FieldByName('id').AsLargeInt;
        Exit;
      end; // if
      q.Next;
    end; // while
  finally
    q.Free;
  end; // try
end; // FindScoreIdByStoredFullPath

//***************************************************************************
//
// OPERATION : Check every score and audio row against the files on disk.
//
//             Export and import identify files by the stored hash, so they
//             run this before reading the catalogue. Ordinary browsing does
//             not: a row is checked when its file is about to be used.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure CheckCatalogueFiles;
begin
  CheckCatalogueTable('scores',
    progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath),
    '*.pdf');
  CheckCatalogueTable('audio',
    progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath),
    '*.mp3');
end; // CheckCatalogueFiles

end. // Catalogue.Files
