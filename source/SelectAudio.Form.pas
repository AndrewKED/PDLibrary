unit SelectAudio.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Actions,
  System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.ActnList, FMX.Dialogs, FMX.DialogService.Sync, FMX.StdCtrls,
  FMX.Edit, FMX.Controls.Presentation, FMX.Layouts, System.Rtti, FMX.Grid.Style,
  FMX.Grid, FMX.ScrollBox, FMX.Memo.Types, FMX.Memo, FMX.ListBox;

type
  TfSelectAudio = class(TForm)
    OpenDialog: TOpenDialog;
    sgFiles: TStringGrid;
    scTitle: TStringColumn;
    pBottom: TPanel;
    gbDetails: TGroupBox;
    eAlternateNames: TEdit;
    memNotes: TMemo;
    Label1: TLabel;
    Label4: TLabel;
    pOptions: TPanel;
    bSearch: TButton;
    bListen: TButton;
    Label6: TLabel;
    ePerformer: TEdit;
    ccChanter: TStringColumn;
    ccBagpipes: TStringColumn;
    ccDrums: TStringColumn;
    ccHarmonies: TStringColumn;
    ccOtherInstruments: TStringColumn;
    sbFilter: TSpeedButton;
    bAccept: TButton;
    bCancel: TButton;
    cbDefault: TCheckBox;
    procedure bAcceptClick(Sender: TObject);
    procedure bCancelClick(Sender: TObject);
    procedure FormActivate(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure sgFilesCellClick(const Column: TColumn; const Row: Integer);
    procedure sgFilesSelChanged(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure sgFilesHeaderClick(Column: TColumn);
    procedure sgFilesCellDblClick(const Column: TColumn; const Row: Integer);
    procedure bListenClick(Sender: TObject);
    procedure bSearchClick(Sender: TObject);
    procedure sbFilterClick(Sender: TObject);
  private
    { Private declarations }
    type
      TRecordDetail = record
        Id : Int64;
        AlternateTitle : String;
        Path : String;
        Notes : String;
        Performer : String;
        Chanter : Boolean;
        Bagpipes : Boolean;
        Drums : Boolean;
        Harmonies : Boolean;
        OtherInstruments : Boolean;
      end;
    var
      recordDetails : TArray<TRecordDetail>;
      sortFwd : Boolean;
      savedId : Int64;
      FSelectedAudioId: Int64;
      FselectedFilePath : String;
      FScoreId: Int64;
      FMakeDefault: Boolean;
    procedure RepairFilePaths;
    procedure LoadRecords(const selectId : Int64);
    procedure ShowSelectedRecord;
    function FileAlreadyListed(const fileHash : String;
                               const filePath : String;
                               out existingTitle : String) : Boolean;
    procedure LayoutFileColumns;
    function VerticalScrollBarWidth : Single;
    procedure SetupEscapeToCancel;
    procedure EscapeCancelExecute(Sender: TObject);
    procedure AcceptSelection;
    procedure UpdateDefaultCheckbox;
  public
    { Public declarations }
    function Execute(const AScoreId: Int64; const AScoreTitle: string;
                     out AAudioId: Int64): Boolean;
    property MakeDefault: Boolean read FMakeDefault;
    property SelectedFilePath : String read FselectedFilePath;
    property SelectedAudioId : Int64 read FSelectedAudioId;
  end;

var
  fSelectAudio: TfSelectAudio;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  Data.DB,
{$IFDEF MSWINDOWS}
  WinApi.Windows,
{$ENDIF}
  FireDAC.Stan.Param,
  Constants, Configuration, Data, PlayAudio.Form, NameSearch.Form, Form.Nested,
  Hash_Ops, FMX.Grid_Ops, Str_Ops;

{$R *.fmx}

//***************************************************************************
procedure TfSelectAudio.ShowSelectedRecord;
var
  row : Integer;

begin
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    eAlternateNames.Text := '';
    ePerformer.Text := '';
    memNotes.Text := '';
    Exit;
  end; // if

  eAlternateNames.Text := recordDetails[row].AlternateTitle;
  ePerformer.Text := recordDetails[row].Performer;
  memNotes.Text := recordDetails[row].Notes;
end; // ShowSelectedRecord

//***************************************************************************
//
// OPERATION : Report whether the records table already has this file, by
//             file hash or by relative path.
//
// I/P : fileHash : String - SHA-256 of the PDF file.
//
//       filePath : String - Path relative to the PDF folder.
//
//       existingTitle : String - Title of the matching row, when found.
//
// O/P : Boolean - TRUE when a matching file already exists.
//
//***************************************************************************
function TfSelectAudio.FileAlreadyListed(const fileHash : String;
                                         const filePath : String;
                                         out existingTitle : String) : Boolean;
begin
  existingTitle := '';
  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT title FROM audio ' +
    'WHERE (fileHash = :fileHash) OR ' +
    '(lower(path) = lower(:path)) ' +
    'LIMIT 1';
  DataModule1.query.ParamByName('fileHash').AsString := fileHash;
  DataModule1.query.ParamByName('path').AsString := filePath;
  DataModule1.query.Open;
  try
    Result := not DataModule1.query.IsEmpty;
    if Result then
      existingTitle := DataModule1.query.FieldByName('title').AsString;
  finally
    DataModule1.query.Close;
  end; // try
end; // FileAlreadyListed

//***************************************************************************
//
// OPERATION : If a stored Audio file is no longer at its path, find a file in
//             the Audio folder with the same SHA-256 and store that path.
//
// I/P : None
//
// O/P : None
//
//***************************************************************************
procedure TfSelectAudio.RepairfilePaths;
type
  TRecordFile = record
    Id : Int64;
    Path : String;
    FileHash : String;
  end;

var
  pdfDir : String;
  fullBase : String;
  rows : TArray<TRecordFile>;
  pdfFiles : TArray<String>;
  row : Integer;
  fileIndex : Integer;
  missing : Boolean;
  fullFile : String;
  relativePath : String;

begin
  pdfDir := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);
  if not TDirectory.Exists(pdfDir) then
    Exit;

  DataModule1.query.Close;
  DataModule1.query.SQL.Text := 'SELECT id, path, fileHash FROM audio';
  DataModule1.query.Open;
  try
    row := 0;
    while not DataModule1.query.Eof do
    begin
      SetLength(rows, row + 1);
      rows[row].Id := DataModule1.query.FieldByName('id').AsLargeInt;
      rows[row].Path := DataModule1.query.FieldByName('path').AsString;
      rows[row].FileHash := DataModule1.query.FieldByName('fileHash').AsString;
      Inc(row);
      DataModule1.query.Next;
    end; // while
  finally
    DataModule1.query.Close;
  end; // try

  missing := False;
  for row := 0 to High(rows) do
  begin
    if TPath.IsRelativePath(rows[row].Path) then
      fullFile := TPath.Combine(pdfDir, rows[row].Path)
    else
      fullFile := rows[row].Path;
    if not TFile.Exists(fullFile) then
      missing := True;
  end; // for
  if not missing then
    Exit;

  try
    pdfFiles := TDirectory.GetFiles(pdfDir, '*.mp3',
      TSearchOption.soAllDirectories);
  except
    Exit;
  end; // try

  fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(
    ExcludeTrailingPathDelimiter(pdfDir)));
  for row := 0 to High(rows) do
  begin
    if TPath.IsRelativePath(rows[row].Path) then
      fullFile := TPath.Combine(pdfDir, rows[row].Path)
    else
      fullFile := rows[row].Path;
    if TFile.Exists(fullFile) then
      Continue;

    for fileIndex := 0 to High(pdfFiles) do
    begin
      if not SameText(HashFile(pdfFiles[fileIndex]), rows[row].FileHash) then
        Continue;
      relativePath := TPath.GetFullPath(pdfFiles[fileIndex]);
      if not relativePath.StartsWith(fullBase, True) then
        Continue;
      relativePath := relativePath.Substring(fullBase.Length);
      DataModule1.query.Close;
      DataModule1.query.SQL.Text :=
        'UPDATE audio SET path = :path WHERE id = :id';
      DataModule1.query.ParamByName('path').AsString := relativePath;
      DataModule1.query.ParamByName('id').AsLargeInt := rows[row].Id;
      DataModule1.query.ExecSQL;
      Break;
    end; // for
  end; // for
