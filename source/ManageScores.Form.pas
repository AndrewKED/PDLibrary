unit ManageScores.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Actions,
  System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.ActnList, FMX.Dialogs, FMX.DialogService.Sync, FMX.StdCtrls,
  FMX.Edit, FMX.Controls.Presentation, FMX.Layouts, System.Rtti, FMX.Grid.Style,
  FMX.Grid, FMX.ScrollBox, FMX.Memo.Types, FMX.Memo, FMX.ListBox,
  ScoreFilter.Form, Pdl.Select;

type
  TfManageScores = class(TForm)
    OpenDialog: TOpenDialog;
    sgFiles: TStringGrid;
    ccSelect: TCheckColumn;
    scTitle: TStringColumn;
    scAudio: TStringColumn;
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
    bAudio: TButton;
    pEdit: TPanel;
    bAccept: TButton;
    bCancel: TButton;
    bOpenFile: TButton;
    bView: TButton;
    Label5: TLabel;
    eTimeSignature: TEdit;
    scTimeSignature: TStringColumn;
    Label3: TLabel;
    cbGenre: TComboBox;
    Label6: TLabel;
    eComposer: TEdit;
    Label7: TLabel;
    eTempo: TEdit;
    sbFilter: TSpeedButton;
    lblListStatus: TLabel;
    scGenre: TStringColumn;
    bPreview: TButton;
    bExport: TButton;
    pQuickSearch: TPanel;
    bEditPreview: TButton;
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
    procedure sgFilesCellClick(const Column: TColumn; const Row: Integer);
    procedure sgFilesSelChanged(Sender: TObject);
    procedure bOpenFileClick(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure sgFilesHeaderClick(Column: TColumn);
    procedure sgFilesCellDblClick(const Column: TColumn; const Row: Integer);
    procedure bViewClick(Sender: TObject);
    procedure cbGenrePopup(Sender: TObject);
    procedure bDeleteClick(Sender: TObject);
    procedure bAudioClick(Sender: TObject);
    procedure sbFilterClick(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure bPreviewClick(Sender: TObject);
    procedure bExportClick(Sender: TObject);
    procedure bEditPreviewClick(Sender: TObject);
    procedure eQuickSearchChange(Sender: TObject);
    procedure bFindAgainClick(Sender: TObject);
  private
    { Private declarations }
    type
      TRecordDetail = record
        Id : Int64;
        AlternateTitle : String;
        Path : String;
        Notes : String;
        TimeSignature : String;
        Tempo : String;
        Genre : Integer;
        Composer : String;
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
      FFilterCriteria: TScoreFilterCriteria;
      FPreviewCriteria: TScoreFilterCriteria;
      FTotalCount: Integer;
      FExportIds: TExportIdList;
    procedure SelectGenre(const genreId : Integer);
    procedure SetEditing(const editing : Boolean);
    procedure SetExporting(const exporting : Boolean);
    procedure ApplyExportChecksToGrid;
    procedure TickShownExportRows;
    procedure AcceptExport;
    function CurrentExportTitle: string;
    procedure LoadRecords(const selectId : Int64);
    procedure ShowSelectedRecord;
    procedure UpdateFilterButton;
    procedure UpdateListStatus;
    function EmptyFilterCriteria: TScoreFilterCriteria;
    function EffectiveFilterCriteria(out AActive: Boolean): TScoreFilterCriteria;
    procedure LoadFilterSettings;
    procedure SaveFilterSettings;
    procedure FilterPreview(Sender: TObject; const ACriteria: TScoreFilterCriteria);
    procedure FilterAccepted(Sender: TObject; const ACriteria: TScoreFilterCriteria);
    procedure FilterCancelled(Sender: TObject);
    function FileAlreadyListed(const fileHash : String;
                               const filePath : String;
                               out existingTitle : String) : Boolean;
    procedure LayoutFileColumns;
    function GenreName(const genreId: Integer): string;
    function VerticalScrollBarWidth : Single;
    function ResolveSelectedPath(out AFullPath: string): Boolean;
    procedure UpdateEditPreviewButton;
    procedure ShowRepairedScorePath(const ARow: Integer;
      const AFullPath: string);
    function ResolveEditPreviewPath(out AFullPath: string): Boolean;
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
    procedure SelectScore(const AScoreId : Int64);
    property SelectedFilePath : String read FselectedFilePath;
  end;

var
  fManageScores: TfManageScores;

implementation

uses
  System.IOUtils, System.StrUtils,
{$IFDEF MSWINDOWS}
  WinApi.Windows,
{$ENDIF}
  FireDAC.Stan.Param, Data.DB,
  Constants, Configuration, Data, Catalogue.Files,
  ScorePreview.Form, NameSearch.Form, ScoreAudioLinking.Form,
  Pdl.Package,
  Hash_Ops, FMX.Grid_Ops, Str_Ops, Character_Ops;

{$R *.fmx}

// OPERATION : Select the genre combo item that matches the stored value.
//
// I/P : genre : Integer - Genre id
//
// O/P : None
//
//***************************************************************************
procedure TfManageScores.SelectGenre(const genreId : Integer);
var
  i : Integer;

begin
  cbGenre.ItemIndex := 0;
  for i := 0 to cbGenre.Items.Count - 1 do
  begin
    if NativeInt(cbGenre.Items.Objects[i]) = genreId then
    begin
      cbGenre.ItemIndex := i;
      Exit;
    end; // if
  end; // for
end; // SelectGenre

//***************************************************************************
//
// OPERATION : Show the score for the selected grid row in the details
//             panel. The location is the stored path relative to the
//             configured PDF folder.
//
// I/P : None
//
// O/P : None
//
//***************************************************************************
procedure TfManageScores.ShowSelectedRecord;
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
    eTimeSignature.Text := '';
    eTempo.Text := '';
    eComposer.Text := '';
    cbGenre.ItemIndex := 0;
    lRelativeFileName.Text := '';
    memNotes.Text := '';
    Exit;
  end; // if

  eName.Text := sgFiles.Cells[1, row];
  eAlternateNames.Text := recordDetails[row].AlternateTitle;
  eTimeSignature.Text := recordDetails[row].TimeSignature;
  eTempo.Text := recordDetails[row].Tempo;
  eComposer.Text := recordDetails[row].Composer;
  memNotes.Text := recordDetails[row].Notes;
  SelectGenre(recordDetails[row].Genre);

  storedPath := recordDetails[row].Path;
  if storedPath = '' then
    lRelativeFileName.Text := ''
  else if TPath.IsRelativePath(storedPath) then
    lRelativeFileName.Text := storedPath
  else
  begin
    rootDir := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
    fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(rootDir));
    fullPath := TPath.GetFullPath(storedPath);
    if fullPath.StartsWith(fullBase, True) then
      lRelativeFileName.Text := fullPath.Substring(fullBase.Length)
    else
      lRelativeFileName.Text := storedPath;
  end; // if
  UpdateEditPreviewButton;
end; // ShowSelectedScore

//***************************************************************************
//
// OPERATION : Report whether the record table already has this file-, by
//             file hash or by relative path.
//
// I/P : scoreHash : String - SHA-256 of the PDF file.
//
//       scorePath : String - Path relative to the PDF folder.
//
//       existingTitle : String - Title of the matching row, when found.
//
// O/P : Boolean - TRUE when a matching score already exists.
//
//***************************************************************************
function TfManageScores.FileAlreadyListed(const fileHash : String;
                                        const filePath : String;
                                        out existingTitle : String) : Boolean;
begin
  existingTitle := '';
  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT title FROM scores ' +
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
procedure TfManageScores.SetEditing(const editing : Boolean);
begin
  editingRecord := editing;

  eName.ReadOnly := not editing;
  eAlternateNames.ReadOnly := not editing;
  eTimeSignature.ReadOnly := not editing;
  eTempo.ReadOnly := not editing;
  eComposer.ReadOnly := not editing;
  memNotes.ReadOnly := not editing;
  cbGenre.HitTest := editing;
  cbGenre.CanFocus := editing;
  bOpenFile.Visible := editing;
  bEditPreview.Visible := editing;
  UpdateEditPreviewButton;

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
// OPERATION : Enter or leave PDF export mode.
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
procedure TfManageScores.SetExporting(const exporting : Boolean);
var
  row: Integer;

begin
  exportingRecord := exporting;
  ccSelect.Visible := exporting;
  ccSelect.ReadOnly := True;

  bAdd.Visible := not exporting;
  bEdit.Visible := not exporting;
  bDelete.Visible := not exporting;
  bAudio.Visible := not exporting;
  bView.Visible := not exporting;
  bPreview.Visible := not exporting;
  bExport.Visible := not exporting;
  sbFilter.Visible := True;
  ArrangeLeftControls([bView, bPreview, bAdd, bEdit, bAudio,
    sbFilter, bExport, bDelete]);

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
// OPERATION : Refresh the Select checkboxes from the ticked PDF ids.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.ApplyExportChecksToGrid;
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
// OPERATION : Tick every PDF currently shown in the grid, including rows
//             that are scrolled off-screen. Hidden catalogue rows that
//             are not in the current list are left unchanged.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.TickShownExportRows;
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
// OPERATION : Return the title of the first ticked PDF, for the default
//             package file name.
//
// I/P       : None
//
// O/P       : string - Title, or blank when nothing is ticked.
//
//***************************************************************************
function TfManageScores.CurrentExportTitle: string;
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
// OPERATION : Save the ticked scores to a new .pdl package, or add them to
//             an existing one.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.AcceptExport;
var
  fileName: string;
  addToExisting: Boolean;

begin
  if (FExportIds = nil) or (FExportIds.Count = 0) then
  begin
    FMX.Dialogs.ShowMessage('Tick at least one score to export.');
    Exit;
  end; // if

  if not ChoosePdlFile(Self, SuggestedPdlName(CurrentExportTitle),
    fileName, addToExisting) then
  begin
    Exit;
  end; // if

  try
    if not WriteExportPackage(fileName, ekScores, FExportIds.ToArray,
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
// OPERATION : Reload the scores grid in alphabetical order and select
//             the row with the given id.
//
// I/P : selectId : Int64 - Row to select. The first row is selected when
//             this id is not in the table.
//
// O/P : None
//
//***************************************************************************
function TfManageScores.EmptyFilterCriteria: TScoreFilterCriteria;
begin
  Result.Text := '';
  Result.FilterNames := True;
  Result.FilterComposer := False;
  Result.FilterNotes := False;
  Result.TimeSignature := '';
  Result.Tempo := '';
  Result.GenreId := -1;
  Result.GenreSelected := False;
end; // EmptyFilterCriteria

function TfManageScores.EffectiveFilterCriteria(out AActive: Boolean): TScoreFilterCriteria;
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

  if fScoreFilter <> nil then
  begin
    AActive := fScoreFilter.CriteriaAreValid(Result);
  end // if
  else
  begin
    AActive := False;
  end; // else
end; // EffectiveFilterCriteria

procedure TfManageScores.UpdateFilterButton;
begin
  if FFilterEnabled then
  begin
    sbFilter.Text := CHAR_FA_FILTERED;
    sbFilter.IsPressed := True;
    sbFilter.Hint := 'Clear score list filter';
  end // if
  else
  begin
    sbFilter.Text := CHAR_FA_UNFILTERED;
    sbFilter.IsPressed := False;
    sbFilter.Hint := 'Filter score list';
  end; // else
end; // UpdateFilterButton

procedure TfManageScores.UpdateListStatus;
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
    lblListStatus.Text := Format('%d scores', [FTotalCount]);
  end; // else

  if exportingRecord and (FExportIds <> nil) then
  begin
    lblListStatus.Text := ExportStatusText(lblListStatus.Text,
      FExportIds.Count);
  end; // if
end; // UpdateListStatus

procedure TfManageScores.LoadFilterSettings;
begin
  FFilterCriteria := EmptyFilterCriteria;
  FFilterCriteria.Text := progConfig.ReadString('ManagePDFs\Filter', 'Text', '');
  FFilterCriteria.FilterNames :=
    progConfig.ReadBool('ManagePDFs\Filter', 'Names', True);
  FFilterCriteria.FilterComposer :=
    progConfig.ReadBool('ManagePDFs\Filter', 'Composer', False);
  FFilterCriteria.FilterNotes :=
    progConfig.ReadBool('ManagePDFs\Filter', 'Notes', False);
  FFilterCriteria.TimeSignature :=
    progConfig.ReadString('ManagePDFs\Filter', 'TimeSignature', '');
  FFilterCriteria.Tempo :=
    progConfig.ReadString('ManagePDFs\Filter', 'Tempo', '');
  FFilterCriteria.GenreId :=
    progConfig.ReadInteger('ManagePDFs\Filter', 'GenreId', -1);
  FFilterCriteria.GenreSelected :=
    progConfig.ReadBool('ManagePDFs\Filter', 'GenreSelected', False);
  FFilterEnabled := progConfig.ReadBool('ManagePDFs\Filter', 'Enabled', False) and
    (fScoreFilter <> nil) and fScoreFilter.CriteriaAreValid(FFilterCriteria);
end; // LoadFilterSettings

procedure TfManageScores.SaveFilterSettings;
begin
  progConfig.WriteBool('ManagePDFs\Filter', 'Enabled', FFilterEnabled);
  progConfig.WriteString('ManagePDFs\Filter', 'Text', FFilterCriteria.Text);
  progConfig.WriteBool('ManagePDFs\Filter', 'Names', FFilterCriteria.FilterNames);
  progConfig.WriteBool('ManagePDFs\Filter', 'Composer',
    FFilterCriteria.FilterComposer);
  progConfig.WriteBool('ManagePDFs\Filter', 'Notes', FFilterCriteria.FilterNotes);
  progConfig.WriteString('ManagePDFs\Filter', 'TimeSignature',
    FFilterCriteria.TimeSignature);
  progConfig.WriteString('ManagePDFs\Filter', 'Tempo', FFilterCriteria.Tempo);
  progConfig.WriteInteger('ManagePDFs\Filter', 'GenreId', FFilterCriteria.GenreId);
  progConfig.WriteBool('ManagePDFs\Filter', 'GenreSelected',
    FFilterCriteria.GenreSelected);
end; // SaveFilterSettings

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfManageScores.LoadRecords(const selectId : Int64);
var
  row : Integer;
  selectRow : Integer;
  sql: string;
  whereSql: string;
  textSql: string;
  criteria: TScoreFilterCriteria;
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
  DataModule1.query.SQL.Text := 'SELECT COUNT(*) AS totalCount FROM scores';
  DataModule1.query.Open;
  FTotalCount := DataModule1.query.FieldByName('totalCount').AsInteger;
  DataModule1.query.Close;

  criteria := EffectiveFilterCriteria(filterActive);
  whereSql := '';
  if filterActive then
  begin
    if (Trim(criteria.Text) <> '') and
       (criteria.FilterNames or criteria.FilterComposer or criteria.FilterNotes) then
    begin
      textSql := '';
      if criteria.FilterNames then
      begin
        textSql := textSql +
          '(title LIKE :textPattern OR alternateTitle LIKE :textPattern)';
      end; // if
      if criteria.FilterComposer then
      begin
        if textSql <> '' then
        begin
          textSql := textSql + ' OR ';
        end; // if
        textSql := textSql + '(composer LIKE :textPattern)';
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
    if Trim(criteria.TimeSignature) <> '' then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(timeSignature LIKE :timeSignature)';
    end; // if
    if Trim(criteria.Tempo) <> '' then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(tempo LIKE :tempo)';
    end; // if
    if criteria.GenreSelected then
    begin
      if whereSql <> '' then
      begin
        whereSql := whereSql + ' AND ';
      end; // if
      whereSql := whereSql + '(genre = :genre)';
    end; // if
  end; // if

  sql :=
    'SELECT id, title, path, alternateTitle, notes, ' +
    'timeSignature, tempo, genre, composer, ' +
    '(SELECT COUNT(*) FROM linking WHERE linking.idScore = scores.id) ' +
    'AS audioAvailable ' +
    'FROM scores';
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
       (criteria.FilterNames or criteria.FilterComposer or criteria.FilterNotes) then
    begin
      pattern := '%' + criteria.Text + '%';
      DataModule1.query.ParamByName('textPattern').AsString := pattern;
    end; // if
    if filterActive and (Trim(criteria.TimeSignature) <> '') then
    begin
      DataModule1.query.ParamByName('timeSignature').AsString :=
        '%' + criteria.TimeSignature + '%';
    end; // if
    if filterActive and (Trim(criteria.Tempo) <> '') then
    begin
      DataModule1.query.ParamByName('tempo').AsString := '%' + criteria.Tempo + '%';
    end; // if
    if filterActive and criteria.GenreSelected then
    begin
      DataModule1.query.ParamByName('genre').AsInteger := criteria.GenreId;
    end; // if
    DataModule1.query.Open;

    row := 0;
    while not DataModule1.query.Eof do
    begin
      SetLength(recordDetails, row + 1);
      sgFiles.RowCount := row + 1;
      recordDetails[row].Id :=
        DataModule1.query.FieldByName('id').AsLargeInt;
      recordDetails[row].AlternateTitle :=
        DataModule1.query.FieldByName('alternateTitle').AsString;
      recordDetails[row].Path :=
        DataModule1.query.FieldByName('path').AsString;
      recordDetails[row].Notes :=
        DataModule1.query.FieldByName('notes').AsString;
      recordDetails[row].TimeSignature :=
        DataModule1.query.FieldByName('timeSignature').AsString;
      recordDetails[row].Tempo :=
        DataModule1.query.FieldByName('tempo').AsString;
      recordDetails[row].Genre :=
        DataModule1.query.FieldByName('genre').AsInteger;
      recordDetails[row].Composer :=
        DataModule1.query.FieldByName('composer').AsString;
      sgFiles.Cells[0, row] := ExportCheckText(False);
      sgFiles.Cells[1, row] :=
        DataModule1.query.FieldByName('title').AsString;
      sgFiles.Cells[2, row] := GenreName(recordDetails[row].Genre);
      sgFiles.Cells[3, row] := recordDetails[row].TimeSignature;
      if DataModule1.query.FieldByName('audioAvailable').AsInteger = 0 then
      begin
        sgFiles.Cells[4, row] := 'None';
      end // if
      else
      begin
        sgFiles.Cells[4, row] :=
          IntToStr(DataModule1.query.FieldByName('audioAvailable').AsInteger);
      end; // else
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
  bPreview.Enabled := sgFiles.RowCount > 0;
  if sgFiles.RowCount > 0 then
  begin
    sgFiles.Selected := selectRow;
    sgFiles.ScrollToSelectedCell;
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
// OPERATION : Refresh the details panel when the selected grid row changes.
//
// I/P : Sender : TObject - The grid whose selection changed.
//
// O/P : None
//
//***************************************************************************
procedure TfManageScores.sgFilesSelChanged(Sender: TObject);
begin
  if ((sgFiles.Selected >= 0) and
      (sgFiles.Selected < Length(recordDetails))) then
  begin
    savedId := recordDetails[sgFiles.Selected].Id;
  end; // if
  ShowSelectedRecord;
  bPreview.Enabled := (sgFiles.Selected >= 0) and
    (sgFiles.Selected < Length(recordDetails));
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
procedure TfManageScores.bAddClick(Sender: TObject);
begin
  addingRecord := True;
  SetEditing(TRUE);

  eName.Text := '';
  eAlternateNames.Text := '';
  eTimeSignature.Text := '';
  eTempo.Text := '';
  eComposer.Text := '';
  cbGenre.ItemIndex := 0;
  lRelativeFileName.Text := '';
  memNotes.Text := '';
  UpdateEditPreviewButton;

  bOpenFile.SetFocus;
  bOpenFileClick(Sender);
end;

//***************************************************************************
//
// OPERATION : Open the audio-link editor for the selected score.
//
// I/P       : Sender : TObject - The Audio button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.bAudioClick(Sender: TObject);
var
  row: Integer;
  dlg: TfScoreAudioLinking;

begin
  if editingRecord or exportingRecord then
  begin
    Exit;
  end; // if
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  dlg := TfScoreAudioLinking.Create(Self);
  try
    dlg.Execute(recordDetails[row].Id, sgFiles.Cells[1, row]);
  finally
    FreeAndNil(dlg);
  end; // try
  LoadRecords(savedId);
end; // bAudioClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfManageScores.bCancelClick(Sender: TObject);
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
procedure TfManageScores.bEditClick(Sender: TObject);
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
procedure TfManageScores.bExportClick(Sender: TObject);
begin
  if editingRecord or exportingRecord then
  begin
    Exit;
  end; // if
  if sgFiles.RowCount <= 0 then
  begin
    FMX.Dialogs.ShowMessage('There are no scores to export.');
    Exit;
  end; // if

  SetExporting(True);
end; // bExportClick

//***************************************************************************
//
// OPERATION : Store the chosen PDF as a path relative to the configured
//             PDF folder, and fill a blank name from that file.
//
//             When no file has been chosen yet (adding), the dialog opens in
//             the folder the last score was chosen from ([Files] Last Score
//             Dir), provided it still exists inside the PDF folder;
//             otherwise in the PDF folder itself.
//
// I/P : Sender : TObject - The button that was clicked.
//
// O/P : None
//
//***************************************************************************
procedure TfManageScores.bOpenFileClick(Sender: TObject);
var
  rootDir : String;
  fullBase : String;
  fullPath : String;
  relativePath : String;
  lastDir : String;

begin
  rootDir := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  fullBase := TPath.GetFullPath(ExcludeTrailingPathDelimiter(rootDir));
  fullBase := IncludeTrailingPathDelimiter(
    fullBase.Replace('/', TPath.DirectorySeparatorChar));

  relativePath := Trim(lRelativeFileName.Text);
  if relativePath = '' then
  begin
    // Adding, or no file chosen yet
    OpenDialog.InitialDir := rootDir;
    lastDir := Trim(progConfig.ReadString('Files', 'Last Score Dir', ''));
    if (lastDir <> '') and TDirectory.Exists(lastDir) and
       IncludeTrailingPathDelimiter(lastDir).StartsWith(fullBase, True) then
    begin
      OpenDialog.InitialDir := lastDir;
    end; // if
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

  if not SameText(TPath.GetExtension(fullPath), '.pdf') then
  begin
    FMX.Dialogs.ShowMessage('Choose a PDF file.');
    Exit;
  end; // if

  if not fullPath.StartsWith(fullBase, True) then
  begin
    FMX.Dialogs.ShowMessage(
      'Choose a PDF file inside the configured PDF folder.');
    Exit;
  end; // if

  progConfig.WriteString('Files', 'Last Score Dir',
    TPath.GetDirectoryName(fullPath));

  relativePath := fullPath.Substring(fullBase.Length);
  lRelativeFileName.Text := relativePath;
  if Trim(eName.Text) = '' then
  begin
    eName.Text := TPath.GetFileNameWithoutExtension(relativePath);
  end; // if
  UpdateEditPreviewButton;
end; // bOpenFileClick

//***************************************************************************
//
// OPERATION : Resolve the selected score row to an absolute PDF path on disk.
//
// I/P       : None
//
// O/P       : AFullPath : string - Absolute path when Result is True.
//
//             Boolean - True when a readable PDF path was resolved.
//
//***************************************************************************
function TfManageScores.ResolveSelectedPath(out AFullPath: string): Boolean;
var
  row: Integer;

begin
  Result := False;
  AFullPath := '';
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  if not EnsureScoreFile(recordDetails[row].Id, AFullPath) then
  begin
    FMX.Dialogs.ShowMessage('The score file could not be found.');
    AFullPath := '';
    Exit;
  end; // if

  Result := True;
end; // ResolveSelectedPath

//***************************************************************************
//
// OPERATION : Preview the selected PDF in a small centred in-app viewer.
//
// I/P       : Sender : TObject - The Preview button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.bPreviewClick(Sender: TObject);
var
  fullPath: string;
  dlg: TfScorePreview;

begin
  if exportingRecord then
  begin
    Exit;
  end; // if
  if not ResolveSelectedPath(fullPath) then
  begin
    Exit;
  end; // if

  dlg := TfScorePreview.Create(Self);
  try
    dlg.Execute(fullPath);
  finally
    FreeAndNil(dlg);
  end; // try
end; // bPreviewClick

//***************************************************************************
//
// OPERATION : Enable the edit preview button when the score being added
//             or edited has a file that can be looked at.
//
//             Adding needs a chosen PDF. Editing an existing score can
//             still recover a missing file from its stored hash, so the
//             button stays available whenever a row is selected.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.UpdateEditPreviewButton;
var
  row: Integer;

begin
  if not editingRecord then
  begin
    bEditPreview.Enabled := False;
    Exit;
  end; // if

  if addingRecord then
  begin
    bEditPreview.Enabled := Trim(lRelativeFileName.Text) <> '';
    Exit;
  end; // if

  row := sgFiles.Selected;
  bEditPreview.Enabled := (row >= 0) and (row < Length(recordDetails));
end; // UpdateEditPreviewButton

//***************************************************************************
//
// OPERATION : Turn a catalogue or details path into an absolute PDF path.
//
// I/P       : AStoredPath : string - Relative or absolute path.
//
// O/P       : string - Absolute path, or blank when AStoredPath is blank.
//
//***************************************************************************
function EditPreviewFullPath(const AStoredPath: string): string;
var
  storedPath: string;
  rootDir: string;

begin
  Result := '';
  storedPath := Trim(AStoredPath);
  if storedPath = '' then
  begin
    Exit;
  end; // if

  rootDir := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  if TPath.IsRelativePath(storedPath) then
  begin
    Result := TPath.Combine(rootDir, storedPath);
  end // if
  else
  begin
    Result := storedPath;
  end; // else
end; // EditPreviewFullPath

//***************************************************************************
//
// OPERATION : Show a repaired PDF path in the details panel, relative to
//             the configured PDF folder when the file is inside it.
//
// I/P       : ARow : Integer - Grid row whose cached path is updated.
//
//             AFullPath : string - Absolute path returned by the catalogue
//             check.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.ShowRepairedScorePath(const ARow: Integer;
  const AFullPath: string);
var
  rootDir: string;
  fullBase: string;
  fullPath: string;
  relativePath: string;

begin
  rootDir := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  fullBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(
    ExcludeTrailingPathDelimiter(rootDir)));
  fullPath := TPath.GetFullPath(AFullPath);
  if fullPath.StartsWith(fullBase, True) then
  begin
    relativePath := fullPath.Substring(fullBase.Length);
  end // if
  else
  begin
    relativePath := fullPath;
  end; // else

  lRelativeFileName.Text := relativePath;
  if (ARow >= 0) and (ARow < Length(recordDetails)) then
  begin
    recordDetails[ARow].Path := relativePath;
  end; // if
