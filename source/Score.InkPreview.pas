{*******************************************************************************
  Unit: Score.InkPreview

  Staff preview for annotation colour and opacity. Single-pixel black staff
  lines run continuously behind two pairs of quavers. The same quaver pairs
  are repeated behind the colour swatch, so 100% hides the staff, 50% lets it
  show through, and 25% leaves the notes clearly visible. The colour picker
  also uses a row staff with a treble clef and lines that run across the row.
*******************************************************************************}
unit Score.InkPreview;

interface

uses
  System.Types,
  System.Math.Vectors,
  System.UITypes,
  System.Classes,
  FMX.Types,
  FMX.Controls,
  FMX.Graphics,
  FMX.Objects;

type
  TMarkupInkPreviewKind = (pkToolbar, pkPicker);

  // How a picker swatch is drawn: a filled block (shapes, move, erase), the
  // text "Tt" (text tool), or crossing diagonals (pen/line tool).
  TMarkupInkMode = (imBlock, imText, imLine);

  TMarkupInkChoiceEvent = procedure(Sender: TObject; ALevel: Integer) of object;
  TMarkupInkRowChoiceEvent = procedure(Sender: TObject; ACol: Integer;
    ALevel: Integer) of object;

  TMarkupInkPreview = class(TPaintBox)
  private
    FKind: TMarkupInkPreviewKind;
    FInkColor: TAlphaColor;
    FInkAlpha: Byte;
    FSelectedLevel: Integer;
    FLastClickX: Single;
    FOnChoice: TMarkupInkChoiceEvent;
    procedure StaffPaint(Sender: TObject; Canvas: TCanvas);
    procedure PreviewMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure PreviewClick(Sender: TObject);
    function SegmentCount: Integer;
    function SegmentLeft(AIndex: Integer): Single;
    function SegmentWidth: Single;
    function LevelFromX(AX: Single): Integer;
    function StaffGap: Single;
    procedure DrawStaff(Canvas: TCanvas; const ARect: TRectF; AStaffTop,
      AGap: Single);
    procedure DrawSegmentNotes(Canvas: TCanvas; ALeft, AWidth, AStaffTop,
      AStaffBottom: Single);
    procedure DrawSwatch(Canvas: TCanvas; ALeft, AWidth: Single;
      AAlpha: Byte; ASelected: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetKind(AKind: TMarkupInkPreviewKind);
    procedure SetInk(AColor: TAlphaColor; AAlpha: Byte);
    procedure SetPickerInk(AColor: TAlphaColor; ASelectedLevel: Integer);
    property OnChoice: TMarkupInkChoiceEvent read FOnChoice write FOnChoice;
  end;

  TMarkupInkStaffRow = class(TPaintBox)
  private
    FClefW: Single;
    FStripW: Single;
    FGapH: Single;
    FInkMode: TMarkupInkMode;
    FColours: array[0..5] of TAlphaColor;
    FSelectedCol: Integer;
    FSelectedLevel: Integer;
    FLastClickX: Single;
    FOnChoice: TMarkupInkRowChoiceEvent;
    procedure RowPaint(Sender: TObject; Canvas: TCanvas);
    procedure RowMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure RowClick(Sender: TObject);
    function ColourLeft(ACol: Integer): Single;
    function HitColour(AX: Single): Integer;
    function HitLevel(AX: Single; ACol: Integer): Integer;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetLayout(AClefW, AStripW, AGapH: Single);
    procedure SetInkMode(AMode: TMarkupInkMode);
    procedure SetColour(ACol: Integer; AColour: TAlphaColor);
    procedure SetSelection(ACol, ALevel: Integer);
    property OnChoice: TMarkupInkRowChoiceEvent read FOnChoice write FOnChoice;
  end;

function OpacityLevelToAlpha(ALevel: Integer): Byte;
function MarkupInkStaffGap(AHeight: Single): Single;
function MarkupInkStaffTop(AHeight, AGap: Single): Single;

implementation

procedure DrawInkQuaverPair(Canvas: TCanvas; ALeft, AStaffTop, AStaffBottom,
  AHeadY1, AHeadY2: Single; AStemsDown: Boolean); forward;
procedure DrawInkSegmentNotes(Canvas: TCanvas; ALeft, AWidth, AStaffTop,
  AStaffBottom: Single); forward;
procedure InkSegmentPairLefts(ALeft, AWidth: Single; out APair1Left,
  APair2Left: Single); forward;

//***************************************************************************
//
// OPERATION : Map an opacity level to an alpha byte.
//
// I/P       : ALevel : Integer - 0=100%, 1=50%, 2=25%.
//
// O/P       : Byte - 255, 128, or 64.
//
//***************************************************************************
function OpacityLevelToAlpha(ALevel: Integer): Byte;
begin
  case ALevel of
    1:
      begin
        Result := 128;
      end; // 50%
    2:
      begin
        Result := 64;
      end; // 25%
  else
    begin
      Result := $FF;
    end; // else = 100%
  end; // case
end; // OpacityLevelToAlpha

//***************************************************************************
//
// OPERATION : Create a staff preview paint box.
//
// I/P       : AOwner : TComponent - Owner of the preview.
//
// O/P       : None
//
//***************************************************************************
constructor TMarkupInkPreview.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FKind := pkToolbar;
  FInkColor := TAlphaColors.Red;
  FInkAlpha := $FF;
  FSelectedLevel := -1;
  FLastClickX := 0;
  HitTest := False;
  OnPaint := StaffPaint;
  OnMouseDown := PreviewMouseDown;
  OnClick := PreviewClick;
end; // Create

//***************************************************************************
//
// OPERATION : Number of staff segments, including the uncovered reference.
//
// I/P       : None
//
// O/P       : Integer - 2 for the toolbar, 4 for the picker.
//
//***************************************************************************
function TMarkupInkPreview.SegmentCount: Integer;
begin
  if FKind = pkPicker then
  begin
    Result := 4;
  end // if
  else
  begin
    Result := 2;
  end; // else
end; // SegmentCount

//***************************************************************************
//
// OPERATION : Width of one staff segment.
//
// I/P       : None
//
// O/P       : Single - Segment width in local pixels.
//
//***************************************************************************
function TMarkupInkPreview.SegmentWidth: Single;
begin
  Result := Width / SegmentCount;
end; // SegmentWidth

//***************************************************************************
//
// OPERATION : Left edge of one staff segment.
//
// I/P       : AIndex : Integer - Segment index from the left.
//
// O/P       : Single - Left edge in local pixels.
//
//***************************************************************************
function TMarkupInkPreview.SegmentLeft(AIndex: Integer): Single;
begin
  Result := AIndex * SegmentWidth;
end; // SegmentLeft

//***************************************************************************
//
// OPERATION : Map a click X position to an opacity level.
//
// I/P       : AX : Single - Local click X.
//
// O/P       : Integer - 0..2 for a swatch, or -1 for the reference notes.
//
//***************************************************************************
function TMarkupInkPreview.LevelFromX(AX: Single): Integer;
var
  segment: Integer;

begin
  Result := -1;
  if SegmentWidth <= 0 then
  begin
    Exit;
  end; // if

  segment := Trunc(AX / SegmentWidth);
  if segment < 1 then
  begin
    Exit;
  end; // if

  if FKind = pkToolbar then
  begin
    Result := -1;
  end // if
  else if segment <= 3 then
  begin
    Result := segment - 1;
  end; // else if
end; // LevelFromX

//***************************************************************************
//
// OPERATION : Choose the staff-line spacing from the preview height.
//
// I/P       : None
//
// O/P       : Single - Gap in pixels between adjacent staff lines.
//
//***************************************************************************
function TMarkupInkPreview.StaffGap: Single;
begin
  Result := MarkupInkStaffGap(Height);
end; // StaffGap

//***************************************************************************
//
// OPERATION : Choose the staff-line spacing from a preview height.
//
// I/P       : AHeight : Single - Preview or row height in pixels.
//
// O/P       : Single - Gap in pixels between adjacent staff lines.
//
//***************************************************************************
function MarkupInkStaffGap(AHeight: Single): Single;
begin
  if AHeight >= 36 then
  begin
    Result := 4;
  end // if
  else
  begin
    Result := 3;
  end; // else
end; // MarkupInkStaffGap

//***************************************************************************
//
// OPERATION : Top staff-line Y for a preview of the given height.
//
// I/P       : AHeight : Single - Preview or row height in pixels.
//
//             AGap : Single - Gap between adjacent staff lines.
//
// O/P       : Single - Y of the top staff line.
//
//***************************************************************************
function MarkupInkStaffTop(AHeight, AGap: Single): Single;
begin
  Result := Trunc((AHeight - 4 * AGap) / 2) + 0.5;
end; // MarkupInkStaffTop

//***************************************************************************
//
// OPERATION : Draw five single-pixel black staff lines across the preview.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ARect : TRectF - Preview bounds.
//
//             AStaffTop : Single - Top staff line.
//
//             AGap : Single - Gap between adjacent staff lines.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.DrawStaff(Canvas: TCanvas; const ARect: TRectF;
  AStaffTop, AGap: Single);
