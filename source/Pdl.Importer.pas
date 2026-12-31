unit Pdl.Importer;

//  Read a .pdl package and import its scores, audio, links and sets into
//  the catalogue (see docs\Import-Export.md).
//
//  Identity: scores and audio by file hash, links by score hash + audio
//  hash, sets by GUID. Nothing is written until everything has been
//  prepared: database changes run in one transaction, files are extracted
//  to a temporary folder and moved into place just before the commit. Any
//  failure (or the user cancelling) rolls back and leaves no new files.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.JSON,
  System.Zip;

type
  TImportDetailsMode = (idmAsk, idmKeepMine, idmUseIncoming);
  TImportAnnotationMode = (iamAsk, iamIgnore, iamAdd, iamReplace);

  TImportOptions = record
    Details: TImportDetailsMode;
    Annotations: TImportAnnotationMode;
    ReplacePageTurns: Boolean;
  end; // TImportOptions

  // Shows ATitle/AText with one button per entry of AButtons. Returns the
  // index of the pressed button, or -1 when the dialog was dismissed.
  TImportPrompt = reference to function(const ATitle, AText: string;
    const AButtons: TArray<string>): Integer;

  EImportCancelled = class(Exception);

  TPdlImporter = class
  private
    FFileName: string;
    FManifest: TJSONObject;
    FEntries: TDictionary<string, string>;
    FZip: TZipFile;
    FTemp: string;
    FTempCount: Integer;
    FScoreRoot: string;
    FAudioRoot: string;
    FOptions: TImportOptions;
    FPrompt: TImportPrompt;
    FDetailsSticky: Integer;
    FAnnotationSticky: Integer;
    FMoveFrom: TStringList;
    FMoveTo: TStringList;
    FMoved: TStringList;
    FCounts: TDictionary<string, Integer>;
    FNotes: TStringList;
    FProblems: TStringList;
    procedure CheckIntegrity;
    procedure Bump(const AKey: string);
    procedure Note(const ALine: string);
    function FileInPackage(AObject: TJSONObject): Boolean;
    function ExtractEntry(const AEntry, AHash: string): string;
    procedure ScheduleMove(const ATemp, ATarget: string);
    function TargetTaken(const APath: string): Boolean;
    procedure MovePendingFiles;
    procedure UndoMovedFiles;
    function Ask(const ATitle, AText: string;
      const AButtons: TArray<string>): Integer;
    function ResolveDetails(const AWhat, AName: string;
      AChanges: TList<TObject>): Boolean;
    procedure ImportFileItems(const ASection: string; AIsScore: Boolean);
    procedure UpdateExisting(const ATable, ARoot: string; AIsScore: Boolean;
      AObject: TJSONObject; const AHash: string);
    procedure InsertNew(const ATable, ARoot: string; AIsScore: Boolean;
      AObject: TJSONObject; const AHash: string);
    procedure ImportAnnotations(AScoreId: Int64; const ATitle, AMine: string;
      AObject: TJSONObject);
    procedure ImportLinks;
    procedure ImportPageTurns(ALinkId: Int64; ATurns: TJSONArray);
    procedure ImportSets;
    procedure InsertSetItems(ASetId: Int64; AItems: TJSONArray);
    function ItemStatus(const ASection: string; AIsScore: Boolean;
      AObject: TJSONObject): string;
    function SetStatus(AObject: TJSONObject): string;
    function TitleForHash(const ASection, AHash: string): string;
    function BuildReport: string;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    function Describe: string;
    function Run(const AOptions: TImportOptions;
      APrompt: TImportPrompt): string;
    function IsDamaged: Boolean;
    property FileName: string read FFileName;
  end; // TPdlImporter

implementation

uses
  System.IOUtils, System.DateUtils, System.Math,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Constants, Configuration, Data, Catalogue.Files, App_Ops, Hash_Ops,
  Score.Annotations;

const
  CFormatVersion = 1;
  CManifestName = 'manifest.json';

type
  TFieldKind = (fkText, fkGenre, fkFlag, fkPageCount);

  TFieldChange = class
  public
    Caption: string;
    Column: string;
    Mine: string;
    Incoming: string;
    Kind: TFieldKind;
    Fill: Boolean;
  end; // TFieldChange

  TAnnotationState = (asNothing, asApply, asSame, asDiffer);

//***************************************************************************
//
// OPERATION : Read a manifest value as text.
//
// I/P       : AObject : TJSONObject - Manifest item (may be nil).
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
// OPERATION : Read a manifest value as a boolean.
//
// I/P       : AObject : TJSONObject - Manifest item.
//
//             AName : string - Field name.
//
// O/P       : Boolean - True only for a JSON true.
//
//***************************************************************************
function JsonBool(AObject: TJSONObject; const AName: string): Boolean;
begin
  Result := SameText(JsonText(AObject, AName), 'true');
end; // JsonBool

//***************************************************************************
//
// OPERATION : Return a manifest array field.
//
// I/P       : AObject : TJSONObject - Manifest item.
//
//             AName : string - Field name.
//
// O/P       : TJSONArray - The array, or nil when missing or not an array.
//
//***************************************************************************
function JsonArray(AObject: TJSONObject; const AName: string): TJSONArray;
var
  value: TJSONValue;

begin
  Result := nil;
  if AObject = nil then
  begin
    Exit;
  end; // if

  value := AObject.GetValue(AName);
  if value is TJSONArray then
  begin
    Result := TJSONArray(value);
  end; // if
end; // JsonArray

//***************************************************************************
//
// OPERATION : Return a manifest object field.
//
// I/P       : AObject : TJSONObject - Manifest item.
//
//             AName : string - Field name.
//
// O/P       : TJSONObject - The object, or nil when missing.
//
//***************************************************************************
function JsonObjectOf(AObject: TJSONObject; const AName: string): TJSONObject;
var
  value: TJSONValue;

begin
  Result := nil;
  if AObject = nil then
  begin
    Exit;
  end; // if

  value := AObject.GetValue(AName);
  if value is TJSONObject then
  begin
    Result := TJSONObject(value);
  end; // if
end; // JsonObjectOf

//***************************************************************************
//
// OPERATION : Check a package-supplied relative path is safe to use under
//             a local folder (no drive, no rooted path, no "..").
//
// I/P       : APath : string - Path from the manifest or a zip entry.
//
// O/P       : string - The path with '/' separators, or '' when unsafe.
//
//***************************************************************************
function SafeRelativePath(const APath: string): string;
var
  text: string;
  parts: TArray<string>;
  i: Integer;