end; // ShowRepairedScorePath

//***************************************************************************
//
// OPERATION : Resolve the PDF currently shown while adding or editing, so
//             it can be previewed.
//
//             When an existing score is still pointing at its stored path,
//             the path and hash rules are applied first. A repaired path
//             is written back to the details panel, so Accept stores the
//             path that was previewed. A newly chosen file is previewed
//             as chosen; the catalogue is not updated until Accept.
//
// I/P       : None
//
// O/P       : AFullPath : string - Absolute PDF path when Result is True.
//
//             Boolean - True when the PDF can be previewed.
//
//***************************************************************************
function TfManageScores.ResolveEditPreviewPath(out AFullPath: string): Boolean;
var
  row: Integer;
  chosenPath: string;
  storedPath: string;
  chosenFull: string;
  storedFull: string;

begin
  Result := False;
  AFullPath := '';
  chosenPath := Trim(lRelativeFileName.Text);

  if addingRecord then
  begin
    if chosenPath = '' then
    begin
      FMX.Dialogs.ShowMessage('Choose a PDF file.');
      Exit;
    end; // if

    AFullPath := EditPreviewFullPath(chosenPath);
    if (AFullPath = '') or (not TFile.Exists(AFullPath)) then
    begin
      FMX.Dialogs.ShowMessage('The score file could not be found.');
      AFullPath := '';
      Exit;
    end; // if

    Result := True;
    Exit;
  end; // if

  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  storedPath := Trim(recordDetails[row].Path);
  chosenFull := EditPreviewFullPath(chosenPath);
  storedFull := EditPreviewFullPath(storedPath);
  if (chosenPath = '') or
     ((chosenFull <> '') and (storedFull <> '') and
      SameText(TPath.GetFullPath(chosenFull), TPath.GetFullPath(storedFull))) then
  begin
    // Still the catalogue file: refresh path and hash before previewing.
    if not EnsureScoreFile(recordDetails[row].Id, AFullPath) then
    begin
      FMX.Dialogs.ShowMessage('The score file could not be found.');
      AFullPath := '';
      Exit;
    end; // if
    ShowRepairedScorePath(row, AFullPath);
    Result := True;
    Exit;
  end; // if

  if (chosenFull = '') or (not TFile.Exists(chosenFull)) then
  begin
    FMX.Dialogs.ShowMessage('The score file could not be found.');
    Exit;
  end; // if

  AFullPath := chosenFull;
  Result := True;
