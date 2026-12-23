{*******************************************************************************
  Unit: ScoreAudioLinking.Form

  Editor for audio files linked to one score. The grid lists linking rows for
  the current score; Add uses TfSelectAudio; Listen opens the audio player.
*******************************************************************************}
unit ScoreAudioLinking.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Actions,
  System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.ActnList, FMX.Dialogs,
  FMX.DialogService.Sync, FMX.StdCtrls, FMX.Edit, FMX.Controls.Presentation,
  FMX.Layouts, System.Rtti, FMX.Grid.Style, FMX.Grid, FMX.ScrollBox,
  FMX.Memo.Types, FMX.Memo, FMX.ListBox;

type
  TfScoreAudioLinking = class(TForm)
    OpenDialog: TOpenDialog;
    lblListStatus: TLabel;
    pPDFs: TPanel;
    pPDFOptions: TPanel;
    bAddPDF: TButton;
    bListen: TButton;
    Panel4: TPanel;
    Button6: TButton;
    Button7: TButton;
    bRemovePDF: TButton;
    gbPDFNotes: TGroupBox;
    memNotes: TMemo;
    sgFiles: TStringGrid;
    scTitle: TStringColumn;
    ccChanter: TStringColumn;
    ccBagpipes: TStringColumn;
    ccDrums: TStringColumn;
    ccHarmonies: TStringColumn;
    ccOtherInstruments: TStringColumn;
    ccDefault: TStringColumn;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormActivate(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure sgFilesSelChanged(Sender: TObject);
    procedure sgFilesHeaderClick(Column: TColumn);
    procedure bAddPDFClick(Sender: TObject);
    procedure bRemovePDFClick(Sender: TObject);
    procedure bListenClick(Sender: TObject);
    procedure bAcceptClick(Sender: TObject);
    procedure bCancelClick(Sender: TObject);
  private
    type
      TLinkDetail = record
        Id: Int64;
        AudioId: Int64;
        Path: string;
        Notes: string;
      end;
    var
      FScoreId: Int64;
      FScoreTitle: string;
      linkDetails: TArray<TLinkDetail>;
      sortFwd: Boolean;
      savedLinkId: Int64;
      FLoadingNotes: Boolean;
    procedure SetupEscapeToCancel;
    procedure EscapeCancelExecute(Sender: TObject);
    procedure LoadLinks(const selectId: Int64);
    procedure ShowSelectedLink;
    procedure SaveCurrentNotes;
    procedure UpdateButtons;
    procedure UpdateListStatus;
    procedure LayoutFileColumns;
    function CurrentLinkId: Int64;
    function ResolveSelectedAudioPath(out AFullPath: string): Boolean;
  public
    procedure Execute(const AScoreId: Int64; const AScoreTitle: string);
  end;

var
  fScoreAudioLinking: TfScoreAudioLinking;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  Data.DB,
  FireDAC.Stan.Param,
  FMX.Grid_Ops,
  Constants, Configuration, Data, Form.Nested, Str_Ops,
  SelectAudio.Form, PlayAudio.Form;

{$R *.fmx}

//***************************************************************************
//
// OPERATION : Wire Escape so the linking dialog closes.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.SetupEscapeToCancel;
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
// OPERATION : Save notes and close the linking dialog.
//
// I/P       : Sender : TObject - The Escape action.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.EscapeCancelExecute(Sender: TObject);
begin
  SaveCurrentNotes;
  ModalResult := mrCancel;
end; // EscapeCancelExecute

//***************************************************************************
//
// OPERATION : Return linking.id for the highlighted grid row, or 0.
//
// I/P       : None
//
// O/P       : Int64 - linking.id
//
//***************************************************************************
function TfScoreAudioLinking.CurrentLinkId: Int64;
var
  row: Integer;

begin
  Result := 0;
  row := sgFiles.Selected;
  if (row >= 0) and (row < Length(linkDetails)) then
  begin
    Result := linkDetails[row].Id;
  end; // if
end; // CurrentLinkId

//***************************************************************************
//
// OPERATION : Persist the notes memo for the currently loaded link row.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.SaveCurrentNotes;
var
  row: Integer;

begin
  if FLoadingNotes then
  begin
    Exit;
  end; // if
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(linkDetails)) then
  begin
    Exit;
  end; // if
  if linkDetails[row].Notes = memNotes.Text then
  begin
    Exit;
  end; // if

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'UPDATE linking SET notes = :notes WHERE id = :id';
  DataModule1.query.ParamByName('notes').AsString := memNotes.Text;
  DataModule1.query.ParamByName('id').AsLargeInt := linkDetails[row].Id;
  DataModule1.query.ExecSQL;
  linkDetails[row].Notes := memNotes.Text;