begin
  Result := '';
  text := StringReplace(Trim(APath), '\', '/', [rfReplaceAll]);
  if (text = '') or text.StartsWith('/') or (Pos(':', text) > 0) then
  begin
    Exit;
  end; // if

  parts := text.Split(['/']);
  for i := 0 to High(parts) do
  begin
    if (parts[i] = '') or (parts[i] = '.') or (parts[i] = '..') or
       (not TPath.HasValidFileNameChars(parts[i], False)) then
    begin
      Exit;
    end; // if
  end; // for

  Result := text;
end; // SafeRelativePath

//***************************************************************************
//
// OPERATION : Convert a '/' relative path to the local path style.
//
// I/P       : ARelative : string - Relative path with '/' separators.
//
// O/P       : string - Relative path using the local separator.
//
//***************************************************************************
function LocalRelative(const ARelative: string): string;
begin
  Result := StringReplace(ARelative, '/', PathDelim, [rfReplaceAll]);
end; // LocalRelative

//***************************************************************************
//
// OPERATION : Resolve a stored catalogue path to a full file path.
//
// I/P       : ARoot : string - Configured Score or Audio folder.
//
//             AStored : string - Path stored in the database.
//
// O/P       : string - Absolute path.
//
//***************************************************************************
function ResolveStored(const ARoot, AStored: string): string;
begin
  if TPath.IsRelativePath(AStored) then
  begin
    Result := TPath.Combine(ARoot, AStored);
  end // if
  else
  begin
    Result := AStored;
  end; // else
end; // ResolveStored

//***************************************************************************
//
// OPERATION : Map a genre name to its stored id.
//
// I/P       : AName : string - Genre name from the manifest.
//
// O/P       : Integer - TUNE_TYPES id, or 0 (Other) when unknown or blank.
//
//***************************************************************************
function GenreIdFromName(const AName: string): Integer;
var
  n: Integer;

begin
  Result := 0;
  for n := Low(TUNE_TYPES) to High(TUNE_TYPES) do
  begin
    if SameText(TUNE_TYPES[n].name, Trim(AName)) then
    begin
      Result := Ord(TUNE_TYPES[n].id);
      Exit;
    end; // if
  end; // for
end; // GenreIdFromName

//***************************************************************************
//
// OPERATION : Map a stored genre id to its display name.
//
// I/P       : AId : Integer - scores.genre value.
//
// O/P       : string - Genre name, or '' for Other/unknown.
//
//***************************************************************************
function GenreNameFromId(const AId: Integer): string;
var
  n: Integer;

begin
  Result := '';
  if AId = 0 then
  begin
    Exit;
  end; // if

  for n := Low(TUNE_TYPES) to High(TUNE_TYPES) do
  begin
    if Ord(TUNE_TYPES[n].id) = AId then
    begin
      Result := TUNE_TYPES[n].name;
      Exit;
    end; // if
  end; // for
end; // GenreNameFromId

//***************************************************************************
//
// OPERATION : Read a query field as text, or '' when null.
//
// I/P       : AQuery : TFDQuery - Open query.
//
//             AName : string - Field name.
//
// O/P       : string - Field text.
//
//***************************************************************************
function FieldStr(AQuery: TFDQuery; const AName: string): string;
begin
  if AQuery.FieldByName(AName).IsNull then
  begin
    Result := '';
  end // if
  else
  begin
    Result := AQuery.FieldByName(AName).AsString;
  end; // else
end; // FieldStr

//***************************************************************************
//
// OPERATION : Create a query on the catalogue connection.
//
// I/P       : ASql : string - Parameterised SQL.
//
// O/P       : TFDQuery - Caller frees it.
//
//***************************************************************************
function NewQuery(const ASql: string): TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  Result.Connection := DataModule1.connection;
  Result.SQL.Text := ASql;
end; // NewQuery

//***************************************************************************
//
// OPERATION : Find the first catalogue row with a given file hash.
//
// I/P       : AQuery : TFDQuery - Query to open on the row.
//
//             ATable : string - 'scores' or 'audio'.
//
//             AHash : string - File hash.
//
// O/P       : Boolean - True when a row exists (AQuery is positioned on it).
//
//***************************************************************************
function FindByHash(AQuery: TFDQuery; const ATable, AHash: string): Boolean;
begin
  AQuery.Close;
  AQuery.SQL.Text := 'SELECT * FROM ' + ATable +
    ' WHERE fileHash = :h ORDER BY id';
  AQuery.ParamByName('h').AsString := AHash;
  AQuery.Open;
  Result := not AQuery.Eof;
end; // FindByHash

//***************************************************************************
//
// OPERATION : Return the catalogue id for a file hash.
//
// I/P       : ATable : string - 'scores' or 'audio'.
//
//             AHash : string - File hash.
//
// O/P       : Int64 - Row id, or 0 when not catalogued.
//
//***************************************************************************
function IdByHash(const ATable, AHash: string): Int64;
var
  q: TFDQuery;

begin
  Result := 0;
  if AHash = '' then
  begin
    Exit;
  end; // if

  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    if FindByHash(q, ATable, AHash) then
    begin
      Result := q.FieldByName('id').AsLargeInt;
    end; // if
  finally
    q.Free;
  end; // try
end; // IdByHash

//***************************************************************************
//
// OPERATION : Return the id of the link between a score and an audio file.
//
// I/P       : AScoreId, AAudioId : Int64 - Catalogue ids.
//
// O/P       : Int64 - linking.id, or 0 when there is no link.
//
//***************************************************************************
function LinkId(AScoreId, AAudioId: Int64): Int64;
var
  q: TFDQuery;

begin
  Result := 0;
  q := NewQuery('SELECT id FROM linking WHERE idScore = :s AND idAudio = :a');
  try
    q.ParamByName('s').AsLargeInt := AScoreId;
    q.ParamByName('a').AsLargeInt := AAudioId;
    q.Open;
    if not q.Eof then
    begin
      Result := q.FieldByName('id').AsLargeInt;
    end; // if
  finally
    q.Free;
  end; // try
end; // LinkId

//***************************************************************************
//
// OPERATION : Add a text difference to a change list.
//
//             An empty incoming value never overwrites. When the local
//             value is empty the change is a silent fill, otherwise it is
//             a conflict the user decides.
//
// I/P       : AList : TList<TObject> - Changes so far.
//
//             ACaption, AColumn : string - Label and database column
//             ('' for a change handled specially by the caller).
//
//             AMine, AIncoming : string - Local and incoming values.
//
//             AKind : TFieldKind - How the value is stored.
//
// O/P       : None
//
//***************************************************************************
procedure AddChange(AList: TList<TObject>; const ACaption, AColumn, AMine,
  AIncoming: string; AKind: TFieldKind);
var
  mine: string;
  incoming: string;
  change: TFieldChange;

begin
  mine := Trim(AMine);
  incoming := Trim(AIncoming);
  if (incoming = '') or (incoming = mine) then
  begin
    Exit;
  end; // if

  change := TFieldChange.Create;
  change.Caption := ACaption;
  change.Column := AColumn;
  change.Mine := mine;
  change.Incoming := incoming;
  change.Kind := AKind;
  change.Fill := mine = '';
  AList.Add(change);
end; // AddChange

//***************************************************************************
//
// OPERATION : Add an instrument-flag difference. Flags only ever turn on:
//             an incoming "true" over a local "false" is a silent fill.
//
// I/P       : AList : TList<TObject> - Changes so far.
//
//             AQuery : TFDQuery - Query on the audio row.
//
//             AObject : TJSONObject - Incoming audio item.
//
//             AColumn : string - Flag column and manifest field name.
//
// O/P       : None
//
//***************************************************************************
procedure AddFlagChange(AList: TList<TObject>; AQuery: TFDQuery;
  AObject: TJSONObject; const AColumn: string);
var
  change: TFieldChange;

begin
  if JsonBool(AObject, AColumn) and
     (not AQuery.FieldByName(AColumn).AsBoolean) then
  begin
    change := TFieldChange.Create;
    change.Caption := AColumn;
    change.Column := AColumn;
    change.Mine := 'False';
    change.Incoming := 'True';
    change.Kind := fkFlag;
    change.Fill := True;
    AList.Add(change);
  end; // if
end; // AddFlagChange

//***************************************************************************
//
// OPERATION : List the differences between a catalogued score and the
//             incoming score.
//
// I/P       : AQuery : TFDQuery - Query on the score row.
//
//             AObject : TJSONObject - Incoming score item.
//
//             AList : TList<TObject> - Receives TFieldChange objects.
//
// O/P       : None
//
//***************************************************************************
procedure DiffScore(AQuery: TFDQuery; AObject: TJSONObject;
  AList: TList<TObject>);
var
  genreId: Integer;
  change: TFieldChange;

begin
  AddChange(AList, 'Title', 'title', FieldStr(AQuery, 'title'),
    JsonText(AObject, 'title'), fkText);
  AddChange(AList, 'Alternate title', 'alternateTitle',
    FieldStr(AQuery, 'alternateTitle'), JsonText(AObject, 'alternateTitle'),
    fkText);
  AddChange(AList, 'Composer', 'composer', FieldStr(AQuery, 'composer'),
    JsonText(AObject, 'composer'), fkText);
  AddChange(AList, 'Time signature', 'timeSignature',
    FieldStr(AQuery, 'timeSignature'), JsonText(AObject, 'timeSignature'),
    fkText);
  AddChange(AList, 'Tempo', 'tempo', FieldStr(AQuery, 'tempo'),
    JsonText(AObject, 'tempo'), fkText);
  AddChange(AList, 'Notes', 'notes', FieldStr(AQuery, 'notes'),
    JsonText(AObject, 'notes'), fkText);

  genreId := 0;
  if not AQuery.FieldByName('genre').IsNull then
  begin
    genreId := AQuery.FieldByName('genre').AsInteger;
  end; // if
  if GenreIdFromName(JsonText(AObject, 'genre')) <> 0 then
  begin
    AddChange(AList, 'Genre', 'genre', GenreNameFromId(genreId),
      GenreNameFromId(GenreIdFromName(JsonText(AObject, 'genre'))), fkGenre);
  end; // if

  if AQuery.FieldByName('pageCount').IsNull and
     (JsonText(AObject, 'pageCount') <> '') then
  begin
    change := TFieldChange.Create;
    change.Caption := 'Page count';
    change.Column := 'pageCount';
    change.Mine := '';
    change.Incoming := JsonText(AObject, 'pageCount');
    change.Kind := fkPageCount;
    change.Fill := True;
    AList.Add(change);
  end; // if
end; // DiffScore

//***************************************************************************
//
// OPERATION : List the differences between a catalogued audio file and the
//             incoming audio item.
//
// I/P       : AQuery : TFDQuery - Query on the audio row.
//
//             AObject : TJSONObject - Incoming audio item.
//
//             AList : TList<TObject> - Receives TFieldChange objects.
//
// O/P       : None
//
//***************************************************************************
procedure DiffAudio(AQuery: TFDQuery; AObject: TJSONObject;
  AList: TList<TObject>);
begin
  AddChange(AList, 'Title', 'title', FieldStr(AQuery, 'title'),
    JsonText(AObject, 'title'), fkText);
  AddChange(AList, 'Alternate title', 'alternateTitle',
    FieldStr(AQuery, 'alternateTitle'), JsonText(AObject, 'alternateTitle'),
    fkText);
  AddChange(AList, 'Performer', 'performer', FieldStr(AQuery, 'performer'),
    JsonText(AObject, 'performer'), fkText);
  AddChange(AList, 'Notes', 'notes', FieldStr(AQuery, 'notes'),
    JsonText(AObject, 'notes'), fkText);
  AddFlagChange(AList, AQuery, AObject, 'chanter');
  AddFlagChange(AList, AQuery, AObject, 'bagpipes');
  AddFlagChange(AList, AQuery, AObject, 'drums');
  AddFlagChange(AList, AQuery, AObject, 'harmonies');
  AddFlagChange(AList, AQuery, AObject, 'otherInstruments');
end; // DiffAudio

//***************************************************************************
//
// OPERATION : Report whether a change list holds any conflict (a change
//             that is not a silent fill).
//
// I/P       : AList : TList<TObject> - TFieldChange objects.
//
// O/P       : Boolean - True when the user must decide.
//
//***************************************************************************
function HasConflict(AList: TList<TObject>): Boolean;
var
  i: Integer;

begin
  Result := False;
  for i := 0 to AList.Count - 1 do
  begin
    if not TFieldChange(AList[i]).Fill then
    begin
      Result := True;
      Exit;
    end; // if
  end; // for
end; // HasConflict

//***************************************************************************
//
// OPERATION : Write the chosen changes to a catalogue row.
//
//             Silent fills are always written; conflicts only when the
//             user chose the incoming values. Changes with no column are
//             left to the caller.
//
// I/P       : ATable : string - 'scores', 'audio' or 'sets'.
//
//             AId : Int64 - Row id.
//
//             AList : TList<TObject> - TFieldChange objects.
//
//             AUseIncoming : Boolean - True to apply conflicts too.
//
// O/P       : Boolean - True when a row was updated.
//
//***************************************************************************
function ApplyChanges(const ATable: string; AId: Int64;
  AList: TList<TObject>; AUseIncoming: Boolean): Boolean;
var
  q: TFDQuery;
  assignments: string;
  change: TFieldChange;
  param: TFDParam;
  i: Integer;

begin
  Result := False;
  assignments := '';
  for i := 0 to AList.Count - 1 do
  begin
    change := TFieldChange(AList[i]);
    if (change.Column <> '') and (change.Fill or AUseIncoming) then
    begin
      if assignments <> '' then
      begin
        assignments := assignments + ', ';
      end; // if
      assignments := assignments + change.Column + ' = :p' + IntToStr(i);
    end; // if
  end; // for

  if assignments = '' then
  begin
    Exit;
  end; // if

  q := NewQuery('UPDATE ' + ATable + ' SET ' + assignments +
    ' WHERE id = :id');
  try
    for i := 0 to AList.Count - 1 do
    begin
      change := TFieldChange(AList[i]);
      if (change.Column <> '') and (change.Fill or AUseIncoming) then
      begin
        param := q.ParamByName('p' + IntToStr(i));
        case change.Kind of
          fkText:
            begin
              param.AsString := change.Incoming;
            end; // fkText
          fkGenre:
            begin
              param.AsInteger := GenreIdFromName(change.Incoming);
            end; // fkGenre
          fkFlag:
            begin
              param.AsBoolean := SameText(change.Incoming, 'True');
            end; // fkFlag
          fkPageCount:
            begin
              param.AsInteger := StrToIntDef(change.Incoming, 0);
            end; // fkPageCount
        end; // case
      end; // if
    end; // for
    q.ParamByName('id').AsLargeInt := AId;
    q.ExecSQL;
    Result := True;
  finally
    q.Free;
  end; // try
end; // ApplyChanges

//***************************************************************************
//
// OPERATION : Shorten long text for a dialog.
//
// I/P       : AText : string - Text to shorten.
//
// O/P       : string - At most about 200 characters, one line.
//
//***************************************************************************
function ShortText(const AText: string): string;
begin
  Result := StringReplace(StringReplace(Trim(AText), #13, ' ',
    [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
  if Length(Result) > 200 then
  begin
    Result := Copy(Result, 1, 200) + '...';
  end; // if
end; // ShortText

//***************************************************************************
//
// OPERATION : Describe conflicting changes as dialog text.
//
// I/P       : AList : TList<TObject> - TFieldChange objects.
//
// O/P       : string - Mine / Incoming lines for each conflict.
//
//***************************************************************************
function ConflictText(AList: TList<TObject>): string;
var
  change: TFieldChange;
  i: Integer;

begin
  Result := '';
  for i := 0 to AList.Count - 1 do
  begin
    change := TFieldChange(AList[i]);
    if not change.Fill then
    begin
      Result := Result + change.Caption + ':' + sLineBreak +
        '    Mine:      ' + ShortText(change.Mine) + sLineBreak +
        '    Incoming:  ' + ShortText(change.Incoming) + sLineBreak +
        sLineBreak;
    end; // if
  end; // for
end; // ConflictText

//***************************************************************************
//
// OPERATION : List an annotations document's marks as comparable keys,
//             one per stroke, text or shape (ignoring the mark's id).
//
// I/P       : ARoot : TJSONObject - Annotations document, may be nil.
//
//             AKeys : TList<string> - Receives page|kind|content keys.
//
// O/P       : None
//
//***************************************************************************
procedure CollectMarkKeys(ARoot: TJSONObject; AKeys: TList<string>);
const
  CKinds: array[0..2] of string = ('strokes', 'texts', 'shapes');

var
  pagesObj: TJSONObject;
  pagePair: TJSONPair;
  pageObj: TJSONObject;
  arr: TJSONArray;
  clone: TJSONObject;
  k: Integer;
  i: Integer;

begin
  pagesObj := JsonObjectOf(ARoot, 'pages');
  if pagesObj = nil then
  begin
    Exit;
  end; // if

  for pagePair in pagesObj do
  begin
    if not (pagePair.JsonValue is TJSONObject) then
    begin
      Continue;
    end; // if

    pageObj := TJSONObject(pagePair.JsonValue);
    for k := Low(CKinds) to High(CKinds) do
    begin
      arr := JsonArray(pageObj, CKinds[k]);
      if arr = nil then
      begin
        Continue;
      end; // if

      for i := 0 to arr.Count - 1 do
      begin
        if arr.Items[i] is TJSONObject then
        begin
          clone := TJSONObject(arr.Items[i].Clone);
          try
            clone.RemovePair('id').Free;
            AKeys.Add(pagePair.JsonString.Value + '|' + CKinds[k] + '|' +
              clone.ToJSON);
          finally
            clone.Free;
          end; // try
        end; // if
      end; // for
    end; // for
  end; // for
end; // CollectMarkKeys

//***************************************************************************
//
// OPERATION : Summarise a list of mark keys, e.g. "12 marks on 4 pages".
//
// I/P       : AKeys : TList<string> - Keys from CollectMarkKeys.
//
// O/P       : string - Summary text.
//
//***************************************************************************
function MarkSummary(AKeys: TList<string>): string;
var
  pages: TDictionary<string, Boolean>;
  i: Integer;

begin
  pages := TDictionary<string, Boolean>.Create;
  try
    for i := 0 to AKeys.Count - 1 do
    begin
      pages.AddOrSetValue(Copy(AKeys[i], 1, Pos('|', AKeys[i]) - 1), True);
    end; // for
    Result := Format('%d marks on %d pages', [AKeys.Count, pages.Count]);
  finally
    pages.Free;
  end; // try
end; // MarkSummary

//***************************************************************************
//
// OPERATION : Compare local annotations with incoming ones.
//
// I/P       : AMine : string - scores.annotations text (may be empty).
//
//             AIncoming : TJSONValue - Incoming annotations (may be null).
//
//             AMineSummary, AIncomingSummary : string - Receive "N marks
//             on N pages" text for each side.
//
// O/P       : TAnnotationState - Nothing to import, apply directly (local
//             has none), already contained, or differing.
//
//***************************************************************************
function AnnotationStateOf(const AMine: string; AIncoming: TJSONValue;
  out AMineSummary, AIncomingSummary: string): TAnnotationState;
var
  mineValue: TJSONValue;
  mineKeys: TList<string>;
  incomingKeys: TList<string>;
  i: Integer;

begin
  Result := asNothing;
  AMineSummary := '';
  AIncomingSummary := '';
  if not (AIncoming is TJSONObject) then
  begin
    Exit;
  end; // if

  mineKeys := TList<string>.Create;
  incomingKeys := TList<string>.Create;
  mineValue := nil;
  try
    CollectMarkKeys(TJSONObject(AIncoming), incomingKeys);
    if incomingKeys.Count = 0 then
    begin
      Exit;
    end; // if

    if Trim(AMine) <> '' then
    begin
      mineValue := TJSONObject.ParseJSONValue(AMine);
      if mineValue is TJSONObject then
      begin
        CollectMarkKeys(TJSONObject(mineValue), mineKeys);
      end; // if
    end; // if

    AMineSummary := MarkSummary(mineKeys);
    AIncomingSummary := MarkSummary(incomingKeys);
    if mineKeys.Count = 0 then
    begin
      Result := asApply;
      Exit;
    end; // if

    Result := asSame;
    for i := 0 to incomingKeys.Count - 1 do
    begin
      if not mineKeys.Contains(incomingKeys[i]) then
      begin
        Result := asDiffer;
        Exit;
      end; // if
    end; // for
  finally
    mineValue.Free;
    incomingKeys.Free;
    mineKeys.Free;
  end; // try
end; // AnnotationStateOf

//***************************************************************************
//
// OPERATION : Add the incoming marks that are not already present to the
//             local annotations document.
//
// I/P       : AMine : string - Local annotations JSON (may be empty).
//
//             AIncoming : TJSONObject - Incoming annotations document.
//
// O/P       : string - Merged annotations JSON.
//
//***************************************************************************
function MergeAnnotations(const AMine: string;
  AIncoming: TJSONObject): string;
const
  CKinds: array[0..2] of string = ('strokes', 'texts', 'shapes');

var
  value: TJSONValue;
  root: TJSONObject;
  pagesObj: TJSONObject;
  incomingPages: TJSONObject;
  pagePair: TJSONPair;
  destPage: TJSONObject;
  destArr: TJSONArray;
  srcArr: TJSONArray;
  clone: TJSONObject;
  keys: TList<string>;
  key: string;
  k: Integer;
  i: Integer;

begin
  value := nil;
  if Trim(AMine) <> '' then
  begin
    value := TJSONObject.ParseJSONValue(AMine);
  end; // if

  if value is TJSONObject then
  begin
    root := TJSONObject(value);
  end // if
  else
  begin
    value.Free;
    root := TJSONObject.Create;
    root.AddPair('version', TJSONNumber.Create(1));
  end; // else

  keys := TList<string>.Create;
  try
    pagesObj := JsonObjectOf(root, 'pages');
    if pagesObj = nil then
    begin
      pagesObj := TJSONObject.Create;
      root.AddPair('pages', pagesObj);
    end; // if
    CollectMarkKeys(root, keys);

    incomingPages := JsonObjectOf(AIncoming, 'pages');
    if incomingPages <> nil then
    begin
      for pagePair in incomingPages do
      begin
        if not (pagePair.JsonValue is TJSONObject) then
        begin
          Continue;
        end; // if

        destPage := JsonObjectOf(pagesObj, pagePair.JsonString.Value);
        if destPage = nil then
        begin
          destPage := TJSONObject.Create;
          pagesObj.AddPair(pagePair.JsonString.Value, destPage);
        end; // if

        for k := Low(CKinds) to High(CKinds) do
        begin
          srcArr := JsonArray(TJSONObject(pagePair.JsonValue), CKinds[k]);
          if srcArr = nil then
          begin
            Continue;
          end; // if

          destArr := JsonArray(destPage, CKinds[k]);
          if destArr = nil then
          begin
            destArr := TJSONArray.Create;
            destPage.AddPair(CKinds[k], destArr);
          end; // if

          for i := 0 to srcArr.Count - 1 do
          begin
            if not (srcArr.Items[i] is TJSONObject) then
            begin
              Continue;
            end; // if

            clone := TJSONObject(srcArr.Items[i].Clone);
            clone.RemovePair('id').Free;
            key := pagePair.JsonString.Value + '|' + CKinds[k] + '|' +
              clone.ToJSON;
            if keys.Contains(key) then
            begin
              clone.Free;
            end // if
            else
            begin
              keys.Add(key);
              clone.AddPair('id', NewStrokeId);
              destArr.AddElement(clone);
            end; // else
          end; // for
        end; // for
      end; // for
    end; // if

    Result := root.ToJSON;
  finally
    keys.Free;
    root.Free;
  end; // try
end; // MergeAnnotations

//***************************************************************************
//
// OPERATION : Create an importer for a package file and read its manifest.
//
//             Raises an exception when the file is not a readable package
//             or was written by a newer format version.
//
// I/P       : AFileName : string - Path of the .pdl file.
//
// O/P       : None
//
//***************************************************************************
constructor TPdlImporter.Create(const AFileName: string);
var
  zip: TZipFile;
  bytes: TBytes;
  text: string;
  value: TJSONValue;
  names: TArray<string>;
  i: Integer;
  version: Integer;

begin
  inherited Create;
  FFileName := AFileName;
  FEntries := TDictionary<string, string>.Create;
  FMoveFrom := TStringList.Create;
  FMoveTo := TStringList.Create;
  FMoved := TStringList.Create;
  FCounts := TDictionary<string, Integer>.Create;
  FNotes := TStringList.Create;
  FProblems := TStringList.Create;
  FScoreRoot := progConfig.ReadString('Files', 'PDF Dir',
    TPath.GetDocumentsPath);
  FAudioRoot := progConfig.ReadString('Files', 'Audio Dir',
    TPath.GetDocumentsPath);

  zip := TZipFile.Create;
  try
    zip.Open(AFileName, zmRead);
    names := zip.FileNames;
    for i := 0 to High(names) do
    begin
      FEntries.AddOrSetValue(LowerCase(names[i]), names[i]);
    end; // for

    if not FEntries.ContainsKey(CManifestName) then
    begin
      raise Exception.Create('This file is not a ' + DISPLAY_NAME +
        ' package (it has no manifest).');
    end; // if
    zip.Read(FEntries[CManifestName], bytes);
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
  FManifest := TJSONObject(value);

  if JsonText(FManifest, 'format') <> 'pdl' then
  begin
    raise Exception.Create('This file is not a ' + DISPLAY_NAME +
      ' package.');
  end; // if

  version := StrToIntDef(JsonText(FManifest, 'formatVersion'), 0);
  if version > CFormatVersion then
  begin
    raise Exception.Create('This package was written by a newer version of ' +
      DISPLAY_NAME + ' and cannot be imported by this version.');
  end; // if

  CheckIntegrity;
end; // Create

//***************************************************************************
//
// OPERATION : Check that every score and audio item has a hash, a safe
//             path, and its file in the package.
//
//             Export always includes every file, so anything missing means
//             the package was altered or damaged. Problems are listed in
//             FProblems and the package is then not imported at all. File
//             hashes are checked later, as each file is extracted.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.CheckIntegrity;
const
  CSections: array[0..1] of string = ('scores', 'audio');

var
  items: TJSONArray;
  obj: TJSONObject;
  title: string;
  s: Integer;
  i: Integer;

begin
  FProblems.Clear;
  for s := Low(CSections) to High(CSections) do
  begin
    items := JsonArray(FManifest, CSections[s]);
    if items = nil then
    begin
      Continue;
    end; // if

    for i := 0 to items.Count - 1 do
    begin
      if not (items.Items[i] is TJSONObject) then
      begin
        FProblems.Add('An entry in "' + CSections[s] + '" is not readable.');
        Continue;
      end; // if

      obj := TJSONObject(items.Items[i]);
      title := JsonText(obj, 'title');
      if JsonText(obj, 'hash') = '' then
      begin
        FProblems.Add('"' + title + '" has no file hash.');
      end; // if
      if SafeRelativePath(JsonText(obj, 'path')) = '' then
      begin
        FProblems.Add('"' + title + '" has an invalid path: ' +
          JsonText(obj, 'path'));
      end; // if
      if not FileInPackage(obj) then
      begin
        FProblems.Add('The file for "' + title + '" is missing from the ' +
          'package.');
      end; // if
    end; // for
  end; // for
end; // CheckIntegrity

//***************************************************************************
//
// OPERATION : Report whether the package failed its integrity check.
//
// I/P       : None
//
// O/P       : Boolean - True when the package must not be imported.
//
//***************************************************************************
function TPdlImporter.IsDamaged: Boolean;
begin
  Result := FProblems.Count > 0;
end; // IsDamaged

//***************************************************************************
//
// OPERATION : Free the importer and everything it holds.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
destructor TPdlImporter.Destroy;
begin
  FProblems.Free;
  FNotes.Free;
  FCounts.Free;
  FMoved.Free;
  FMoveTo.Free;
  FMoveFrom.Free;
  FEntries.Free;
  FManifest.Free;
  inherited Destroy;
end; // Destroy

//***************************************************************************
//
// OPERATION : Count one event for the final report.
//
// I/P       : AKey : string - Counter name.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.Bump(const AKey: string);
var
  n: Integer;

begin
  if not FCounts.TryGetValue(AKey, n) then
  begin
    n := 0;
  end; // if
  FCounts.AddOrSetValue(AKey, n + 1);
end; // Bump

//***************************************************************************
//
// OPERATION : Add a detail line to the final report.
//
// I/P       : ALine : string - Text to show.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.Note(const ALine: string);
begin
  FNotes.Add(ALine);
end; // Note

//***************************************************************************
//
// OPERATION : Report whether the package holds the file an item refers to.
//
// I/P       : AObject : TJSONObject - Score or audio item.
//
// O/P       : Boolean - True when the 'file' entry exists in the zip.
//
//***************************************************************************
function TPdlImporter.FileInPackage(AObject: TJSONObject): Boolean;
var
  entry: string;

begin
  entry := JsonText(AObject, 'file');
  Result := (entry <> '') and (SafeRelativePath(entry) <> '') and
    FEntries.ContainsKey(LowerCase(entry));
end; // FileInPackage

//***************************************************************************
//
// OPERATION : Extract one zip entry to the temporary folder and check its
//             hash.
//
// I/P       : AEntry : string - Zip entry name.
//
//             AHash : string - Expected file hash.
//
// O/P       : string - Temporary file path. Raises an exception when the
//             entry is missing, unsafe or fails the hash check (the package
//             has been altered or damaged).
//
//***************************************************************************
function TPdlImporter.ExtractEntry(const AEntry, AHash: string): string;
var
  actual: string;
  stream: TStream;
  header: TZipHeader;
  target: TFileStream;

begin
  if (SafeRelativePath(AEntry) = '') or
     (not FEntries.TryGetValue(LowerCase(AEntry), actual)) then
  begin
    raise Exception.Create('The package has been altered or damaged: ' +
      'the file ' + AEntry + ' is missing or invalid.');
  end; // if

  FZip.Read(actual, stream, header);
  try
    Inc(FTempCount);
    Result := TPath.Combine(FTemp, IntToStr(FTempCount) + '.tmp');
    target := TFileStream.Create(Result, fmCreate);
    try
      target.CopyFrom(stream, 0);
    finally
      target.Free;
    end; // try
  finally
    stream.Free;
  end; // try

  if not SameText(HashFile(Result), AHash) then
  begin
    raise Exception.Create('The package has been altered or damaged: ' +
      'the file ' + AEntry + ' does not match its recorded hash.');
  end; // if
end; // ExtractEntry

//***************************************************************************
//
// OPERATION : Remember that an extracted file must be moved into place
//             once the database work has succeeded.
//
// I/P       : ATemp : string - Extracted file.
//
//             ATarget : string - Final full path.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.ScheduleMove(const ATemp, ATarget: string);
begin
  FMoveFrom.Add(ATemp);
  FMoveTo.Add(ATarget);
end; // ScheduleMove

//***************************************************************************
//
// OPERATION : Report whether a file path is already used, on disk or by a
//             file waiting to be moved.
//
// I/P       : APath : string - Full path.
//
// O/P       : Boolean - True when the path is taken.
//
//***************************************************************************
function TPdlImporter.TargetTaken(const APath: string): Boolean;
begin
  Result := TFile.Exists(APath) or (FMoveTo.IndexOf(APath) >= 0);
end; // TargetTaken

//***************************************************************************
//
// OPERATION : Move every extracted file to its final location.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.MovePendingFiles;
var
  i: Integer;

begin
  for i := 0 to FMoveFrom.Count - 1 do
  begin
    ForceDirectories(ExtractFileDir(FMoveTo[i]));
    if TFile.Exists(FMoveTo[i]) then
    begin
      raise Exception.Create('A file already exists at ' + FMoveTo[i]);
    end; // if
    TFile.Copy(FMoveFrom[i], FMoveTo[i], False);
    FMoved.Add(FMoveTo[i]);
    TFile.Delete(FMoveFrom[i]);
  end; // for
end; // MovePendingFiles

//***************************************************************************
//
// OPERATION : Delete files already moved into place, after a failure.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.UndoMovedFiles;
var
  i: Integer;

begin
  for i := 0 to FMoved.Count - 1 do
  begin
    try
      TFile.Delete(FMoved[i]);
    except
      // Best effort: the failure being handled matters more.
    end; // try
  end; // for
  FMoved.Clear;
end; // UndoMovedFiles

//***************************************************************************
//
// OPERATION : Show a choice dialog through the caller's prompt.
//
// I/P       : ATitle, AText : string - Dialog content.
//
//             AButtons : TArray<string> - Button captions.
//
// O/P       : Integer - Button index, or -1 when there is no prompt or it
//             was dismissed.
//
//***************************************************************************
function TPdlImporter.Ask(const ATitle, AText: string;
  const AButtons: TArray<string>): Integer;
begin
  if Assigned(FPrompt) then
  begin
    Result := FPrompt(ATitle, AText, AButtons);
  end // if
  else
  begin
    Result := -1;
  end; // else
end; // Ask

//***************************************************************************
//
// OPERATION : Decide whether conflicting details take the incoming values.
//
//             Follows the chosen import option, asking one item at a time
//             (with "for all remaining" answers) when set to Ask.
//
// I/P       : AWhat : string - 'score', 'audio file' or 'set'.
//
//             AName : string - Item name for the dialog.
//
//             AChanges : TList<TObject> - TFieldChange objects.
//
// O/P       : Boolean - True to use the incoming values.
//
//***************************************************************************
function TPdlImporter.ResolveDetails(const AWhat, AName: string;
  AChanges: TList<TObject>): Boolean;
var
  choice: Integer;

begin
  case FOptions.Details of
    idmKeepMine:
      begin
        Result := False;
        Exit;
      end; // idmKeepMine
    idmUseIncoming:
      begin
        Result := True;
        Exit;
      end; // idmUseIncoming
  end; // case

  if FDetailsSticky = 1 then
  begin
    Result := False;
    Exit;
  end; // if
  if FDetailsSticky = 2 then
  begin
    Result := True;
    Exit;
  end; // if

  choice := Ask('Details differ',
    Format('The %s "%s" is already in your library, but its details differ.' +
      '%s%s%s', [AWhat, AName, sLineBreak, sLineBreak,
      ConflictText(AChanges)]),
    ['Keep mine', 'Use incoming', 'Keep mine for all remaining',
     'Use incoming for all remaining', 'Cancel import']);
  case choice of
    0:
      begin
        Result := False;
      end; // 0
    1:
      begin
        Result := True;
      end; // 1
    2:
      begin
        FDetailsSticky := 1;
        Result := False;
      end; // 2
    3:
      begin
        FDetailsSticky := 2;
        Result := True;
      end; // 3
  else
    begin
      raise EImportCancelled.Create('Import cancelled.');
    end; // else
  end; // case
end; // ResolveDetails

//***************************************************************************
//
// OPERATION : Handle the annotations of a score that is already catalogued.
//
//             No local annotations: apply the incoming ones. Otherwise
//             ignore, add the missing marks, or replace, as chosen. Add and
//             Replace first save the old annotations to annotation_history.
//
// I/P       : AScoreId : Int64 - scores.id.
//
//             ATitle : string - Score title for dialogs.
//
//             AMine : string - Current scores.annotations text.
//
//             AObject : TJSONObject - Incoming score item.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.ImportAnnotations(AScoreId: Int64; const ATitle,
  AMine: string; AObject: TJSONObject);
var
  incoming: TJSONValue;
  state: TAnnotationState;
  mineSummary: string;
  incomingSummary: string;
  mode: TImportAnnotationMode;
  choice: Integer;
  newText: string;
  q: TFDQuery;

begin
  incoming := AObject.GetValue('annotations');
  state := AnnotationStateOf(AMine, incoming, mineSummary, incomingSummary);
  if state in [asNothing, asSame] then
  begin
    Exit;
  end; // if

  if state = asApply then
  begin
    newText := TJSONObject(incoming).ToJSON;
    Bump('annotApply');
  end // if
  else
  begin
    mode := FOptions.Annotations;
    if mode = iamAsk then
    begin
      case FAnnotationSticky of
        1:
          begin
            mode := iamIgnore;
          end; // 1
        2:
          begin
            mode := iamAdd;
          end; // 2
        3:
          begin
            mode := iamReplace;
          end; // 3
      else
        begin
          choice := Ask('Annotations differ',
            Format('The score "%s" already has annotations that differ ' +
              'from the incoming ones.%s%sMine: %s%sIncoming: %s',
              [ATitle, sLineBreak, sLineBreak, mineSummary, sLineBreak,
               incomingSummary]),
            ['Ignore incoming', 'Add incoming to mine',
             'Replace mine with incoming', 'Ignore for all remaining',
             'Add for all remaining', 'Replace for all remaining',
             'Cancel import']);
          case choice of
            0:
              begin
                mode := iamIgnore;
              end; // 0
            1:
              begin
                mode := iamAdd;
              end; // 1
            2:
              begin
                mode := iamReplace;
              end; // 2
            3:
              begin
                FAnnotationSticky := 1;
                mode := iamIgnore;
              end; // 3
            4:
              begin
                FAnnotationSticky := 2;
                mode := iamAdd;
              end; // 4
            5:
              begin
                FAnnotationSticky := 3;
                mode := iamReplace;
              end; // 5
          else
            begin
              raise EImportCancelled.Create('Import cancelled.');
            end; // else
          end; // case
        end; // else
      end; // case
    end; // if

    if mode = iamIgnore then
    begin
      Exit;
    end; // if

    if Trim(AMine) <> '' then
    begin
      q := NewQuery('INSERT INTO annotation_history ' +
        '(idScore, savedAt, reason, annotations) ' +
        'VALUES (:s, :t, :r, :a)');
      try
        q.ParamByName('s').AsLargeInt := AScoreId;
        q.ParamByName('t').AsString :=
          DateToISO8601(TTimeZone.Local.ToUniversalTime(Now), True);
        if mode = iamAdd then
        begin
          q.ParamByName('r').AsString := 'Before import (add)';
        end // if
        else
        begin
          q.ParamByName('r').AsString := 'Before import (replace)';
        end; // else
        q.ParamByName('a').AsString := AMine;
        q.ExecSQL;
      finally
        q.Free;
      end; // try
    end; // if

    if mode = iamAdd then
    begin
      newText := MergeAnnotations(AMine, TJSONObject(incoming));
      Bump('annotAdd');
    end // if
    else
    begin
      newText := TJSONObject(incoming).ToJSON;
      Bump('annotRep');
    end; // else
  end; // else

  q := NewQuery('UPDATE scores SET annotations = :a WHERE id = :id');
  try
    q.ParamByName('a').AsString := newText;
    q.ParamByName('id').AsLargeInt := AScoreId;
    q.ExecSQL;
  finally
    q.Free;
  end; // try
end; // ImportAnnotations

//***************************************************************************
//
// OPERATION : Merge the incoming details of a catalogued score or audio
//             item, and restore its file if it is missing from this PC.
//
// I/P       : ATable : string - 'scores' or 'audio'.
//
//             ARoot : string - Configured folder for the file type.
//
//             AIsScore : Boolean - True for a score.
//
//             AObject : TJSONObject - Incoming item.
//
//             AHash : string - Item file hash.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.UpdateExisting(const ATable, ARoot: string;
  AIsScore: Boolean; AObject: TJSONObject; const AHash: string);
var
  q: TFDQuery;
  changes: TList<TObject>;
  id: Int64;
  stored: string;
  title: string;
  mineAnnotations: string;
  useIncoming: Boolean;
  what: string;
  full: string;
  temp: string;
  i: Integer;

begin
  changes := TList<TObject>.Create;
  q := TFDQuery.Create(nil);
  try
    q.Connection := DataModule1.connection;
    FindByHash(q, ATable, AHash);
    id := q.FieldByName('id').AsLargeInt;
    stored := FieldStr(q, 'path');
    title := FieldStr(q, 'title');
    mineAnnotations := '';
    if AIsScore then
    begin
      mineAnnotations := FieldStr(q, 'annotations');
      DiffScore(q, AObject, changes);
      what := 'score';
    end // if
    else
    begin
      DiffAudio(q, AObject, changes);
      what := 'audio file';
    end; // else
    q.Close;

    useIncoming := False;
    if HasConflict(changes) then
    begin
      useIncoming := ResolveDetails(what, title, changes);
    end; // if
    if ApplyChanges(ATable, id, changes, useIncoming) then
    begin
      if AIsScore then
      begin
        Bump('scoreUpd');
      end // if
      else
      begin
        Bump('audioUpd');
      end; // else
    end // if
    else
    begin
      if AIsScore then
      begin
        Bump('scoreSame');
      end // if
      else
      begin
        Bump('audioSame');
      end; // else
    end; // else

    full := ResolveStored(ARoot, stored);
    if (not TFile.Exists(full)) and (not TargetTaken(full)) then
    begin
      temp := ExtractEntry(JsonText(AObject, 'file'), AHash);
      ScheduleMove(temp, full);
      Bump('restored');
    end; // if

    if AIsScore then
    begin
      ImportAnnotations(id, title, mineAnnotations, AObject);
    end; // if
  finally
    q.Free;
    for i := 0 to changes.Count - 1 do
    begin
      changes[i].Free;
    end; // for
    changes.Free;
  end; // try
end; // UpdateExisting

//***************************************************************************
//
// OPERATION : Add a score or audio item that is not yet catalogued, and
//             schedule its file.
//
//             The file goes to the same relative path under the configured
//             folder. A file already there with the same hash is simply
//             catalogued; a different file there causes the new one to be
//             saved as "name (2).ext".
//
// I/P       : ATable : string - 'scores' or 'audio'.
//
//             ARoot : string - Configured folder for the file type.
//
//             AIsScore : Boolean - True for a score.
//
//             AObject : TJSONObject - Incoming item.
//
//             AHash : string - Item file hash.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.InsertNew(const ATable, ARoot: string;
  AIsScore: Boolean; AObject: TJSONObject; const AHash: string);
var
  q: TFDQuery;
  rel: string;
  relDir: string;
  baseName: string;
  ext: string;
  target: string;
  temp: string;
  slash: Integer;
  n: Integer;
  title: string;
  incomingAnnotations: TJSONValue;
  newId: Int64;
  hashHere: Boolean;

begin
  title := JsonText(AObject, 'title');
  rel := SafeRelativePath(JsonText(AObject, 'path'));
  if rel = '' then
  begin
    raise Exception.Create('The package has been altered or damaged: "' +
      title + '" has an invalid path.');
  end; // if

  target := TPath.Combine(ARoot, LocalRelative(rel));
  hashHere := False;
  if TargetTaken(target) then
  begin
    if TFile.Exists(target) and SameText(HashFile(target), AHash) then
    begin
      hashHere := True;
    end // if
    else
    begin
      slash := rel.LastDelimiter('/');
      relDir := rel.Substring(0, slash + 1);
      baseName := TPath.GetFileNameWithoutExtension(rel.Substring(slash + 1));
      ext := TPath.GetExtension(rel);
      n := 1;
      repeat
        Inc(n);
        rel := relDir + baseName + ' (' + IntToStr(n) + ')' + ext;
        target := TPath.Combine(ARoot, LocalRelative(rel));
        if TFile.Exists(target) and SameText(HashFile(target), AHash) then
        begin
          hashHere := True;
        end; // if
      until hashHere or (not TargetTaken(target));
      Bump('renamed');
      Note('"' + title + '" is saved as ' + rel +
        ' because another file uses its path.');
    end; // else
  end; // if

  temp := '';
  if not hashHere then
  begin
    temp := ExtractEntry(JsonText(AObject, 'file'), AHash);
  end; // if

  if AIsScore then
  begin
    q := NewQuery('INSERT INTO scores (title, path, fileHash, ' +
      'alternateTitle, timeSignature, tempo, genre, composer, notes, ' +
      'pageCount) VALUES (:title, :path, :fileHash, :alternateTitle, ' +
      ':timeSignature, :tempo, :genre, :composer, :notes, :pageCount)');
  end // if
  else
  begin
    q := NewQuery('INSERT INTO audio (title, path, fileHash, ' +
      'alternateTitle, performer, notes, chanter, bagpipes, drums, ' +
      'harmonies, otherInstruments) VALUES (:title, :path, :fileHash, ' +
      ':alternateTitle, :performer, :notes, :chanter, :bagpipes, :drums, ' +
      ':harmonies, :otherInstruments)');
  end; // else

  try
    q.ParamByName('title').AsString := title;
    q.ParamByName('path').AsString := LocalRelative(rel);
    q.ParamByName('fileHash').AsString := AHash;
    q.ParamByName('alternateTitle').AsString :=
      JsonText(AObject, 'alternateTitle');
    q.ParamByName('notes').AsString := JsonText(AObject, 'notes');
    if AIsScore then
    begin
      q.ParamByName('timeSignature').AsString :=
        JsonText(AObject, 'timeSignature');
      q.ParamByName('tempo').AsString := JsonText(AObject, 'tempo');
      q.ParamByName('genre').AsInteger :=
        GenreIdFromName(JsonText(AObject, 'genre'));
      q.ParamByName('composer').AsString := JsonText(AObject, 'composer');
      if JsonText(AObject, 'pageCount') = '' then
      begin
        q.ParamByName('pageCount').DataType := ftInteger;
        q.ParamByName('pageCount').Clear;
      end // if
      else
      begin
        q.ParamByName('pageCount').AsInteger :=
          StrToIntDef(JsonText(AObject, 'pageCount'), 0);
      end; // else
    end // if
    else
    begin
      q.ParamByName('performer').AsString := JsonText(AObject, 'performer');
      q.ParamByName('chanter').AsBoolean := JsonBool(AObject, 'chanter');
      q.ParamByName('bagpipes').AsBoolean := JsonBool(AObject, 'bagpipes');
      q.ParamByName('drums').AsBoolean := JsonBool(AObject, 'drums');
      q.ParamByName('harmonies').AsBoolean := JsonBool(AObject, 'harmonies');
      q.ParamByName('otherInstruments').AsBoolean := JsonBool(AObject, 'otherInstruments');
    end; // else
    q.ExecSQL;
  finally
    q.Free;
  end; // try
  newId := Int64(DataModule1.connection.GetLastAutoGenValue(''));

  if temp <> '' then
  begin
    ScheduleMove(temp, target);
  end; // if

  if AIsScore then
  begin
    incomingAnnotations := AObject.GetValue('annotations');
    if incomingAnnotations is TJSONObject then
    begin
      q := NewQuery('UPDATE scores SET annotations = :a WHERE id = :id');
      try
        q.ParamByName('a').AsString := TJSONObject(incomingAnnotations).ToJSON;
        q.ParamByName('id').AsLargeInt := newId;
        q.ExecSQL;
      finally
        q.Free;
      end; // try
    end; // if
    Bump('scoreNew');
  end // if
  else
  begin
    Bump('audioNew');
  end; // else
end; // InsertNew

//***************************************************************************
//
// OPERATION : Import every item of the 'scores' or 'audio' section.
//
// I/P       : ASection : string - 'scores' or 'audio'.
//
//             AIsScore : Boolean - True for scores.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.ImportFileItems(const ASection: string;
  AIsScore: Boolean);
