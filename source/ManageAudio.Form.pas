unit ManageAudio.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Actions,
  System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.ActnList, FMX.Dialogs, FMX.DialogService.Sync, FMX.StdCtrls,
  FMX.Edit, FMX.Controls.Presentation, FMX.Layouts, System.Rtti, FMX.Grid.Style,
  FMX.Grid, FMX.ScrollBox, FMX.Memo.Types, FMX.Memo, FMX.ListBox,
  AudioFilter.Form, Pdl.Select;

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
    pQuickSearch: TPanel;
    Layout1: TLayout;
    Label8: TLabel;
    eQuickSearch: TEdit;
    bFindAgain: TButton;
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
    procedure bExportClick(Sender: TObject);
    procedure eQuickSearchChange(Sender: TObject);
    procedure sbFilterClick(Sender: TObject);
    procedure bFindAgainClick(Sender: TObject);
  private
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
      FFilterEnabled: Boolean;
      FFilterPreviewing: Boolean;
      FFilterCriteria: TAudioFilterCriteria;
      FPreviewCriteria: TAudioFilterCriteria;
      FTotalCount: Integer;
      FExportIds: TExportIdList;
    procedure SetEditing(const editing : Boolean);
    procedure SetExporting(const exporting : Boolean);
    procedure ApplyExportChecksToGrid;
    procedure TickShownExportRows;
    procedure AcceptExport;
    function CurrentExportTitle: string;
    procedure UpdateFilterButton;
    procedure UpdateListStatus;
    function EmptyFilterCriteria: TAudioFilterCriteria;
    function EffectiveFilterCriteria(out AActive: Boolean): TAudioFilterCriteria;
    procedure LoadFilterSettings;
    procedure SaveFilterSettings;
    procedure FilterPreview(Sender: TObject; const ACriteria: TAudioFilterCriteria);
    procedure FilterAccepted(Sender: TObject; const ACriteria: TAudioFilterCriteria);
    procedure FilterCancelled(Sender: TObject);
    procedure LoadRecords(const selectId : Int64);
    procedure ShowSelectedRecord;
    function FileAlreadyListed(const fileHash : String;
                               const filePath : String;
                               out existingTitle : String) : Boolean;
    procedure LayoutFileColumns;
    function VerticalScrollBarWidth : Single;
    procedure ApplyQuickSearch(const AKeepCurrentMatch: Boolean);
    procedure UpdateFindAgainButton;
    procedure FindAgain;
    procedure FindAgainKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: WideChar; Shift: TShiftState);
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
  Constants, Configuration, Data, Catalogue.Files, PlayAudio.Form,
  NameSearch.Form, Pdl.Package,
  Hash_Ops, FMX.Grid_Ops, Str_Ops, Character_Ops;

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
  pQuickSearch.Visible := not editing;
  eQuickSearch.Enabled := not editing;
  UpdateFindAgainButton;
  if editing then
  begin
    pBottom.Height := 100;
  end // if
  else
  begin
    pBottom.Height := 140;
  end; // else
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
  sbFilter.Visible := True;
  ArrangeLeftControls([bListen, bAdd, bEdit, bDelete, sbFilter,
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

  if FFilterEnabled or FFilterPreviewing then
  begin
    lblListStatus.Text := Format('Showing %d of %d',
      [sgFiles.RowCount, FTotalCount]);
  end // if
  else
  begin
    lblListStatus.Text := Format('%d audio file(s)', [FTotalCount]);
  end; // else

  if exportingRecord and (FExportIds <> nil) then
  begin
    lblListStatus.Text := ExportStatusText(lblListStatus.Text,
      FExportIds.Count);
  end; // if
end; // UpdateListStatus

//***************************************************************************
//
// OPERATION : Return filter criteria that match the whole audio list.
//
// I/P       : None
//
// O/P       : TAudioFilterCriteria - Empty text, names checked, no
//             instruments ticked.
//
//***************************************************************************
function TfManageAudio.EmptyFilterCriteria: TAudioFilterCriteria;
begin
  Result.Text := '';
  Result.FilterNames := True;
  Result.FilterPerformer := False;
  Result.FilterNotes := False;
  Result.Chanter := False;
  Result.Bagpipes := False;
  Result.Drums := False;
  Result.Harmonies := False;
  Result.OtherInstruments := False;
end; // EmptyFilterCriteria

//***************************************************************************
//
// OPERATION : Choose the criteria currently applied to the audio list.
//
//             Live preview wins over a committed filter. An invalid set
//             of criteria is treated as not filtering.
//
// I/P       : AActive : Boolean - Set True when the returned criteria
//             restrict the list.
//
// O/P       : TAudioFilterCriteria - Criteria to apply, or the empty set.
//
//***************************************************************************
function TfManageAudio.EffectiveFilterCriteria(out AActive: Boolean): TAudioFilterCriteria;
begin
  if FFilterPreviewing then
  begin
    Result := FPreviewCriteria;
  end // if
  else if FFilterEnabled then
  begin
    Result := FFilterCriteria;
  end // else if
  else
  begin
    Result := EmptyFilterCriteria;
    AActive := False;
    Exit;
  end; // else

  if fAudioFilter <> nil then
  begin
    AActive := fAudioFilter.CriteriaAreValid(Result);
  end // if
  else
  begin
    AActive := False;
  end; // else
end; // EffectiveFilterCriteria

//***************************************************************************
//
// OPERATION : Update the filter button icon, pressed state, and hint.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.UpdateFilterButton;
begin
  if FFilterEnabled then
  begin
    sbFilter.Text := CHAR_FA_FILTERED;
    sbFilter.IsPressed := True;
    sbFilter.Hint := 'Clear audio list filter';
  end // if
  else
  begin
    sbFilter.Text := CHAR_FA_UNFILTERED;
    sbFilter.IsPressed := False;
    sbFilter.Hint := 'Filter audio list';
  end; // else
end; // UpdateFilterButton

//***************************************************************************
//
// OPERATION : Restore the last accepted audio filter from the config file.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.LoadFilterSettings;
begin
  FFilterCriteria := EmptyFilterCriteria;
  FFilterCriteria.Text := progConfig.ReadString('ManageAudio\Filter', 'Text', '');
  FFilterCriteria.FilterNames :=
    progConfig.ReadBool('ManageAudio\Filter', 'Names', True);
  FFilterCriteria.FilterPerformer :=
    progConfig.ReadBool('ManageAudio\Filter', 'Performer', False);
  FFilterCriteria.FilterNotes :=
    progConfig.ReadBool('ManageAudio\Filter', 'Notes', False);
  FFilterCriteria.Chanter :=
    progConfig.ReadBool('ManageAudio\Filter', 'Chanter', False);
  FFilterCriteria.Bagpipes :=
    progConfig.ReadBool('ManageAudio\Filter', 'Bagpipes', False);
  FFilterCriteria.Drums :=
    progConfig.ReadBool('ManageAudio\Filter', 'Drums', False);
  FFilterCriteria.Harmonies :=
    progConfig.ReadBool('ManageAudio\Filter', 'Harmonies', False);
  FFilterCriteria.OtherInstruments :=
    progConfig.ReadBool('ManageAudio\Filter', 'OtherInstruments', False);
  FFilterEnabled := progConfig.ReadBool('ManageAudio\Filter', 'Enabled', False) and
    (fAudioFilter <> nil) and fAudioFilter.CriteriaAreValid(FFilterCriteria);
end; // LoadFilterSettings

//***************************************************************************
//
// OPERATION : Store the accepted audio filter in the config file.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.SaveFilterSettings;
begin
  progConfig.WriteBool('ManageAudio\Filter', 'Enabled', FFilterEnabled);
  progConfig.WriteString('ManageAudio\Filter', 'Text', FFilterCriteria.Text);
  progConfig.WriteBool('ManageAudio\Filter', 'Names', FFilterCriteria.FilterNames);
  progConfig.WriteBool('ManageAudio\Filter', 'Performer',
    FFilterCriteria.FilterPerformer);
  progConfig.WriteBool('ManageAudio\Filter', 'Notes', FFilterCriteria.FilterNotes);
  progConfig.WriteBool('ManageAudio\Filter', 'Chanter', FFilterCriteria.Chanter);
  progConfig.WriteBool('ManageAudio\Filter', 'Bagpipes', FFilterCriteria.Bagpipes);
  progConfig.WriteBool('ManageAudio\Filter', 'Drums', FFilterCriteria.Drums);
  progConfig.WriteBool('ManageAudio\Filter', 'Harmonies',
    FFilterCriteria.Harmonies);
  progConfig.WriteBool('ManageAudio\Filter', 'OtherInstruments',
    FFilterCriteria.OtherInstruments);
end; // SaveFilterSettings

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
  sql: string;
  whereSql: string;
  textSql: string;
  criteria: TAudioFilterCriteria;
  filterActive: Boolean;
  pattern: string;

begin
  if (sortFwd) then
  begin
    scTitle.Header := 'Name (ascending alphabetically)';
  end // if
  else
  begin
    scTitle.Header := 'Name (descending alphabetically)';
  end; // else

  DataModule1.query.Close;
  DataModule1.query.SQL.Text := 'SELECT COUNT(*) AS totalCount FROM audio';
  DataModule1.query.Open;
  FTotalCount := DataModule1.query.FieldByName('totalCount').AsInteger;
  DataModule1.query.Close;

  criteria := EffectiveFilterCriteria(filterActive);
  whereSql := '';
  if filterActive then
  begin
    if (Trim(criteria.Text) <> '') and
       (criteria.FilterNames or criteria.FilterPerformer or criteria.FilterNotes) then
    begin
      textSql := '';
      if criteria.FilterNames then
      begin
        textSql := textSql +
          '(title LIKE :textPattern OR alternateTitle LIKE :textPattern)';
      end; // if
      if criteria.FilterPerformer then
      begin
        if textSql <> '' then
        begin
          textSql := textSql + ' OR ';
        end; // if
        textSql := textSql + '(performer LIKE :textPattern)';
      end; // if
      if criteria.FilterNotes then
      begin
        if textSql <> '' then
        begin
          textSql := textSql + ' OR ';
        end; // if
        textSql := textSql + '(notes LIKE :textPattern)';
      end; // if
      whereSql := '(' + textSql + ')';
    end; // if
    if criteria.Chanter then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(chanter <> 0)';
    end; // if
    if criteria.Bagpipes then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(bagpipes <> 0)';
    end; // if
    if criteria.Drums then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(drums <> 0)';
    end; // if
    if criteria.Harmonies then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(harmonies <> 0)';
    end; // if
    if criteria.OtherInstruments then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(otherInstruments <> 0)';
    end; // if
  end; // if

  sql :=
    'SELECT id, title, path, alternateTitle, notes, ' +
    'performer, ' +
    'chanter, bagpipes, drums, harmonies, otherInstruments, ' +
    'CASE WHEN EXISTS (' +
    '  SELECT 1 FROM linking WHERE linking.idAudio = audio.id' +
    ') THEN ''Yes'' ELSE ''No'' END AS scoreAvailable ' +
    'FROM audio';
  if whereSql <> '' then
  begin
    sql := sql + ' WHERE ' + whereSql;
  end; // if
  sql := sql + ' ' + IfThenS(sortFwd,
    'ORDER BY title COLLATE NOCASE',
    'ORDER BY title COLLATE NOCASE DESC');

  selectRow := 0;
  sgFiles.BeginUpdate;
  try
    sgFiles.RowCount := 0;
    SetLength(recordDetails, 0);
    DataModule1.query.Close;
    DataModule1.query.SQL.Text := sql;
    if filterActive and (Trim(criteria.Text) <> '') and
       (criteria.FilterNames or criteria.FilterPerformer or criteria.FilterNotes) then
    begin
      pattern := '%' + criteria.Text + '%';
      DataModule1.query.ParamByName('textPattern').AsString := pattern;
    end; // if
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
      begin
        selectRow := row;
      end; // if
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
  begin
    sgFiles.Selected := -1;
  end; // else

  ShowSelectedRecord;
  if exportingRecord then
  begin
    ApplyExportChecksToGrid;
  end; // if
  UpdateListStatus;
  LayoutFileColumns;
  ApplyQuickSearch(True);
  UpdateFindAgainButton;
end; // LoadRecords

//***************************************************************************
//
// OPERATION : Toggle audio list filtering, or open the filter editor.
//
//             A second click while a filter is active clears it. Otherwise
//             the editor opens with the last accepted criteria.
//
// I/P       : Sender : TObject - The filter speed button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.sbFilterClick(Sender: TObject);
begin
  if editingRecord then
  begin
    Exit;
  end; // if
  if FFilterEnabled and not FFilterPreviewing then
  begin
    FFilterEnabled := False;
    FFilterPreviewing := False;
    SaveFilterSettings;
    UpdateFilterButton;
    LoadRecords(savedId);
    Exit;
  end; // if

  if fAudioFilter = nil then
  begin
    Exit;
  end; // if

  FFilterPreviewing := True;
  FPreviewCriteria := FFilterCriteria;
  fAudioFilter.ShowFilter(FFilterCriteria);
end; // sbFilterClick

//***************************************************************************
//
// OPERATION : Live-update the audio grid while filter criteria are edited.
//
// I/P       : Sender : TObject - The filter form.
//
//             ACriteria : TAudioFilterCriteria - Current editor values.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FilterPreview(Sender: TObject;
  const ACriteria: TAudioFilterCriteria);
begin
  FFilterPreviewing := True;
  FPreviewCriteria := ACriteria;
  LoadRecords(savedId);
end; // FilterPreview

//***************************************************************************
//
// OPERATION : Commit filter criteria from the editor and keep filtering on.
//
// I/P       : Sender : TObject - The filter form.
//
//             ACriteria : TAudioFilterCriteria - Accepted values.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FilterAccepted(Sender: TObject;
  const ACriteria: TAudioFilterCriteria);