end; // SaveCurrentNotes

//***************************************************************************
//
// OPERATION : Enable Add always; Listen/Remove only when a link is selected.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.UpdateButtons;
var
  hasLink: Boolean;

begin
  hasLink := CurrentLinkId <> 0;
  bAddPDF.Enabled := FScoreId <> 0;
  bListen.Enabled := hasLink;
  bRemovePDF.Enabled := hasLink;
end; // UpdateButtons

//***************************************************************************
//
// OPERATION : Show how many audio files are linked to this score.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.UpdateListStatus;
begin
  lblListStatus.Text := Format('%d audio file(s) linked', [Length(linkDetails)]);
end; // UpdateListStatus

//***************************************************************************
//
// OPERATION : Size the audio-link grid columns.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.LayoutFileColumns;
begin
  ResizeGridColumns(sgFiles, [7, 1, 1, 1, 1, 1, 1]);
  SetGridHeaderHeight(sgFiles, 46);
end; // LayoutFileColumns

//***************************************************************************
//
// OPERATION : Load link notes for the highlighted audio row.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.ShowSelectedLink;
var
  row: Integer;

begin
  row := sgFiles.Selected;
  FLoadingNotes := True;
  try
    if (row < 0) or (row >= Length(linkDetails)) then
    begin
      memNotes.Text := '';
    end // if
    else
    begin
      memNotes.Text := linkDetails[row].Notes;
      savedLinkId := linkDetails[row].Id;
    end; // else
  finally
    FLoadingNotes := False;
  end; // try
  UpdateButtons;
end; // ShowSelectedLink

//***************************************************************************
//
// OPERATION : Fill the grid with audio files linked to FScoreId.
//
// I/P       : selectId : Int64 - linking.id to reselect; first row when 0.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.LoadLinks(const selectId: Int64);
var
  row: Integer;
  selectRow: Integer;

begin
  SaveCurrentNotes;

  if sortFwd then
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
    SetLength(linkDetails, 0);
    if FScoreId = 0 then
    begin
      Exit;
    end; // if

    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'SELECT linking.id, linking.idAudio, linking.notes, linking.defaultAudio, ' +
      'audio.title, audio.path, audio.chanter, audio.bagpipes, ' +
      'audio.drums, audio.harmonies, audio.otherInstruments ' +
      'FROM linking ' +
      'JOIN audio ON audio.id = linking.idAudio ' +
      'WHERE linking.idScore = :idScore ' +
      IfThenS(sortFwd,
        'ORDER BY audio.title COLLATE NOCASE',
        'ORDER BY audio.title COLLATE NOCASE DESC');
    DataModule1.query.ParamByName('idScore').AsLargeInt := FScoreId;
    DataModule1.query.Open;

    row := 0;
    while not DataModule1.query.Eof do
    begin
      SetLength(linkDetails, row + 1);
      sgFiles.RowCount := row + 1;
      linkDetails[row].Id := DataModule1.query.FieldByName('id').AsLargeInt;
      linkDetails[row].AudioId :=
        DataModule1.query.FieldByName('idAudio').AsLargeInt;
      linkDetails[row].Path := DataModule1.query.FieldByName('path').AsString;
      linkDetails[row].Notes := DataModule1.query.FieldByName('notes').AsString;

      sgFiles.Cells[0, row] := DataModule1.query.FieldByName('title').AsString;
      sgFiles.Cells[1, row] :=
        IfThen(DataModule1.query.FieldByName('defaultAudio').AsInteger = 1,
               'Y', '');
      sgFiles.Cells[2, row] := IfThen(DataModule1.query.FieldByName('chanter').AsBoolean, 'Y', '');
      sgFiles.Cells[3, row] := IfThen(DataModule1.query.FieldByName('bagpipes').AsBoolean, 'Y', '');
      sgFiles.Cells[4, row] := IfThen(DataModule1.query.FieldByName('drums').AsBoolean, 'Y', '');
      sgFiles.Cells[5, row] := IfThen(DataModule1.query.FieldByName('harmonies').AsBoolean, 'Y', '');
      sgFiles.Cells[6, row] :=
        IfThen(DataModule1.query.FieldByName('otherInstruments').AsBoolean, 'Y', '');

      if linkDetails[row].Id = selectId then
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

  if sgFiles.RowCount > 0 then
  begin
    sgFiles.Selected := selectRow;
    savedLinkId := linkDetails[selectRow].Id;
  end // if
  else
  begin
    sgFiles.Selected := -1;
    savedLinkId := 0;
  end; // else
  ShowSelectedLink;
  UpdateListStatus;
  LayoutFileColumns;