var
  items: TJSONArray;
  obj: TJSONObject;
  hash: string;
  table: string;
  root: string;
  q: TFDQuery;
  exists: Boolean;
  i: Integer;

begin
  items := JsonArray(FManifest, ASection);
  if items = nil then
  begin
    Exit;
  end; // if

  if AIsScore then
  begin
    table := 'scores';
    root := FScoreRoot;
  end // if
  else
  begin
    table := 'audio';
    root := FAudioRoot;
  end; // else

  for i := 0 to items.Count - 1 do
  begin
    if not (items.Items[i] is TJSONObject) then
    begin
      Continue;
    end; // if

    obj := TJSONObject(items.Items[i]);
    hash := JsonText(obj, 'hash');
    if hash = '' then
    begin
      Note('Skipped an item with no file hash.');
      Continue;
    end; // if

    q := TFDQuery.Create(nil);
    try
      q.Connection := DataModule1.connection;
      exists := FindByHash(q, table, hash);
    finally
      q.Free;
    end; // try

    if exists then
    begin
      UpdateExisting(table, root, AIsScore, obj, hash);
    end // if
    else
    begin
      InsertNew(table, root, AIsScore, obj, hash);
    end; // else
  end; // for
end; // ImportFileItems

//***************************************************************************
//
// OPERATION : Add or replace the page-turn schedule of a link.
//
//             An existing different schedule is only replaced when the
//             "replace page-turn schedules" option is on.
//
// I/P       : ALinkId : Int64 - linking.id.
//
//             ATurns : TJSONArray - Turn times in seconds, may be nil.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.ImportPageTurns(ALinkId: Int64; ATurns: TJSONArray);
var
  q: TFDQuery;
  existingId: Int64;
  existing: TList<Double>;
  same: Boolean;
  turnId: Int64;
  i: Integer;

