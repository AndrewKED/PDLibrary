unit ScoreFilter.Form;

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
  FMX.ListBox,
  FMX.Edit,
  FMX.Controls.Presentation;

type
  TScoreFilterCriteria = record
    Text: string;
    FilterNames: Boolean;
    FilterComposer: Boolean;
    FilterNotes: Boolean;
    TimeSignature: string;
    Tempo: string;
    GenreId: Integer;
    GenreSelected: Boolean;
  end;

  TScoreFilterCriteriaEvent = procedure(Sender: TObject;
    const ACriteria: TScoreFilterCriteria) of object;

  TfScoreFilter = class(TForm)
    gbDetails: TGroupBox;
    eName: TEdit;
    Name: TLabel;
    Label5: TLabel;
    eTimeSignature: TEdit;
    Label3: TLabel;
    cbGenre: TComboBox;
    Label7: TLabel;
    eTempo: TEdit;
    cbFilterNames: TCheckBox;
    cbFilterComposer: TCheckBox;
    cbFilterNotes: TCheckBox;
    Panel1: TPanel;
    bDone: TButton;
    bCancel: TButton;
    timPreview: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure bDoneClick(Sender: TObject);
    procedure bCancelClick(Sender: TObject);
    procedure CriteriaChanged(Sender: TObject);
    procedure timPreviewTimer(Sender: TObject);
  private
    FOnPreview: TScoreFilterCriteriaEvent;
    FOnAccepted: TScoreFilterCriteriaEvent;
    FOnCancelled: TNotifyEvent;
    FClosing: Boolean;
    procedure PopulateGenres;
    procedure UpdateDoneEnabled;
    procedure QueuePreview;
    function ReadCriteria: TScoreFilterCriteria;
    procedure WriteCriteria(const ACriteria: TScoreFilterCriteria);
  public
    procedure ShowFilter(const ACriteria: TScoreFilterCriteria);
    function CriteriaAreValid(const ACriteria: TScoreFilterCriteria): Boolean;
    property OnPreview: TScoreFilterCriteriaEvent read FOnPreview write FOnPreview;
    property OnAccepted: TScoreFilterCriteriaEvent read FOnAccepted write FOnAccepted;
    property OnCancelled: TNotifyEvent read FOnCancelled write FOnCancelled;
  end;

var
  fScoreFilter: TfScoreFilter;

implementation

uses
  Constants;

{$R *.fmx}

//***************************************************************************
//
// OPERATION : True when the criteria would restrict the score list.
//
// I/P       : ACriteria : TScoreFilterCriteria - Candidate filter values.
//
// O/P       : Boolean - True when Done may accept the filter.
//
//***************************************************************************
function TfScoreFilter.CriteriaAreValid(const ACriteria: TScoreFilterCriteria): Boolean;
var
  hasText: Boolean;

begin
  hasText := Trim(ACriteria.Text) <> '';
  Result :=
    (hasText and (ACriteria.FilterNames or ACriteria.FilterComposer or
      ACriteria.FilterNotes)) or
    (Trim(ACriteria.TimeSignature) <> '') or
    (Trim(ACriteria.Tempo) <> '') or
    ACriteria.GenreSelected;
end; // CriteriaAreValid

function TfScoreFilter.ReadCriteria: TScoreFilterCriteria;
begin
  Result.Text := Trim(eName.Text);
  Result.FilterNames := cbFilterNames.IsChecked;
  Result.FilterComposer := cbFilterComposer.IsChecked;
  Result.FilterNotes := cbFilterNotes.IsChecked;
  Result.TimeSignature := Trim(eTimeSignature.Text);
  Result.Tempo := Trim(eTempo.Text);
  Result.GenreSelected := cbGenre.ItemIndex > 0;
  if Result.GenreSelected then
  begin
    Result.GenreId := NativeInt(cbGenre.Items.Objects[cbGenre.ItemIndex]);
  end // if
  else
  begin
    Result.GenreId := -1;
  end; // else