end; // ResolveEditPreviewPath

//***************************************************************************
//
// OPERATION : Preview the PDF currently chosen while adding or editing.
//
// I/P       : Sender : TObject - The edit preview button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.bEditPreviewClick(Sender: TObject);
var
  fullPath: string;
  dlg: TfScorePreview;

begin
  if not editingRecord then
  begin
    Exit;
  end; // if
  if not ResolveEditPreviewPath(fullPath) then
  begin
    Exit;
  end; // if

  dlg := TfScorePreview.Create(Self);
  try
    dlg.Execute(fullPath);
  finally
    FreeAndNil(dlg);
  end; // try
end; // bEditPreviewClick

//***************************************************************************
//
// OPERATION : Move the scores grid to the first Name that contains the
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
procedure TfManageScores.ApplyQuickSearch(const AKeepCurrentMatch: Boolean);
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
// OPERATION : Search the scores grid as the quick-search text changes.
//
//             FMX raises OnTyping while the user types, and OnChange when
//             the edit is finished or focus leaves. Both call this handler.
//
// I/P       : Sender : TObject - The quick-search edit.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.eQuickSearchChange(Sender: TObject);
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
// OPERATION : Enable Find again only when the scores list can be searched.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.UpdateFindAgainButton;
begin
  bFindAgain.Enabled := (not editingRecord) and
    (Trim(eQuickSearch.Text) <> '') and (sgFiles.RowCount > 0);