end; // RepairFilePaths

//***************************************************************************
//
// OPERATION : Reload the records grid in alphabetical order and select
//             the row with the given id.
//
// I/P : selectId : Int64 - Row to select. The first row is selected when
//             this id is not in the table.
//
// O/P : None
//
//***************************************************************************
procedure TfSelectAudio.LoadRecords(const selectId : Int64);
var
  row : Integer;
  selectRow : Integer;

begin
{TODO -oAndrew Spencer -cGeneric : Repairing should be a maintenance function, under Settings, - not every time}
  RepairFilePaths;

  if (sortFwd) then
  begin
    scTitle.Header := 'Name (ascending alphabetically)';
  end // if
  else
  begin
    scTitle.Header := 'Name (descending alphabetically)';
  end; // else

  selectRow := 0;
  sgFiles.BeginUpdate;
  try
    sgFiles.RowCount := 0;
    SetLength(recordDetails, 0);
    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'SELECT id, title, path, alternateTitle, notes, ' +
      'performer, ' +
      'chanter, bagpipes, drums, harmonies, otherInstruments, ' +
      'CASE WHEN EXISTS (' +
      '  SELECT 1 FROM linking WHERE linking.idAudio = audio.id' +
      ') THEN ''Yes'' ELSE ''No'' END AS scoreAvailable ' +
      'FROM audio ' +
      IfThenS(sortFwd,
        'ORDER BY title COLLATE NOCASE',
        'ORDER BY title COLLATE NOCASE DESC'
      );
    DataModule1.query.Open;

    row := 0;
    while not DataModule1.query.Eof do
    begin
      SetLength(recordDetails, row + 1);
      sgFiles.RowCount := row + 1;
      sgFiles.Cells[0, row] :=
        DataModule1.query.FieldByName('title').AsString;
      sgFiles.Cells[1, row] :=
        IfThen(DataModule1.query.FieldByName('chanter').AsBoolean, 'Y', '');
      sgFiles.Cells[2, row] :=
        IfThen(DataModule1.query.FieldByName('bagpipes').AsBoolean, 'Y', '');
      sgFiles.Cells[3, row] :=
        IfThen(DataModule1.query.FieldByName('drums').AsBoolean, 'Y', '');
      sgFiles.Cells[4, row] :=
        IfThen(DataModule1.query.FieldByName('harmonies').AsBoolean, 'Y', '');
      sgFiles.Cells[5, row] :=
        IfThen(DataModule1.query.FieldByName('otherInstruments').AsBoolean, 'Y', '');

      recordDetails[row].Id :=
        DataModule1.query.FieldByName('id').AsLargeInt;
      recordDetails[row].AlternateTitle :=
        DataModule1.query.FieldByName('alternateTitle').AsString;
      recordDetails[row].Path :=
        DataModule1.query.FieldByName('path').AsString;
      recordDetails[row].Notes :=
        DataModule1.query.FieldByName('notes').AsString;
      recordDetails[row].Performer :=
        DataModule1.query.FieldByName('performer').AsString;
      recordDetails[row].Chanter :=
        DataModule1.query.FieldByName('chanter').AsBoolean;
      recordDetails[row].Bagpipes :=
        DataModule1.query.FieldByName('bagpipes').AsBoolean;
      recordDetails[row].Drums :=
        DataModule1.query.FieldByName('drums').AsBoolean;
      recordDetails[row].Harmonies :=
        DataModule1.query.FieldByName('harmonies').AsBoolean;
      recordDetails[row].OtherInstruments :=
        DataModule1.query.FieldByName('otherInstruments').AsBoolean;

      if recordDetails[row].Id = selectId then
        selectRow := row;
      Inc(row);
      DataModule1.query.Next;
    end; // while
    DataModule1.query.Close;
  finally
    sgFiles.EndUpdate;
  end; // try

  if sgFiles.RowCount > 0 then
  begin
    sgFiles.Selected := selectRow;
    savedId := recordDetails[selectRow].Id;
  end // if
  else
    sgFiles.Selected := -1;

  ShowSelectedRecord;
  LayoutFileColumns;
