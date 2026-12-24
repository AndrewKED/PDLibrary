unit ManageAudio.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Actions,
  System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.ActnList, FMX.Dialogs, FMX.DialogService.Sync, FMX.StdCtrls,
  FMX.Edit, FMX.Controls.Presentation, FMX.Layouts, System.Rtti, FMX.Grid.Style,
  FMX.Grid, FMX.ScrollBox, FMX.Memo.Types, FMX.Memo, FMX.ListBox,
  Pdl.Select;

type
  TfManageAudio = class(TForm)
    OpenDialog: TOpenDialog;
    lblListStatus: TLabel;
    sgFiles: TStringGrid;
    ccSelect: TCheckColumn;
    scTitle: TStringColumn;
    pBottom: TPanel;
    gbDetails: TGroupBox;
    eName: TEdit;
    eAlternateNames: TEdit;
    memNotes: TMemo;
    Name: TLabel;
    Label1: TLabel;
    Label2: TLabel;
    lRelativeFileName: TLabel;
    Label4: TLabel;
    pOptions: TPanel;
    bAdd: TButton;
    bEdit: TButton;
    bDelete: TButton;
    bSearch: TButton;
    pEdit: TPanel;
    bAccept: TButton;
    bCancel: TButton;
    bOpenFile: TButton;
    bListen: TButton;
    Label6: TLabel;
    ePerformer: TEdit;
    scPDF: TStringColumn;
    Label3: TLabel;
    pInstruments: TPanel;
    cbChanter: TCheckBox;
    cbBagpipes: TCheckBox;
    cbHarmonies: TCheckBox;
    cbOtherInstruments: TCheckBox;
    cbDrums: TCheckBox;
    ccChanter: TStringColumn;
    ccBagpipes: TStringColumn;
    ccDrums: TStringColumn;
    ccHarmonies: TStringColumn;
    ccOtherInstruments: TStringColumn;
    sbFilter: TSpeedButton;
    bExport: TButton;
    procedure bAddClick(Sender: TObject);
    procedure bEditClick(Sender: TObject);
    procedure bAcceptClick(Sender: TObject);
    procedure bCancelClick(Sender: TObject);
    procedure FormActivate(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure sgFilesCellClick(const Column: TColumn; const Row: Integer);
    procedure sgFilesSelChanged(Sender: TObject);
    procedure bOpenFileClick(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure sgFilesHeaderClick(Column: TColumn);
    procedure sgFilesCellDblClick(const Column: TColumn; const Row: Integer);
    procedure bListenClick(Sender: TObject);
    procedure bDeleteClick(Sender: TObject);
    procedure bSearchClick(Sender: TObject);
    procedure bExportClick(Sender: TObject);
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
      editingRecord : Boolean;
      addingRecord : Boolean;
      exportingRecord : Boolean;
      sortFwd : Boolean;
      savedId : Int64;
      FselectedFilePath : String;
      FExportIds: TExportIdList;
    procedure SetEditing(const editing : Boolean);
    procedure SetExporting(const exporting : Boolean);
    procedure ApplyExportChecksToGrid;
    procedure TickShownExportRows;
    procedure AcceptExport;
    function CurrentExportTitle: string;
    procedure UpdateListStatus;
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
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: WideChar; Shift: TShiftState);
  public
    { Public declarations }
    property SelectedFilePath : String read FselectedFilePath;
  end;

var
  fManageAudio: TfManageAudio;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  Data.DB,
{$IFDEF MSWINDOWS}
  WinApi.Windows,
{$ENDIF}
  FireDAC.Stan.Param,
  Constants, Configuration, Data, PlayAudio.Form, NameSearch.Form,
  Pdl.Package,
  Hash_Ops, FMX.Grid_Ops, Str_Ops;

{$R *.fmx}

//***************************************************************************
procedure TfManageAudio.ShowSelectedRecord;
var
  row : Integer;
  rootDir : String;
  storedPath : String;
  fullBase : String;
  fullPath : String;

begin
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    eName.Text := '';
    eAlternateNames.Text := '';
    ePerformer.Text := '';
    lRelativeFileName.Text := '';
    memNotes.Text := '';
    cbChanter.IsChecked := FALSE;
    cbBagpipes.IsChecked := FALSE;
    cbDrums.IsChecked := FALSE;
    cbHarmonies.IsChecked := FALSE;
    cbOtherInstruments.IsChecked := FALSE;
    Exit;
  end; // if

  eName.Text := sgFiles.Cells[1, row];
  eAlternateNames.Text := recordDetails[row].AlternateTitle;
  ePerformer.Text := recordDetails[row].Performer;
  memNotes.Text := recordDetails[row].Notes;
  cbChanter.IsChecked := recordDetails[row].Chanter;
  cbBagpipes.IsChecked := recordDetails[row].Bagpipes;
  cbDrums.IsChecked := recordDetails[row].Drums;
  cbHarmonies.IsChecked := recordDetails[row].Harmonies;
  cbOtherInstruments.IsChecked := recordDetails[row].OtherInstruments;

  storedPath := recordDetails[row].Path;
  if storedPath = '' then
    lRelativeFileName.Text := ''
  else if TPath.IsRelativePath(storedPath) then
    lRelativeFileName.Text := storedPath
  else
  begin
    rootDir := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);
    fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(rootDir));
    fullPath := TPath.GetFullPath(storedPath);
    if fullPath.StartsWith(fullBase, True) then
      lRelativeFileName.Text := fullPath.Substring(fullBase.Length)
    else
      lRelativeFileName.Text := storedPath;
  end; // if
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
function TfManageAudio.FileAlreadyListed(const fileHash : String;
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
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfManageAudio.SetEditing(const editing : Boolean);
begin
  editingRecord := editing;

  eName.ReadOnly := not editing;
  eAlternateNames.ReadOnly := not editing;
  ePerformer.ReadOnly := not editing;
  memNotes.ReadOnly := not editing;
  bOpenFile.Visible := editing;
  pInstruments.Enabled := editing;
//  cbChanter.Enabled := editing;
//  cbBagpipes.Enabled := editing;
//  cbDrums.Enabled := editing;
//  cbHarmonies.Enabled := editing;
//  cbOtherInstruments.Enabled := editing;

  sgFiles.Enabled := not editing;
  pOptions.Visible := not editing;
  pEdit.Visible := editing;
end;

//***************************************************************************
//
// OPERATION : Enter or leave audio export mode.
//
//             The Select column is shown, catalogue actions are hidden,
//             and Search / Filter stay available. The current row is
//             pre-ticked when export mode starts.
//
// I/P       : exporting : Boolean - True to enter export mode.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.SetExporting(const exporting : Boolean);
var
  row: Integer;

begin
  exportingRecord := exporting;
  ccSelect.Visible := exporting;
  ccSelect.ReadOnly := True;

  bAdd.Visible := not exporting;
  bEdit.Visible := not exporting;
  bDelete.Visible := not exporting;
  bListen.Visible := not exporting;
  bExport.Visible := not exporting;
  bSearch.Visible := True;
  sbFilter.Visible := True;
  ArrangeLeftControls([bListen, bAdd, bEdit, bDelete, bSearch, sbFilter,
    bExport]);

  pOptions.Visible := True;
  pEdit.Visible := exporting;
  sgFiles.Enabled := True;
  if exporting then
  begin
    bAccept.Hint := 'Export';
  end // if
  else
  begin
    bAccept.Hint := 'Accept';
  end; // else

  if exporting then
  begin
    FExportIds.Clear;
    row := sgFiles.Selected;
    if (row >= 0) and (row < Length(recordDetails)) then
    begin
      FExportIds.Include(recordDetails[row].Id);
    end; // if
    ApplyExportChecksToGrid;
  end // if
  else
  begin
    FExportIds.Clear;
  end; // else

  UpdateListStatus;
  LayoutFileColumns;
end; // SetExporting

//***************************************************************************
//
// OPERATION : Refresh the Select checkboxes from the ticked audio ids.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.ApplyExportChecksToGrid;
var
  ids: TArray<Int64>;
  row: Integer;

begin
  SetLength(ids, Length(recordDetails));
  for row := 0 to High(recordDetails) do
  begin
    ids[row] := recordDetails[row].Id;
  end; // for
  ApplyExportChecks(sgFiles, 0, ids, FExportIds);
end; // ApplyExportChecksToGrid

//***************************************************************************
//
// OPERATION : Tick every audio file currently shown in the grid, including
//             rows that are scrolled off-screen. Hidden catalogue rows
//             that are not in the current list are left unchanged.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.TickShownExportRows;
var
  row: Integer;

begin
  if (not exportingRecord) or (FExportIds = nil) then
  begin
    Exit;
  end; // if

  for row := 0 to High(recordDetails) do
  begin
    FExportIds.Include(recordDetails[row].Id);
  end; // for

  ApplyExportChecksToGrid;
  UpdateListStatus;
end; // TickShownExportRows

//***************************************************************************
//
// OPERATION : Return the title of the first ticked audio file, for the
//             default package file name.
//
// I/P       : None
//
// O/P       : string - Title, or blank when nothing is ticked.
//
//***************************************************************************
function TfManageAudio.CurrentExportTitle: string;
var
  row: Integer;
  ids: TArray<Int64>;

begin
  Result := '';
  ids := FExportIds.ToArray;
  if Length(ids) = 0 then
  begin
    Exit;
  end; // if

  for row := 0 to High(recordDetails) do
  begin
    if recordDetails[row].Id = ids[0] then
    begin
      Result := sgFiles.Cells[1, row];
      Exit;
    end; // if
  end; // for
end; // CurrentExportTitle

//***************************************************************************
//
// OPERATION : Save the ticked audio files to a new .pdl package, or add
//             them to an existing one.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.AcceptExport;
var
  fileName: string;
  addToExisting: Boolean;

begin
  if (FExportIds = nil) or (FExportIds.Count = 0) then
  begin
    FMX.Dialogs.ShowMessage('Tick at least one audio file to export.');
    Exit;
  end; // if

  if not ChoosePdlFile(Self, SuggestedPdlName(CurrentExportTitle),
    fileName, addToExisting) then
  begin
    Exit;
  end; // if

  try
    if not WriteExportPackage(fileName, ekAudio, FExportIds.ToArray,
      addToExisting, ConfirmPackageReplace) then
    begin
      Exit;
    end; // if
  except
    on E: Exception do
    begin
      FMX.Dialogs.ShowMessage('The package could not be written.' +
        sLineBreak + sLineBreak + E.Message);
      Exit;
    end; // on
  end; // try

  if addToExisting then
  begin
    FMX.Dialogs.ShowMessage('Added to ' + fileName);
  end // if
  else
  begin
    FMX.Dialogs.ShowMessage('Exported to ' + fileName);
  end; // else
  SetExporting(False);
end; // AcceptExport

//***************************************************************************
//
// OPERATION : Show the audio list count, and the export selection count
//             while export mode is active.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.UpdateListStatus;
begin
  if lblListStatus = nil then
  begin
    Exit;
  end; // if

  lblListStatus.Text := Format('%d audio file(s)', [sgFiles.RowCount]);
  if exportingRecord and (FExportIds <> nil) then
  begin
    lblListStatus.Text := ExportStatusText(lblListStatus.Text,
      FExportIds.Count);
  end; // if
end; // UpdateListStatus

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
procedure TfManageAudio.RepairfilePaths;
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
procedure TfManageAudio.LoadRecords(const selectId : Int64);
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
      sgFiles.Cells[0, row] := ExportCheckText(False);
      sgFiles.Cells[1, row] :=
        DataModule1.query.FieldByName('title').AsString;
      sgFiles.Cells[2, row] :=
        IfThen(DataModule1.query.FieldByName('chanter').AsBoolean, 'Y', '');
      sgFiles.Cells[3, row] :=
        IfThen(DataModule1.query.FieldByName('bagpipes').AsBoolean, 'Y', '');
      sgFiles.Cells[4, row] :=
        IfThen(DataModule1.query.FieldByName('drums').AsBoolean, 'Y', '');
      sgFiles.Cells[5, row] :=
        IfThen(DataModule1.query.FieldByName('harmonies').AsBoolean, 'Y', '');
      sgFiles.Cells[6, row] :=
        IfThen(DataModule1.query.FieldByName('otherInstruments').AsBoolean, 'Y', '');
      sgFiles.Cells[7, row] :=
        DataModule1.query.FieldByName('scoreAvailable').AsString;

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

  bEdit.Enabled := sgFiles.RowCount > 0;
  if sgFiles.RowCount > 0 then
  begin
    sgFiles.Selected := selectRow;
    savedId := recordDetails[selectRow].Id;
  end // if
  else
    sgFiles.Selected := -1;

  ShowSelectedRecord;
  if exportingRecord then
  begin
    ApplyExportChecksToGrid;
  end; // if
  UpdateListStatus;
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
procedure TfManageAudio.sgFilesSelChanged(Sender: TObject);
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
procedure TfManageAudio.bAddClick(Sender: TObject);
begin
  addingRecord := True;
  SetEditing(TRUE);

  eName.Text := '';
  eAlternateNames.Text := '';
  ePerformer.Text := '';
  lRelativeFileName.Text := '';
  memNotes.Text := '';
  cbChanter.IsChecked := FALSE;
  cbBagpipes.IsChecked := FALSE;
  cbDrums.IsChecked := FALSE;
  cbHarmonies.IsChecked := FALSE;
  cbOtherInstruments.IsChecked := FALSE;

  bOpenFile.SetFocus;
  bOpenFileClick(Sender);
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
procedure TfManageAudio.bCancelClick(Sender: TObject);
begin
  if exportingRecord then
  begin
    SetExporting(False);
    Exit;
  end; // if

  addingRecord := False;
  SetEditing(FALSE);
  ShowSelectedRecord;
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
procedure TfManageAudio.bEditClick(Sender: TObject);
begin
  if ((sgFiles.Selected < 0) or
      (sgFiles.Selected >= Length(recordDetails))) then
  begin
    Exit;
  end;

  addingRecord := False;
  SetEditing(TRUE);

  eName.SetFocus;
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
procedure TfManageAudio.bExportClick(Sender: TObject);
begin
  if editingRecord or exportingRecord then
  begin
    Exit;
  end; // if
  if sgFiles.RowCount <= 0 then
  begin
    FMX.Dialogs.ShowMessage('There are no audio files to export.');
    Exit;
  end; // if

  SetExporting(True);
end; // bExportClick

//***************************************************************************
//
// OPERATION : Store the chosen PDF as a path relative to the configured
//             PDF folder, and fill a blank name from that file.
//
// I/P : Sender : TObject - The button that was clicked.
//
// O/P : None
//
//***************************************************************************
procedure TfManageAudio.bOpenFileClick(Sender: TObject);
var
  rootDir : String;
  fullBase : String;
  fullPath : String;
  relativePath : String;

begin
  rootDir := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);

  relativePath := Trim(lRelativeFileName.Text);
  if relativePath = '' then
  begin
    // Adding, or no file chosen yet
    OpenDialog.InitialDir := rootDir;
    OpenDialog.FileName := '';
  end // if
  else
  begin
    // Editing: show the current file (may be in a subfolder)
    fullPath := TPath.GetFullPath(TPath.Combine(rootDir, relativePath));
    OpenDialog.InitialDir := TPath.GetDirectoryName(fullPath);
    OpenDialog.FileName := TPath.GetFileName(relativePath);;
  end; // else

  if not OpenDialog.Execute then
    Exit;

  fullPath := OpenDialog.FileName;
  if TPath.IsRelativePath(fullPath) then
    fullPath := TPath.Combine(rootDir, fullPath);
  fullPath := TPath.GetFullPath(fullPath);
  fullPath := fullPath.Replace('/', TPath.DirectorySeparatorChar);

  if not SameText(TPath.GetExtension(fullPath), '.mp3') then
  begin
    FMX.Dialogs.ShowMessage('Choose an audio file.');
    Exit;
  end; // if

  fullBase := TPath.GetFullPath(ExcludeTrailingPathDelimiter(rootDir));
  fullBase := IncludeTrailingPathDelimiter(
    fullBase.Replace('/', TPath.DirectorySeparatorChar));

  if not fullPath.StartsWith(fullBase, True) then
  begin
    FMX.Dialogs.ShowMessage(
      'Choose an audio file inside the configured audio folder.');
    Exit;
  end; // if

  relativePath := fullPath.Substring(fullBase.Length);
  lRelativeFileName.Text := relativePath;
  if Trim(eName.Text) = '' then
    eName.Text := TPath.GetFileNameWithoutExtension(relativePath);