end; // UpdateFindAgainButton

//***************************************************************************
//
// OPERATION : Move the scores grid to the next Name that contains the
//             quick-search text, wrapping to the top after the last match.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.FindAgain;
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
// OPERATION : Find the next matching score name.
//
// I/P       : Sender : TObject - The Find again button, or nil from F3.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.bFindAgainClick(Sender: TObject);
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
procedure TfManageScores.FindAgainKeyDown(Sender: TObject; var Key: Word;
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
procedure TfManageScores.bViewClick(Sender: TObject);
begin
  if exportingRecord then
  begin
    Exit;
  end; // if
  sgFilesCellDblClick(scTitle, sgFiles.Row);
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
procedure TfManageScores.cbGenrePopup(Sender: TObject);
begin
 if not editingRecord then
    cbGenre.DropDown; // already open → toggle closed
end;

//***************************************************************************
//
// OPERATION : Delete the selected score from the catalogue, after
//             confirmation.
//
//             Refused when the score is used in a set, either directly or
//             through one of its audio links; the sets are named so the user
//             can remove it from them first.
//
//             Only the score's audio links and its scores row are deleted
//             (the database also drops what hangs off them: audio page
//             turns and annotation history). The PDF and audio files on
//             disk, and the audio entries in Manage Audio, are kept. The
//             score's annotations are stored in its row, so they are lost.
//
//             Afterwards the next row (or, at the end, the previous one) is
//             selected.
//
// I/P       : Sender : TObject - The Delete button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.bDeleteClick(Sender: TObject);
var
  row : Integer;
  scoreId : Int64;
  nextId : Int64;
  title : String;
  linkCount : Integer;
  setNames : TStringList;
  setText : String;
  linkText : String;

begin
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(recordDetails)) then
  begin
    Exit;
  end; // if

  scoreId := recordDetails[row].Id;
  title := sgFiles.Cells[1, row];

  setNames := TStringList.Create;
  try
    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'SELECT DISTINCT sets.name FROM set_items ' +
      'JOIN sets ON sets.id = set_items.idSet ' +
      'WHERE set_items.idScore = :idScore ' +
      'OR set_items.idLinking IN ' +
      '(SELECT id FROM linking WHERE idScore = :idLinkScore) ' +
      'ORDER BY sets.name';
    DataModule1.query.ParamByName('idScore').AsLargeInt := scoreId;
    DataModule1.query.ParamByName('idLinkScore').AsLargeInt := scoreId;
    DataModule1.query.Open;
    try
      while not DataModule1.query.Eof do
      begin
        setNames.Add('  ' + DataModule1.query.FieldByName('name').AsString);
        DataModule1.query.Next;
      end; // while
    finally
      DataModule1.query.Close;
    end; // try

    if setNames.Count > 0 then
    begin
      if setNames.Count = 1 then
      begin
        setText := 'this set';
      end // if
      else
      begin
        setText := Format('these %d sets', [setNames.Count]);
      end; // else
      TDialogServiceSync.MessageDialog(
        '"' + title + '" cannot be deleted because it is used in ' +
        setText + ':' + sLineBreak + TrimRight(setNames.Text) +
        sLineBreak + sLineBreak + 'Remove it from the set(s) first.',
        TMsgDlgType.mtWarning, [TMsgDlgBtn.mbOK], TMsgDlgBtn.mbOK, 0);
      Exit;
    end; // if
  finally
    setNames.Free;
  end; // try

  DataModule1.query.SQL.Text :=
    'SELECT COUNT(*) AS linkCount FROM linking WHERE idScore = :idScore';
  DataModule1.query.ParamByName('idScore').AsLargeInt := scoreId;
  DataModule1.query.Open;
  try
    linkCount := DataModule1.query.FieldByName('linkCount').AsInteger;
  finally
    DataModule1.query.Close;
  end; // try

  case linkCount of
    0:
    begin
      linkText := 'It has no linked audio.';
    end; // 0
    1:
    begin
      linkText := 'It is linked to 1 audio file; that link will be removed.';
    end; // 1
  else
    begin
      linkText := Format('It is linked to %d audio files; those links ' +
                         'will be removed.', [linkCount]);
    end; // else
  end; // case

  if TDialogServiceSync.MessageDialog(
       'Delete score "' + title + '"?' + sLineBreak + sLineBreak +
       linkText + sLineBreak + sLineBreak +
       'The PDF file, the audio files and their Manage Audio entries ' +
       'are kept. Any annotations on this score will be lost.',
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
    DataModule1.query.SQL.Text :=
      'DELETE FROM linking WHERE idScore = :idScore';
    DataModule1.query.ParamByName('idScore').AsLargeInt := scoreId;
    DataModule1.query.ExecSQL;

    DataModule1.query.SQL.Text := 'DELETE FROM scores WHERE id = :id';
    DataModule1.query.ParamByName('id').AsLargeInt := scoreId;
    DataModule1.query.ExecSQL;

    DataModule1.connection.Commit;
  except
    on E: Exception do
    begin
      DataModule1.connection.Rollback;
      FMX.Dialogs.ShowMessage('The score could not be deleted.' +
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
function TfManageScores.VerticalScrollBarWidth : Single;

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
//***************************************************************************
//
// OPERATION : Resolve a stored genre id to its display name.
//
// I/P       : genreId : Integer - Genre id from the scores table.
//
// O/P       : string - Matching TUNE_TYPES name, or blank when unknown.
//
//***************************************************************************
function TfManageScores.GenreName(const genreId: Integer): string;
var
  n: Integer;

begin
  Result := '';
  for n := Low(TUNE_TYPES) to High(TUNE_TYPES) do
  begin
    if (TUNE_TYPES[n].id = TTuneType(genreId)) then
    begin
      Result := TUNE_TYPES[n].name;
      Exit;
    end; // if
  end; // for
end; // GenreName

procedure TfManageScores.LayoutFileColumns;
begin
  ResizeGridColumns(sgFiles, [1, 7, 2, 2, 1]);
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
procedure TfManageScores.FormActivate(Sender: TObject);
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
procedure TfManageScores.FormResize(Sender: TObject);
begin
  LayoutFileColumns;
end;

//***************************************************************************
//
// OPERATION : Load the scores table into the grid, in alphabetical order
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
procedure TfManageScores.SetupEscapeToCancel;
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
procedure TfManageScores.EscapeCancelExecute(Sender: TObject);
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
// OPERATION : In export mode, tick every PDF currently shown in the grid
//             when Ctrl-A is pressed. Text fields keep the usual
//             select-all behaviour.
//
// I/P       : Sender : TObject - The form.
//
//             Key / KeyChar / Shift - Keystroke details.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.FormKeyDown(Sender: TObject; var Key: Word;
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

procedure TfManageScores.FormCreate(Sender: TObject);
var
  n : Integer;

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

  cbGenre.Items.Clear;
  for n := Low(TUNE_TYPES) to High(TUNE_TYPES) do
  begin
    cbGenre.Items.AddObject(TUNE_TYPES[n].name, TObject(TUNE_TYPES[n].id));
  end; // for

  if fScoreFilter <> nil then
  begin
    fScoreFilter.OnPreview := FilterPreview;
    fScoreFilter.OnAccepted := FilterAccepted;
    fScoreFilter.OnCancelled := FilterCancelled;
  end; // if

  LoadFilterSettings;
  UpdateFilterButton;

  sortFwd := progConfig.ReadBool('ManagePDFs', 'SortAscending', True);
  LoadRecords(-1);
end; // FormCreate

//***************************************************************************
//
// OPERATION : Select the given score in the list, e.g. the one Main is
//             showing when the user returns here with Escape.
//
//             The first row stays selected when the score is not listed
//             (for example, it is hidden by the current filter).
//
// I/P       : AScoreId : Int64 - scores.id of the row to select.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.SelectScore(const AScoreId : Int64);
begin
  LoadRecords(AScoreId);
end; // SelectScore

//***************************************************************************
//
// OPERATION : Hide the filter form when Manage PDFs is destroyed.
//
// I/P       : Sender : TObject - The form being destroyed.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FExportIds);
  if (fScoreFilter <> nil) and fScoreFilter.Visible then
  begin
    fScoreFilter.Hide;
  end; // if
  if fScoreFilter <> nil then
  begin
    fScoreFilter.OnPreview := nil;
    fScoreFilter.OnAccepted := nil;
    fScoreFilter.OnCancelled := nil;
  end; // if
end; // FormDestroy

//***************************************************************************
//
// OPERATION : Toggle PDF list filtering, or open the filter editor.
//
// I/P       : Sender : TObject - The filter speed button.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.sbFilterClick(Sender: TObject);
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

  if fScoreFilter = nil then
  begin
    Exit;
  end; // if

  FFilterPreviewing := True;
  FPreviewCriteria := FFilterCriteria;
  fScoreFilter.ShowFilter(FFilterCriteria);
end; // sbFilterClick

//***************************************************************************
//
// OPERATION : Live-update the PDF grid while filter criteria are edited.
//
// I/P       : Sender : TObject - The filter form.
//
//             ACriteria : TScoreFilterCriteria - Current editor values.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.FilterPreview(Sender: TObject;
  const ACriteria: TScoreFilterCriteria);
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
//             ACriteria : TScoreFilterCriteria - Accepted values.
//
// O/P       : None
//
//***************************************************************************
procedure TfManageScores.FilterAccepted(Sender: TObject;
  const ACriteria: TScoreFilterCriteria);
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
procedure TfManageScores.FilterCancelled(Sender: TObject);
begin
  FFilterPreviewing := False;
  UpdateFilterButton;
  LoadRecords(savedId);
end; // FilterCancelled

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfManageScores.sgFilesCellClick(const Column: TColumn;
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
procedure TfManageScores.sgFilesCellDblClick(const Column: TColumn;
  const Row: Integer);
begin
  if editingRecord or exportingRecord then
  begin
    Exit;
  end; // if
  if (Row < 0) or (Row >= Length(recordDetails)) then
    Exit;

  if not EnsureScoreFile(recordDetails[Row].Id, FselectedFilePath) then
  begin
    FMX.Dialogs.ShowMessage('The score file could not be found.');
    FselectedFilePath := '';
    Exit;
  end; // if

  ModalResult := mrOk;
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
procedure TfManageScores.sgFilesHeaderClick(Column: TColumn);
begin
  if ((Column = scTitle) and (not editingRecord)) then
  begin
    sortFwd := not sortFwd;
    progConfig.WriteBool('ManagePDFs', 'SortAscending', sortFwd);
    LoadRecords(savedId);
  end; // if
end;

//***************************************************************************
//
// OPERATION : Insert a new score, or update the selected score, then
//             reload the grid.
//
// I/P : Sender : TObject - The button that was clicked.
//
// O/P : None
//
//***************************************************************************
procedure TfManageScores.bAcceptClick(Sender: TObject);
var
  fileName : String;
  filePath : String;
  row : Integer;
  fullFile : String;
  fileHash : String;
  existingTitle : String;
  fileGenre : Integer;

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
    FMX.Dialogs.ShowMessage('Enter a name for this score.');
    eName.SetFocus;
    Exit;
  end; // if
  if filePath = '' then
  begin
    FMX.Dialogs.ShowMessage('Choose a PDF file.');
    Exit;
  end; // if

  fullFile := TPath.Combine(
    progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath),
    filePath);
  if not TFile.Exists(fullFile) then
  begin
    FMX.Dialogs.ShowMessage('The PDF file could not be found.');
    Exit;
  end; // if
  try
    fileHash := HashFile(fullFile);
  except
    FMX.Dialogs.ShowMessage('The PDF file could not be read.');
    Exit;
  end; // try

  if cbGenre.ItemIndex >= 0 then
    fileGenre := NativeInt(cbGenre.Items.Objects[cbGenre.ItemIndex])
  else
    fileGenre := Ord(TYPE_OTHER);

  if addingRecord then
  begin
    if FileAlreadyListed(fileHash, filePath, existingTitle) then
    begin
      if TDialogServiceSync.MessageDialog(
           Format(
             'This score is already in the list as "%s".%sAdd another entry for it?',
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
      'INSERT INTO scores (title, path, fileHash, alternateTitle, ' +
      'timeSignature, tempo, genre, composer, notes) ' +
      'VALUES (:title, :path, :fileHash, :alternateTitle, ' +
      ':timeSignature, :tempo, :genre, :composer, :notes)';
    DataModule1.query.ParamByName('title').AsString := fileName;
    DataModule1.query.ParamByName('path').AsString := filePath;
    DataModule1.query.ParamByName('fileHash').AsString := fileHash;
    DataModule1.query.ParamByName('alternateTitle').AsString :=
      Trim(eAlternateNames.Text);
    DataModule1.query.ParamByName('timeSignature').AsString :=
      Trim(eTimeSignature.Text);
    DataModule1.query.ParamByName('tempo').AsString :=
      Trim(eTempo.Text);
    DataModule1.query.ParamByName('genre').AsInteger := fileGenre;
    DataModule1.query.ParamByName('composer').AsString :=
      Trim(eComposer.Text);
    DataModule1.query.ParamByName('notes').AsString := memNotes.Text;
  end // if
  else
  begin
    row := sgFiles.Selected;
    if (row < 0) or (row >= Length(recordDetails)) then
      Exit;
    savedId := recordDetails[row].Id;
    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'UPDATE scores ' +
      'SET title = :title, path = :path, fileHash = :fileHash, ' +
      'alternateTitle = :alternateTitle, timeSignature = :timeSignature, ' +
      'tempo = :tempo, genre = :genre, composer = :composer, notes = :notes ' +
      'WHERE id = :id';
    DataModule1.query.ParamByName('title').AsString := fileName;
    DataModule1.query.ParamByName('path').AsString := filePath;
    DataModule1.query.ParamByName('fileHash').AsString := fileHash;
    DataModule1.query.ParamByName('alternateTitle').AsString :=
      Trim(eAlternateNames.Text);
    DataModule1.query.ParamByName('timeSignature').AsString :=
      Trim(eTimeSignature.Text);
    DataModule1.query.ParamByName('tempo').AsString :=
      Trim(eTempo.Text);
    DataModule1.query.ParamByName('genre').AsInteger := fileGenre;
    DataModule1.query.ParamByName('composer').AsString :=
      Trim(eComposer.Text);
    DataModule1.query.ParamByName('notes').AsString := memNotes.Text;
    DataModule1.query.ParamByName('id').AsLargeInt := savedId;
  end; // else
  DataModule1.query.ExecSQL;
  if addingRecord then
  begin
    savedId := Int64(DataModule1.connection.GetLastAutoGenValue(''));
  end; // if

  addingRecord := False;
  SetEditing(FALSE);
  LoadRecords(savedId);
end; // bAcceptClick

end.