var
  i: Integer;
  y: Single;

begin
  Canvas.Stroke.Kind := TBrushKind.Solid;
  Canvas.Stroke.Color := TAlphaColors.Black;
  Canvas.Stroke.Thickness := 1;
  for i := 0 to 4 do
  begin
    y := AStaffTop + i * AGap;
    Canvas.DrawLine(PointF(ARect.Left + 1, y),
      PointF(ARect.Right - 1, y), 1);
  end; // for
end; // DrawStaff

//***************************************************************************
//
// OPERATION : Draw two quaver pairs in one staff segment.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ALeft : Single - Segment left edge.
//
//             AWidth : Single - Segment width.
//
//             AStaffTop : Single - Top staff line.
//
//             AStaffBottom : Single - Bottom staff line.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.DrawSegmentNotes(Canvas: TCanvas; ALeft, AWidth,
  AStaffTop, AStaffBottom: Single);
begin
  DrawInkSegmentNotes(Canvas, ALeft, AWidth, AStaffTop, AStaffBottom);
end; // DrawSegmentNotes

//***************************************************************************
//
// OPERATION : Cover one staff segment with the annotation colour at the
//             given opacity.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ALeft : Single - Segment left edge.
//
//             AWidth : Single - Segment width.
//
//             AAlpha : Byte - Swatch opacity.
//
//             ASelected : Boolean - True to emphasise this swatch.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.DrawSwatch(Canvas: TCanvas; ALeft, AWidth: Single;
  AAlpha: Byte; ASelected: Boolean);