begin
  FFilterCriteria := ACriteria;
  FFilterEnabled := True;
  FFilterPreviewing := False;
  SaveFilterSettings;
  UpdateFilterButton;
  LoadRecords(savedId);
end; // FilterAccepted

//***************************************************************************
//
// OPERATION : Discard in-progress filter edits and restore the prior list.
//
// I/P       : Sender : TObject - The filter form.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FilterCancelled(Sender: TObject);
begin
  FFilterPreviewing := False;
  UpdateFilterButton;
  LoadRecords(savedId);
end; // FilterCancelled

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
// OPERATION : Move the audio grid to the first Name that contains the
//             quick-search text. An empty search leaves the selection
//             where it is. When AKeepCurrentMatch is True, a selected
//             row that already matches is left selected.
//
// I/P       : AKeepCurrentMatch : Boolean - True after a grid reload, so a
//             row that still matches is not replaced by an earlier match.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.ApplyQuickSearch(const AKeepCurrentMatch: Boolean);
var
  needle: string;
  row: Integer;

begin
  needle := Trim(eQuickSearch.Text);
  if (needle = '') or (sgFiles.RowCount <= 0) then
  begin
    Exit;
  end; // if

  if AKeepCurrentMatch and (sgFiles.Selected >= 0) and
     (sgFiles.Selected < sgFiles.RowCount) and
     AnsiContainsText(sgFiles.Cells[1, sgFiles.Selected], needle) then
  begin
    Exit;
  end; // if

  row := NameSearchFindRow(sgFiles, needle, sgFiles.Selected, 1);
  if row >= 0 then
  begin
    sgFiles.Selected := row;
    sgFiles.ScrollToSelectedCell;
  end; // if
