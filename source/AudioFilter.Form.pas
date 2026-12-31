unit AudioFilter.Form;

interface

uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  System.Classes,
  FMX.Types,
  FMX.Controls,
  FMX.Forms,
  FMX.Graphics,
  FMX.Dialogs,
  FMX.StdCtrls,
  FMX.Edit,
  FMX.Controls.Presentation;

type
  TAudioFilterCriteria = record
    Text: string;
    FilterNames: Boolean;
    FilterPerformer: Boolean;
    FilterNotes: Boolean;
    Chanter: Boolean;
    Bagpipes: Boolean;
    Drums: Boolean;
    Harmonies: Boolean;
    OtherInstruments: Boolean;
  end;

  TAudioFilterCriteriaEvent = procedure(Sender: TObject;
    const ACriteria: TAudioFilterCriteria) of object;

  TfAudioFilter = class(TForm)
    gbDetails: TGroupBox;
    eName: TEdit;
    Name: TLabel;
    cbFilterNames: TCheckBox;
    cbFilterPerformer: TCheckBox;
    cbFilterNotes: TCheckBox;
    Panel1: TPanel;
    bDone: TButton;
    bCancel: TButton;
    timPreview: TTimer;
    pInstruments: TPanel;
    cbChanter: TCheckBox;
    cbBagpipes: TCheckBox;
    cbHarmonies: TCheckBox;
    cbOtherInstruments: TCheckBox;
    cbDrums: TCheckBox;
    Label3: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure bDoneClick(Sender: TObject);
    procedure bCancelClick(Sender: TObject);
    procedure CriteriaChanged(Sender: TObject);
    procedure timPreviewTimer(Sender: TObject);
  private
    FOnPreview: TAudioFilterCriteriaEvent;
    FOnAccepted: TAudioFilterCriteriaEvent;
    FOnCancelled: TNotifyEvent;
    FClosing: Boolean;
    procedure UpdateDoneEnabled;
    procedure QueuePreview;
    function ReadCriteria: TAudioFilterCriteria;
    procedure WriteCriteria(const ACriteria: TAudioFilterCriteria);
  public
    procedure ShowFilter(const ACriteria: TAudioFilterCriteria);
    function CriteriaAreValid(const ACriteria: TAudioFilterCriteria): Boolean;
    property OnPreview: TAudioFilterCriteriaEvent read FOnPreview write FOnPreview;
    property OnAccepted: TAudioFilterCriteriaEvent read FOnAccepted write FOnAccepted;
    property OnCancelled: TNotifyEvent read FOnCancelled write FOnCancelled;
  end;

var
  fAudioFilter: TfAudioFilter;

implementation

{$R *.fmx}

//***************************************************************************
//
// OPERATION : True when the criteria would restrict the audio list.
//
//             Text matches only when at least one of name/s, performer,
//             or notes is selected. Each ticked instrument is required.
//             An unticked instrument is ignored.
//
// I/P       : ACriteria : TAudioFilterCriteria - Candidate filter values.
//
// O/P       : Boolean - True when Done may accept the filter.
//
//***************************************************************************
function TfAudioFilter.CriteriaAreValid(const ACriteria: TAudioFilterCriteria): Boolean;
var
  hasText: Boolean;

begin
  hasText := Trim(ACriteria.Text) <> '';
  Result :=
    (hasText and (ACriteria.FilterNames or ACriteria.FilterPerformer or
      ACriteria.FilterNotes)) or
    ACriteria.Chanter or ACriteria.Bagpipes or ACriteria.Drums or
    ACriteria.Harmonies or ACriteria.OtherInstruments;
end; // CriteriaAreValid

//***************************************************************************
//
// OPERATION : Read the current editor values into a criteria record.
//
// I/P       : None
//
// O/P       : TAudioFilterCriteria - The values currently shown.
//
//***************************************************************************
function TfAudioFilter.ReadCriteria: TAudioFilterCriteria;
begin
  Result.Text := Trim(eName.Text);
  Result.FilterNames := cbFilterNames.IsChecked;
  Result.FilterPerformer := cbFilterPerformer.IsChecked;
  Result.FilterNotes := cbFilterNotes.IsChecked;
  Result.Chanter := cbChanter.IsChecked;
  Result.Bagpipes := cbBagpipes.IsChecked;
  Result.Drums := cbDrums.IsChecked;
  Result.Harmonies := cbHarmonies.IsChecked;
  Result.OtherInstruments := cbOtherInstruments.IsChecked;
end; // ReadCriteria