begin
  if (ATurns = nil) or (ATurns.Count = 0) then
  begin
    Exit;
  end; // if

  existingId := 0;
  existing := TList<Double>.Create;
  try
    q := NewQuery('SELECT t.id, p.turnTime FROM audio_page_turns t ' +
      'LEFT JOIN audio_page_turn_points p ON p.idAudioPageTurn = t.id ' +
      'WHERE t.idLinking = :l ORDER BY p.turnTime');
    try
      q.ParamByName('l').AsLargeInt := ALinkId;
      q.Open;
      while not q.Eof do
      begin
        existingId := q.FieldByName('id').AsLargeInt;
        if not q.FieldByName('turnTime').IsNull then
        begin
          existing.Add(q.FieldByName('turnTime').AsFloat);
        end; // if
        q.Next;
      end; // while
    finally
      q.Free;
    end; // try

    if existingId <> 0 then
    begin
      if not FOptions.ReplacePageTurns then
      begin
        Exit;
      end; // if

      same := existing.Count = ATurns.Count;
      if same then
      begin
        for i := 0 to ATurns.Count - 1 do
        begin
          if Abs(existing[i] - StrToFloatDef(ATurns.Items[i].Value, -1,
               TFormatSettings.Invariant)) > 0.001 then
          begin
            same := False;
            Break;
          end; // if
        end; // for
      end; // if
      if same then
      begin
        Exit;
      end; // if

      q := NewQuery('DELETE FROM audio_page_turns WHERE id = :id');
      try
        q.ParamByName('id').AsLargeInt := existingId;
        q.ExecSQL;
      finally
        q.Free;
      end; // try
    end; // if
  finally
    existing.Free;
  end; // try

  q := NewQuery('INSERT INTO audio_page_turns (idLinking) VALUES (:l)');
  try
    q.ParamByName('l').AsLargeInt := ALinkId;
    q.ExecSQL;
  finally
    q.Free;
  end; // try
  turnId := Int64(DataModule1.connection.GetLastAutoGenValue(''));

  q := NewQuery('INSERT INTO audio_page_turn_points ' +
    '(idAudioPageTurn, turnTime) VALUES (:t, :time)');
  try
    for i := 0 to ATurns.Count - 1 do
    begin
      q.ParamByName('t').AsLargeInt := turnId;
      q.ParamByName('time').AsFloat :=
        StrToFloatDef(ATurns.Items[i].Value, 0, TFormatSettings.Invariant);
      q.ExecSQL;
    end; // for
  finally
    q.Free;
  end; // try
  Bump('pageTurns');