end; // ApplyQuickSearch

//***************************************************************************
//
// OPERATION : Search the audio grid as the quick-search text changes.
//
//             FMX raises OnTyping while the user types, and OnChange when
//             the edit is finished or focus leaves. Both call this handler.
//
// I/P       : Sender : TObject - The quick-search edit.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.eQuickSearchChange(Sender: TObject);
begin
  if editingRecord then
  begin
    Exit;
  end; // if
  ApplyQuickSearch(False);
  UpdateFindAgainButton;
end; // eQuickSearchChange

//***************************************************************************
//
// OPERATION : Enable Find again only when the audio list can be searched.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.UpdateFindAgainButton;
begin
  bFindAgain.Enabled := (not editingRecord) and
    (Trim(eQuickSearch.Text) <> '') and (sgFiles.RowCount > 0);
end; // UpdateFindAgainButton

//***************************************************************************
//
// OPERATION : Move the audio grid to the next Name that contains the
//             quick-search text, wrapping to the top after the last match.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FindAgain;
var
  row: Integer;

begin
  if editingRecord then
  begin
    Exit;
  end; // if

  row := NameSearchFindNextRow(sgFiles, eQuickSearch.Text, sgFiles.Selected, 1);
  if row >= 0 then
  begin
    sgFiles.Selected := row;
    sgFiles.ScrollToSelectedCell;
  end; // if