var
  ink: TAlphaColorRec;
  swatch: TRectF;

begin
  ink.Color := FInkColor;
  ink.A := AAlpha;
  swatch := TRectF.Create(ALeft + 1, 1, ALeft + AWidth - 1, Height - 1);

  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := ink.Color;
  Canvas.FillRect(swatch, 0, 0, [], 1);

  if ASelected then
  begin
    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := TAlphaColors.Black;
    Canvas.Stroke.Thickness := 2;
    Canvas.DrawRect(swatch, 0, 0, [], 1);
  end; // if
end; // DrawSwatch

//***************************************************************************
//
// OPERATION : Paint the continuous staff, repeated quaver pairs, and colour
//             swatches.
//
// I/P       : Sender : TObject - The preview paint box.
//
//             Canvas : TCanvas - Destination canvas.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.StaffPaint(Sender: TObject; Canvas: TCanvas);
var
  paintRect: TRectF;
  staffTop: Single;
  staffBottom: Single;
  gap: Single;
  i: Integer;
  left: Single;
  segW: Single;

begin
  paintRect := TRectF.Create(0, 0, Width, Height);

  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := TAlphaColors.White;
  Canvas.FillRect(paintRect, 0, 0, [], 1);

  gap := StaffGap;
  staffTop := MarkupInkStaffTop(Height, gap);
  staffBottom := staffTop + 4 * gap;

  DrawStaff(Canvas, paintRect, staffTop, gap);

  segW := SegmentWidth;
  for i := 0 to SegmentCount - 1 do
  begin
    left := SegmentLeft(i);
    DrawSegmentNotes(Canvas, left, segW, staffTop, staffBottom);
  end; // for

  if FKind = pkToolbar then
  begin
    DrawSwatch(Canvas, SegmentLeft(1), segW, FInkAlpha, False);
  end // if
  else
  begin
    DrawSwatch(Canvas, SegmentLeft(1), segW, OpacityLevelToAlpha(0),
      FSelectedLevel = 0);
    DrawSwatch(Canvas, SegmentLeft(2), segW, OpacityLevelToAlpha(1),
      FSelectedLevel = 1);
    DrawSwatch(Canvas, SegmentLeft(3), segW, OpacityLevelToAlpha(2),
      FSelectedLevel = 2);
  end; // else
