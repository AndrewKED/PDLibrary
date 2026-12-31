unit Pdl.Package;

//  Write a .pdl export package: a zip file holding manifest.json plus the
//  selected PDF and audio files, or add the selected items to an existing
//  package. A package can hold any mix of scores, audio, links and sets.
//
//  Scores and audio are identified by file hash, and sets by their GUID
//  (sets.guid), both when adding to a package and on import. No database
//  ids are written.
//
//  The manifest's top-level library (GUID and name from config.ini
//  [Library]) records who originated the package; each export run also
//  records the library that added it.
//
//  The unit is named Pdl.Package because Export is a reserved word in
//  Delphi.

interface

uses
  System.SysUtils;

type
  TExportKind = (ekScores, ekAudio, ekSets);

function WriteExportPackage(const AFileName: string; AKind: TExportKind;
  const AIds: TArray<Int64>; AAddToExisting: Boolean;
  AConfirmReplace: TFunc<string, Boolean>): Boolean;

implementation

uses
  System.Classes, System.IOUtils, System.JSON, System.Zip,
  System.Generics.Collections, System.DateUtils,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Constants, Configuration, Data, Catalogue.Files, App_Ops;

const
  CFormatVersion = 1;
  CManifestName = 'manifest.json';
  CScorePrefix = 'score';
  CAudioPrefix = 'audio';

type
  TPackedFile = record
    Hash: string;
    RelativePath: string;
    FullPath: string;
    ZipName: string;
  end; // TPackedFile

//***************************************************************************
//
// OPERATION : Map a stored genre id to its display name.
//
// I/P       : AGenreId : Integer - Value from scores.genre.
//
// O/P       : string - Matching TUNE_TYPES name, or blank when unknown.
//
//***************************************************************************
function GenreName(const AGenreId: Integer): string;
var
  n: Integer;

begin
  Result := '';
  for n := Low(TUNE_TYPES) to High(TUNE_TYPES) do
  begin
    if Ord(TUNE_TYPES[n].id) = AGenreId then
    begin
      Result := TUNE_TYPES[n].name;
      Exit;
    end; // if
  end; // for
end; // GenreName

//***************************************************************************
//
// OPERATION : Resolve a stored catalogue path to a full file path.
//
// I/P       : ARoot : string - Configured PDF or Audio folder.
//
//             AStored : string - Path stored in the database.
//
// O/P       : string - Absolute path.
//
//***************************************************************************
function ResolveStoredPath(const ARoot, AStored: string): string;
begin
  if TPath.IsRelativePath(AStored) then
  begin
    Result := TPath.Combine(ARoot, AStored);
  end // if
  else
  begin
    Result := AStored;
  end; // else
  Result := TPath.GetFullPath(Result);
end; // ResolveStoredPath

//***************************************************************************
//
// OPERATION : Build the relative path written to the manifest for a
//             catalogue file.
//
//             Catalogue files must be under the configured folder (adding
//             a file enforces this, and Settings will not change a folder
//             that is in use). A file outside it is an error, so local
//             folder paths never reach the manifest.
//
// I/P       : ARoot : string - Configured Score or Audio folder.
//
//             AStored : string - Path stored in the database.
//
//             AFullPath : string - Resolved file path.
//
// O/P       : string - Relative path using '/' separators.
//
//***************************************************************************
function ManifestRelativePath(const ARoot, AStored, AFullPath: string): string;
var
  relativePath: string;
  fullBase: string;