end; // FindAgain

//***************************************************************************
//
// OPERATION : Find the next matching audio name.
//
// I/P       : Sender : TObject - The Find again button, or nil from F3.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.bFindAgainClick(Sender: TObject);
begin
  FindAgain;
  if (not editingRecord) and eQuickSearch.CanFocus then
  begin
    eQuickSearch.SetFocus;
  end; // if
end; // bFindAgainClick

//***************************************************************************
//
// OPERATION : Run Find again when F3 is pressed with no modifier keys.
//
// I/P       : Sender : TObject - The control that received the key.
//
//             Key / KeyChar / Shift - Keystroke details.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageAudio.FindAgainKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  if (Key = vkF3) and
     ((Shift * [ssShift, ssAlt, ssCtrl, ssCommand]) = []) then
  begin
    bFindAgainClick(nil);
    Key := 0;
    KeyChar := #0;
  end; // if
end; // FindAgainKeyDown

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

  if (not editingRecord) and eQuickSearch.CanFocus then
  begin
    eQuickSearch.SetFocus;
  end; // if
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
  eQuickSearch.OnKeyDown := FindAgainKeyDown;
  sgFiles.OnKeyDown := FindAgainKeyDown;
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
  FindAgainKeyDown(Sender, Key, KeyChar, Shift);
  if Key = 0 then
  begin
    Exit;
  end; // if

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
  FFilterEnabled := False;
  FFilterPreviewing := False;
  FFilterCriteria := EmptyFilterCriteria;
  FPreviewCriteria := EmptyFilterCriteria;
  FTotalCount := 0;

  if fAudioFilter <> nil then
  begin
    fAudioFilter.OnPreview := FilterPreview;
    fAudioFilter.OnAccepted := FilterAccepted;
    fAudioFilter.OnCancelled := FilterCancelled;
  end; // if

  LoadFilterSettings;
  UpdateFilterButton;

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
  if (fAudioFilter <> nil) and fAudioFilter.Visible then
  begin
    fAudioFilter.Hide;
  end; // if
  if fAudioFilter <> nil then
  begin
    fAudioFilter.OnPreview := nil;
    fAudioFilter.OnAccepted := nil;
    fAudioFilter.OnCancelled := nil;
  end; // if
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

  if not EnsureAudioFile(recordDetails[Row].Id, FselectedFilePath) then
  begin
    FMX.Dialogs.ShowMessage('The audio file could not be found.');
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