end; // LoadRecords

//***************************************************************************
//
// OPERATION : Refresh the details panel when the selected grid row changes.
//
// I/P : Sender : TObject - The grid whose selection changed.
//
// O/P : None
//
//***************************************************************************
procedure TfSelectAudio.sgFilesSelChanged(Sender: TObject);
begin
  if ((sgFiles.Selected >= 0) and
      (sgFiles.Selected < Length(recordDetails))) then
  begin
    savedId := recordDetails[sgFiles.Selected].Id;
  end; // if
  ShowSelectedRecord;
end; // sgFilesSelChanged

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.bCancelClick(Sender: TObject);
begin
  FSelectedAudioId := 0;
  FSelectedFilePath := '';
  ModalResult := mrCancel;
end;

//***************************************************************************
//
// OPERATION : Open the centred name search panel and move the audio grid
//             selection as the user types (case insensitive).
//
// I/P       : Sender : TObject - The Search button.
//
// O/P       : None
//
//***************************************************************************
procedure TfSelectAudio.bSearchClick(Sender: TObject);
var
  startRow: Integer;
  dlg: TfNameSearch;

begin
  if sgFiles.RowCount <= 0 then
  begin
    Exit;
  end; // if

  startRow := sgFiles.Selected;
  dlg := TfNameSearch.Create(Self);
  try
    if not dlg.Execute(
      procedure(const AText: string)
      var
        row: Integer;
      begin
        row := NameSearchFindRow(sgFiles, AText, startRow);
        if row >= 0 then
        begin
          sgFiles.Selected := row;
        end; // if
      end) then
    begin
      if (startRow >= 0) and (startRow < sgFiles.RowCount) then
      begin
        sgFiles.Selected := startRow;
      end; // if
    end; // if
  finally
    FreeAndNil(dlg);
  end; // try
  ShowSelectedRecord;
end; // bSearchClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.bListenClick(Sender: TObject);
var
  rootDir : String;
  storedPath : String;
  fPlayAudio : TfPlayAudio;

begin
  if (sgFiles.Row < 0) or (sgFiles.Row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  storedPath := Trim(recordDetails[sgFiles.Row].Path);
  if storedPath = '' then
  begin
    FMX.Dialogs.ShowMessage('This audio has no file path.');
    Exit;
  end; // if

  rootDir := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);
  if TPath.IsRelativePath(storedPath) then
  begin
    FselectedFilePath := TPath.Combine(rootDir, storedPath);
  end // if
  else
  begin
    FselectedFilePath := storedPath;
  end; // else

  if not TFile.Exists(selectedFilePath) then
  begin
    FMX.Dialogs.ShowMessage('File not found: ' + selectedFilePath);
    FselectedFilePath := '';
    Exit;
  end; // if

  fPlayAudio := TfPlayAudio.Create(self);
  try
    fPlayAudio.PlayFile(FselectedFilePath, sgFiles.Cells[0, sgFiles.Row]);
    fPlayAudio.ShowModal;
  finally
    fPlayAudio.Free;
  end;
end;

//***************************************************************************
//
// OPERATION : Return the thickness of the grid's vertical scrollbar.
//
// I/P : None
//
// O/P : Single - The scrollbar width, or 0 when it is not showing.
//
//***************************************************************************
function TfSelectAudio.VerticalScrollBarWidth : Single;

  function FindBar(parent : TFmxObject) : TScrollBar;
  var
    i : Integer;
    child : TFmxObject;

  begin
    Result := nil;
    if parent = nil then
      Exit;

    for i := 0 to parent.ChildrenCount - 1 do
    begin
      child := parent.Children[i];
      if (child is TScrollBar) and
         (TScrollBar(child).Orientation = TOrientation.Vertical) then
        Exit(TScrollBar(child));
      Result := FindBar(child);
      if Result <> nil then
        Exit;
    end; // for
  end; // FindBar

var
  bar : TScrollBar;

begin
  Result := 0;
  bar := FindBar(sgFiles);
  if (bar <> nil) and bar.Visible then
    Result := bar.Width;
end; // VerticalScrollBarWidth

//***************************************************************************
//
// OPERATION : Give the name column about 90% of the grid, and the audio
//             column the rest, leaving room for the vertical scrollbar.
//
// I/P : None
//
// O/P : None
//
//***************************************************************************
procedure TfSelectAudio.LayoutFileColumns;
begin
  ResizeGridColumns(sgFiles, [7, 1, 1, 1, 1, 1]);
  SetGridHeaderHeight(sgFiles, 46);
end; // LayoutFileColumns

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.FormActivate(Sender: TObject);
begin
  LayoutFileColumns;

  sgFiles.SetFocus;
end;

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.FormResize(Sender: TObject);
begin
  LayoutFileColumns;
end;

//***************************************************************************
//
// OPERATION : Load the audio table into the grid, in alphabetical order
//             of title.
//
// I/P : Sender : TObject - The form being created.
//
// O/P : None
//
//***************************************************************************

//***************************************************************************
//
// OPERATION : Wire Escape to cancel the modal dialog without accepting.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfSelectAudio.SetupEscapeToCancel;
var
  actions: TActionList;
  act: TAction;

begin
  actions := TActionList.Create(Self);
  act := TAction.Create(Self);
  act.ActionList := actions;
  act.ShortCut := vkEscape;
  act.OnExecute := EscapeCancelExecute;
end; // SetupEscapeToCancel

//***************************************************************************
//
// OPERATION : Close the form as Cancel so Main does not open a selection.
//
// I/P       : Sender : TObject - The Escape action.
//
// O/P       : None
//
//***************************************************************************
procedure TfSelectAudio.EscapeCancelExecute(Sender: TObject);
begin
  FselectedFilePath := '';
  ModalResult := mrCancel;
