unit Pdl.Select;

//  Shared helpers for Manage-form export mode: tick lists, checkbox text,
//  status wording, and the save dialog for a new or existing .pdl package.
//
//  The unit is named Pdl.Select because Export is a reserved word in
//  Delphi.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  FMX.Controls, FMX.Grid;

type
  TExportIdList = class
  private
    FIds: TList<Int64>;

  public
    constructor Create;
    destructor Destroy; override;

    procedure Clear;
    procedure Include(const AId: Int64);
    procedure Exclude(const AId: Int64);
    procedure Toggle(const AId: Int64);
    function Contains(const AId: Int64): Boolean;
    function Count: Integer;
    function ToArray: TArray<Int64>;
  end; // TExportIdList

function ExportCheckText(const ATicked: Boolean): string;
function ExportCheckTicked(const AText: string): Boolean;
procedure ApplyExportChecks(AGrid: TStringGrid; const ASelectCol: Integer;
  const AIds: TArray<Int64>; ASelection: TExportIdList);
function ExportStatusText(const ABaseText: string;
  const ASelectedCount: Integer): string;
function ChoosePdlFile(AOwner: TComponent; const ASuggestedName: string;
  out AFileName: string; out AAddToExisting: Boolean): Boolean;
function ChooseOpenPdlFile(AOwner: TComponent; out AFileName: string): Boolean;
// Not const: must match TFunc<string, Boolean> for WriteExportPackage.
function ConfirmPackageReplace(AMessage: string): Boolean;
function SuggestedPdlName(const ATitle: string): string;
procedure ArrangeLeftControls(const AControls: array of TControl);

implementation

uses
  System.IOUtils, System.UITypes,
  FMX.Dialogs, FMX.DialogService.Sync,

  Configuration;

//***************************************************************************
//
// OPERATION : Create an empty list of ticked catalogue ids.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
constructor TExportIdList.Create;
begin
  inherited Create;
  FIds := TList<Int64>.Create;
end; // Create

//***************************************************************************
//
// OPERATION : Free the id list.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
destructor TExportIdList.Destroy;
begin
  FIds.Free;
  inherited Destroy;
end; // Destroy

//***************************************************************************
//
// OPERATION : Remove every ticked id.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TExportIdList.Clear;
begin
  FIds.Clear;
end; // Clear

//***************************************************************************
//
// OPERATION : Tick an id if it is not already ticked.
//
// I/P       : AId : Int64 - Catalogue id to add.
//
// O/P       : None
//
//***************************************************************************
procedure TExportIdList.Include(const AId: Int64);
begin
  if (AId <> 0) and (not FIds.Contains(AId)) then
  begin
    FIds.Add(AId);
  end; // if
end; // Include

//***************************************************************************
//
// OPERATION : Untick an id.
//
// I/P       : AId : Int64 - Catalogue id to remove.
//
// O/P       : None
//
//***************************************************************************
procedure TExportIdList.Exclude(const AId: Int64);
begin
  FIds.Remove(AId);
end; // Exclude

//***************************************************************************
//
// OPERATION : Tick an id if it is clear, or untick it if it is already
//             ticked.
//
// I/P       : AId : Int64 - Catalogue id to toggle.
//
// O/P       : None
//
//***************************************************************************
procedure TExportIdList.Toggle(const AId: Int64);
begin
  if Contains(AId) then
  begin
    Exclude(AId);
  end // if
  else
  begin
    Include(AId);
  end; // else
end; // Toggle

//***************************************************************************
//
// OPERATION : Report whether an id is currently ticked.
//
// I/P       : AId : Int64 - Catalogue id to test.
//
// O/P       : Boolean - True when the id is in the list.
//
//***************************************************************************
function TExportIdList.Contains(const AId: Int64): Boolean;
begin
  Result := FIds.Contains(AId);
end; // Contains

//***************************************************************************
//
// OPERATION : Return how many ids are ticked.
//
// I/P       : None
//
// O/P       : Integer - Tick count.
//
//***************************************************************************
function TExportIdList.Count: Integer;
begin
  Result := FIds.Count;
end; // Count

//***************************************************************************
//
// OPERATION : Return the ticked ids in the order they were added.
//
// I/P       : None
//
// O/P       : TArray<Int64> - Copy of the ticked ids.
//
//***************************************************************************
function TExportIdList.ToArray: TArray<Int64>;
begin
  Result := FIds.ToArray;
