unit Export.Package;

//  Write a new .pdl export package: a zip file holding manifest.json plus
//  the selected PDF and audio files. Database ids are never written.

interface

uses
  System.SysUtils;

type
  TExportKind = (ekScores, ekAudio, ekSets);

procedure WriteExportPackage(const AFileName: string; AKind: TExportKind;
  const AIds: TArray<Int64>);

implementation

uses
  System.Classes, System.IOUtils, System.JSON, System.Zip,
  System.Generics.Collections, System.DateUtils,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Constants, Configuration, Data, App_Ops;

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
// OPERATION : Build the path used inside the zip for a catalogue file.
//
//             Files under the configured folder keep their relative path.
//             Any other file is stored under Imported/.
//
// I/P       : APrefix : string - 'pdf' or 'audio'.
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
var
  relativePath: string;
  fullBase: string;

begin
  relativePath := AStored;
  if not TPath.IsRelativePath(AStored) then
  begin
    fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARoot));
    if AFullPath.StartsWith(fullBase, True) then
    begin
      relativePath := AFullPath.Substring(fullBase.Length);
    end // if
    else
    begin
      relativePath := 'Imported/' + TPath.GetFileName(AFullPath);
    end; // else
  end; // if

  relativePath := StringReplace(relativePath, '\', '/', [rfReplaceAll]);
  Result := APrefix + '/' + relativePath;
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
// OPERATION : Remember a file that must be copied into the package.
//
// I/P       : AFiles : TList<TPackedFile> - Files collected so far.
//
//             ASeen : TDictionary<string, Boolean> - Hashes already added.
//
//             APrefix, ARoot, AStored, AHash : file identity and location.
//
// O/P       : None
//
//***************************************************************************
procedure RememberFile(AFiles: TList<TPackedFile>;
  ASeen: TDictionary<string, Boolean>;
  const APrefix, ARoot, AStored, AHash: string);
var
  packedFile: TPackedFile;

begin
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
end; // RememberFile

//***************************************************************************
//
// OPERATION : Build the JSON object for one score, including annotations.
//
// I/P       : AQuery : TFDQuery - Query positioned on the score row.
//
// O/P       : TJSONObject - Score metadata.
//
//***************************************************************************
function ScoreObject(AQuery: TFDQuery): TJSONObject;
var
  annotations: TJSONValue;
  pageCount: Integer;

begin
  Result := TJSONObject.Create;
  Result.AddPair('hash', FieldText(AQuery, 'fileHash'));
  Result.AddPair('path',
    StringReplace(FieldText(AQuery, 'path'), '\', '/', [rfReplaceAll]));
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
// O/P       : TJSONObject - Audio metadata.
//
//***************************************************************************
function AudioObject(AQuery: TFDQuery): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('hash', FieldText(AQuery, 'fileHash'));
  Result.AddPair('path',
    StringReplace(FieldText(AQuery, 'path'), '\', '/', [rfReplaceAll]));
  Result.AddPair('fileIncluded', TJSONBool.Create(True));
  Result.AddPair('title', FieldText(AQuery, 'title'));
  AddText(Result, 'alternateTitle', FieldText(AQuery, 'alternateTitle'));
  AddText(Result, 'performer', FieldText(AQuery, 'performer'));
  Result.AddPair('chanter',
    TJSONBool.Create(AQuery.FieldByName('chanter').AsInteger = 1));
  Result.AddPair('bagpipes',
    TJSONBool.Create(AQuery.FieldByName('bagpipes').AsInteger = 1));
  Result.AddPair('drums',
    TJSONBool.Create(AQuery.FieldByName('drums').AsInteger = 1));
  Result.AddPair('harmonies',
    TJSONBool.Create(AQuery.FieldByName('harmonies').AsInteger = 1));
  Result.AddPair('otherInstruments',
    TJSONBool.Create(AQuery.FieldByName('otherInstruments').AsInteger = 1));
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
    AAudio.AddElement(AudioObject(ALinkQuery));
    RememberFile(AFiles, ASeenAudio, 'audio', AAudioRoot,
      FieldText(ALinkQuery, 'path'), audioHash);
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
      AScores.AddElement(ScoreObject(q));
      RememberFile(AFiles, ASeenScores, 'pdf', APdfRoot,
        FieldText(q, 'path'), scoreHash);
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
      AAudio.AddElement(AudioObject(q));
      RememberFile(AFiles, ASeenAudio, 'audio', AAudioRoot,
        FieldText(q, 'path'), audioHash);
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
    q.SQL.Text := 'SELECT id, name, notes FROM sets WHERE id = :id';
    q.ParamByName('id').AsLargeInt := ASetId;
    q.Open;
    if q.Eof then
    begin
      raise Exception.Create('A selected set is no longer in the catalogue.');
    end; // if

    setObj := TJSONObject.Create;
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
// OPERATION : Write a new .pdl package for the ticked catalogue ids.
//
//             The package always includes files, catalogue details and,
//             for PDFs, annotations. Linked audio travels with PDFs and
//             sets. An audio export includes the audio files and their
//             link records.
//
// I/P       : AFileName : string - New package path.
//
//             AKind : TExportKind - Scores, audio or sets.
//
//             AIds : TArray<Int64> - Ticked catalogue ids.
//
// O/P       : None
//
//***************************************************************************
procedure WriteExportPackage(const AFileName: string; AKind: TExportKind;
  const AIds: TArray<Int64>);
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
  zip: TZipFile;
  tempFile: string;
  manifestFile: string;
  i: Integer;
  sourceName: string;
  stamp: string;
  manifestOwned: Boolean;

begin
  if Length(AIds) = 0 then
  begin
    raise Exception.Create('Select at least one item to export.');
  end; // if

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
  manifest := nil;
  manifestOwned := False;
  tempFile := AFileName + '.tmp';
  manifestFile := AFileName + '.manifest.tmp';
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
      exportRun := TJSONObject.Create;
      exportRun.AddPair('date', stamp);
      exportRun.AddPair('source', sourceName);
      exportRuns := TJSONArray.Create;
      exportRuns.AddElement(exportRun);

      manifest := TJSONObject.Create;
      manifestOwned := True;
      manifest.AddPair('format', 'pdl');
      manifest.AddPair('formatVersion', TJSONNumber.Create(1));
      manifest.AddPair('appName', DISPLAY_NAME);
      manifest.AddPair('appVersion', GetApplicationVersion(True));
      manifest.AddPair('created', stamp);
      manifest.AddPair('modified', stamp);
      manifest.AddPair('exports', exportRuns);
      manifest.AddPair('scores', scores);
      manifest.AddPair('audio', audio);
      manifest.AddPair('links', links);
      manifest.AddPair('sets', sets);

      TFile.WriteAllText(manifestFile, manifest.ToJSON, TEncoding.UTF8);

      if TFile.Exists(tempFile) then
      begin
        TFile.Delete(tempFile);
      end; // if

      zip := TZipFile.Create;
      try
        zip.Open(tempFile, zmWrite);
        zip.Add(manifestFile, 'manifest.json');
        for i := 0 to files.Count - 1 do
        begin
          zip.Add(files[i].FullPath, files[i].ZipName);
        end; // for
        zip.Close;
      finally
        zip.Free;
      end; // try

      if TFile.Exists(AFileName) then
      begin
        raise Exception.Create('The package file already exists.');
      end; // if
      TFile.Move(tempFile, AFileName);
    except
      if TFile.Exists(tempFile) then
      begin
        TFile.Delete(tempFile);
      end; // if
      raise;
    end; // try
  finally
    if TFile.Exists(manifestFile) then
    begin
      TFile.Delete(manifestFile);
    end; // if
    if manifestOwned then
    begin
      manifest.Free;
    end // if
    else
    begin
      scores.Free;
      audio.Free;
      links.Free;
      sets.Free;
    end; // else
    seenLinks.Free;
    seenAudio.Free;
    seenScores.Free;
    files.Free;
  end; // try
end; // WriteExportPackage

end. // Export.Package