end; // LoadLinks

//***************************************************************************
//
// OPERATION : Resolve the selected linked audio file to an absolute path.
//
// I/P       : None
//
// O/P       : AFullPath : string - Absolute path when Result is True.
//
//             Boolean - True when a readable audio path was resolved.
//
//***************************************************************************
function TfScoreAudioLinking.ResolveSelectedAudioPath(out AFullPath: string): Boolean;
var
  row: Integer;
  rootDir: string;
  storedPath: string;

begin
  Result := False;
  AFullPath := '';
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(linkDetails)) then
  begin
    Exit;
  end; // if

  storedPath := Trim(linkDetails[row].Path);
  if storedPath = '' then
  begin
    FMX.Dialogs.ShowMessage('This audio has no file path.');
    Exit;
  end; // if

  rootDir := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);
  if TPath.IsRelativePath(storedPath) then
  begin
    AFullPath := TPath.Combine(rootDir, storedPath);
  end // if
  else
  begin
    AFullPath := storedPath;
  end; // else

  if not TFile.Exists(AFullPath) then
  begin
    FMX.Dialogs.ShowMessage('File not found: ' + AFullPath);
    AFullPath := '';
    Exit;
  end; // if

  Result := True;
end; // ResolveSelectedAudioPath

//***************************************************************************
//
// OPERATION : Initialise Escape, notes, and sort for the linking dialog.
//
// I/P       : Sender : TObject - The form being created.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.FormCreate(Sender: TObject);
begin
  SetupEscapeToCancel;
  FScoreId := 0;
  FScoreTitle := '';
  savedLinkId := 0;
  FLoadingNotes := False;
  sortFwd := progConfig.ReadBool('PDFAudioLinking', 'SortAscending', True);
  memNotes.ReadOnly := False;
  Panel4.Visible := False;
  Caption := 'Score audio links';
  UpdateButtons;
end; // FormCreate

//***************************************************************************
//
// OPERATION : Persist sort preference and any unsaved link notes.
//
// I/P       : Sender : TObject - The form being destroyed.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.FormDestroy(Sender: TObject);
begin
  SaveCurrentNotes;
  progConfig.WriteBool('PDFAudioLinking', 'SortAscending', sortFwd);
end; // FormDestroy

//***************************************************************************
//
// OPERATION : Save notes when the dialog is closing.
//
// I/P       : Sender : TObject - The form.
//
//             Action : TCloseAction - Close behaviour.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  SaveCurrentNotes;
end; // FormClose

//***************************************************************************
//
// OPERATION : Layout columns when the linking dialog is shown.
//
// I/P       : Sender : TObject - The form.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.FormActivate(Sender: TObject);
begin
  LayoutFileColumns;
  sgFiles.SetFocus;
end; // FormActivate

//***************************************************************************
//
// OPERATION : Keep grid columns proportional on resize.
//
// I/P       : Sender : TObject - The form.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.FormResize(Sender: TObject);
begin
  LayoutFileColumns;