//***************************************************************************
//
// OPERATION : Copy stored criteria onto the editor controls.
//
// I/P       : ACriteria : TAudioFilterCriteria - Values to display.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.WriteCriteria(const ACriteria: TAudioFilterCriteria);
begin
  eName.Text := ACriteria.Text;
  cbFilterNames.IsChecked := ACriteria.FilterNames;
  cbFilterPerformer.IsChecked := ACriteria.FilterPerformer;
  cbFilterNotes.IsChecked := ACriteria.FilterNotes;
  cbChanter.IsChecked := ACriteria.Chanter;
  cbBagpipes.IsChecked := ACriteria.Bagpipes;
  cbDrums.IsChecked := ACriteria.Drums;
  cbHarmonies.IsChecked := ACriteria.Harmonies;
  cbOtherInstruments.IsChecked := ACriteria.OtherInstruments;
  UpdateDoneEnabled;
end; // WriteCriteria

//***************************************************************************
//
// OPERATION : Enable Done only when the current criteria would restrict
//             the audio list.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.UpdateDoneEnabled;
begin
  bDone.Enabled := CriteriaAreValid(ReadCriteria);
end; // UpdateDoneEnabled

//***************************************************************************
//
// OPERATION : Restart the short delay that applies a live preview.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.QueuePreview;
begin
  if FClosing then
  begin
    Exit;
  end; // if
  timPreview.Enabled := False;
  timPreview.Enabled := True;
end; // QueuePreview

//***************************************************************************
//
// OPERATION : Prepare the editor for live filtering.
//
// I/P       : Sender : TObject - The filter form.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.FormCreate(Sender: TObject);
begin
  FClosing := False;
  timPreview.Interval := 200;
  timPreview.Enabled := False;
  eName.ReadOnly := False;
  eName.OnChangeTracking := CriteriaChanged;
  cbFilterNames.OnChange := CriteriaChanged;
  cbFilterPerformer.OnChange := CriteriaChanged;
  cbFilterNotes.OnChange := CriteriaChanged;
  cbChanter.OnChange := CriteriaChanged;
  cbBagpipes.OnChange := CriteriaChanged;
  cbDrums.OnChange := CriteriaChanged;
  cbHarmonies.OnChange := CriteriaChanged;
  cbOtherInstruments.OnChange := CriteriaChanged;
  UpdateDoneEnabled;
end; // FormCreate

//***************************************************************************
//
// OPERATION : Hide the editor instead of destroying it, so Manage Audio
//             can show it again.
//
// I/P       : Sender : TObject - The filter form.
//
//             Action : TCloseAction - Close action, set to hide.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  timPreview.Enabled := False;
  Action := TCloseAction.caHide;
end; // FormClose

//***************************************************************************
//
// OPERATION : Show the editor with the given criteria and start a preview.
//
// I/P       : ACriteria : TAudioFilterCriteria - Values to edit.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.ShowFilter(const ACriteria: TAudioFilterCriteria);
begin
  FClosing := False;
  WriteCriteria(ACriteria);
  Show;
  BringToFront;
  eName.SetFocus;
  QueuePreview;
end; // ShowFilter

//***************************************************************************
//
// OPERATION : Update Done and queue a live preview after any control change.
//
// I/P       : Sender : TObject - The control that changed.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.CriteriaChanged(Sender: TObject);
begin
  UpdateDoneEnabled;
  QueuePreview;
end; // CriteriaChanged

//***************************************************************************
//
// OPERATION : Apply the current editor values to the audio list.
//
// I/P       : Sender : TObject - The preview timer.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.timPreviewTimer(Sender: TObject);
begin
  timPreview.Enabled := False;
  if Assigned(FOnPreview) then
  begin
    FOnPreview(Self, ReadCriteria);
  end; // if
end; // timPreviewTimer

//***************************************************************************
//
// OPERATION : Accept the current criteria and close the editor.
//
// I/P       : Sender : TObject - The Done button.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.bDoneClick(Sender: TObject);
var
  criteria: TAudioFilterCriteria;

begin
  criteria := ReadCriteria;
  if not CriteriaAreValid(criteria) then
  begin
    Exit;
  end; // if

  FClosing := True;
  timPreview.Enabled := False;
  if Assigned(FOnAccepted) then
  begin
    FOnAccepted(Self, criteria);
  end; // if
  Hide;
end; // bDoneClick

//***************************************************************************
//
// OPERATION : Discard in-progress edits and close the editor.
//
// I/P       : Sender : TObject - The Cancel button.
//
// O/P       : None
//
//***************************************************************************
procedure TfAudioFilter.bCancelClick(Sender: TObject);
begin
  FClosing := True;
  timPreview.Enabled := False;
  if Assigned(FOnCancelled) then
  begin
    FOnCancelled(Self);
  end; // if
  Hide;
end; // bCancelClick

end.