end; // bOpenFileClick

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
procedure TfManageAudio.bSearchClick(Sender: TObject);
var
  startRow: Integer;
  dlg: TfNameSearch;

begin
  if editingRecord then
  begin
    Exit;
  end; // if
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
        row := NameSearchFindRow(sgFiles, AText, startRow, 1);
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
procedure TfManageAudio.bListenClick(Sender: TObject);
begin
  if exportingRecord then
  begin
    Exit;
  end; // if
  sgFilesCellDblClick(scTitle, sgFiles.Row);
end;

//***************************************************************************
//
// OPERATION : Delete the selected audio from the catalogue, after
//             confirmation.
//
//             The prompt says how many scores the audio is linked to and
//             how many sets use it through one of those links.
//
//             Only the audio's score links and its audio row are deleted
//             (the database also drops the links' audio page turns). Set
//             items that play a score with this audio are kept, as plain
//             score items, so no set loses a score. Scores that last played
//             this audio forget that choice and fall back to their default.
//             A score whose default audio this was gets its remaining link
//             with the lowest id (linked earliest) as the new default. The audio file on
//             disk, and the scores, are kept.
//
//             Afterwards the next row (or, at the end, the previous one) is
//             selected.
//
// I/P       : Sender : TObject - The Delete button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.bDeleteClick(Sender: TObject);
var
  row : Integer;
  audioId : Int64;
  nextId : Int64;
  title : String;
  scoreCount : Integer;
  setCount : Integer;
  usageText : String;