end; // FormResize

//***************************************************************************
//
// OPERATION : Save notes for the previous link and show the new selection.
//
// I/P       : Sender : TObject - The audio-link grid.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.sgFilesSelChanged(Sender: TObject);
var
  row: Integer;
  prevId: Int64;

begin
  prevId := savedLinkId;
  if (prevId <> 0) and (not FLoadingNotes) then
  begin
    for row := 0 to High(linkDetails) do
    begin
      if linkDetails[row].Id = prevId then
      begin
        if linkDetails[row].Notes <> memNotes.Text then
        begin
          DataModule1.query.Close;
          DataModule1.query.SQL.Text :=
            'UPDATE linking SET notes = :notes WHERE id = :id';
          DataModule1.query.ParamByName('notes').AsString := memNotes.Text;
          DataModule1.query.ParamByName('id').AsLargeInt := prevId;
          DataModule1.query.ExecSQL;
          linkDetails[row].Notes := memNotes.Text;
        end; // if
        Break;
      end; // if
    end; // for
  end; // if
  ShowSelectedLink;
end; // sgFilesSelChanged

//***************************************************************************
//
// OPERATION : Toggle alphabetical sort of the linked audio list.
//
// I/P       : Column : TColumn - The header that was clicked.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.sgFilesHeaderClick(Column: TColumn);
begin
  if Column = scTitle then
  begin
    sortFwd := not sortFwd;
    progConfig.WriteBool('PDFAudioLinking', 'SortAscending', sortFwd);
    LoadLinks(savedLinkId);
  end; // if
end; // sgFilesHeaderClick

//***************************************************************************
//
// OPERATION : Pick an audio file and link it to the current score.
//
// I/P       : Sender : TObject - The Add button.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.bAddPDFClick(Sender: TObject);
var
  audioId: Int64;
  newLinkId: Int64;
  makeDefault: Boolean;
  existingCount: Integer;
  dlg: TfSelectAudio;

begin
  if FScoreId = 0 then
  begin
    Exit;
  end; // if

  SaveCurrentNotes;
  dlg := TfSelectAudio.Create(Self);
  try
    if not dlg.Execute(FScoreId, FScoreTitle, audioId) then
    begin
      Exit;
    end; // if
    makeDefault := dlg.MakeDefault;
  finally
    FreeAndNil(dlg);
  end; // try

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT id FROM linking WHERE idScore = :idScore AND idAudio = :idAudio';
  DataModule1.query.ParamByName('idScore').AsLargeInt := FScoreId;
  DataModule1.query.ParamByName('idAudio').AsLargeInt := audioId;
  DataModule1.query.Open;
  try
    if not DataModule1.query.IsEmpty then
    begin
      newLinkId := DataModule1.query.FieldByName('id').AsLargeInt;
      DataModule1.query.Close;
      LoadLinks(newLinkId);
      FMX.Dialogs.ShowMessage('That audio file is already linked to this score.');
      Exit;
    end; // if
  finally
    DataModule1.query.Close;
  end; // try

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT COUNT(*) AS linkCount FROM linking WHERE idScore = :idScore';
  DataModule1.query.ParamByName('idScore').AsLargeInt := FScoreId;
  DataModule1.query.Open;
  try
    existingCount := DataModule1.query.FieldByName('linkCount').AsInteger;
  finally
    DataModule1.query.Close;
  end; // try

  // The first linked file is the default even though the checkbox is hidden.
  if existingCount = 0 then
  begin
    makeDefault := True;
  end; // if

  if makeDefault then
  begin
    DataModule1.query.SQL.Text :=
      'UPDATE linking SET defaultAudio = 0 WHERE idScore = :idScore';
    DataModule1.query.ParamByName('idScore').AsLargeInt := FScoreId;
    DataModule1.query.ExecSQL;
  end; // if

  DataModule1.query.SQL.Text :=
    'INSERT INTO linking (idScore, idAudio, notes, defaultAudio) ' +
    'VALUES (:idScore, :idAudio, :notes, :isDefault)';
  DataModule1.query.ParamByName('idScore').AsLargeInt := FScoreId;
  DataModule1.query.ParamByName('idAudio').AsLargeInt := audioId;
  DataModule1.query.ParamByName('notes').AsString := '';
  if makeDefault then
  begin
    DataModule1.query.ParamByName('isDefault').AsInteger := 1;
  end // if
  else
  begin
    DataModule1.query.ParamByName('isDefault').AsInteger := 0;
  end; // else
  DataModule1.query.ExecSQL;
  newLinkId := Int64(DataModule1.connection.GetLastAutoGenValue(''));
  LoadLinks(newLinkId);