end; // StaffPaint

//***************************************************************************
//
// OPERATION : Remember the click X so a picker choice can be resolved.
//
// I/P       : Sender : TObject - The preview.
//
//             Button : TMouseButton - Mouse button.
//
//             Shift : TShiftState - Keyboard modifiers.
//
//             X : Single - Local click X.
//
//             Y : Single - Local click Y.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.PreviewMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FLastClickX := X;
end; // PreviewMouseDown

//***************************************************************************
//
// OPERATION : Report the opacity swatch that was clicked.
//
// I/P       : Sender : TObject - The preview.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.PreviewClick(Sender: TObject);
var
  level: Integer;

begin
  if FKind <> pkPicker then
  begin
    Exit;
  end; // if

  level := LevelFromX(FLastClickX);
  if (level >= 0) and Assigned(FOnChoice) then
  begin
    FOnChoice(Self, level);
  end; // if
end; // PreviewClick

//***************************************************************************
//
// OPERATION : Choose toolbar or picker layout.
//
// I/P       : AKind : TMarkupInkPreviewKind - Preview use.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.SetKind(AKind: TMarkupInkPreviewKind);
begin
  FKind := AKind;
  HitTest := AKind = pkPicker;
  Repaint;
end; // SetKind

//***************************************************************************
//
// OPERATION : Show the current toolbar colour and opacity.
//
// I/P       : AColor : TAlphaColor - Annotation RGB (alpha ignored).
//
//             AAlpha : Byte - Overlay opacity.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.SetInk(AColor: TAlphaColor; AAlpha: Byte);
var
  rgb: TAlphaColorRec;

begin
  rgb.Color := AColor;
  rgb.A := $FF;
  FInkColor := rgb.Color;
  FInkAlpha := AAlpha;
  Repaint;
end; // SetInk

//***************************************************************************
//
// OPERATION : Show one picker colour with 100%, 50%, and 25% swatches.
//
// I/P       : AColor : TAlphaColor - Palette colour.
//
//             ASelectedLevel : Integer - Selected level, or -1 if none.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkPreview.SetPickerInk(AColor: TAlphaColor;
  ASelectedLevel: Integer);
var
  rgb: TAlphaColorRec;

begin
  rgb.Color := AColor;
  rgb.A := $FF;
  FInkColor := rgb.Color;
  FSelectedLevel := ASelectedLevel;
  Repaint;
end; // SetPickerInk

//***************************************************************************
//
// OPERATION : Create a picker row with a treble clef and continuous staff.
//
// I/P       : AOwner : TComponent - Owner of the row.
//
// O/P       : None
//
//***************************************************************************
constructor TMarkupInkStaffRow.Create(AOwner: TComponent);
var
  i: Integer;

begin
  inherited Create(AOwner);

  FClefW := 28;
  FStripW := 212;
  FGapH := 10;
  FInkMode := imBlock;
  FSelectedCol := -1;
  FSelectedLevel := -1;
  FLastClickX := 0;
  for i := 0 to 5 do
  begin
    FColours[i] := TAlphaColors.White;
  end; // for
  Cursor := crHandPoint;
  OnPaint := RowPaint;
  OnMouseDown := RowMouseDown;
  OnClick := RowClick;
end; // Create

//***************************************************************************
//
// OPERATION : Store the horizontal layout used by this picker row.
//
// I/P       : AClefW : Single - Width reserved for the treble clef.
//
//             AStripW : Single - Width of one colour strip.
//
//             AGapH : Single - Gap between colour strips.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.SetLayout(AClefW, AStripW, AGapH: Single);
begin
  FClefW := AClefW;
  FStripW := AStripW;
  FGapH := AGapH;
  Repaint;
end; // SetLayout

