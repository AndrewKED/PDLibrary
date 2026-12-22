{*******************************************************************************
  Unit: Colour.Form

  Combined colour and opacity picker for markup annotations. The 6x6 palette
  is laid out as six rows of related shades. Each row has a treble clef and
  staff lines that run across the row. Each colour is shown as uncovered
  quavers, then the same quavers behind 100%, 50%, and 25% colour swatches.
*******************************************************************************}
unit Colour.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Actions,
  System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.ActnList, FMX.Dialogs,
  FMX.StdCtrls, FMX.Controls.Presentation, FMX.Layouts, FMX.Objects,
  Score.InkPreview;

type
  TfColour = class(TForm)
    recBackground: TRectangle;
    layButtons: TLayout;
    procedure FormCreate(Sender: TObject);
  private
    FSelectedColor: TAlphaColor;
    FSelectedLevel: Integer;
    FRows: array[0..5] of TMarkupInkStaffRow;
    procedure SetupEscapeToCancel;
    procedure EscapeCancelExecute(Sender: TObject);
    procedure BuildSwatches;
    procedure ApplySelection;
    procedure RowChoice(Sender: TObject; ACol: Integer; ALevel: Integer);
    function NearestPaletteIndex(AColor: TAlphaColor): Integer;
  public
    function Execute(var AColor: TAlphaColor; var ALevel: Integer;
      AMode: TMarkupInkMode = imBlock): Boolean;
  end;

var
  fColour: TfColour;

implementation

{$R *.fmx}

const
  CCols = 6;
  CRows = 6;
  CStripW = 212;
  CStripH = 48;
  CClefW = 30;
  CGapH = 10;
  CGapV = 15;
  CPadL = 16;
  CPadT = 16;
  CPadR = 16;
  CPadB = 16;

  // Fixed 6x6 palette: greys, pastels, bright, mid, dark, extras.
  CPalette: array[0..35] of TAlphaColor = (
    $FFFFFFFF, $FFE8E8E8, $FFC0C0C0, $FF808080, $FF404040, $FF000000,
    $FFFFCCCC, $FFFFE0B3, $FFFFFFCC, $FFCCFFCC, $FFCCF2FF, $FFE0CCFF,
    $FFFF6666, $FFFF9933, $FFFFFF66, $FF66FF66, $FF66CCFF, $FF9966FF,
    $FFFF0000, $FFFF8000, $FFFFFF00, $FF00CC00, $FF0099FF, $FF6600CC,
    $FFCC0000, $FFCC6600, $FFCCCC00, $FF008000, $FF0066CC, $FF4B0082,
    $FF990000, $FF8B4513, $FF808000, $FF006666, $FF000080, $FF660033
  );

//***************************************************************************
//
// OPERATION : Wire Escape so the picker closes without changing colour.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfColour.SetupEscapeToCancel;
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
// OPERATION : Cancel the modal colour and opacity picker.
//
// I/P       : Sender : TObject - The Escape action.
//
// O/P       : None
//
//***************************************************************************
procedure TfColour.EscapeCancelExecute(Sender: TObject);
begin
  ModalResult := mrCancel;
end; // EscapeCancelExecute

//***************************************************************************
//
// OPERATION : Refresh selection borders for the current colour and opacity.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfColour.ApplySelection;
var
  i: Integer;
  selectedColour: Integer;

begin
  selectedColour := NearestPaletteIndex(FSelectedColor);
  FSelectedColor := CPalette[selectedColour];
  if FSelectedLevel < 0 then
  begin
    FSelectedLevel := 0;
  end // if
  else if FSelectedLevel > 2 then
  begin
    FSelectedLevel := 2;
  end; // else if

  for i := 0 to CRows - 1 do
  begin
    if FRows[i] <> nil then
    begin
      if i = selectedColour div CCols then
      begin
        FRows[i].SetSelection(selectedColour mod CCols, FSelectedLevel);
      end // if
      else
      begin
        FRows[i].SetSelection(-1, -1);
      end; // else
    end; // if
  end; // for
end; // ApplySelection

//***************************************************************************
//
// OPERATION : Find the palette entry closest to a stored RGB colour.
//
// I/P       : AColor : TAlphaColor - Colour to match (alpha ignored).
//
// O/P       : Integer - Palette index 0..35.
//
//***************************************************************************
function TfColour.NearestPaletteIndex(AColor: TAlphaColor): Integer;
var
  i: Integer;
  rgb: TAlphaColorRec;
  cand: TAlphaColorRec;
  best: Integer;
  bestDist: Integer;
  dist: Integer;
  dr: Integer;
  dg: Integer;
  db: Integer;