end; // bAddPDFClick

//***************************************************************************
//
// OPERATION : Remove the selected audio link; files on disk are kept.
//
// I/P       : Sender : TObject - The Remove button.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.bRemovePDFClick(Sender: TObject);
var
  row: Integer;
  linkId: Int64;
  title: string;
  selectAfter: Int64;

begin
  row := sgFiles.Selected;
  if (row < 0) or (row >= Length(linkDetails)) then
  begin
    Exit;
  end; // if

  SaveCurrentNotes;
  linkId := linkDetails[row].Id;
  title := Trim(sgFiles.Cells[0, row]);
  if title = '' then
  begin
    title := 'this audio file';
  end; // if

  if TDialogServiceSync.MessageDialog(
       Format('Remove the link to "%s"?', [title]),
       TMsgDlgType.mtConfirmation,
       [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
       TMsgDlgBtn.mbNo, 0) <> mrYes then
  begin
    Exit;
  end; // if

  if row + 1 <= High(linkDetails) then
  begin
    selectAfter := linkDetails[row + 1].Id;
  end // if
  else if row > 0 then
  begin
    selectAfter := linkDetails[row - 1].Id;
  end // else if
  else
  begin
    selectAfter := 0;
  end; // else

  DataModule1.query.Close;
  DataModule1.query.SQL.Text := 'DELETE FROM linking WHERE id = :id';
  DataModule1.query.ParamByName('id').AsLargeInt := linkId;
  DataModule1.query.ExecSQL;
  LoadLinks(selectAfter);
end; // bRemovePDFClick

//***************************************************************************
//
// OPERATION : Play the selected linked audio file.
//
// I/P       : Sender : TObject - The Listen button.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.bListenClick(Sender: TObject);
var
  fullPath: string;
  dlg: TfPlayAudio;
  row: Integer;

begin
  if not ResolveSelectedAudioPath(fullPath) then
  begin
    Exit;
  end; // if

  row := sgFiles.Selected;
  dlg := TfPlayAudio.Create(Self);
  try
    dlg.PlayFile(fullPath, sgFiles.Cells[0, row]);
    dlg.ShowModal;
  finally
    FreeAndNil(dlg);
  end; // try
end; // bListenClick

//***************************************************************************
//
// OPERATION : Hidden Accept from the ManageSets clone; unused here.
//
// I/P       : Sender : TObject - Unused button.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.bAcceptClick(Sender: TObject);
begin
  SaveCurrentNotes;
  ModalResult := mrOk;
end; // bAcceptClick

//***************************************************************************
//
// OPERATION : Hidden Cancel from the ManageSets clone; unused here.
//
// I/P       : Sender : TObject - Unused button.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.bCancelClick(Sender: TObject);
begin
  SaveCurrentNotes;
  ModalResult := mrCancel;
end; // bCancelClick

//***************************************************************************
//
// OPERATION : Show the linking editor for one score.
//
// I/P       : AScoreId : Int64 - scores.id to edit links for.
//
//             AScoreTitle : string - Title shown in the form caption.
//
// O/P       : None
//
//***************************************************************************
procedure TfScoreAudioLinking.Execute(const AScoreId: Int64; const AScoreTitle: string);
begin
  FScoreId := AScoreId;
  FScoreTitle := Trim(AScoreTitle);
  Caption := NestedFormCaption('Audio links', FScoreTitle);
  ApplyNestedFormLayout(Self, 1);
  savedLinkId := 0;
  LoadLinks(0);
  ShowModal;
end; // Execute

end.