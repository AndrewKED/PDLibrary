unit Import.Prompt;

//  A small choice dialog for the import: a read-only text block and one
//  button per choice. Built in code so any number of choices can be shown.

interface

function PromptChoice(const ATitle, AText: string;
  const AButtons: TArray<string>): Integer;
procedure ShowImportReport(const ATitle, AText: string);

implementation

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.StdCtrls, FMX.Layouts, FMX.Memo,
  FMX.Memo.Types, FMX.ScrollBox, FMX.Controls.Presentation;

const
  CChoiceBase = 100;
  CButtonHeight = 32;

//***************************************************************************
//
// OPERATION : Show a modal dialog with a text block and one button for each
//             choice, stacked below the text.
//
// I/P       : ATitle : string - Dialog caption.
//
//             AText : string - Text shown in a read-only memo.
//
//             AButtons : TArray<string> - Button captions, top to bottom.
//
// O/P       : Integer - Index of the button pressed, or -1 when the dialog
//             was closed without choosing.
//
//***************************************************************************
function PromptChoice(const ATitle, AText: string;
  const AButtons: TArray<string>): Integer;
var
  frm: TForm;
  memo: TMemo;
  panel: TLayout;
  btn: TButton;
  modal: TModalResult;
  i: Integer;

begin
  Result := -1;
  frm := TForm.CreateNew(Application);
  try
    frm.Caption := ATitle;
    frm.Position := TFormPosition.OwnerFormCenter;
    frm.BorderIcons := [TBorderIcon.biSystemMenu];
    frm.ClientWidth := 600;
    frm.ClientHeight := 260 + Length(AButtons) * (CButtonHeight + 6) + 20;

    panel := TLayout.Create(frm);
    panel.Parent := frm;
    panel.Align := TAlignLayout.Bottom;
    panel.Height := Length(AButtons) * (CButtonHeight + 6) + 10;
    panel.Margins.Left := 10;
    panel.Margins.Right := 10;
    panel.Margins.Bottom := 10;

    memo := TMemo.Create(frm);
    memo.Parent := frm;
    memo.Align := TAlignLayout.Client;
    memo.Margins.Left := 10;
    memo.Margins.Top := 10;
    memo.Margins.Right := 10;
    memo.Margins.Bottom := 10;
    memo.ReadOnly := True;
    memo.WordWrap := True;
    memo.Lines.Text := AText;

    for i := 0 to High(AButtons) do
    begin
      btn := TButton.Create(frm);
      btn.Parent := panel;
      btn.Align := TAlignLayout.Top;
      btn.Height := CButtonHeight;
      btn.Margins.Top := 3;
      btn.Margins.Bottom := 3;
      btn.Text := AButtons[i];
      btn.ModalResult := CChoiceBase + i;
    end; // for

    modal := frm.ShowModal;
    if modal >= CChoiceBase then
    begin
      Result := modal - CChoiceBase;
    end; // if
  finally
    frm.Free;
  end; // try
end; // PromptChoice

//***************************************************************************
//
// OPERATION : Show a read-only report with a single Close button.
//
// I/P       : ATitle : string - Dialog caption.
//
//             AText : string - Report text.
//
// O/P       : None
//
//***************************************************************************
procedure ShowImportReport(const ATitle, AText: string);
begin
  PromptChoice(ATitle, AText, ['Close']);
end; // ShowImportReport

end. // Import.Prompt