end; // ImportPageTurns

//***************************************************************************
//
// OPERATION : Import the links between scores and audio.
//
//             A link is matched by score hash + audio hash. The score's
//             existing default audio stays default unless it has none.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.ImportLinks;
var
  links: TJSONArray;
  obj: TJSONObject;
  scoreId: Int64;
  audioId: Int64;
  existingLink: Int64;
  hasDefault: Boolean;
  wantDefault: Boolean;
  q: TFDQuery;
  i: Integer;

begin
  links := JsonArray(FManifest, 'links');
  if links = nil then
  begin
    Exit;
  end; // if

  for i := 0 to links.Count - 1 do
  begin
    if not (links.Items[i] is TJSONObject) then
    begin
      Continue;
    end; // if

    obj := TJSONObject(links.Items[i]);
    scoreId := IdByHash('scores', JsonText(obj, 'scoreHash'));
    audioId := IdByHash('audio', JsonText(obj, 'audioHash'));
    if (scoreId = 0) or (audioId = 0) then
    begin
      Note('Skipped a link because its score or audio is not in the ' +
        'library.');
      Continue;
    end; // if

    q := NewQuery('SELECT COUNT(*) AS n FROM linking ' +
      'WHERE idScore = :s AND defaultAudio = 1');
    try
      q.ParamByName('s').AsLargeInt := scoreId;
      q.Open;
      hasDefault := q.FieldByName('n').AsInteger > 0;
    finally
      q.Free;
    end; // try
    wantDefault := JsonBool(obj, 'defaultAudio') and (not hasDefault);

    existingLink := LinkId(scoreId, audioId);
    if existingLink = 0 then
    begin
      q := NewQuery('INSERT INTO linking (idScore, idAudio, notes, ' +
        'defaultAudio) VALUES (:s, :a, :n, :d)');
      try
        q.ParamByName('s').AsLargeInt := scoreId;
        q.ParamByName('a').AsLargeInt := audioId;
        q.ParamByName('n').AsString := JsonText(obj, 'notes');
        q.ParamByName('d').AsInteger := Ord(wantDefault);
        q.ExecSQL;
      finally
        q.Free;
      end; // try
      existingLink := Int64(DataModule1.connection.GetLastAutoGenValue(''));
      Bump('linkNew');
    end // if
    else if wantDefault then
    begin
      q := NewQuery('UPDATE linking SET defaultAudio = 1 WHERE id = :id');
      try
        q.ParamByName('id').AsLargeInt := existingLink;
        q.ExecSQL;
      finally
        q.Free;
      end; // try
    end; // else if

    ImportPageTurns(existingLink, JsonArray(obj, 'pageTurns'));
  end; // for