//***************************************************************************
//
// OPERATION : Choose how the colour/opacity swatches on this row are drawn.
//
// I/P       : AMode : TMarkupInkMode - Block, text "Tt", or crossing lines.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.SetInkMode(AMode: TMarkupInkMode);
begin
  FInkMode := AMode;
  Repaint;
end; // SetInkMode

//***************************************************************************
//
// OPERATION : Set one palette colour on this row.
//
// I/P       : ACol : Integer - Column 0..5.
//
//             AColour : TAlphaColor - Palette colour.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.SetColour(ACol: Integer; AColour: TAlphaColor);
var
  rgb: TAlphaColorRec;

begin
  if (ACol >= 0) and (ACol <= 5) then
  begin
    rgb.Color := AColour;
    rgb.A := $FF;
    FColours[ACol] := rgb.Color;
    Repaint;
  end; // if
end; // SetColour

//***************************************************************************
//
// OPERATION : Highlight the selected colour and opacity on this row.
//
// I/P       : ACol : Integer - Selected column, or -1 if none.
//
//             ALevel : Integer - Selected opacity level, or -1 if none.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.SetSelection(ACol, ALevel: Integer);
begin
  FSelectedCol := ACol;
  FSelectedLevel := ALevel;
  Repaint;
end; // SetSelection

//***************************************************************************
//
// OPERATION : Left edge of one colour strip on the row.
//
// I/P       : ACol : Integer - Column 0..5.
//
// O/P       : Single - Left edge in local pixels.
//
//***************************************************************************
function TMarkupInkStaffRow.ColourLeft(ACol: Integer): Single;
begin
  Result := FClefW + ACol * (FStripW + FGapH);
end; // ColourLeft

//***************************************************************************
//
// OPERATION : Find the colour strip under a click X position.
//
// I/P       : AX : Single - Local click X.
//
// O/P       : Integer - Column 0..5, or -1 if the click missed a strip.
//
//***************************************************************************
function TMarkupInkStaffRow.HitColour(AX: Single): Integer;
var
  col: Integer;
  left: Single;

begin
  Result := -1;
  for col := 0 to 5 do
  begin
    left := ColourLeft(col);
    if (AX >= left) and (AX < left + FStripW) then
    begin
      Result := col;
      Exit;
    end; // if
  end; // for
end; // HitColour

//***************************************************************************
//
// OPERATION : Map a click X position to an opacity level in one strip.
//
// I/P       : AX : Single - Local click X.
//
//             ACol : Integer - Colour column.
//
// O/P       : Integer - 0..2 for a swatch, or -1 for the reference notes.
//
//***************************************************************************
function TMarkupInkStaffRow.HitLevel(AX: Single; ACol: Integer): Integer;
var
  localX: Single;
  segment: Integer;
  segW: Single;

begin
  Result := -1;
  if (ACol < 0) or (FStripW <= 0) then
  begin
    Exit;
  end; // if

  localX := AX - ColourLeft(ACol);
  segW := FStripW / 4;
  segment := Trunc(localX / segW);
  if (segment >= 1) and (segment <= 3) then
  begin
    Result := segment - 1;
  end; // if
end; // HitLevel

//***************************************************************************
//
// OPERATION : Draw a treble clef sitting on the G line of the staff.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ALeft : Single - Left edge of the clef.
//
//             AWidth : Single - Width reserved for the clef.
//
//             AHeight : Single - Row height.
//
//             AStaffTop : Single - Top staff line.
//
//             AGap : Single - Gap between adjacent staff lines.
//
// O/P       : None
//
//***************************************************************************
procedure DrawTrebleClef(Canvas: TCanvas; ALeft, AWidth, AHeight, AStaffTop,
  AGap: Single);
var
  dest: TRectF;

begin
  dest := TRectF.Create(ALeft, AStaffTop - 3.0 * AGap, ALeft + AWidth,
    AStaffTop + 7.0 * AGap);
  if dest.Top < 0 then
  begin
    dest.Top := 0;
  end; // if
  if dest.Bottom > AHeight then
  begin
    dest.Bottom := AHeight;
  end; // if

  Canvas.Font.Family := 'Segoe UI Symbol';
  Canvas.Font.Size := AGap * 9.4;
  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := TAlphaColors.Black;
  Canvas.FillText(dest, #$D834#$DD1E, False, 1, [], TTextAlign.Center,
    TTextAlign.Center);