end; // ReadCriteria

procedure TfScoreFilter.WriteCriteria(const ACriteria: TScoreFilterCriteria);
var
  i: Integer;

begin
  eName.Text := ACriteria.Text;
  cbFilterNames.IsChecked := ACriteria.FilterNames;
  cbFilterComposer.IsChecked := ACriteria.FilterComposer;
  cbFilterNotes.IsChecked := ACriteria.FilterNotes;
  eTimeSignature.Text := ACriteria.TimeSignature;
  eTempo.Text := ACriteria.Tempo;
  cbGenre.ItemIndex := 0;
  if ACriteria.GenreSelected then
  begin
    for i := 1 to cbGenre.Items.Count - 1 do
    begin
      if NativeInt(cbGenre.Items.Objects[i]) = ACriteria.GenreId then
      begin
        cbGenre.ItemIndex := i;
        Break;
      end; // if
    end; // for
  end; // if
  UpdateDoneEnabled;
end; // WriteCriteria

procedure TfScoreFilter.PopulateGenres;
var
  n: Integer;

begin
  cbGenre.Items.Clear;
  cbGenre.Items.AddObject('(any)', TObject(NativeInt(-1)));
  for n := Low(TUNE_TYPES) to High(TUNE_TYPES) do
  begin
    cbGenre.Items.AddObject(TUNE_TYPES[n].name, TObject(TUNE_TYPES[n].id));
  end; // for
  cbGenre.ItemIndex := 0;
end; // PopulateGenres

procedure TfScoreFilter.UpdateDoneEnabled;
begin
  bDone.Enabled := CriteriaAreValid(ReadCriteria);
end; // UpdateDoneEnabled

procedure TfScoreFilter.QueuePreview;
begin
  if FClosing then
  begin
    Exit;
  end; // if
  timPreview.Enabled := False;
  timPreview.Enabled := True;
end; // QueuePreview

procedure TfScoreFilter.FormCreate(Sender: TObject);
begin
  FClosing := False;
  timPreview.Interval := 200;
  timPreview.Enabled := False;
  PopulateGenres;
  eName.ReadOnly := False;
  eTimeSignature.ReadOnly := False;
  eTempo.ReadOnly := False;
  eName.OnChangeTracking := CriteriaChanged;
  eTimeSignature.OnChangeTracking := CriteriaChanged;
  eTempo.OnChangeTracking := CriteriaChanged;
  cbFilterNames.OnChange := CriteriaChanged;
  cbFilterComposer.OnChange := CriteriaChanged;
  cbFilterNotes.OnChange := CriteriaChanged;
  cbGenre.OnChange := CriteriaChanged;
  UpdateDoneEnabled;
end; // FormCreate

procedure TfScoreFilter.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  timPreview.Enabled := False;
  Action := TCloseAction.caHide;
end; // FormClose

procedure TfScoreFilter.ShowFilter(const ACriteria: TScoreFilterCriteria);
begin
  FClosing := False;
  if cbGenre.Items.Count = 0 then
  begin
    PopulateGenres;
  end; // if
  WriteCriteria(ACriteria);
  Show;
  BringToFront;
  eName.SetFocus;
  QueuePreview;
end; // ShowFilter

procedure TfScoreFilter.CriteriaChanged(Sender: TObject);
begin
  UpdateDoneEnabled;
  QueuePreview;
end; // CriteriaChanged

procedure TfScoreFilter.timPreviewTimer(Sender: TObject);
begin
  timPreview.Enabled := False;
  if Assigned(FOnPreview) then
  begin
    FOnPreview(Self, ReadCriteria);
  end; // if
end; // timPreviewTimer

procedure TfScoreFilter.bDoneClick(Sender: TObject);
var
  criteria: TScoreFilterCriteria;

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

procedure TfScoreFilter.bCancelClick(Sender: TObject);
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