end; // EscapeCancelExecute

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.FormCreate(Sender: TObject);
begin
  SetupEscapeToCancel;
  FselectedFilePath := '';
  FSelectedAudioId := 0;
  FScoreId := 0;
  FMakeDefault := False;
  ModalResult := mrCancel;
  Caption := 'Select audio';
  if cbDefault <> nil then
  begin
    cbDefault.Visible := False;
    cbDefault.IsChecked := False;
  end; // if
  if sbFilter <> nil then
  begin
    sbFilter.Enabled := False;
  end; // if

  sortFwd := progConfig.ReadBool('ManageAudio', 'SortAscending', True);
  LoadRecords(-1);
end; // FormCreate

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.sgFilesCellClick(const Column: TColumn;
  const Row: Integer);
begin
  ShowSelectedRecord;
end;

//***************************************************************************
//
// OPERATION : Close the form and hand the chosen PDF path back to the
//             caller for display in the viewer.
//
// I/P : Column : TColumn - The column that was double-clicked.
//
//       Row : Integer - The row that was double-clicked.
//
// O/P : None
//
//***************************************************************************
procedure TfSelectAudio.sgFilesCellDblClick(const Column: TColumn;
  const Row: Integer);
begin
  AcceptSelection;
end; // sgFilesCellDblClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSelectAudio.sgFilesHeaderClick(Column: TColumn);
begin
  if (Column = scTitle) then
  begin
    sortFwd := not sortFwd;
    progConfig.WriteBool('ManageAudio', 'SortAscending', sortFwd);
    LoadRecords(savedId);
  end; // if
end;

//***************************************************************************
//
// OPERATION : Close the dialog accepting the currently selected score.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
//***************************************************************************
//
// OPERATION : Show the default checkbox only when this score already has
//             at least one linked audio file; keep it unchecked.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfSelectAudio.UpdateDefaultCheckbox;
var
  linkCount: Integer;

begin
  if cbDefault = nil then
  begin
    Exit;
  end; // if

  linkCount := 0;
  if FScoreId <> 0 then
  begin
    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'SELECT COUNT(*) AS linkCount FROM linking WHERE idScore = :idScore';
    DataModule1.query.ParamByName('idScore').AsLargeInt := FScoreId;
    DataModule1.query.Open;
    try
      linkCount := DataModule1.query.FieldByName('linkCount').AsInteger;
    finally
      DataModule1.query.Close;
    end; // try
  end; // if

  cbDefault.Visible := linkCount > 0;
  cbDefault.IsChecked := False;
end; // UpdateDefaultCheckbox

procedure TfSelectAudio.AcceptSelection;
var
  row: Integer;
  rootDir: string;
  storedPath: string;

begin
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  FSelectedAudioId := recordDetails[row].Id;
  FMakeDefault := (cbDefault <> nil) and cbDefault.Visible and cbDefault.IsChecked;
  FSelectedFilePath := '';
  storedPath := Trim(recordDetails[row].Path);
  if storedPath <> '' then
  begin
    rootDir := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);
    if TPath.IsRelativePath(storedPath) then
    begin
      FSelectedFilePath := TPath.Combine(rootDir, storedPath);
    end // if
    else
    begin
      FSelectedFilePath := storedPath;
    end; // else
  end; // if

  ModalResult := mrOk;
end; // AcceptSelection

//***************************************************************************
//
// OPERATION : Insert a new audio, or update the selected audio, then
//             reload the grid.
//
// I/P : Sender : TObject - The button that was clicked.
//
// O/P : None
//
//***************************************************************************
procedure TfSelectAudio.bAcceptClick(Sender: TObject);
begin
  AcceptSelection;
end; // bAcceptClick

procedure TfSelectAudio.sbFilterClick(Sender: TObject);
begin
  // To be managed, similar to filtering PDFs
end;

//***************************************************************************
//
// OPERATION : Show this form modally and return the chosen audio.id.
//
// I/P       : AScoreId : Int64 - scores.id that the audio will be linked to.
//
//             AScoreTitle : string - Parent PDF title for the caption.
//
//             AAudioId : Int64 - Receives the selected id when Result is True.
//
// O/P       : Boolean - True when the user accepted a row.
//
//***************************************************************************
function TfSelectAudio.Execute(const AScoreId: Int64; const AScoreTitle: string;
  out AAudioId: Int64): Boolean;
begin
  FScoreId := AScoreId;
  FSelectedAudioId := 0;
  FMakeDefault := False;
  FSelectedFilePath := '';
  AAudioId := 0;
  Caption := NestedFormCaption('Select audio file', AScoreTitle);
  ApplyNestedFormLayout(Self, 2);
  UpdateDefaultCheckbox;
  Result := ShowModal = mrOk;
  if Result then
  begin
    AAudioId := FSelectedAudioId;
    Result := AAudioId <> 0;
  end; // if
end; // Execute

end.