end; // ToArray

//***************************************************************************
//
// OPERATION : Convert a tick flag to the TCheckColumn cell text.
//
// I/P       : ATicked : Boolean - True when the row is selected for export.
//
// O/P       : string - 'True' or 'False'.
//
//***************************************************************************
function ExportCheckText(const ATicked: Boolean): string;
begin
  if ATicked then
  begin
    Result := 'True';
  end // if
  else
  begin
    Result := 'False';
  end; // else
end; // ExportCheckText

//***************************************************************************
//
// OPERATION : Read a TCheckColumn cell as a tick flag.
//
// I/P       : AText : string - Cell text.
//
// O/P       : Boolean - True when the cell is ticked.
//
//***************************************************************************
function ExportCheckTicked(const AText: string): Boolean;
begin
  Result := SameText(Trim(AText), 'True') or (Trim(AText) = '1');
end; // ExportCheckTicked

//***************************************************************************
//
// OPERATION : Set the Select checkbox on each visible grid row from the
//             ticked-id list.
//
// I/P       : AGrid : TStringGrid - Grid that owns the Select column.
//
//             ASelectCol : Integer - Index of the Select column.
//
//             AIds : TArray<Int64> - Catalogue id for each grid row.
//
//             ASelection : TExportIdList - Ticked ids.
//
// O/P       : None
//
//***************************************************************************
procedure ApplyExportChecks(AGrid: TStringGrid; const ASelectCol: Integer;
  const AIds: TArray<Int64>; ASelection: TExportIdList);
var
  row: Integer;

begin
  if (AGrid = nil) or (ASelection = nil) then
  begin
    Exit;
  end; // if

  for row := 0 to AGrid.RowCount - 1 do
  begin
    if row <= High(AIds) then
    begin
      AGrid.Cells[ASelectCol, row] :=
        ExportCheckText(ASelection.Contains(AIds[row]));
    end // if
    else
    begin
      AGrid.Cells[ASelectCol, row] := ExportCheckText(False);
    end; // else
  end; // for
end; // ApplyExportChecks

//***************************************************************************
//
// OPERATION : Append the current export selection count to a status line.
//
// I/P       : ABaseText : string - Existing status text.
//
//             ASelectedCount : Integer - Number of ticked items.
//
// O/P       : string - Status text including the export selection count.
//
//***************************************************************************
function ExportStatusText(const ABaseText: string;
  const ASelectedCount: Integer): string;
begin
  Result := ABaseText + Format('  |  %d selected for export',
    [ASelectedCount]);
end; // ExportStatusText

//***************************************************************************
//
// OPERATION : Build a default .pdl file name from a catalogue title.
//
// I/P       : ATitle : string - Title or set name.
//
// O/P       : string - File name ending in .pdl.
//
//***************************************************************************
function SuggestedPdlName(const ATitle: string): string;
var
  name: string;
  i: Integer;
  ch: Char;