end; // ImportLinks

//***************************************************************************
//
// OPERATION : Replace the items of a set with the incoming ordered items.
//
//             A score item is "scoreHash"; a score + audio item also has
//             "audioHash" and refers to the link. Items whose score is not
//             in the library are skipped.
//
// I/P       : ASetId : Int64 - sets.id (its items must already be removed).
//
//             AItems : TJSONArray - Incoming ordered items.
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.InsertSetItems(ASetId: Int64; AItems: TJSONArray);
var
  q: TFDQuery;
  obj: TJSONObject;
  scoreId: Int64;
  audioId: Int64;
  linkRow: Int64;
  order: Integer;
  i: Integer;

begin
  if AItems = nil then
  begin
    Exit;
  end; // if

  order := 0;
  for i := 0 to AItems.Count - 1 do
  begin
    if not (AItems.Items[i] is TJSONObject) then
    begin
      Continue;
    end; // if

    obj := TJSONObject(AItems.Items[i]);
    scoreId := IdByHash('scores', JsonText(obj, 'scoreHash'));
    if scoreId = 0 then
    begin
      Note('Skipped a set item whose score is not in the library.');
      Continue;
    end; // if

    linkRow := 0;
    if JsonText(obj, 'audioHash') <> '' then
    begin
      audioId := IdByHash('audio', JsonText(obj, 'audioHash'));
      if audioId <> 0 then
      begin
        linkRow := LinkId(scoreId, audioId);
      end; // if
    end; // if

    q := NewQuery('INSERT INTO set_items (idSet, idScore, idLinking, ' +
      'itemOrder, notes) VALUES (:set, :score, :link, :ord, :notes)');
    try
      q.ParamByName('set').AsLargeInt := ASetId;
      if linkRow <> 0 then
      begin
        q.ParamByName('score').DataType := ftLargeint;
        q.ParamByName('score').Clear;
        q.ParamByName('link').AsLargeInt := linkRow;
      end // if
      else
      begin
        q.ParamByName('score').AsLargeInt := scoreId;
        q.ParamByName('link').DataType := ftLargeint;
        q.ParamByName('link').Clear;
      end; // else
      q.ParamByName('ord').AsInteger := order;
      q.ParamByName('notes').AsString := JsonText(obj, 'notes');
      q.ExecSQL;
    finally
      q.Free;
    end; // try
    Inc(order);
  end; // for