begin
  rgb.Color := AColor;
  best := 0;
  bestDist := MaxInt;
  for i := 0 to High(CPalette) do
  begin
    cand.Color := CPalette[i];
    dr := Integer(rgb.R) - Integer(cand.R);
    dg := Integer(rgb.G) - Integer(cand.G);
    db := Integer(rgb.B) - Integer(cand.B);
    dist := dr * dr + dg * dg + db * db;
    if dist < bestDist then
    begin
      bestDist := dist;
      best := i;
    end; // if
  end; // for
  Result := best;
end; // NearestPaletteIndex

//***************************************************************************
//
// OPERATION : Build one staff row, with a treble clef, for each palette row.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfColour.BuildSwatches;
var
  colourIndex: Integer;
  col: Integer;
  row: Integer;
  rowWidth: Single;
  staffRow: TMarkupInkStaffRow;

begin
  rowWidth := CClefW + CCols * CStripW + (CCols - 1) * CGapH;

  for row := 0 to CRows - 1 do
  begin
    staffRow := TMarkupInkStaffRow.Create(Self);
    staffRow.Parent := layButtons;
    staffRow.Tag := row;
    staffRow.Position.X := CPadL;
    staffRow.Position.Y := CPadT + row * (CStripH + CGapV);
    staffRow.Width := rowWidth;
    staffRow.Height := CStripH;
    staffRow.SetLayout(CClefW, CStripW, CGapH);
    for col := 0 to CCols - 1 do
    begin
      colourIndex := row * CCols + col;
      staffRow.SetColour(col, CPalette[colourIndex]);
    end; // for
    staffRow.OnChoice := RowChoice;
    FRows[row] := staffRow;
  end; // for

  ClientWidth := Trunc(CPadL + rowWidth + CPadR);
  ClientHeight := Trunc(CPadT + CRows * CStripH + (CRows - 1) * CGapV + CPadB);
end; // BuildSwatches

//***************************************************************************
//
// OPERATION : Accept the clicked colour and opacity, then close the dialog.
//
// I/P       : Sender : TObject - The staff row that was clicked.
//
//             ACol : Integer - Colour column on that row.
//
//             ALevel : Integer - Opacity level 0..2.
//
// O/P       : None
//
//***************************************************************************
procedure TfColour.RowChoice(Sender: TObject; ACol: Integer; ALevel: Integer);
var
  idx: Integer;

begin
  if not (Sender is TMarkupInkStaffRow) then
  begin
    Exit;
  end; // if

  idx := TMarkupInkStaffRow(Sender).Tag * CCols + ACol;
  if (idx >= 0) and (idx <= High(CPalette)) and
     (ALevel >= 0) and (ALevel <= 2) then
  begin
    FSelectedColor := CPalette[idx];
    FSelectedLevel := ALevel;
    ApplySelection;
    ModalResult := mrOk;
  end; // if
end; // RowChoice

//***************************************************************************
//
// OPERATION : Create the colour/opacity matrix and Escape shortcut.
//
// I/P       : Sender : TObject - The form being created.
//
// O/P       : None
//
//***************************************************************************
procedure TfColour.FormCreate(Sender: TObject);
begin
  Caption := 'Colour and opacity';
  Fill.Kind := TBrushKind.Solid;
  Fill.Color := TAlphaColors.White;
  SetupEscapeToCancel;
  FSelectedColor := TAlphaColors.Red;
  FSelectedLevel := 0;
  BuildSwatches;
  ApplySelection;
end; // FormCreate

//***************************************************************************
//
// OPERATION : Show the centred picker and return the chosen colour and
//             opacity.
//
// I/P       : AColor : TAlphaColor - Incoming/outgoing RGB colour.
//
//             ALevel : Integer - Incoming/outgoing level (0/1/2).
//
//             AMode : TMarkupInkMode - Swatch style for the active tool:
//             imBlock (shapes, move, erase), imText ("Tt"), imLine (pen).
//
// O/P       : Boolean - True when the user picked a colour and opacity.
//
//***************************************************************************
function TfColour.Execute(var AColor: TAlphaColor; var ALevel: Integer;
  AMode: TMarkupInkMode): Boolean;
var
  i: Integer;

begin
  for i := 0 to CRows - 1 do
  begin
    if FRows[i] <> nil then
    begin
      FRows[i].SetInkMode(AMode);
    end; // if
  end; // for
  FSelectedColor := AColor;
  FSelectedLevel := ALevel;
  ApplySelection;
  Result := ShowModal = mrOk;
  if Result then
  begin
    AColor := FSelectedColor;
    ALevel := FSelectedLevel;
  end; // if
end; // Execute

end. // Colour.Form