end; // DrawTrebleClef

//***************************************************************************
//
// OPERATION : Draw one beamed pair of quavers on the staff.
//
//             Lower notes use upward stems on the right of each head.
//             Higher notes use downward stems on the left of each head.
//             Both stems in a pair have the same length, so the beam follows
//             the angle between the note centres. The beam is twice as thick
//             as a stem.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ALeft : Single - Left edge of the pair.
//
//             AStaffTop : Single - Top staff line.
//
//             AStaffBottom : Single - Bottom staff line.
//
//             AHeadY1 : Single - First note-head centre.
//
//             AHeadY2 : Single - Second note-head centre.
//
//             AStemsDown : Boolean - True for downward stems on the left.
//
// O/P       : None
//
//***************************************************************************
procedure DrawInkQuaverPair(Canvas: TCanvas; ALeft, AStaffTop, AStaffBottom,
  AHeadY1, AHeadY2: Single; AStemsDown: Boolean);
var
  gap: Single;
  stemLen: Single;
  stemX1: Single;
  stemX2: Single;
  beamY1: Single;
  beamY2: Single;
  x1: Single;
  x2: Single;

begin
  gap := (AStaffBottom - AStaffTop) / 4;
  // Same length as the previous stem of the second note in the first pair.
  stemLen := 3 * gap + 1;
  x1 := ALeft + 2.5;
  x2 := ALeft + 8.5;

  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := TAlphaColors.Black;
  Canvas.FillEllipse(TRectF.Create(x1 - 2.2, AHeadY1 - 1.6, x1 + 2.2,
    AHeadY1 + 1.6), 1);
  Canvas.FillEllipse(TRectF.Create(x2 - 2.2, AHeadY2 - 1.6, x2 + 2.2,
    AHeadY2 + 1.6), 1);

  if AStemsDown then
  begin
    stemX1 := x1 - 2.0;
    stemX2 := x2 - 2.0;
    beamY1 := AHeadY1 + stemLen;
    beamY2 := AHeadY2 + stemLen;
  end // if
  else
  begin
    stemX1 := x1 + 2.0;
    stemX2 := x2 + 2.0;
    beamY1 := AHeadY1 - stemLen;
    beamY2 := AHeadY2 - stemLen;
  end; // else

  Canvas.Stroke.Kind := TBrushKind.Solid;
  Canvas.Stroke.Color := TAlphaColors.Black;
  Canvas.Stroke.Thickness := 1;
  Canvas.DrawLine(PointF(stemX1, AHeadY1), PointF(stemX1, beamY1), 1);
  Canvas.DrawLine(PointF(stemX2, AHeadY2), PointF(stemX2, beamY2), 1);

  Canvas.Stroke.Thickness := 2;
  Canvas.DrawLine(PointF(stemX1, beamY1), PointF(stemX2, beamY2), 1);
end; // DrawInkQuaverPair

//***************************************************************************
//
// OPERATION : Place the two quaver pairs so the first note head is as far
//             from the left of the segment as the last note head is from
//             the right. The gap between the pair origins stays the same as
//             the previous picker layout.
//
// I/P       : ALeft : Single - Segment left edge.
//
//             AWidth : Single - Segment width.
//
// O/P       : APair1Left : Single - Left edge of the first pair.
//
//             APair2Left : Single - Left edge of the second pair.
//
//***************************************************************************
procedure InkSegmentPairLefts(ALeft, AWidth: Single; out APair1Left,
  APair2Left: Single);
const
  CHeadRadius = 2.2;
  CFirstHeadDX = 2.5;
  CLastHeadDX = 8.5;
  CPairOriginGap = 20.0;
var
  firstHeadInset: Single;
  lastHeadExtent: Single;
  groupWidth: Single;
  sideMargin: Single;

begin
  firstHeadInset := CFirstHeadDX - CHeadRadius;
  lastHeadExtent := CLastHeadDX + CHeadRadius;
  groupWidth := (lastHeadExtent - firstHeadInset) + CPairOriginGap;
  sideMargin := (AWidth - groupWidth) / 2;
  if sideMargin < 2 then
  begin
    sideMargin := 2;
  end; // if

  APair1Left := ALeft + sideMargin - firstHeadInset;
  APair2Left := APair1Left + CPairOriginGap;