end; // InsertSetItems

//***************************************************************************
//
// OPERATION : Look up a score or audio title in the manifest by hash.
//
// I/P       : ASection : string - 'scores' or 'audio'.
//
//             AHash : string - File hash.
//
// O/P       : string - The title, or the hash when not found.
//
//***************************************************************************
function TPdlImporter.TitleForHash(const ASection, AHash: string): string;
var
  items: TJSONArray;
  i: Integer;

begin
  Result := AHash;
  items := JsonArray(FManifest, ASection);
  if items = nil then
  begin
    Exit;
  end; // if

  for i := 0 to items.Count - 1 do
  begin
    if (items.Items[i] is TJSONObject) and
       SameText(JsonText(TJSONObject(items.Items[i]), 'hash'), AHash) then
    begin
      Result := JsonText(TJSONObject(items.Items[i]), 'title');
      Exit;
    end; // if
  end; // for
end; // TitleForHash

//***************************************************************************
//
// OPERATION : Import the sets.
//
//             A set is matched by GUID. A set with the same GUID follows
//             the details choice (Use incoming replaces name, notes and
//             items). A set with the same name but a different GUID is
//             imported as "Name (imported)".
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TPdlImporter.ImportSets;
var
  sets: TJSONArray;
  obj: TJSONObject;
  q: TFDQuery;
  guid: string;
  name: string;
  notes: string;
  uniqueName: string;
  setId: Int64;
  found: Boolean;
  mineName: string;
  mineNotes: string;
  mineItems: string;
  mineTitles: string;
  incomingItems: string;
  incomingTitles: string;
  itemArr: TJSONArray;
  itemObj: TJSONObject;
  changes: TList<TObject>;
  change: TFieldChange;
  useIncoming: Boolean;
  n: Integer;
  i: Integer;
  j: Integer;

begin
  sets := JsonArray(FManifest, 'sets');
  if sets = nil then
  begin
    Exit;
  end; // if

  for i := 0 to sets.Count - 1 do
  begin
    if not (sets.Items[i] is TJSONObject) then
    begin
      Continue;
    end; // if

    obj := TJSONObject(sets.Items[i]);
    guid := Trim(JsonText(obj, 'guid'));
    name := Trim(JsonText(obj, 'name'));
    notes := JsonText(obj, 'notes');
    itemArr := JsonArray(obj, 'items');
    if name = '' then
    begin
      Note('Skipped a set with no name.');
      Continue;
    end; // if
    if guid = '' then
    begin
      guid := TGUID.NewGuid.ToString;
    end; // if

    found := False;
    setId := 0;
    mineName := '';
    mineNotes := '';
    q := NewQuery('SELECT id, name, notes FROM sets ' +
      'WHERE guid = :g COLLATE NOCASE');
    try
      q.ParamByName('g').AsString := guid;
      q.Open;
      if not q.Eof then
      begin
        found := True;
        setId := q.FieldByName('id').AsLargeInt;
        mineName := FieldStr(q, 'name');
        mineNotes := FieldStr(q, 'notes');
      end; // if
    finally
      q.Free;
    end; // try

    if found then
    begin
      mineItems := '';
      mineTitles := '';
      q := NewQuery('SELECT COALESCE(sc.fileHash, ls.fileHash) AS scoreHash, ' +
        'COALESCE(sc.title, ls.title) AS scoreTitle, ' +
        'au.fileHash AS audioHash FROM set_items si ' +
        'LEFT JOIN scores sc ON sc.id = si.idScore ' +
        'LEFT JOIN linking lk ON lk.id = si.idLinking ' +
        'LEFT JOIN scores ls ON ls.id = lk.idScore ' +
        'LEFT JOIN audio au ON au.id = lk.idAudio ' +
        'WHERE si.idSet = :id ORDER BY si.itemOrder');
      try
        q.ParamByName('id').AsLargeInt := setId;
        q.Open;
        while not q.Eof do
        begin
          mineItems := mineItems + LowerCase(FieldStr(q, 'scoreHash')) + '|' +
            LowerCase(FieldStr(q, 'audioHash')) + ';';
          if mineTitles <> '' then
          begin
            mineTitles := mineTitles + '; ';
          end; // if
          mineTitles := mineTitles + FieldStr(q, 'scoreTitle');
          q.Next;
        end; // while
      finally
        q.Free;
      end; // try

      incomingItems := '';
      incomingTitles := '';
      if itemArr <> nil then
      begin
        for j := 0 to itemArr.Count - 1 do
        begin
          if itemArr.Items[j] is TJSONObject then
          begin
            itemObj := TJSONObject(itemArr.Items[j]);
            incomingItems := incomingItems +
              LowerCase(JsonText(itemObj, 'scoreHash')) + '|' +
              LowerCase(JsonText(itemObj, 'audioHash')) + ';';
            if incomingTitles <> '' then
            begin
              incomingTitles := incomingTitles + '; ';
            end; // if
            incomingTitles := incomingTitles +
              TitleForHash('scores', JsonText(itemObj, 'scoreHash'));
          end; // if
        end; // for
      end; // if

      changes := TList<TObject>.Create;
      try
        AddChange(changes, 'Name', 'name', mineName, name, fkText);
        AddChange(changes, 'Notes', 'notes', mineNotes, notes, fkText);
        if (incomingItems <> '') and (incomingItems <> mineItems) then
        begin
          change := TFieldChange.Create;
          change.Caption := 'Items';
          change.Column := '';
          change.Mine := mineTitles;
          change.Incoming := incomingTitles;
          change.Kind := fkText;
          change.Fill := mineItems = '';
          changes.Add(change);
        end; // if

        if changes.Count = 0 then
        begin
          Bump('setSame');
        end // if
        else
        begin
          useIncoming := False;
          if HasConflict(changes) then
          begin
            useIncoming := ResolveDetails('set', mineName, changes);
          end; // if
          ApplyChanges('sets', setId, changes, useIncoming);
          for n := 0 to changes.Count - 1 do
          begin
            change := TFieldChange(changes[n]);
            if (change.Column = '') and (change.Fill or useIncoming) then
            begin
              q := NewQuery('DELETE FROM set_items WHERE idSet = :id');
              try
                q.ParamByName('id').AsLargeInt := setId;
                q.ExecSQL;
              finally
                q.Free;
              end; // try
              InsertSetItems(setId, itemArr);
            end; // if
          end; // for
          Bump('setUpd');
        end; // else
      finally
        for n := 0 to changes.Count - 1 do
        begin
          changes[n].Free;
        end; // for
        changes.Free;
      end; // try
    end // if found
    else
    begin
      uniqueName := name;
      n := 1;
      repeat
        q := NewQuery('SELECT COUNT(*) AS n FROM sets ' +
          'WHERE name = :n COLLATE NOCASE');
        try
          q.ParamByName('n').AsString := uniqueName;
          q.Open;
          found := q.FieldByName('n').AsInteger > 0;
        finally
          q.Free;
        end; // try
        if found then
        begin
          Inc(n);
          if n = 2 then
          begin
            uniqueName := name + ' (imported)';
          end // if
          else
          begin
            uniqueName := name + ' (imported ' + IntToStr(n - 1) + ')';
          end; // else
        end; // if
      until not found;

      if uniqueName <> name then
      begin
        Bump('renamed');
        Note('Set "' + name + '" is saved as "' + uniqueName +
          '" because you already have a set with that name.');
      end; // if

      q := NewQuery('INSERT INTO sets (name, notes, guid) ' +
        'VALUES (:n, :notes, :g)');
      try
        q.ParamByName('n').AsString := uniqueName;
        q.ParamByName('notes').AsString := notes;
        q.ParamByName('g').AsString := guid;
        q.ExecSQL;
      finally
        q.Free;
      end; // try
      setId := Int64(DataModule1.connection.GetLastAutoGenValue(''));
      InsertSetItems(setId, itemArr);
      Bump('setNew');
    end; // else
  end; // for
end; // ImportSets

//***************************************************************************
//
// OPERATION : Build the closing report text from the counters and notes.
//
// I/P       : None
//
// O/P       : string - Multi-line report.
//
//***************************************************************************
function TPdlImporter.BuildReport: string;
const
  CKeys: array[0..15] of string = ('scoreNew', 'scoreSame', 'scoreUpd',
    'audioNew', 'audioSame', 'audioUpd', 'linkNew', 'pageTurns',
    'annotApply', 'annotAdd', 'annotRep', 'setNew', 'setSame', 'setUpd',
    'renamed', 'restored');
  CLabels: array[0..15] of string = ('Scores added',
    'Scores already present', 'Scores with details updated', 'Audio added',
    'Audio already present', 'Audio with details updated', 'Links added',
    'Page-turn schedules added or replaced', 'Annotations applied to scores',
    'Annotations added to existing scores',
    'Annotations replaced on existing scores', 'Sets added',
    'Sets already present', 'Sets updated', 'Items saved under a new name',
    'Missing files restored');

var
  n: Integer;
  i: Integer;

begin
  Result := 'Import complete.' + sLineBreak + sLineBreak;
  for i := Low(CKeys) to High(CKeys) do
  begin
    if FCounts.TryGetValue(CKeys[i], n) then
    begin
      Result := Result + Format('%s: %d', [CLabels[i], n]) + sLineBreak;
    end; // if
  end; // for

  if FNotes.Count > 0 then
  begin
    Result := Result + sLineBreak + 'Details:' + sLineBreak +
      FNotes.Text;
  end; // if
end; // BuildReport

//***************************************************************************
//
// OPERATION : Import everything in the package.
//
//             Raises EImportCancelled (after rolling back) when the user
//             cancels, or another exception on failure; in both cases the
//             library and the file folders are left as they were.
//
// I/P       : AOptions : TImportOptions - Choices from the import form.
//
//             APrompt : TImportPrompt - Shows per-item questions; may be nil
//             (conflicts then keep local values).
//
// O/P       : string - Report text.
//
//***************************************************************************
function TPdlImporter.Run(const AOptions: TImportOptions;
  APrompt: TImportPrompt): string;