begin
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  audioId := recordDetails[row].Id;
  title := sgFiles.Cells[1, row];

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT ' +
    '(SELECT COUNT(DISTINCT idScore) FROM linking ' +
    ' WHERE idAudio = :idScoreAudio) AS scoreCount, ' +
    '(SELECT COUNT(DISTINCT set_items.idSet) FROM set_items ' +
    ' JOIN linking ON linking.id = set_items.idLinking ' +
    ' WHERE linking.idAudio = :idSetAudio) AS setCount';
  DataModule1.query.ParamByName('idScoreAudio').AsLargeInt := audioId;
  DataModule1.query.ParamByName('idSetAudio').AsLargeInt := audioId;
  DataModule1.query.Open;
  try
    scoreCount := DataModule1.query.FieldByName('scoreCount').AsInteger;
    setCount := DataModule1.query.FieldByName('setCount').AsInteger;
  finally
    DataModule1.query.Close;
  end; // try

  case scoreCount of
    0:
    begin
      usageText := 'It is not linked to any scores.';
    end; // 0
    1:
    begin
      usageText := 'It is linked to 1 score; that link will be removed.';
    end; // 1
  else
    begin
      usageText := Format('It is linked to %d scores; those links will ' +
                          'be removed.', [scoreCount]);
    end; // else
  end; // case

  if setCount = 1 then
  begin
    usageText := usageText + sLineBreak + sLineBreak +
      'It is also used in 1 set. The set keeps its score, but will no ' +
      'longer play this audio.';
  end // if
  else if setCount > 1 then
  begin
    usageText := usageText + sLineBreak + sLineBreak +
      Format('It is also used in %d sets. The sets keep their scores, ' +
             'but will no longer play this audio.', [setCount]);
  end; // else if

  if TDialogServiceSync.MessageDialog(
       'Delete audio "' + title + '"?' + sLineBreak + sLineBreak +
       usageText + sLineBreak + sLineBreak +
       'The audio file and the scores are kept.',
       TMsgDlgType.mtConfirmation,
       [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
       TMsgDlgBtn.mbNo, 0) <> mrYes then
  begin
    Exit;
  end; // if

  if row + 1 < Length(recordDetails) then
  begin
    nextId := recordDetails[row + 1].Id;
  end // if
  else if row > 0 then
  begin
    nextId := recordDetails[row - 1].Id;
  end // else if
  else
  begin
    nextId := -1;
  end; // else

  DataModule1.connection.StartTransaction;
  try
    // A set item is either a score or a score+audio link; keep the score.
    DataModule1.query.SQL.Text :=
      'UPDATE set_items ' +
      'SET idScore = (SELECT linking.idScore FROM linking ' +
      '               WHERE linking.id = set_items.idLinking), ' +
      'idLinking = NULL ' +
      'WHERE idLinking IN (SELECT id FROM linking WHERE idAudio = :idAudio)';
    DataModule1.query.ParamByName('idAudio').AsLargeInt := audioId;
    DataModule1.query.ExecSQL;

    DataModule1.query.SQL.Text :=
      'UPDATE scores SET idLastAudio = NULL WHERE idLastAudio = :idAudio';
    DataModule1.query.ParamByName('idAudio').AsLargeInt := audioId;
    DataModule1.query.ExecSQL;

    // Where this audio was a score's default, the score's remaining link
    // with the lowest id (the one linked earliest, so presumably the most
    // important) becomes its default instead.
    DataModule1.query.SQL.Text :=
      'UPDATE linking SET defaultAudio = 1 ' +
      'WHERE idAudio <> :idAudio ' +
      'AND id = (SELECT MIN(other.id) FROM linking other ' +
      '          WHERE other.idScore = linking.idScore ' +
      '          AND other.idAudio <> :idOtherAudio) ' +
      'AND idScore IN (SELECT idScore FROM linking ' +
      '                WHERE idAudio = :idDeletedAudio ' +
      '                AND defaultAudio = 1)';
    DataModule1.query.ParamByName('idAudio').AsLargeInt := audioId;
    DataModule1.query.ParamByName('idOtherAudio').AsLargeInt := audioId;
    DataModule1.query.ParamByName('idDeletedAudio').AsLargeInt := audioId;
    DataModule1.query.ExecSQL;

    DataModule1.query.SQL.Text :=
      'DELETE FROM linking WHERE idAudio = :idAudio';
    DataModule1.query.ParamByName('idAudio').AsLargeInt := audioId;
    DataModule1.query.ExecSQL;

    DataModule1.query.SQL.Text := 'DELETE FROM audio WHERE id = :id';
    DataModule1.query.ParamByName('id').AsLargeInt := audioId;
    DataModule1.query.ExecSQL;

    DataModule1.connection.Commit;
  except
    on E: Exception do
    begin
      DataModule1.connection.Rollback;
      FMX.Dialogs.ShowMessage('The audio could not be deleted.' +
        sLineBreak + sLineBreak + E.Message);
      Exit;
    end; // on
  end; // try

  LoadRecords(nextId);
end; // bDeleteClick

//***************************************************************************
//
// OPERATION : Return the thickness of the grid's vertical scrollbar.
//
// I/P : None
//
// O/P : Single - The scrollbar width, or 0 when it is not showing.
//
//***************************************************************************
function TfManageAudio.VerticalScrollBarWidth : Single;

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
procedure TfManageAudio.LayoutFileColumns;
begin
  ResizeGridColumns(sgFiles, [1, 7, 1, 1, 1, 1, 1, 2]);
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
procedure TfManageAudio.FormActivate(Sender: TObject);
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
procedure TfManageAudio.FormResize(Sender: TObject);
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
// OPERATION : Wire Escape to cancel the modal dialog without accepting,
//             and handle Ctrl-A on the form.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.SetupEscapeToCancel;
var
  actions: TActionList;
  act: TAction;

begin
  actions := TActionList.Create(Self);
  act := TAction.Create(Self);
  act.ActionList := actions;
  act.ShortCut := vkEscape;
  act.OnExecute := EscapeCancelExecute;

  OnKeyDown := FormKeyDown;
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
procedure TfManageAudio.EscapeCancelExecute(Sender: TObject);
begin
  if exportingRecord then
  begin
    SetExporting(False);
    Exit;
  end; // if

  FselectedFilePath := '';
  ModalResult := mrCancel;
end; // EscapeCancelExecute

//***************************************************************************
//
// OPERATION : In export mode, tick every audio file currently shown in
//             the grid when Ctrl-A is pressed. Text fields keep the
//             usual select-all behaviour.
//
// I/P       : Sender : TObject - The form.
//
//             Key / KeyChar / Shift - Keystroke details.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FormKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
var
  focusedObj: TObject;

begin
  if exportingRecord and (Key = vkA) and (ssCtrl in Shift) and
     (not (ssAlt in Shift)) then
  begin
    focusedObj := nil;
    if Focused <> nil then
    begin
      focusedObj := Focused.GetObject;
    end; // if

    if (not (focusedObj is TCustomEdit)) and
       (not (focusedObj is TCustomMemo)) then
    begin
      TickShownExportRows;
      Key := 0;
      KeyChar := #0;
    end; // if
  end; // if
end; // FormKeyDown

procedure TfManageAudio.FormCreate(Sender: TObject);
begin
  SetupEscapeToCancel;
  FselectedFilePath := '';
  addingRecord := False;
  exportingRecord := False;
  FExportIds := TExportIdList.Create;
  ccSelect.Visible := False;
  SetEditing(FALSE);

  sortFwd := progConfig.ReadBool('ManageAudio', 'SortAscending', True);
  LoadRecords(-1);
end; // FormCreate

//***************************************************************************
//
// OPERATION : Free the export selection list.
//
// I/P       : Sender : TObject - The form being destroyed.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FExportIds);
end; // FormDestroy

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfManageAudio.sgFilesCellClick(const Column: TColumn;
  const Row: Integer);
begin
  if exportingRecord and (Column = ccSelect) and
     (Row >= 0) and (Row < Length(recordDetails)) then
  begin
    FExportIds.Toggle(recordDetails[Row].Id);
    sgFiles.Cells[0, Row] :=
      ExportCheckText(FExportIds.Contains(recordDetails[Row].Id));
    UpdateListStatus;
  end; // if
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
procedure TfManageAudio.sgFilesCellDblClick(const Column: TColumn;
  const Row: Integer);
var
  rootDir : String;
  storedPath : String;
  fPlayAudio : TfPlayAudio;

begin
  if editingRecord or exportingRecord then
  begin
    Exit;
  end; // if

  if (Row < 0) or (Row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  storedPath := Trim(recordDetails[Row].Path);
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
    fPlayAudio.PlayFile(FselectedFilePath, sgFiles.Cells[1, Row]);
    fPlayAudio.ShowModal;
  finally
    fPlayAudio.Free;
  end;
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
procedure TfManageAudio.sgFilesHeaderClick(Column: TColumn);
begin
  if ((Column = scTitle) and (not editingRecord)) then
  begin
    sortFwd := not sortFwd;
    progConfig.WriteBool('ManageAudio', 'SortAscending', sortFwd);
    LoadRecords(savedId);
  end; // if
end;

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
procedure TfManageAudio.bAcceptClick(Sender: TObject);
var
  fileName : String;
  filePath : String;
  row : Integer;
  fullFile : String;
  fileHash : String;
  existingTitle : String;

begin
  if exportingRecord then
  begin
    AcceptExport;
    Exit;
  end; // if

  fileName := Trim(eName.Text);
  filePath := Trim(lRelativeFileName.Text);
  if fileName = '' then
  begin
    FMX.Dialogs.ShowMessage('Enter a name for this audio.');
    eName.SetFocus;
    Exit;
  end; // if
  if filePath = '' then
  begin
    FMX.Dialogs.ShowMessage('Choose an audio file.');
    Exit;
  end; // if

  fullFile := TPath.Combine(
    progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath),
    filePath);
  if not TFile.Exists(fullFile) then
  begin
    FMX.Dialogs.ShowMessage('The audio file could not be found.');
    Exit;
  end; // if
  try
    fileHash := HashFile(fullFile);
  except
    FMX.Dialogs.ShowMessage('The audio file could not be read.');
    Exit;
  end; // try

  if addingRecord then
  begin
    if FileAlreadyListed(fileHash, filePath, existingTitle) then
    begin
      if TDialogServiceSync.MessageDialog(
           Format(
             'This audio is already in the list as "%s".%sAdd another entry for it?',
             [existingTitle, sLineBreak]),
           TMsgDlgType.mtWarning,
           [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
           TMsgDlgBtn.mbNo, 0) <> mrYes then
        begin
          Exit;
        end; // if
    end; // if
  end; // if

  eName.Text := fileName;
  if addingRecord then
  begin
    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'INSERT INTO audio (title, path, fileHash, alternateTitle, ' +
      'performer, notes, chanter, bagpipes, drums, harmonies, otherInstruments) ' +
      'VALUES (:title, :path, :fileHash, :alternateTitle, ' +
      ':performer, :notes, ' +
      ':chanter, :bagpipes, :drums, :harmonies, :otherInstruments)';
    DataModule1.query.ParamByName('title').AsString := fileName;
    DataModule1.query.ParamByName('path').AsString := filePath;
    DataModule1.query.ParamByName('fileHash').AsString := fileHash;
    DataModule1.query.ParamByName('alternateTitle').AsString :=
      Trim(eAlternateNames.Text);
    DataModule1.query.ParamByName('performer').AsString :=
      Trim(ePerformer.Text);
    DataModule1.query.ParamByName('notes').AsString := memNotes.Text;
    DataModule1.query.ParamByName('chanter').AsBoolean := cbChanter.IsChecked;
    DataModule1.query.ParamByName('bagpipes').AsBoolean := cbBagpipes.IsChecked;
    DataModule1.query.ParamByName('drums').AsBoolean := cbDrums.IsChecked;
    DataModule1.query.ParamByName('harmonies').AsBoolean := cbHarmonies.IsChecked;
    DataModule1.query.ParamByName('otherInstruments').AsBoolean := cbOtherInstruments.IsChecked;
  end // if
  else
  begin
    row := sgFiles.Selected;
    if (row < 0) or (row >= Length(recordDetails)) then
      Exit;
    savedId := recordDetails[row].Id;
    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'UPDATE audio ' +
      'SET title = :title, path = :path, fileHash = :fileHash, ' +
      'alternateTitle = :alternateTitle, ' +
      'performer = :performer, notes = :notes, ' +
      'chanter = :chanter, bagpipes = :bagpipes,' +
      'drums = :drums, harmonies = :harmonies, otherInstruments = :otherInstruments ' +
      'WHERE id = :id';
    DataModule1.query.ParamByName('title').AsString := fileName;
    DataModule1.query.ParamByName('path').AsString := filePath;
    DataModule1.query.ParamByName('fileHash').AsString := fileHash;
    DataModule1.query.ParamByName('alternateTitle').AsString :=
      Trim(eAlternateNames.Text);
    DataModule1.query.ParamByName('performer').AsString :=
      Trim(ePerformer.Text);
    DataModule1.query.ParamByName('notes').AsString := memNotes.Text;
    DataModule1.query.ParamByName('id').AsLargeInt := savedId;
    DataModule1.query.ParamByName('chanter').AsBoolean := cbChanter.IsChecked;
    DataModule1.query.ParamByName('bagpipes').AsBoolean := cbBagpipes.IsChecked;
    DataModule1.query.ParamByName('drums').AsBoolean := cbDrums.IsChecked;
    DataModule1.query.ParamByName('harmonies').AsBoolean := cbHarmonies.IsChecked;
    DataModule1.query.ParamByName('otherInstruments').AsBoolean := cbOtherInstruments.IsChecked;
  end; // else
  DataModule1.query.ExecSQL;

  addingRecord := False;
  SetEditing(FALSE);
  LoadRecords(savedId);
end; // bAcceptClick

end.