end; // InkSegmentPairLefts

//***************************************************************************
//
// OPERATION : Draw two quaver pairs in one staff segment.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ALeft : Single - Segment left edge.
//
//             AWidth : Single - Segment width.
//
//             AStaffTop : Single - Top staff line.
//
//             AStaffBottom : Single - Bottom staff line.
//
// O/P       : None
//
//***************************************************************************
procedure DrawInkSegmentNotes(Canvas: TCanvas; ALeft, AWidth, AStaffTop,
  AStaffBottom: Single);
var
  gap: Single;
  pair1Left: Single;
  pair2Left: Single;

begin
  gap := (AStaffBottom - AStaffTop) / 4;
  InkSegmentPairLefts(ALeft, AWidth, pair1Left, pair2Left);
  DrawInkQuaverPair(Canvas, pair1Left, AStaffTop, AStaffBottom, AStaffBottom,
    AStaffBottom - gap, False);
  DrawInkQuaverPair(Canvas, pair2Left, AStaffTop, AStaffBottom,
    AStaffBottom - 2 * gap, AStaffBottom - 3 * gap, True);
end; // DrawInkSegmentNotes

//***************************************************************************
//
// OPERATION : Cover one staff segment with the annotation colour at the
//             given opacity.
//
// I/P       : Canvas : TCanvas - Destination canvas.
//
//             ALeft : Single - Segment left edge.
//
//             AWidth : Single - Segment width.
//
//             AHeight : Single - Row or preview height.
//
//             AColour : TAlphaColor - Swatch RGB.
//
//             AAlpha : Byte - Swatch opacity.
//
//             ASelected : Boolean - True to emphasise this swatch.
//
//             AMode : TMarkupInkMode - Block, text "Tt", or crossing lines.
//
// O/P       : None
//
//***************************************************************************
procedure DrawInkSwatch(Canvas: TCanvas; ALeft, AWidth, AHeight: Single;
  AColour: TAlphaColor; AAlpha: Byte; ASelected: Boolean;
  AMode: TMarkupInkMode);
const
  CLineWidth = 6;
  CCapHeight = 0.70;
  CCapOffset = 0.065;
var
  ink: TAlphaColorRec;
  swatch: TRectF;
  fontSize: Single;
  textW: Single;
  scaleX: Single;
  centreX: Single;
  centreY: Single;
  savedMatrix: TMatrix;
  textRect: TRectF;

begin
  ink.Color := AColour;
  ink.A := AAlpha;
  swatch := TRectF.Create(ALeft + 1, 1, ALeft + AWidth - 1, AHeight - 1);

  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := ink.Color;
  case AMode of
    imText:
      begin
        Canvas.Font.Family := 'Segoe UI';
        Canvas.Font.Style := [TFontStyle.fsBold];
        // Capital "T" fills the full height of the block.
        fontSize := (swatch.Bottom - swatch.Top) / CCapHeight;
        Canvas.Font.Size := fontSize;
        textW := Canvas.TextWidth('Tt');
        scaleX := 1;
        if (textW > 0) and (textW > (swatch.Right - swatch.Left) * 0.94) then
        begin
          // Condense horizontally so the text stays inside the block width.
          scaleX := (swatch.Right - swatch.Left) * 0.94 / textW;
        end; // if
        centreX := (swatch.Left + swatch.Right) / 2;
        centreY := (swatch.Top + swatch.Bottom) / 2;
        // The line box is taller than the capitals; lift so caps are centred.
        textRect := TRectF.Create(centreX - textW, centreY - fontSize -
          CCapOffset * fontSize, centreX + textW, centreY + fontSize -
          CCapOffset * fontSize);
        savedMatrix := Canvas.Matrix;
        Canvas.SetMatrix(TMatrix.CreateTranslation(-centreX, -centreY) *
          TMatrix.CreateScaling(scaleX, 1) *
          TMatrix.CreateTranslation(centreX, centreY) * savedMatrix);
        Canvas.FillText(textRect, 'Tt', False, 1, [], TTextAlign.Center,
          TTextAlign.Center);
        Canvas.SetMatrix(savedMatrix);
        Canvas.Font.Style := [];
      end; // imText
    imLine:
      begin
        Canvas.Stroke.Kind := TBrushKind.Solid;
        Canvas.Stroke.Color := ink.Color;
        Canvas.Stroke.Thickness := CLineWidth;
        Canvas.DrawLine(swatch.TopLeft, swatch.BottomRight, 1);
        Canvas.DrawLine(PointF(swatch.Right, swatch.Top),
          PointF(swatch.Left, swatch.Bottom), 1);
      end; // imLine
  else
    begin
      Canvas.FillRect(swatch, 0, 0, [], 1);
    end; // else = block
  end; // case

  if ASelected then
  begin
    Canvas.Stroke.Kind := TBrushKind.Solid;
    Canvas.Stroke.Color := TAlphaColors.Black;
    Canvas.Stroke.Thickness := 2;
    Canvas.DrawRect(swatch, 0, 0, [], 1);
  end; // if