begin
  if IsDamaged then
  begin
    raise Exception.Create('The package has been altered or damaged and ' +
      'cannot be imported.' + sLineBreak + FProblems.Text);
  end; // if

  // Matching is by stored hash, so refresh local path and hash first.
  CheckCatalogueFiles;

  FOptions := AOptions;
  FPrompt := APrompt;
  FDetailsSticky := 0;
  FAnnotationSticky := 0;
  FCounts.Clear;
  FNotes.Clear;
  FMoveFrom.Clear;
  FMoveTo.Clear;
  FMoved.Clear;
  FTempCount := 0;
  FTemp := TPath.Combine(TPath.GetTempPath,
    'PDLImport-' + StringReplace(TGUID.NewGuid.ToString, '{', '',
    [rfReplaceAll]).Replace('}', ''));
  TDirectory.CreateDirectory(FTemp);

  FZip := TZipFile.Create;
  try
    FZip.Open(FFileName, zmRead);
    DataModule1.connection.StartTransaction;
    try
      ImportFileItems('scores', True);
      ImportFileItems('audio', False);
      ImportLinks;
      ImportSets;
      MovePendingFiles;
      DataModule1.connection.Commit;
    except
      if DataModule1.connection.InTransaction then
      begin
        DataModule1.connection.Rollback;
      end; // if
      UndoMovedFiles;
      raise;
    end; // try
    FZip.Close;
    Result := BuildReport;
  finally
    FZip.Free;
    FZip := nil;
    try
      TDirectory.Delete(FTemp, True);
    except
      // Leftover temporary files are harmless.
    end; // try
  end; // try
end; // Run

//***************************************************************************
//
// OPERATION : Work out the status of one score or audio item against this
//             library, without changing anything.
//
// I/P       : ASection : string - 'scores' or 'audio'.
//
//             AIsScore : Boolean - True for a score.
//
//             AObject : TJSONObject - Incoming item.
//
// O/P       : string - Short status text.
//
//***************************************************************************
function TPdlImporter.ItemStatus(const ASection: string; AIsScore: Boolean;
  AObject: TJSONObject): string;
var
  q: TFDQuery;
  changes: TList<TObject>;
  hash: string;
  table: string;
  mineSummary: string;
  incomingSummary: string;
  i: Integer;

begin
  hash := JsonText(AObject, 'hash');
  if hash = '' then
  begin
    Result := 'No file hash';
    Exit;
  end; // if

  if AIsScore then
  begin
    table := 'scores';
  end // if
  else
  begin
    table := 'audio';
  end; // else

  q := TFDQuery.Create(nil);
  changes := TList<TObject>.Create;
  try
    q.Connection := DataModule1.connection;
    if not FindByHash(q, table, hash) then
    begin
      Result := 'New';
      Exit;
    end; // if

    if AIsScore then
    begin
      DiffScore(q, AObject, changes);
    end // if
    else
    begin
      DiffAudio(q, AObject, changes);
    end; // else

    if HasConflict(changes) then
    begin
      Result := 'Details differ';
    end // if
    else
    begin
      Result := 'Already present';
    end; // else

    if AIsScore and
       (AnnotationStateOf(FieldStr(q, 'annotations'),
          AObject.GetValue('annotations'), mineSummary,
          incomingSummary) = asDiffer) then
    begin
      Result := Result + ', annotations differ';
    end; // if
  finally
    for i := 0 to changes.Count - 1 do
    begin
      changes[i].Free;
    end; // for
    changes.Free;
    q.Free;
  end; // try
end; // ItemStatus

//***************************************************************************
//
// OPERATION : Work out the status of one set against this library.
//
// I/P       : AObject : TJSONObject - Incoming set.
//
// O/P       : string - 'New', 'Already present', 'Details differ' or a
//             name-clash note.
//
//***************************************************************************
function TPdlImporter.SetStatus(AObject: TJSONObject): string;
var
  q: TFDQuery;
  guid: string;

begin
  Result := 'New';
  guid := Trim(JsonText(AObject, 'guid'));
  q := NewQuery('SELECT name, notes FROM sets WHERE guid = :g COLLATE NOCASE');
  try
    q.ParamByName('g').AsString := guid;
    q.Open;
    if not q.Eof then
    begin
      if SameText(Trim(FieldStr(q, 'name')), Trim(JsonText(AObject, 'name'))) then
      begin
        Result := 'Already present (details and items checked on import)';
      end // if
      else
      begin
        Result := 'Already present under the name "' + FieldStr(q, 'name') +
          '"';
      end; // else
      Exit;
    end; // if
  finally
    q.Free;
  end; // try

  q := NewQuery('SELECT COUNT(*) AS n FROM sets WHERE name = :n COLLATE NOCASE');
  try
    q.ParamByName('n').AsString := Trim(JsonText(AObject, 'name'));
    q.Open;
    if q.FieldByName('n').AsInteger > 0 then
    begin
      Result := 'New (name already used: will be imported as "' +
        Trim(JsonText(AObject, 'name')) + ' (imported)")';
    end; // if
  finally
    q.Free;
  end; // try
end; // SetStatus

//***************************************************************************
//
// OPERATION : Describe the package contents and the status of each item
//             against this library, for the import form.
//
// I/P       : None
//
// O/P       : string - Multi-line text.
//
//***************************************************************************
function TPdlImporter.Describe: string;
var
  lines: TStringList;
  libObj: TJSONObject;
  runs: TJSONArray;
  items: TJSONArray;
  obj: TJSONObject;
  runObj: TJSONObject;
  linkArr: TJSONArray;
  itemArr: TJSONArray;
  itemObj: TJSONObject;
  stamp: TDateTime;
  text: string;
  line: string;
  i: Integer;
  j: Integer;

begin
  // Matching is by stored hash, so refresh local path and hash before the
  // contents list says whether each item is already present.
  if not IsDamaged then
  begin
    CheckCatalogueFiles;
  end; // if

  lines := TStringList.Create;
  try
    if IsDamaged then
    begin
      lines.Add('THIS PACKAGE HAS BEEN ALTERED OR DAMAGED AND CANNOT BE ' +
        'IMPORTED:');
      lines.AddStrings(FProblems);
      lines.Add('');
    end; // if

    libObj := JsonObjectOf(FManifest, 'library');
    if libObj <> nil then
    begin
      line := JsonText(libObj, 'name') + '  ' + JsonText(libObj, 'guid');
      if SameText(JsonText(libObj, 'guid'), LibraryGuid) then
      begin
        line := line + '  (this library)';
      end; // if
      lines.Add('Originating library: ' + line);
    end // if
    else
    begin
      lines.Add('Originating library: not recorded');
    end; // else
    lines.Add('Written by: ' + JsonText(FManifest, 'appName') + ' ' +
      JsonText(FManifest, 'appVersion'));

    text := JsonText(FManifest, 'created');
    if text <> '' then
    begin
      try
        stamp := ISO8601ToDate(text, True);
        lines.Add('Created: ' + DateTimeToStr(stamp));
      except
        lines.Add('Created: ' + text);
      end; // try
    end; // if
    text := JsonText(FManifest, 'modified');
    if text <> '' then
    begin
      try
        stamp := ISO8601ToDate(text, True);
        lines.Add('Last modified: ' + DateTimeToStr(stamp));
      except
        lines.Add('Last modified: ' + text);
      end; // try
    end; // if

    runs := JsonArray(FManifest, 'exports');
    if (runs <> nil) and (runs.Count > 0) then
    begin
      lines.Add('Export runs:');
      for i := 0 to runs.Count - 1 do
      begin
        if runs.Items[i] is TJSONObject then
        begin
          runObj := TJSONObject(runs.Items[i]);
          line := JsonText(runObj, 'date');
          try
            line := DateTimeToStr(ISO8601ToDate(line, True));
          except
            // Keep the raw text.
          end; // try
          line := '  ' + line + '  ' + JsonText(runObj, 'source');
          if JsonObjectOf(runObj, 'library') <> nil then
          begin
            line := line + '  by ' +
              JsonText(JsonObjectOf(runObj, 'library'), 'name');
          end; // if
          lines.Add(line);
        end; // if
      end; // for
    end; // if
    lines.Add('');

    items := JsonArray(FManifest, 'scores');
    if items <> nil then
    begin
      lines.Add(Format('SCORES (%d)', [items.Count]));
      for i := 0 to items.Count - 1 do
      begin
        if not (items.Items[i] is TJSONObject) then
        begin
          Continue;
        end; // if

        obj := TJSONObject(items.Items[i]);
        lines.Add('  ' + JsonText(obj, 'title') + '   [' +
          ItemStatus('scores', True, obj) + ']');
        linkArr := JsonArray(FManifest, 'links');
        if linkArr <> nil then
        begin
          for j := 0 to linkArr.Count - 1 do
          begin
            if (linkArr.Items[j] is TJSONObject) and
               SameText(JsonText(TJSONObject(linkArr.Items[j]), 'scoreHash'),
                 JsonText(obj, 'hash')) then
            begin
              lines.Add('      Audio: ' + TitleForHash('audio',
                JsonText(TJSONObject(linkArr.Items[j]), 'audioHash')));
            end; // if
          end; // for
        end; // if
      end; // for
      lines.Add('');
    end; // if

    items := JsonArray(FManifest, 'audio');
    if items <> nil then
    begin
      lines.Add(Format('AUDIO (%d)', [items.Count]));
      for i := 0 to items.Count - 1 do
      begin
        if items.Items[i] is TJSONObject then
        begin
          obj := TJSONObject(items.Items[i]);
          lines.Add('  ' + JsonText(obj, 'title') + '   [' +
            ItemStatus('audio', False, obj) + ']');
        end; // if
      end; // for
      lines.Add('');
    end; // if

    items := JsonArray(FManifest, 'sets');
    if items <> nil then
    begin
      lines.Add(Format('SETS (%d)', [items.Count]));
      for i := 0 to items.Count - 1 do
      begin
        if not (items.Items[i] is TJSONObject) then
        begin
          Continue;
        end; // if

        obj := TJSONObject(items.Items[i]);
        lines.Add('  ' + JsonText(obj, 'name') + '   [' + SetStatus(obj) + ']');
        itemArr := JsonArray(obj, 'items');
        if itemArr <> nil then
        begin
          for j := 0 to itemArr.Count - 1 do
          begin
            if itemArr.Items[j] is TJSONObject then
            begin
              itemObj := TJSONObject(itemArr.Items[j]);
              line := Format('      %d. %s', [j + 1,
                TitleForHash('scores', JsonText(itemObj, 'scoreHash'))]);
              if JsonText(itemObj, 'audioHash') <> '' then
              begin
                line := line + '  -  ' + TitleForHash('audio',
                  JsonText(itemObj, 'audioHash'));
              end; // if
              lines.Add(line);
            end; // if
          end; // for
        end; // if
      end; // for
    end; // if

    Result := lines.Text;
  finally
    lines.Free;
  end; // try
end; // Describe

end. // Pdl.Importer