begin
  fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARoot));
  if not TPath.GetFullPath(AFullPath).StartsWith(fullBase, True) then
  begin
    raise Exception.Create('This file is not inside the configured folder ' +
      ExcludeTrailingPathDelimiter(fullBase) + ', so it cannot be exported:' +
      sLineBreak + AFullPath);
  end; // if

  relativePath := TPath.GetFullPath(AFullPath).Substring(fullBase.Length);

  while (relativePath <> '') and CharInSet(relativePath[1], ['\', '/']) do
  begin
    relativePath := relativePath.Substring(1);
  end; // while

  Result := StringReplace(relativePath, '\', '/', [rfReplaceAll]);
end; // ManifestRelativePath

//***************************************************************************
//
// OPERATION : Build the path used inside the zip for a catalogue file.
//
//             The entry is the prefix plus the file's path relative to the
//             configured folder.
//
// I/P       : APrefix : string - 'score' or 'audio'.
//
//             ARoot : string - Configured folder.
//
//             AStored : string - Path stored in the database.
//
//             AFullPath : string - Resolved file path.
//
// O/P       : string - Zip entry name, using '/' separators.
//
//***************************************************************************
function ZipEntryName(const APrefix, ARoot, AStored, AFullPath: string): string;
begin
  Result := APrefix + '/' + ManifestRelativePath(ARoot, AStored, AFullPath);
end; // ZipEntryName

//***************************************************************************
//
// OPERATION : Add a string field to a JSON object, using null when blank.
//
// I/P       : AObject : TJSONObject - Object to update.
//
//             AName : string - Field name.
//
//             AValue : string - Field value.
//
// O/P       : None
//
//***************************************************************************
procedure AddText(AObject: TJSONObject; const AName, AValue: string);
begin
  if Trim(AValue) = '' then
  begin
    AObject.AddPair(AName, TJSONNull.Create);
  end // if
  else
  begin
    AObject.AddPair(AName, AValue);
  end; // else
end; // AddText

//***************************************************************************
//
// OPERATION : Read a query field as text, or '' when the field is null.
//
// I/P       : AQuery : TFDQuery - Open query.
//
//             AName : string - Field name.
//
// O/P       : string - Field text.
//
//***************************************************************************
function FieldText(AQuery: TFDQuery; const AName: string): string;
begin
  if AQuery.FieldByName(AName).IsNull then
  begin
    Result := '';
  end // if
  else
  begin
    Result := AQuery.FieldByName(AName).AsString;
  end; // else
end; // FieldText

//***************************************************************************
//
// OPERATION : Build the manifest object that identifies this library.
//
// I/P       : None
//
// O/P       : TJSONObject - { guid, name }; the caller owns it.
//
//***************************************************************************
function LibraryObject: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('guid', LibraryGuid);
  Result.AddPair('name', LibraryName);
end; // LibraryObject

//***************************************************************************
//
// OPERATION : Remember a file that must be copied into the package.
//
// I/P       : AFiles : TList<TPackedFile> - Files collected so far.
//
//             ASeen : TDictionary<string, Boolean> - Hashes already added.
//
//             APrefix, ARoot, AStored, AHash : file identity and location.
//
// O/P       : string - Zip entry name for the file, or '' when the hash is
//             blank or already remembered.
//
//***************************************************************************
function RememberFile(AFiles: TList<TPackedFile>;
  ASeen: TDictionary<string, Boolean>;
  const APrefix, ARoot, AStored, AHash: string): string;
var
  packedFile: TPackedFile;

begin
  Result := '';
  if (AHash = '') or ASeen.ContainsKey(AHash) then
  begin
    Exit;
  end; // if

  packedFile.Hash := AHash;
  packedFile.RelativePath := AStored;
  packedFile.FullPath := ResolveStoredPath(ARoot, AStored);
  packedFile.ZipName := ZipEntryName(APrefix, ARoot, AStored,
    packedFile.FullPath);

  if not TFile.Exists(packedFile.FullPath) then
  begin
    raise Exception.Create('File not found: ' + packedFile.FullPath);
  end; // if

  ASeen.Add(AHash, True);
  AFiles.Add(packedFile);
  Result := packedFile.ZipName;
end; // RememberFile

//***************************************************************************
//
// OPERATION : Build the JSON object for one score, including annotations.
//
// I/P       : AQuery : TFDQuery - Query positioned on the score row.
//
//             APdfRoot : string - Configured Score folder.
//
// O/P       : TJSONObject - Score metadata.
//
//***************************************************************************
function ScoreObject(AQuery: TFDQuery; const APdfRoot: string): TJSONObject;
var
  annotations: TJSONValue;
  pageCount: Integer;
  storedPath: string;
  fullPath: string;

begin
  storedPath := FieldText(AQuery, 'path');
  fullPath := ResolveStoredPath(APdfRoot, storedPath);
  Result := TJSONObject.Create;
  Result.AddPair('hash', FieldText(AQuery, 'fileHash'));
  Result.AddPair('path', ManifestRelativePath(APdfRoot, storedPath, fullPath));
  Result.AddPair('fileIncluded', TJSONBool.Create(True));
  Result.AddPair('title', FieldText(AQuery, 'title'));
  AddText(Result, 'alternateTitle', FieldText(AQuery, 'alternateTitle'));
  AddText(Result, 'composer', FieldText(AQuery, 'composer'));
  if AQuery.FieldByName('genre').IsNull then
  begin
    Result.AddPair('genre', TJSONNull.Create);
  end // if
  else
  begin
    AddText(Result, 'genre', GenreName(AQuery.FieldByName('genre').AsInteger));
  end; // else
  AddText(Result, 'timeSignature', FieldText(AQuery, 'timeSignature'));
  AddText(Result, 'tempo', FieldText(AQuery, 'tempo'));
  if AQuery.FieldByName('pageCount').IsNull then
  begin
    Result.AddPair('pageCount', TJSONNull.Create);
  end // if
  else
  begin
    pageCount := AQuery.FieldByName('pageCount').AsInteger;
    Result.AddPair('pageCount', TJSONNumber.Create(pageCount));
  end; // else
  AddText(Result, 'notes', FieldText(AQuery, 'notes'));

  annotations := TJSONObject.ParseJSONValue(FieldText(AQuery, 'annotations'));
  if annotations <> nil then
  begin
    Result.AddPair('annotations', annotations);
  end // if
  else
  begin
    Result.AddPair('annotations', TJSONNull.Create);
  end; // else
end; // ScoreObject

//***************************************************************************
//
// OPERATION : Build the JSON object for one audio file.
//
// I/P       : AQuery : TFDQuery - Query positioned on the audio row.
//
//             AAudioRoot : string - Configured Audio folder.
//
// O/P       : TJSONObject - Audio metadata.
//
//***************************************************************************
function AudioObject(AQuery: TFDQuery; const AAudioRoot: string): TJSONObject;
var
  storedPath: string;
  fullPath: string;

begin
  storedPath := FieldText(AQuery, 'path');
  fullPath := ResolveStoredPath(AAudioRoot, storedPath);
  Result := TJSONObject.Create;
  Result.AddPair('hash', FieldText(AQuery, 'fileHash'));
  Result.AddPair('path',
    ManifestRelativePath(AAudioRoot, storedPath, fullPath));
  Result.AddPair('fileIncluded', TJSONBool.Create(True));
  Result.AddPair('title', FieldText(AQuery, 'title'));
  AddText(Result, 'alternateTitle', FieldText(AQuery, 'alternateTitle'));
  AddText(Result, 'performer', FieldText(AQuery, 'performer'));
  Result.AddPair('chanter',
    TJSONBool.Create(AQuery.FieldByName('chanter').AsBoolean));
  Result.AddPair('bagpipes',
    TJSONBool.Create(AQuery.FieldByName('bagpipes').AsBoolean));
  Result.AddPair('drums',
    TJSONBool.Create(AQuery.FieldByName('drums').AsBoolean));
  Result.AddPair('harmonies',
    TJSONBool.Create(AQuery.FieldByName('harmonies').AsBoolean));
  Result.AddPair('otherInstruments',
    TJSONBool.Create(AQuery.FieldByName('otherInstruments').AsBoolean));
  AddText(Result, 'notes', FieldText(AQuery, 'notes'));
end; // AudioObject

//***************************************************************************
//
// OPERATION : Load page-turn times for one score/audio link.
//
// I/P       : ALinkId : Int64 - linking.id.
//
// O/P       : TJSONArray - Turn times in seconds.
//
//***************************************************************************
function PageTurnArray(const ALinkId: Int64): TJSONArray;
var
  q: TFDQuery;

begin
  Result := TJSONArray.Create;
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text :=
      'SELECT p.turnTime FROM audio_page_turns t ' +
      'JOIN audio_page_turn_points p ON p.idAudioPageTurn = t.id ' +
      'WHERE t.idLinking = :idLinking ' +
      'ORDER BY p.turnTime';
    q.ParamByName('idLinking').AsLargeInt := ALinkId;
    q.Open;
    while not q.Eof do
    begin
      Result.AddElement(TJSONNumber.Create(q.FieldByName('turnTime').AsFloat));
      q.Next;
    end; // while
  finally
    q.Free;
  end; // try
end; // PageTurnArray

//***************************************************************************
//
// OPERATION : Add one link, and its audio file, to the package collections.
//
// I/P       : ALinkQuery : TFDQuery - Query positioned on a linking row
//             joined to audio and scores.
//
//             AAudioRoot : string - Configured Audio folder.
//
//             AAudio : TJSONArray - Audio objects already collected.
//
//             ALinks : TJSONArray - Link objects already collected.
//
//             AFiles : TList<TPackedFile> - Files to copy.
//
//             ASeenAudio : TDictionary<string, Boolean> - Audio hashes.
//
//             ASeenLinks : TDictionary<string, Boolean> - Link keys.
//
// O/P       : None
//
//***************************************************************************
procedure AddLink(ALinkQuery: TFDQuery; const AAudioRoot: string;
  AAudio, ALinks: TJSONArray; AFiles: TList<TPackedFile>;
  ASeenAudio, ASeenLinks: TDictionary<string, Boolean>);
var
  linkKey: string;
  linkObj: TJSONObject;
  audioObj: TJSONObject;
  audioHash: string;
  scoreHash: string;

begin
  scoreHash := FieldText(ALinkQuery, 'scoreHash');
  audioHash := FieldText(ALinkQuery, 'fileHash');
  linkKey := scoreHash + #9 + audioHash;
  if ASeenLinks.ContainsKey(linkKey) then
  begin
    Exit;
  end; // if

  if not ASeenAudio.ContainsKey(audioHash) then
  begin
    audioObj := AudioObject(ALinkQuery, AAudioRoot);
    AAudio.AddElement(audioObj);
    AddText(audioObj, 'file', RememberFile(AFiles, ASeenAudio, CAudioPrefix,
      AAudioRoot, FieldText(ALinkQuery, 'path'), audioHash));
  end; // if

  linkObj := TJSONObject.Create;
  linkObj.AddPair('scoreHash', scoreHash);
  linkObj.AddPair('audioHash', audioHash);
  AddText(linkObj, 'notes', FieldText(ALinkQuery, 'linkNotes'));
  linkObj.AddPair('defaultAudio',
    TJSONBool.Create(ALinkQuery.FieldByName('defaultAudio').AsInteger = 1));
  linkObj.AddPair('pageTurns',
    PageTurnArray(ALinkQuery.FieldByName('linkId').AsLargeInt));
  ALinks.AddElement(linkObj);
  ASeenLinks.Add(linkKey, True);
end; // AddLink

//***************************************************************************
//
// OPERATION : Load one score by id into the package collections.
//
// I/P       : AScoreId : Int64 - scores.id.
//
//             APdfRoot, AAudioRoot : string - Configured folders.
//
//             AScores, AAudio, ALinks : TJSONArray - Manifest arrays.
//
//             AFiles : TList<TPackedFile> - Files to copy.
//
//             ASeenScores, ASeenAudio, ASeenLinks : hashes already added.
//
// O/P       : None
//
//***************************************************************************
procedure AddScoreById(const AScoreId: Int64;
  const APdfRoot, AAudioRoot: string;
  AScores, AAudio, ALinks: TJSONArray; AFiles: TList<TPackedFile>;
  ASeenScores, ASeenAudio, ASeenLinks: TDictionary<string, Boolean>);
var
  q: TFDQuery;
  links: TFDQuery;
  scoreObj: TJSONObject;
  scoreHash: string;

begin
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text :=
      'SELECT id, title, alternateTitle, fileHash, timeSignature, path, ' +
      'genre, composer, pageCount, notes, annotations, tempo ' +
      'FROM scores WHERE id = :id';
    q.ParamByName('id').AsLargeInt := AScoreId;
    q.Open;
    if q.Eof then
    begin
      raise Exception.Create('A selected score is no longer in the catalogue.');
    end; // if

    scoreHash := FieldText(q, 'fileHash');
    if not ASeenScores.ContainsKey(scoreHash) then
    begin
      scoreObj := ScoreObject(q, APdfRoot);
      AScores.AddElement(scoreObj);
      AddText(scoreObj, 'file', RememberFile(AFiles, ASeenScores, CScorePrefix,
        APdfRoot, FieldText(q, 'path'), scoreHash));
    end; // if
  finally
    q.Free;
  end; // try

  links := TFDQuery.Create(nil);
  try
    links.Connection := DataModule1.connection;
    links.SQL.Text :=
      'SELECT linking.id AS linkId, linking.notes AS linkNotes, ' +
      'linking.defaultAudio, scores.fileHash AS scoreHash, ' +
      'audio.title, audio.alternateTitle, audio.fileHash, audio.path, ' +
      'audio.performer, audio.chanter, audio.bagpipes, audio.drums, ' +
      'audio.harmonies, audio.otherInstruments, audio.notes ' +
      'FROM linking ' +
      'JOIN scores ON scores.id = linking.idScore ' +
      'JOIN audio ON audio.id = linking.idAudio ' +
      'WHERE linking.idScore = :idScore';
    links.ParamByName('idScore').AsLargeInt := AScoreId;
    links.Open;
    while not links.Eof do
    begin
      AddLink(links, AAudioRoot, AAudio, ALinks, AFiles,
        ASeenAudio, ASeenLinks);
      links.Next;
    end; // while
  finally
    links.Free;
  end; // try
end; // AddScoreById

//***************************************************************************
//
// OPERATION : Load one audio file by id, plus its link records.
//
// I/P       : AAudioId : Int64 - audio.id.
//
//             AAudioRoot : string - Configured Audio folder.
//
//             AAudio, ALinks : TJSONArray - Manifest arrays.
//
//             AFiles : TList<TPackedFile> - Files to copy.
//
//             ASeenAudio, ASeenLinks : hashes already added.
//
// O/P       : None
//
//***************************************************************************
procedure AddAudioById(const AAudioId: Int64; const AAudioRoot: string;
  AAudio, ALinks: TJSONArray; AFiles: TList<TPackedFile>;
  ASeenAudio, ASeenLinks: TDictionary<string, Boolean>);
var
  q: TFDQuery;
  links: TFDQuery;
  audioObj: TJSONObject;
  audioHash: string;

begin
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text :=
      'SELECT id, title, alternateTitle, fileHash, path, performer, ' +
      'chanter, bagpipes, drums, harmonies, otherInstruments, notes ' +
      'FROM audio WHERE id = :id';
    q.ParamByName('id').AsLargeInt := AAudioId;
    q.Open;
    if q.Eof then
    begin
      raise Exception.Create(
        'A selected audio file is no longer in the catalogue.');
    end; // if

    audioHash := FieldText(q, 'fileHash');
    if not ASeenAudio.ContainsKey(audioHash) then
    begin
      audioObj := AudioObject(q, AAudioRoot);
      AAudio.AddElement(audioObj);
      AddText(audioObj, 'file', RememberFile(AFiles, ASeenAudio, CAudioPrefix,
        AAudioRoot, FieldText(q, 'path'), audioHash));
    end; // if
  finally
    q.Free;
  end; // try

  links := TFDQuery.Create(nil);
  try
    links.Connection := DataModule1.connection;
    links.SQL.Text :=
      'SELECT linking.id AS linkId, linking.notes AS linkNotes, ' +
      'linking.defaultAudio, scores.fileHash AS scoreHash, ' +
      'audio.title, audio.alternateTitle, audio.fileHash, audio.path, ' +
      'audio.performer, audio.chanter, audio.bagpipes, audio.drums, ' +
      'audio.harmonies, audio.otherInstruments, audio.notes ' +
      'FROM linking ' +
      'JOIN scores ON scores.id = linking.idScore ' +
      'JOIN audio ON audio.id = linking.idAudio ' +
      'WHERE linking.idAudio = :idAudio';
    links.ParamByName('idAudio').AsLargeInt := AAudioId;
    links.Open;
    while not links.Eof do
    begin
      AddLink(links, AAudioRoot, AAudio, ALinks, AFiles,
        ASeenAudio, ASeenLinks);
      links.Next;
    end; // while
  finally
    links.Free;
  end; // try
end; // AddAudioById

//***************************************************************************
//
// OPERATION : Load one set, its items, and every PDF and linked audio
//             those items use.
//
// I/P       : ASetId : Int64 - sets.id.
//
//             APdfRoot, AAudioRoot : string - Configured folders.
//
//             AScores, AAudio, ALinks, ASets : TJSONArray - Manifest arrays.
//
//             AFiles : TList<TPackedFile> - Files to copy.
//
//             ASeenScores, ASeenAudio, ASeenLinks : hashes already added.
//
// O/P       : None
//
//***************************************************************************
procedure AddSetById(const ASetId: Int64; const APdfRoot, AAudioRoot: string;
  AScores, AAudio, ALinks, ASets: TJSONArray; AFiles: TList<TPackedFile>;
  ASeenScores, ASeenAudio, ASeenLinks: TDictionary<string, Boolean>);
var
  q: TFDQuery;
  items: TFDQuery;
  setObj: TJSONObject;
  itemArray: TJSONArray;
  itemObj: TJSONObject;
  scoreId: Int64;

begin
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text := 'SELECT id, guid, name, notes FROM sets WHERE id = :id';
    q.ParamByName('id').AsLargeInt := ASetId;
    q.Open;
    if q.Eof then
    begin
      raise Exception.Create('A selected set is no longer in the catalogue.');
    end; // if
    if Trim(FieldText(q, 'guid')) = '' then
    begin
      raise Exception.CreateFmt('The set "%s" has no GUID, so it cannot be ' +
        'exported. Give it one in the sets table first.',
        [FieldText(q, 'name')]);
    end; // if

    setObj := TJSONObject.Create;
    setObj.AddPair('guid', Trim(FieldText(q, 'guid')));
    setObj.AddPair('name', FieldText(q, 'name'));
    AddText(setObj, 'notes', FieldText(q, 'notes'));
    itemArray := TJSONArray.Create;
    setObj.AddPair('items', itemArray);
    ASets.AddElement(setObj);
  finally
    q.Free;
  end; // try

  items := TFDQuery.Create(nil);
  try
    items.Connection := DataModule1.connection;
    items.SQL.Text :=
      'SELECT set_items.itemOrder, set_items.notes, set_items.idScore, ' +
      'set_items.idLinking, scores.fileHash AS scoreHash, ' +
      'linkScore.fileHash AS linkScoreHash, audio.fileHash AS audioHash, ' +
      'linking.idScore AS linkScoreId ' +
      'FROM set_items ' +
      'LEFT JOIN scores ON scores.id = set_items.idScore ' +
      'LEFT JOIN linking ON linking.id = set_items.idLinking ' +
      'LEFT JOIN scores AS linkScore ON linkScore.id = linking.idScore ' +
      'LEFT JOIN audio ON audio.id = linking.idAudio ' +
      'WHERE set_items.idSet = :idSet ' +
      'ORDER BY set_items.itemOrder';
    items.ParamByName('idSet').AsLargeInt := ASetId;
    items.Open;
    while not items.Eof do
    begin
      itemObj := TJSONObject.Create;
      AddText(itemObj, 'notes', FieldText(items, 'notes'));
      if not items.FieldByName('idScore').IsNull then
      begin
        scoreId := items.FieldByName('idScore').AsLargeInt;
        itemObj.AddPair('scoreHash', FieldText(items, 'scoreHash'));
        AddScoreById(scoreId, APdfRoot, AAudioRoot, AScores, AAudio, ALinks,
          AFiles, ASeenScores, ASeenAudio, ASeenLinks);
      end // if
      else
      begin
        scoreId := items.FieldByName('linkScoreId').AsLargeInt;
        itemObj.AddPair('scoreHash', FieldText(items, 'linkScoreHash'));
        itemObj.AddPair('audioHash', FieldText(items, 'audioHash'));
        AddScoreById(scoreId, APdfRoot, AAudioRoot, AScores, AAudio, ALinks,
          AFiles, ASeenScores, ASeenAudio, ASeenLinks);
      end; // else
      itemArray.AddElement(itemObj);
      items.Next;
    end; // while
  finally
    items.Free;
  end; // try
end; // AddSetById

//***************************************************************************
//
// OPERATION : Read a manifest value as text.
//
// I/P       : AObject : TJSONObject - Manifest item.
//
//             AName : string - Field name.
//
// O/P       : string - Field text, or '' when missing or null.
//
//***************************************************************************
function JsonText(AObject: TJSONObject; const AName: string): string;
var
  value: TJSONValue;

begin
  Result := '';
  if AObject = nil then
  begin
    Exit;
  end; // if

  value := AObject.GetValue(AName);
  if (value <> nil) and not (value is TJSONNull) then
  begin
    Result := value.Value;
  end; // if
end; // JsonText

//***************************************************************************
//
// OPERATION : Build the key that decides whether two manifest items are
//             the same item.
//
//             Scores and audio: file hash. Links: score hash + audio hash.
//             Sets: GUID, ignoring case. A set without one (written before
//             sets had GUIDs) never matches.
//
// I/P       : AItem : TJSONValue - Manifest item.
//
//             ASection : string - 'scores', 'audio', 'links' or 'sets'.
//
// O/P       : string - Key, or '' when the item cannot be matched.
//
//***************************************************************************
function ItemKey(AItem: TJSONValue; const ASection: string): string;
var
  obj: TJSONObject;
  first: string;
  second: string;

begin
  Result := '';
  if not (AItem is TJSONObject) then
  begin
    Exit;
  end; // if
  obj := TJSONObject(AItem);

  if ASection = 'links' then
  begin
    first := JsonText(obj, 'scoreHash');
    second := JsonText(obj, 'audioHash');
  end // if
  else if ASection = 'sets' then
  begin
    Result := UpperCase(Trim(JsonText(obj, 'guid')));
    Exit;
  end // else if
  else
  begin
    Result := JsonText(obj, 'hash');
    Exit;
  end; // else

  if (first <> '') and (second <> '') then
  begin
    Result := first + #9 + second;
  end; // if
end; // ItemKey

//***************************************************************************
//
// OPERATION : Return one array section of a manifest.
//
// I/P       : AManifest : TJSONObject - Manifest, or nil.
//
//             ASection : string - Section name.
//
// O/P       : TJSONArray - The section, or nil when absent.
//
//***************************************************************************
function ManifestArray(AManifest: TJSONObject;
  const ASection: string): TJSONArray;
var
  value: TJSONValue;

begin
  Result := nil;
  if AManifest = nil then
  begin
    Exit;
  end; // if

  value := AManifest.GetValue(ASection);
  if value is TJSONArray then
  begin
    Result := TJSONArray(value);
  end; // if
end; // ManifestArray

//***************************************************************************
//
// OPERATION : Count incoming items that are already in the package.
//
// I/P       : AOld : TJSONArray - Section in the existing package, or nil.
//
//             ANew : TJSONArray - Section built from this library.
//
//             ASection : string - Section name.
//
// O/P       : Integer - Number of incoming items already present.
//
//***************************************************************************
function CountExisting(AOld, ANew: TJSONArray;
  const ASection: string): Integer;
var
  oldKeys: TDictionary<string, Boolean>;
  key: string;
  i: Integer;

begin
  Result := 0;
  if AOld = nil then
  begin
    Exit;
  end; // if

  oldKeys := TDictionary<string, Boolean>.Create;
  try
    for i := 0 to AOld.Count - 1 do
    begin
      key := ItemKey(AOld.Items[i], ASection);
      if key <> '' then
      begin
        oldKeys.AddOrSetValue(key, True);
      end; // if
    end; // for

    for i := 0 to ANew.Count - 1 do
    begin
      key := ItemKey(ANew.Items[i], ASection);
      if (key <> '') and oldKeys.ContainsKey(key) then
      begin
        Inc(Result);
      end; // if
    end; // for
  finally
    oldKeys.Free;
  end; // try
end; // CountExisting

//***************************************************************************
//
// OPERATION : Merge one manifest section: incoming items replace matching
//             existing items in place, and new items are appended.
//
//             Nothing already in the package is removed.
//
// I/P       : AOld : TJSONArray - Section in the existing package, or nil.
//
//             ANew : TJSONArray - Section built from this library.
//
//             ASection : string - Section name.
//
// O/P       : TJSONArray - New merged array (caller owns it).
//
//***************************************************************************
function MergeItems(AOld, ANew: TJSONArray;
  const ASection: string): TJSONArray;
var
  newIndex: TDictionary<string, Integer>;
  used: TDictionary<string, Boolean>;
  key: string;
  idx: Integer;
  i: Integer;

begin
  Result := TJSONArray.Create;
  newIndex := TDictionary<string, Integer>.Create;
  used := TDictionary<string, Boolean>.Create;
  try
    try
      for i := 0 to ANew.Count - 1 do
      begin
        key := ItemKey(ANew.Items[i], ASection);
        if key <> '' then
        begin
          newIndex.AddOrSetValue(key, i);
        end; // if
      end; // for

      if AOld <> nil then
      begin
        for i := 0 to AOld.Count - 1 do
        begin
          key := ItemKey(AOld.Items[i], ASection);
          if (key <> '') and newIndex.TryGetValue(key, idx) then
          begin
            if not used.ContainsKey(key) then
            begin
              Result.AddElement(TJSONValue(ANew.Items[idx].Clone));
              used.Add(key, True);
            end; // if
          end // if
          else
          begin
            Result.AddElement(TJSONValue(AOld.Items[i].Clone));
          end; // else
        end; // for
      end; // if

      for i := 0 to ANew.Count - 1 do
      begin
        key := ItemKey(ANew.Items[i], ASection);
        if (key = '') or not used.ContainsKey(key) then
        begin
          Result.AddElement(TJSONValue(ANew.Items[i].Clone));
        end; // if
      end; // for
    except
      Result.Free;
      raise;
    end; // try
  finally
    used.Free;
    newIndex.Free;
  end; // try
end; // MergeItems

//***************************************************************************
//
// OPERATION : Make a zip entry name unique among names already used.
//
// I/P       : AName : string - Preferred entry name.
//
//             AUsed : TDictionary<string, Boolean> - Names in use.
//
// O/P       : string - AName, or AName with " (2)", " (3)"... before the
//             extension.
//
//***************************************************************************
function UniqueEntryName(const AName: string;
  AUsed: TDictionary<string, Boolean>): string;
var
  dotPos: Integer;
  slashPos: Integer;
  baseName: string;
  ext: string;
  n: Integer;

begin
  Result := AName;
  if not AUsed.ContainsKey(LowerCase(Result)) then
  begin
    Exit;
  end; // if

  dotPos := AName.LastIndexOf('.');
  slashPos := AName.LastIndexOf('/');
  if dotPos > slashPos then
  begin
    baseName := AName.Substring(0, dotPos);
    ext := AName.Substring(dotPos);
  end // if
  else
  begin
    baseName := AName;
    ext := '';
  end; // else

  n := 2;
  repeat
    Result := Format('%s (%d)%s', [baseName, n, ext]);
    Inc(n);
  until not AUsed.ContainsKey(LowerCase(Result));
end; // UniqueEntryName

//***************************************************************************
//
// OPERATION : Replace (or add) a string field on a manifest item.
//
// I/P       : AObject : TJSONObject - Item to update.
//
//             AName : string - Field name.
//
//             AValue : string - New value.
//
// O/P       : None
//
//***************************************************************************
procedure SetText(AObject: TJSONObject; const AName, AValue: string);
begin
  AObject.RemovePair(AName).Free;
  AddText(AObject, AName, AValue);
end; // SetText

//***************************************************************************
//
// OPERATION : Open an existing package and read its manifest and entry
//             names.
//
// I/P       : AFileName : string - Existing .pdl file.
//
//             AEntries : TDictionary<string, Boolean> - Filled with the
//             lower-case names of every file entry except the manifest.
//
// O/P       : TJSONObject - Parsed manifest (caller owns it).
//
//***************************************************************************
function ReadPackageManifest(const AFileName: string;
  AEntries: TDictionary<string, Boolean>): TJSONObject;
var
  zip: TZipFile;
  names: TArray<string>;
  bytes: TBytes;
  text: string;
  value: TJSONValue;
  idx: Integer;
  i: Integer;
  version: Integer;

begin
  zip := TZipFile.Create;
  try
    zip.Open(AFileName, zmRead);
    names := zip.FileNames;
    idx := -1;
    for i := 0 to High(names) do
    begin
      if SameText(names[i], CManifestName) then
      begin
        idx := i;
      end // if
      else
      begin
        AEntries.AddOrSetValue(LowerCase(names[i]), True);
      end; // else
    end; // for

    if idx < 0 then
    begin
      raise Exception.Create('This file is not a ' + DISPLAY_NAME +
        ' package (manifest.json is missing).');
    end; // if

    zip.Read(idx, bytes);
    zip.Close;
  finally
    zip.Free;
  end; // try

  text := TEncoding.UTF8.GetString(bytes);
  if text.StartsWith(#$FEFF) then
  begin
    text := text.Substring(1);
  end; // if

  value := TJSONObject.ParseJSONValue(text);
  if not (value is TJSONObject) then
  begin
    value.Free;
    raise Exception.Create('The package manifest could not be read.');
  end; // if
  Result := TJSONObject(value);

  try
    if JsonText(Result, 'format') <> 'pdl' then
    begin
      raise Exception.Create('This file is not a ' + DISPLAY_NAME +
        ' package.');
    end; // if

    version := StrToIntDef(JsonText(Result, 'formatVersion'), 0);
    if version > CFormatVersion then
    begin
      raise Exception.Create('This package was written by a newer version ' +
        'of ' + DISPLAY_NAME + ' and cannot be changed by this version.' +
        sLineBreak + 'Export to a new package instead.');
    end; // if
  except
    Result.Free;
    raise;
  end; // try
end; // ReadPackageManifest

//***************************************************************************
//
// OPERATION : Find the zip entry that already holds a file in the existing
//             package.
//
//             Uses the item's "file" field. Packages written before that
//             field existed stored relative paths as <prefix>/<path>, so
//             that name is tried as well.
//
// I/P       : AOld : TJSONArray - 'scores' or 'audio' in the existing
//             package, or nil.
//
//             AHash : string - File hash.
//
//             APrefix : string - 'pdf' or 'audio'.
//
//             AEntries : TDictionary<string, Boolean> - Lower-case entry
//             names in the existing package.
//
// O/P       : string - Existing entry name, or '' when the file is not in
//             the package.
//
//***************************************************************************
function ExistingEntry(AOld: TJSONArray; const AHash, APrefix: string;
  AEntries: TDictionary<string, Boolean>): string;
var
  obj: TJSONObject;
  candidate: string;
  i: Integer;

begin
  Result := '';
  if AOld = nil then
  begin
    Exit;
  end; // if

  for i := 0 to AOld.Count - 1 do
  begin
    if not (AOld.Items[i] is TJSONObject) then
    begin
      Continue;
    end; // if
    obj := TJSONObject(AOld.Items[i]);
    if JsonText(obj, 'hash') <> AHash then
    begin
      Continue;
    end; // if

    candidate := JsonText(obj, 'file');
    if (candidate <> '') and AEntries.ContainsKey(LowerCase(candidate)) then
    begin
      Result := candidate;
      Exit;
    end; // if

    candidate := APrefix + '/' + JsonText(obj, 'path');
    if AEntries.ContainsKey(LowerCase(candidate)) then
    begin
      Result := candidate;
      Exit;
    end; // if
  end; // for
end; // ExistingEntry

//***************************************************************************
//
// OPERATION : Decide which incoming files go into an existing package and
//             under which entry names.
//
//             A file already in the package (same hash) is not copied
//             again; the incoming item points at the existing entry. A new
//             file whose name is taken by a different file gets a
//             " (2)" style name.
//
// I/P       : AOld : TJSONArray - Section in the existing package, or nil.
//
//             ANew : TJSONArray - Incoming 'scores' or 'audio' section.
//
//             APrefix : string - 'pdf' or 'audio'.
//
//             AFiles : TList<TPackedFile> - Incoming files; entry names
//             are updated in place.
//
//             AUsed : TDictionary<string, Boolean> - Lower-case entry
//             names in use; new names are added.
//
//             ASkip : TDictionary<string, Boolean> - Receives the hashes
//             of files that are already in the package.
//
// O/P       : None
//
//***************************************************************************
procedure ResolveFileEntries(AOld, ANew: TJSONArray; const APrefix: string;
  AFiles: TList<TPackedFile>; AUsed, ASkip: TDictionary<string, Boolean>);
var
  obj: TJSONObject;
  hash: string;
  existing: string;
  packedFile: TPackedFile;
  i: Integer;
  f: Integer;

begin
  for i := 0 to ANew.Count - 1 do
  begin
    if not (ANew.Items[i] is TJSONObject) then
    begin
      Continue;
    end; // if
    obj := TJSONObject(ANew.Items[i]);
    hash := JsonText(obj, 'hash');
    if hash = '' then
    begin
      Continue;
    end; // if

    existing := ExistingEntry(AOld, hash, APrefix, AUsed);
    if existing <> '' then
    begin
      SetText(obj, 'file', existing);
      ASkip.AddOrSetValue(hash, True);
      Continue;
    end; // if

    for f := 0 to AFiles.Count - 1 do
    begin
      if AFiles[f].Hash = hash then
      begin
        packedFile := AFiles[f];
        packedFile.ZipName := UniqueEntryName(packedFile.ZipName, AUsed);
        AFiles[f] := packedFile;
        AUsed.AddOrSetValue(LowerCase(packedFile.ZipName), True);
        SetText(obj, 'file', packedFile.ZipName);
        Break;
      end; // if
    end; // for
  end; // for
end; // ResolveFileEntries

//***************************************************************************
//
// OPERATION : Describe the incoming items that are already in the package.
//
// I/P       : AScores, AAudio, ASets : Integer - Counts already present.
//
// O/P       : string - Warning text, or '' when nothing is duplicated.
//
//***************************************************************************
function DuplicateWarning(AScores, AAudio, ASets: Integer): string;
var
  parts: TList<string>;
  i: Integer;

begin
  Result := '';
  parts := TList<string>.Create;
  try
    if AScores = 1 then
    begin
      parts.Add('1 score');
    end // if
    else if AScores > 1 then
    begin
      parts.Add(Format('%d scores', [AScores]));
    end; // else if
    if AAudio = 1 then
    begin
      parts.Add('1 audio file');
    end // if
    else if AAudio > 1 then
    begin
      parts.Add(Format('%d audio files', [AAudio]));
    end; // else if
    if ASets = 1 then
    begin
      parts.Add('1 set');
    end // if
    else if ASets > 1 then
    begin
      parts.Add(Format('%d sets', [ASets]));
    end; // else if

    if parts.Count = 0 then
    begin
      Exit;
    end; // if

    for i := 0 to parts.Count - 1 do
    begin
      if i > 0 then
      begin
        if i = parts.Count - 1 then
        begin
          Result := Result + ' and ';
        end // if
        else
        begin
          Result := Result + ', ';
        end; // else
      end; // if
      Result := Result + parts[i];
    end; // for

    if AScores + AAudio + ASets = 1 then
    begin
      Result := Result + ' is already in this package. Its details';
    end // if
    else
    begin
      Result := Result + ' are already in this package. Their details';
    end; // else
    Result := Result + ' will be replaced with the current ones from this ' +
      'library.';
  finally
    parts.Free;
  end; // try
end; // DuplicateWarning

//***************************************************************************
//
// OPERATION : Copy every entry except the manifest from one zip to another.
//
// I/P       : ASourceFile : string - Existing package.
//
//             ATarget : TZipFile - Zip open for writing.
//
// O/P       : None
//
//***************************************************************************
procedure CopyPackageEntries(const ASourceFile: string; ATarget: TZipFile);
var
  source: TZipFile;
  names: TArray<string>;
  bytes: TBytes;
  i: Integer;

begin
  source := TZipFile.Create;
  try
    source.Open(ASourceFile, zmRead);
    names := source.FileNames;
    for i := 0 to High(names) do
    begin
      if not SameText(names[i], CManifestName) then
      begin
        source.Read(i, bytes);
        ATarget.Add(bytes, names[i]);
      end; // if
    end; // for
    source.Close;
  finally
    source.Free;
  end; // try
end; // CopyPackageEntries

//***************************************************************************
//
// OPERATION : Replace (or add) one pair on a JSON object.
//
// I/P       : AObject : TJSONObject - Object to update.
//
//             AName : string - Pair name.
//
//             AValue : TJSONValue - New value (AObject takes ownership).
//
// O/P       : None
//
//***************************************************************************
procedure ReplacePair(AObject: TJSONObject; const AName: string;
  AValue: TJSONValue);
begin
  AObject.RemovePair(AName).Free;
  AObject.AddPair(AName, AValue);
end; // ReplacePair

//***************************************************************************
//
// OPERATION : Write the ticked catalogue ids to a new .pdl package, or add
//             them to an existing one.
//
//             The package always includes files, catalogue details and,
//             for PDFs, annotations. Linked audio travels with PDFs and
//             sets. An audio export includes the audio files and their
//             link records.
//
//             When adding, items already in the package (scores and audio
//             by hash, links by score + audio hash, sets by source library
//             and set id) are replaced with the current details after the
//             user confirms; everything else in the package is kept. A file
//             already in the package is not copied again. The package is
//             rebuilt in a temporary file, so a failure leaves the original
//             untouched.
//
// I/P       : AFileName : string - Package path.
//
//             AKind : TExportKind - Scores, audio or sets.
//
//             AIds : TArray<Int64> - Ticked catalogue ids.
//
//             AAddToExisting : Boolean - True to add to AFileName, which
//             must exist; False to create it, which must not exist.
//
//             AConfirmReplace : TFunc<string, Boolean> - Asked, with a
//             description, when incoming items are already in the package.
//             nil replaces without asking.
//
// O/P       : Boolean - True when the package was written; False when the
//             user declined to replace existing items.
//
//***************************************************************************
function WriteExportPackage(const AFileName: string; AKind: TExportKind;
  const AIds: TArray<Int64>; AAddToExisting: Boolean;
  AConfirmReplace: TFunc<string, Boolean>): Boolean;
var
  pdfRoot: string;
  audioRoot: string;
  scores: TJSONArray;
  audio: TJSONArray;
  links: TJSONArray;
  sets: TJSONArray;
  exportRuns: TJSONArray;
  exportRun: TJSONObject;
  manifest: TJSONObject;
  files: TList<TPackedFile>;
  seenScores: TDictionary<string, Boolean>;
  seenAudio: TDictionary<string, Boolean>;
  seenLinks: TDictionary<string, Boolean>;
  usedEntries: TDictionary<string, Boolean>;
  skipFiles: TDictionary<string, Boolean>;
  zip: TZipFile;
  tempFile: string;
  oldFile: string;
  warning: string;
  i: Integer;
  sourceName: string;
  stamp: string;
  arraysInManifest: Boolean;

begin
  Result := False;
  if Length(AIds) = 0 then
  begin
    raise Exception.Create('Select at least one item to export.');
  end; // if

  if AAddToExisting and not TFile.Exists(AFileName) then
  begin
    raise Exception.Create('The package file no longer exists.');
  end; // if
  if not AAddToExisting and TFile.Exists(AFileName) then
  begin
    raise Exception.Create('The package file already exists.');
  end; // if

  // Export identifies files by the stored hash, so refresh path and hash
  // first. A replaced or moved file would otherwise be packed under the
  // old hash.
  CheckCatalogueFiles;

  pdfRoot := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  audioRoot := progConfig.ReadString('Files', 'Audio Dir',
    TPath.GetDocumentsPath);

  scores := TJSONArray.Create;
  audio := TJSONArray.Create;
  links := TJSONArray.Create;
  sets := TJSONArray.Create;
  files := TList<TPackedFile>.Create;
  seenScores := TDictionary<string, Boolean>.Create;
  seenAudio := TDictionary<string, Boolean>.Create;
  seenLinks := TDictionary<string, Boolean>.Create;
  usedEntries := TDictionary<string, Boolean>.Create;
  skipFiles := TDictionary<string, Boolean>.Create;
  manifest := nil;
  arraysInManifest := False;
  tempFile := AFileName + '.tmp';
  oldFile := AFileName + '.old.tmp';
  try
    try
      for i := 0 to High(AIds) do
      begin
        case AKind of
          ekScores:
            begin
              AddScoreById(AIds[i], pdfRoot, audioRoot, scores, audio, links,
                files, seenScores, seenAudio, seenLinks);
            end; // ekScores
          ekAudio:
            begin
              AddAudioById(AIds[i], audioRoot, audio, links, files,
                seenAudio, seenLinks);
            end; // ekAudio
          ekSets:
            begin
              AddSetById(AIds[i], pdfRoot, audioRoot, scores, audio, links,
                sets, files, seenScores, seenAudio, seenLinks);
            end; // ekSets
        end; // case
      end; // for

      case AKind of
        ekScores:
          begin
            sourceName := 'Manage Scores';
          end; // ekScores
        ekAudio:
          begin
            sourceName := 'Manage Audio';
          end; // ekAudio
      else
        begin
          sourceName := 'Manage Sets';
        end; // else
      end; // case

      stamp := DateToISO8601(TTimeZone.Local.ToUniversalTime(Now), True);

      if AAddToExisting then
      begin
        manifest := ReadPackageManifest(AFileName, usedEntries);

        warning := DuplicateWarning(
          CountExisting(ManifestArray(manifest, 'scores'), scores, 'scores'),
          CountExisting(ManifestArray(manifest, 'audio'), audio, 'audio'),
          CountExisting(ManifestArray(manifest, 'sets'), sets, 'sets'));
        if (warning <> '') and Assigned(AConfirmReplace) and
           not AConfirmReplace(warning) then
        begin
          Exit;
        end; // if

        ResolveFileEntries(ManifestArray(manifest, 'scores'), scores,
          CScorePrefix, files, usedEntries, skipFiles);
        ResolveFileEntries(ManifestArray(manifest, 'audio'), audio,
          CAudioPrefix, files, usedEntries, skipFiles);

        ReplacePair(manifest, 'scores',
          MergeItems(ManifestArray(manifest, 'scores'), scores, 'scores'));
        ReplacePair(manifest, 'audio',
          MergeItems(ManifestArray(manifest, 'audio'), audio, 'audio'));
        ReplacePair(manifest, 'links',
          MergeItems(ManifestArray(manifest, 'links'), links, 'links'));
        ReplacePair(manifest, 'sets',
          MergeItems(ManifestArray(manifest, 'sets'), sets, 'sets'));

        exportRuns := ManifestArray(manifest, 'exports');
        if exportRuns = nil then
        begin
          exportRuns := TJSONArray.Create;
          ReplacePair(manifest, 'exports', exportRuns);
        end; // if

        ReplacePair(manifest, 'formatVersion',
          TJSONNumber.Create(CFormatVersion));
        ReplacePair(manifest, 'appName', TJSONString.Create(DISPLAY_NAME));
        ReplacePair(manifest, 'appVersion',
          TJSONString.Create(GetApplicationVersion(True)));
        ReplacePair(manifest, 'modified', TJSONString.Create(stamp));
        if not (manifest.GetValue('library') is TJSONObject) then
        begin
          ReplacePair(manifest, 'library', LibraryObject);
        end; // if
      end // if
      else
      begin
        exportRuns := TJSONArray.Create;
        manifest := TJSONObject.Create;
        manifest.AddPair('format', 'pdl');
        manifest.AddPair('formatVersion', TJSONNumber.Create(CFormatVersion));
        manifest.AddPair('appName', DISPLAY_NAME);
        manifest.AddPair('appVersion', GetApplicationVersion(True));
        manifest.AddPair('library', LibraryObject);
        manifest.AddPair('created', stamp);
        manifest.AddPair('modified', stamp);
        manifest.AddPair('exports', exportRuns);
        manifest.AddPair('scores', scores);
        manifest.AddPair('audio', audio);
        manifest.AddPair('links', links);
        manifest.AddPair('sets', sets);
        arraysInManifest := True;
      end; // else

      exportRun := TJSONObject.Create;
      exportRun.AddPair('date', stamp);
      exportRun.AddPair('source', sourceName);
      exportRun.AddPair('library', LibraryObject);
      exportRuns.AddElement(exportRun);

      if TFile.Exists(tempFile) then
      begin
        TFile.Delete(tempFile);
      end; // if

      zip := TZipFile.Create;
      try
        zip.Open(tempFile, zmWrite);
        zip.Add(TEncoding.UTF8.GetBytes(manifest.ToJSON), CManifestName);
        if AAddToExisting then
        begin
          CopyPackageEntries(AFileName, zip);
        end; // if
        for i := 0 to files.Count - 1 do
        begin
          if not skipFiles.ContainsKey(files[i].Hash) then
          begin
            zip.Add(files[i].FullPath, files[i].ZipName);
          end; // if
        end; // for
        zip.Close;
      finally
        zip.Free;
      end; // try

      if AAddToExisting then
      begin
        if TFile.Exists(oldFile) then
        begin
          TFile.Delete(oldFile);
        end; // if
        TFile.Move(AFileName, oldFile);
        try
          TFile.Move(tempFile, AFileName);
        except
          TFile.Move(oldFile, AFileName);
          raise;
        end; // try
        TFile.Delete(oldFile);
      end // if
      else
      begin
        if TFile.Exists(AFileName) then
        begin
          raise Exception.Create('The package file already exists.');
        end; // if
        TFile.Move(tempFile, AFileName);
      end; // else
      Result := True;
    except
      if TFile.Exists(tempFile) then
      begin
        TFile.Delete(tempFile);
      end; // if
      raise;
    end; // try
  finally
    manifest.Free;
    if not arraysInManifest then
    begin
      scores.Free;
      audio.Free;
      links.Free;
      sets.Free;
    end; // if
    skipFiles.Free;
    usedEntries.Free;
    seenLinks.Free;
    seenAudio.Free;
    seenScores.Free;
    files.Free;
  end; // try
end; // WriteExportPackage

end. // Pdl.Package