end; // DrawInkSwatch

//***************************************************************************
//
// OPERATION : Paint one picker row: treble clef, continuous staff, notes,
//             and colour/opacity swatches.
//
// I/P       : Sender : TObject - The row paint box.
//
//             Canvas : TCanvas - Destination canvas.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.RowPaint(Sender: TObject; Canvas: TCanvas);
var
  paintRect: TRectF;
  gap: Single;
  staffTop: Single;
  staffBottom: Single;
  i: Integer;
  y: Single;
  col: Integer;
  stripLeft: Single;
  segW: Single;
  seg: Integer;
  selected: Boolean;

begin
  paintRect := TRectF.Create(0, 0, Width, Height);

  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := TAlphaColors.White;
  Canvas.FillRect(paintRect, 0, 0, [], 1);

  gap := MarkupInkStaffGap(Height);
  staffTop := MarkupInkStaffTop(Height, gap);
  staffBottom := staffTop + 4 * gap;

  Canvas.Stroke.Kind := TBrushKind.Solid;
  Canvas.Stroke.Color := TAlphaColors.Black;
  Canvas.Stroke.Thickness := 1;
  for i := 0 to 4 do
  begin
    y := staffTop + i * gap;
    Canvas.DrawLine(PointF(paintRect.Left, y),
      PointF(paintRect.Right, y), 1);
  end; // for

  DrawTrebleClef(Canvas, 0, FClefW, Height, staffTop, gap);

  segW := FStripW / 4;
  for col := 0 to 5 do
  begin
    stripLeft := ColourLeft(col);
    for seg := 0 to 3 do
    begin
      DrawInkSegmentNotes(Canvas, stripLeft + seg * segW, segW, staffTop,
        staffBottom);
    end; // for

    for seg := 1 to 3 do
    begin
      selected := (col = FSelectedCol) and (FSelectedLevel = seg - 1);
      DrawInkSwatch(Canvas, stripLeft + seg * segW, segW, Height,
        FColours[col], OpacityLevelToAlpha(seg - 1), selected, FInkMode);
    end; // for
  end; // for
end; // RowPaint

//***************************************************************************
//
// OPERATION : Remember the click X so a row choice can be resolved.
//
// I/P       : Sender : TObject - The row.
//
//             Button : TMouseButton - Mouse button.
//
//             Shift : TShiftState - Keyboard modifiers.
//
//             X : Single - Local click X.
//
//             Y : Single - Local click Y.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.RowMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  FLastClickX := X;
end; // RowMouseDown

//***************************************************************************
//
// OPERATION : Report the colour strip and opacity swatch that were clicked.
//
// I/P       : Sender : TObject - The row.
//
// O/P       : None
//
//***************************************************************************
procedure TMarkupInkStaffRow.RowClick(Sender: TObject);
var
  col: Integer;
  level: Integer;

begin
  col := HitColour(FLastClickX);
  level := HitLevel(FLastClickX, col);
  if (col >= 0) and (level >= 0) and Assigned(FOnChoice) then
  begin
    FOnChoice(Self, col, level);
  end; // if
end; // RowClick

end. // Score.InkPreview