begin
  name := Trim(ATitle);
  if name = '' then
  begin
    name := 'Export';
  end; // if

  for i := 1 to Length(name) do
  begin
    ch := name[i];
    if CharInSet(ch, ['\', '/', ':', '*', '?', '"', '<', '>', '|']) then
    begin
      name[i] := '_';
    end; // if
  end; // for

  Result := name + '.pdl';
end; // SuggestedPdlName

//***************************************************************************
//
// OPERATION : Ask for the .pdl file to export to.
//
//             Choosing an existing package asks whether to add the selected
//             items to it. No leaves the package untouched and cancels.
//
// I/P       : AOwner : TComponent - Owner for the save dialog.
//
//             ASuggestedName : string - Default file name.
//
// O/P       : AFileName : string - Chosen full path, when Result is True.
//
//             AAddToExisting : Boolean - True when AFileName already
//             exists and the user chose to add to it.
//
//             Boolean - True when a file was chosen.
//
//***************************************************************************
function ChoosePdlFile(AOwner: TComponent; const ASuggestedName: string;
  out AFileName: string; out AAddToExisting: Boolean): Boolean;
var
  dlg: TSaveDialog;
  initialDir: string;
  chosenDir: string;

begin
  Result := False;
  AFileName := '';
  AAddToExisting := False;

  dlg := TSaveDialog.Create(AOwner);
  try
    dlg.Title := 'Export package';
    dlg.DefaultExt := 'pdl';
    dlg.Filter := 'Pipes & Drums Library packages (*.pdl)|*.pdl';
    initialDir := Trim(progConfig.ReadString('Files', 'Package Dir', ''));
    if (initialDir <> '') and TDirectory.Exists(initialDir) then
    begin
      dlg.InitialDir := initialDir;
    end; // if
    dlg.FileName := ASuggestedName;
    if not dlg.Execute then
    begin
      Exit;
    end; // if

    AFileName := dlg.FileName;
    if ExtractFileExt(AFileName) = '' then
    begin
      AFileName := AFileName + '.pdl';
    end; // if

    if TFile.Exists(AFileName) then
    begin
      if TDialogServiceSync.MessageDialog(
           Format('"%s" already exists.%s%sAdd the selected items to it?',
             [TPath.GetFileName(AFileName), sLineBreak, sLineBreak]),
           TMsgDlgType.mtConfirmation,
           [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
           TMsgDlgBtn.mbNo, 0) <> mrYes then
      begin
        AFileName := '';
        Exit;
      end; // if
      AAddToExisting := True;
    end; // if

    chosenDir := ExtractFileDir(AFileName);
    if chosenDir <> '' then
    begin
      progConfig.WriteString('Files', 'Package Dir', chosenDir);
    end; // if
    Result := True;
  finally
    dlg.Free;
  end; // try
end; // ChoosePdlFile

//***************************************************************************
//
// OPERATION : Ask for an existing .pdl package file to import.
//
//             Shares the remembered [Files] Package Dir folder with
//             ChoosePdlFile.
//
// I/P       : AOwner : TComponent - Owner for the open dialog.
//
// O/P       : AFileName : string - Chosen full path, when Result is True.
//
//             Boolean - True when an existing file was chosen.
//
//***************************************************************************
function ChooseOpenPdlFile(AOwner: TComponent; out AFileName: string): Boolean;
var
  dlg: TOpenDialog;
  initialDir: string;
  chosenDir: string;

begin
  Result := False;
  AFileName := '';

  dlg := TOpenDialog.Create(AOwner);
  try
    dlg.Title := 'Import package';
    dlg.DefaultExt := 'pdl';
    dlg.Filter := 'Pipes & Drums Library packages (*.pdl)|*.pdl';
    dlg.Options := [TOpenOption.ofFileMustExist, TOpenOption.ofPathMustExist];
    initialDir := Trim(progConfig.ReadString('Files', 'Package Dir', ''));
    if (initialDir <> '') and TDirectory.Exists(initialDir) then
    begin
      dlg.InitialDir := initialDir;
    end; // if
    if not dlg.Execute then
    begin
      Exit;
    end; // if

    AFileName := dlg.FileName;
    chosenDir := ExtractFileDir(AFileName);
    if chosenDir <> '' then
    begin
      progConfig.WriteString('Files', 'Package Dir', chosenDir);
    end; // if
    Result := True;
  finally
    dlg.Free;
  end; // try
end; // ChooseOpenPdlFile

//***************************************************************************
//
// OPERATION : Ask whether to replace items that are already in the package.
//
// I/P       : AMessage : string - Description of the duplicates.
//
// O/P       : Boolean - True for Continue, False for Cancel.
//
//***************************************************************************
function ConfirmPackageReplace(AMessage: string): Boolean;
begin
  Result := TDialogServiceSync.MessageDialog(AMessage,
    TMsgDlgType.mtWarning, [TMsgDlgBtn.mbOK, TMsgDlgBtn.mbCancel],
    TMsgDlgBtn.mbCancel, 0) = mrOk;
end; // ConfirmPackageReplace

//***************************************************************************
//
// OPERATION : Put left-aligned buttons back in their designed order.
//
//             FireMonkey re-inserts a left-aligned control that becomes
//             visible again according to its stale Position.X, so hiding
//             and showing buttons for export mode shuffles them. Giving
//             each control an ascending Position.X restores the order.
//
// I/P       : AControls : array of TControl - Controls, left to right.
//
// O/P       : None
//
//***************************************************************************
procedure ArrangeLeftControls(const AControls: array of TControl);
var
  x: Single;
  i: Integer;

begin
  x := 0;
  for i := 0 to High(AControls) do
  begin
    AControls[i].Position.X := x;
    x := x + AControls[i].Margins.Left + AControls[i].Width +
      AControls[i].Margins.Right;
  end; // for
end; // ArrangeLeftControls

end. // Pdl.Select
