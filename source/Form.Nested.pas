unit Form.Nested;

{*******************************************************************************
  Shared layout and caption helpers for nested PDLibrary dialogs.

  Level 1 dialogs occupy 75% of the parent display. Level 2 dialogs occupy
  50%. Both are restored to a normal window state and centred on that display.
*******************************************************************************}

interface

uses
  FMX.Forms;

const
  NESTED_FORM_FRACTION_LEVEL1 = 0.75;
  NESTED_FORM_FRACTION_LEVEL2 = 0.50;

procedure ApplyNestedFormLayout(AForm : TCommonCustomForm;
                                ALevel : Integer);
function NestedFormCaption(const AAction : string;
                           const AParentName : string) : string;

implementation

uses
  System.Math, System.SysUtils, System.Types, System.UITypes,
  FMX.Types;

//***************************************************************************
//
// OPERATION : Return the display that should host a nested dialog, preferring
//             the owner form's monitor when one is available.
//
// I/P : AForm : TCommonCustomForm - The nested dialog being placed.
//
// O/P : TDisplay - The display used for size and centring.
//
//***************************************************************************
function NestedDisplay(AForm : TCommonCustomForm) : TDisplay;
var
  ownerForm : TCommonCustomForm;

begin
  ownerForm := nil;
  if (AForm <> nil) and (AForm.Owner is TCommonCustomForm) then
  begin
    ownerForm := TCommonCustomForm(AForm.Owner);
  end; // if

  if ownerForm <> nil then
  begin
    Result := Screen.DisplayFromForm(ownerForm);
  end // if
  else if AForm <> nil then
  begin
    Result := Screen.DisplayFromForm(AForm);
  end // else if
  else
  begin
    Result := Screen.DisplayFromPoint(TPointF.Create(0, 0));
  end; // else
end; // NestedDisplay

//***************************************************************************
//
// OPERATION : Size a nested dialog to the requested screen fraction, restore
//             a normal window state, and centre it on the parent display.
//
//             Level 1 uses 75% of display width and height. Level 2 and
//             deeper use 50%.
//
// I/P : AForm : TCommonCustomForm - The nested dialog to place.
//
//       ALevel : Integer - Nesting depth beneath a maximised main form.
//
// O/P : None
//
//***************************************************************************
procedure ApplyNestedFormLayout(AForm : TCommonCustomForm;
                                ALevel : Integer);
var
  disp : TDisplay;
  fraction : Single;
  screenLeft : Single;
  screenTop : Single;
  screenW : Single;
  screenH : Single;

begin
  if AForm = nil then
  begin
    Exit;
  end; // if

  if ALevel <= 1 then
  begin
    fraction := NESTED_FORM_FRACTION_LEVEL1;
  end // if
  else
  begin
    fraction := NESTED_FORM_FRACTION_LEVEL2;
  end; // else

  disp := NestedDisplay(AForm);
  screenLeft := disp.Bounds.Left;
  screenTop := disp.Bounds.Top;
  screenW := disp.Bounds.Width;
  screenH := disp.Bounds.Height;
  if screenW < 100 then
  begin
    screenW := Screen.Size.Width;
    screenLeft := 0;
  end; // if
  if screenH < 100 then
  begin
    screenH := Screen.Size.Height;
    screenTop := 0;
  end; // if
  if screenW < 100 then
  begin
    screenW := 1280;
  end; // if
  if screenH < 100 then
  begin
    screenH := 800;
  end; // if

  AForm.WindowState := TWindowState.wsNormal;
  AForm.Position := TFormPosition.Designed;
  AForm.Width := Max(320, Round(screenW * fraction));
  AForm.Height := Max(240, Round(screenH * fraction));
  AForm.Left := Round(screenLeft + (screenW - AForm.Width) / 2);
  AForm.Top := Round(screenTop + (screenH - AForm.Height) / 2);
end; // ApplyNestedFormLayout

//***************************************************************************
//
// OPERATION : Build a nested-dialog caption that names the action and, when
//             known, the parent set or PDF.
//
// I/P : AAction : string - What the dialog is doing, e.g. 'Select audio file'.
//
//       AParentName : string - Parent set name or PDF title; may be blank.
//
// O/P : string - Caption text for the dialog title bar.
//
//***************************************************************************
function NestedFormCaption(const AAction : string;
                           const AParentName : string) : string;
var
  actionText : string;
  parentText : string;

begin
  actionText := Trim(AAction);
  parentText := Trim(AParentName);
  if actionText = '' then
  begin
    actionText := 'PDLibrary';
  end; // if

  if parentText = '' then
  begin
    Result := actionText;
  end // if
  else
  begin
    Result := actionText + ' - ' + parentText;
  end; // else
end; // NestedFormCaption

end.
