{*******************************************************************************
  Unit: Main.Form

  FMX port of the VCL score viewer shell.
  Shows one PDF page, a menu button, and a status line.
*******************************************************************************}
unit Main.Form;

interface

uses
  System.SysUtils,
  Winapi.Windows,
  System.Types,
  System.UITypes,
  System.Classes,
  FMX.Types,
  FMX.Controls, CPDrv, FMX.StdCtrls, FMX.Layouts, FMX.Media,
  FMX.Controls.Presentation,
  FMX.Forms, FMX.ListBox, FMX.EditBox, FMX.SpinBox,
  FMX.Dialogs,
  FMX.DialogService.Sync,
  DX.Pdf.Viewer.FMX,
  DX.Pdf.Document,
  Score.PageTurn.Touch,
  Score.Markup.Overlay,
  Score.Annotations,
  Score.InkPreview,
  Footswitch.Serial, Audio.Transport, Metronome.Transport, FMX.Edit;

type
  TSetSessionItem = record
    ScoreId: Int64;
    PdfPath: string;
    Title: string;
  end;

  // The tool bar currently shown under the right menu (at most one at a time).
  TToolbarKind = (tkNone, tkAnnotations, tkMetronome, tkPlayAudio);

  // The screen the document on show was opened from; Escape returns there.
  TReturnScreen = (rsNone, rsManageScores, rsManageSets);

  TfMain = class(TForm)
    StatusBar: TStatusBar;
    StatusSet: TLabel;
    StatusFile: TLabel;
    StatusPage: TLabel;
    StatusFootswitch: TLabel;
    bOpenLeftMenu: TButton;
    OpenDialog: TOpenDialog;
    cpDrv: TCommPortDriver;
    MediaPlayer1: TMediaPlayer;
    tbAnnotations: TToolBar;
    bCloseAnnotations: TButton;
    lAnnotationTools: TLayout;
    bEraseAll: TButton;
    sbPen: TSpeedButton; sbErase: TSpeedButton;
    bOpenRightMenu: TButton;
    bUndo: TButton;
    bRedo: TButton;
    sbText: TSpeedButton;
    sbMove: TSpeedButton;
    sbShape: TSpeedButton;
    sbColour: TButton;
    pLeftMenu: TPanel;
    bScores: TButton;
    bSets: TButton;
    bSettings: TButton;
    bAbout: TButton;
    bExit: TButton;
    bAudio: TButton;
    Label1: TLabel;
    Label2: TLabel;
    Label3: TLabel;
    Label4: TLabel;
    Label5: TLabel;
    Label6: TLabel;
    pRightMenu: TPanel;
    bAnnotate: TButton;
    bPlayAudio: TButton;
    bBWW: TButton;
    bMetronome: TButton;
    Label7: TLabel;
    Label8: TLabel;
    Label9: TLabel;
    Label10: TLabel;
    tbMetronome: TToolBar;
    bCloseMetronome: TButton;
    tbPlayAudio: TToolBar;
    bClosePlayAudio: TButton;
    lAudioTitle: TLabel;
    lAudioTools: TLayout;
    bAudioPlayPause: TButton;
    bAudioStop: TButton;
    bAudioFromStart: TButton;
    sbAudioRepeat: TSpeedButton;
    tbAudioPosition: TTrackBar;
    lAudioTime: TLabel;
    lAnnotationsTitle: TLabel;
    lMetronomeTitle: TLabel;
    lMetronomeTools: TLayout;
    bMetroPlay: TButton;
    bMetroStop: TButton;
    bMetroMinus: TButton;
    tbMetroTempo: TTrackBar;
    bMetroPlus: TButton;
    lMetroTempo: TLabel;
    lMetroStress: TLabel;
    sbMetroStress: TSpinBox;
    bImport: TButton;
    Label11: TLabel;
    bAudioInfo: TButton;
    cbAudio: TComboBox;
    timEvents: TTimer;
    StatusPiece: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure bOpenLeftMenuClick(Sender: TObject);
    procedure cpDrvReceiveData(Sender: TObject; DataPtr: Pointer;
      DataSize: DWORD);
    procedure sbPenClick(Sender: TObject);
    procedure sbEraseClick(Sender: TObject);
    procedure sbTextClick(Sender: TObject);
    procedure bEraseAllClick(Sender: TObject);
    procedure bCloseAnnotationsClick(Sender: TObject);
    procedure bOpenRightMenuClick(Sender: TObject);
    procedure bUndoClick(Sender: TObject);
    procedure bRedoClick(Sender: TObject);
    procedure sbMoveClick(Sender: TObject);
    procedure sbShapeClick(Sender: TObject);
    procedure sbColourClick(Sender: TObject);
    procedure bScoresClick(Sender: TObject);
    procedure bSetsClick(Sender: TObject);
    procedure bAudioClick(Sender: TObject);
    procedure bSettingsClick(Sender: TObject);
    procedure bAboutClick(Sender: TObject);
    procedure bExitClick(Sender: TObject);
    procedure bAnnotateClick(Sender: TObject);
    procedure bPlayAudioClick(Sender: TObject);
    procedure bMetronomeClick(Sender: TObject);
    procedure bCloseMetronomeClick(Sender: TObject);
    procedure bClosePlayAudioClick(Sender: TObject);
    procedure bBWWClick(Sender: TObject);
    procedure bImportClick(Sender: TObject);
    procedure cbAudioChange(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: WideChar; Shift: TShiftState);
  private
    annotating : Boolean;
    FActiveToolbar: TToolbarKind;
    FAudio: TAudioTransport;
    FMetronome: TMetronomeTransport;
    FPdfViewer: TPdfViewer;
    FCurrentPdfPath: string;
    FPageTurn: TScorePageTurnTouch;
    FFoot: TFootswitchSerial;
    FAnnotations: TScoreAnnotations;
    FMarkupOverlay: TScoreMarkupOverlay;
    FScoreId: Int64;
    FAnnotationColour: TAlphaColor;
    FOpacityLevel: Integer;
    FInkPreview: TMarkupInkPreview;
    FSetId: Int64;
    FSetName: string;
    FSetItems: TArray<TSetSessionItem>;
    FSetItemIndex: Integer;
    FStartupReady: Boolean;
    FLoadingPdf: Boolean;
    FKeepAudioToolbar: Boolean;
    FKeepAnnotatingToolbar: Boolean;
    // audio.id for each cbAudio item; item 0 is "-- Default --" (id -1)
    FAudioIds: TArray<Int64>;
    FDefaultAudioIndex: Integer;
    FLoadedAudioIndex: Integer;
    FFillingAudio: Boolean;
    FSizingAudioCombo: Boolean;
    FReturnTo: TReturnScreen;
    // scores.id whose metronome settings the open metronome is using (-1
    // when the metronome is closed or the PDF is not in the catalogue).
    FMetronomeScoreId: Int64;
    procedure SizeAudioCombo(Sender: TObject);
    procedure OpenToolbarFromKey(const AKind: TToolbarKind);
    procedure OpenManageFromKey(const AWhich: Integer);
    procedure ApplyScoreMetronome;
    procedure SaveScoreMetronome;
    procedure SetAnnotating;
    procedure ShowToolbar(const AKind: TToolbarKind);
    procedure UpdateToolbarVisibility;
    procedure HideLeftMenu;
    procedure HideRightMenu;
    function CurrentScoreId: Int64;
    function LinkedAudioCount: Integer;
    function FillAudioChoices(const ASilent: Boolean): Boolean;
    function AudioFullPath(const AStoredPath: string): string;
    function LoadSelectedAudio(const ASilent: Boolean): Boolean;
    procedure RememberAudioChoice(const AAudioId: Int64);
    procedure AudioInformation(Sender: TObject);
    procedure SwitchAudioToCurrentPdf(const AAutoPlay: Boolean);
    procedure UpdatePlayAudioButton;
    procedure CreatePdfViewer;
    procedure CreateMarkupOverlay;
    procedure MarkupTextPlace(Sender: TObject;
      const APagePt: TAnnotationPoint; APageHeightPx: Single);
    procedure LoadAnnotationsForCurrentPdf;
    procedure SyncMarkupOverlayPage;
    procedure SaveAnnotationsIfNeeded;
    procedure UpdateUndoRedoButtons;
    procedure AnnotationsChanged(Sender: TObject);
    procedure ApplyAnnotationColour(AColor: TAlphaColor);
    function CurrentOpacityAlpha: Byte;
    procedure SetupColourButton;
    procedure UpdateColourButton;
    procedure LoadAnnotationSettings;
    procedure SaveAnnotationSettings;
    procedure ApplyAnnotationToolButtons;
    procedure FitStatusLabel(ALabel: TLabel);
    procedure UpdateStatusBar;
    procedure OnPdfViewerPageChanged(Sender: TObject);
    procedure OpenSettings;
    procedure AboutInfo;
    procedure ShowStartupAbout;
    procedure ManageScores(const ASelectScoreId: Int64 = -1);
    procedure ManageAudio;
    procedure ManageSets(const ASelectSetId: Int64 = 0);
    procedure ReturnToOrigin;
    procedure FootPedal(Sender: TObject; Pedal: TFootswitchPedal);
    procedure FootStatusChanged(Sender: TObject);
    function FootswitchStatusText: string;
    procedure ClearSetSession;
    function InSetSession: Boolean;
    procedure OpenStandalonePdf(const AFilePath: string;
      const AReturnTo: TReturnScreen = rsNone);
    procedure OpenSetSession(const ASetId: Int64;
      const AStartIndex: Integer = 0;
      const AReturnTo: TReturnScreen = rsNone);
    procedure SaveLastSession;
    procedure RestoreLastSession;
    procedure LoadSetItemAt(AIndex: Integer; AGoToLastPage: Boolean);
    procedure TurnPerformancePage(ADelta: Integer);
    procedure GoToSetBoundary(AToEnd: Boolean);
    procedure PageTurnForward(Sender: TObject);
    procedure PageTurnBack(Sender: TObject);
    procedure PdfViewerKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: WideChar; Shift: TShiftState);
  protected
    procedure LoadPdfFile(const AFilePath: string);
    function ProcessCommandLineParams: Boolean;
  public
    procedure DragOver(const Data: TDragObject; const Point: TPointF;
      var Operation: TDragOperation); override;
    procedure DragDrop(const Data: TDragObject; const Point: TPointF); override;
  end;

var
  fMain: TfMain;

implementation

uses
  System.IOUtils, System.Variants,
  FMX.TextLayout,
  Data.DB,
  FireDAC.Stan.Param, FireDAC.Comp.Client,
  Configuration, Data, Catalogue.Files, Pdl.Select, Import.Prompt,
  Settings.Form,
  ManageScores.Form, ManageAudio.Form, ManageSets.Form, Import.Form,
  About.Form, TextAnnotation.Form, Colour.Form,
  Font_Ops, Form_Ops;

{$R *.fmx}

type
  // Exposes TControl.Realign, which is protected.
  TControlAccess = class(TControl);

//***************************************************************************
//
// OPERATION : Prepare the viewer, status line, and any PDF passed on the
//             command line.
//
// I/P       : Sender : TObject - The form being created.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.FormCreate(Sender: TObject);
begin
  Caption := 'Pipes & Drums Library';

  LoadResourceFont('FA_6_PRO_SOLID');

  pLeftMenu.Visible := FALSE;
  pRightMenu.Visible := FALSE;

  LoadFormSizePosition(self, progConfig, 'Main\Form');

  FCurrentPdfPath := '';
  FScoreId := -1;
  FReturnTo := rsNone;
  FMetronomeScoreId := -1;
  ClearSetSession;
  FAnnotations := TScoreAnnotations.Create;
  FAnnotations.OnChanged := AnnotationsChanged;

  CreatePdfViewer;
  CreateMarkupOverlay;
  UpdateStatusBar;
  FStartupReady := False;
  FLoadingPdf := False;

  FFoot := TFootswitchSerial.Create(cpDrv, timEvents);
  FFoot.OnPedal := FootPedal;
  FFoot.OnStatusChanged := FootStatusChanged;
  FFoot.Start;

  FAudio := TAudioTransport.Create(Self, MediaPlayer1, tbAudioPosition,
    lAudioTime, bAudioInfo, bAudioPlayPause, bAudioStop, bAudioFromStart,
    sbAudioRepeat);
  FAudio.OnInformation := AudioInformation;
  FDefaultAudioIndex := -1;
  FLoadedAudioIndex := -1;
  FFillingAudio := False;
  FSizingAudioCombo := False;
  tbPlayAudio.OnResized := SizeAudioCombo;

  FMetronome := TMetronomeTransport.Create(Self, bMetroPlay, bMetroStop,
    bMetroMinus, bMetroPlus, tbMetroTempo, lMetroTempo, sbMetroStress);
  FMetronome.Tempo := progConfig.ReadInteger('Metronome', 'Tempo',
    METRONOME_DEFAULT_TEMPO);
  FMetronome.StressEvery := progConfig.ReadInteger('Metronome', 'StressEvery',
    METRONOME_DEFAULT_STRESS);

  sbPen.GroupName := 'MarkupTools';
  sbErase.GroupName := 'MarkupTools';
  sbText.GroupName := 'MarkupTools';
  sbMove.GroupName := 'MarkupTools';
  sbShape.GroupName := 'MarkupTools';
  SetupColourButton;
  LoadAnnotationSettings;

  bOpenRightMenu.Visible := FALSE;
  annotating := FALSE;
  SetAnnotating;
end; // FormCreate

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.SetAnnotating;
begin
  // Keep the active tool bar in step with the annotating flag, which is
  // also set directly by the PDF loading code.
  if annotating then
  begin
    FActiveToolbar := tkAnnotations;
  end // if
  else if FActiveToolbar = tkAnnotations then
  begin
    FActiveToolbar := tkNone;
  end; // else if
  UpdateToolbarVisibility;

  if FMarkupOverlay <> nil then
  begin
    FMarkupOverlay.CaptureEnabled := annotating;
    if annotating then
    begin
      ApplyAnnotationToolButtons;
      ApplyAnnotationColour(FAnnotationColour);
    end // if
    else
    begin
      FMarkupOverlay.Tool := pmtNone;
      SaveAnnotationSettings;
    end; // else
  end; // if

  if FPageTurn <> nil then
  begin
    FPageTurn.Enabled := not annotating;
  end; // if
  UpdateUndoRedoButtons;
end; // SetAnnotating

//***************************************************************************
//
// OPERATION : Stretch the audio combo box so that it ends CAudioComboGap
//             pixels to the left of the audio transport controls
//             (lAudioTools, which starts with the information button).
//
//             lAudioTools is centred in whatever room the combo box leaves,
//             so its position depends on the combo box's width. The width is
//             therefore found by measuring: realign, compare the gap, adjust
//             and repeat until the gap is right.
//
// I/P       : Sender : TObject - Unused; allows use as the tool bar's
//             OnResized handler.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SizeAudioCombo(Sender: TObject);
const
  CAudioComboGap = 20;
  CAudioComboMinWidth = 80;
  CAudioComboMaxPasses = 12;

var
  pass: Integer;
  gap: Single;
  newWidth: Single;

begin
  if FSizingAudioCombo or (not tbPlayAudio.Visible) then
  begin
    Exit;
  end; // if

  FSizingAudioCombo := True;
  try
    for pass := 1 to CAudioComboMaxPasses do
    begin
      TControlAccess(tbPlayAudio).Realign;
      gap := lAudioTools.Position.X -
        (cbAudio.Position.X + cbAudio.Width + cbAudio.Margins.Right);
      if Abs(gap - CAudioComboGap) < 0.5 then
      begin
        Break;
      end; // if

      newWidth := cbAudio.Width + gap - CAudioComboGap;
      if newWidth < CAudioComboMinWidth then
      begin
        newWidth := CAudioComboMinWidth;
      end; // if
      if Abs(newWidth - cbAudio.Width) < 0.5 then
      begin
        Break;
      end; // if

      cbAudio.Width := newWidth;
    end; // for
  finally
    FSizingAudioCombo := False;
  end; // try
end; // SizeAudioCombo

//***************************************************************************
//
// OPERATION : Show or hide each tool bar so that only the active one is
//             visible, and show the two menu buttons only when no tool bar
//             is active.
//
//             Any open menu panel is hidden while a tool bar is showing.
//
//             While a tool bar is showing, the strip of the viewer just
//             below it is a dead zone for page turning.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateToolbarVisibility;
const
  // Height of the strip below a showing tool bar where a press never turns
  // the page: a little more than the 36 px tool bar, so a finger that lands
  // just under it (aiming at a button) is not taken as a page turn.
  CToolbarDeadZone = 48;

begin
  if FPageTurn <> nil then
  begin
    if FActiveToolbar = tkNone then
    begin
      FPageTurn.DeadZoneTop := 0;
    end // if
    else
    begin
      FPageTurn.DeadZoneTop := CToolbarDeadZone;
    end; // else
  end; // if

  tbAnnotations.Visible := FActiveToolbar = tkAnnotations;
  tbMetronome.Visible := FActiveToolbar = tkMetronome;
  tbPlayAudio.Visible := FActiveToolbar = tkPlayAudio;
  if FActiveToolbar = tkPlayAudio then
  begin
    SizeAudioCombo(nil);
  end; // if

  bOpenLeftMenu.Visible := FActiveToolbar = tkNone;
  // The right menu only offers things that act on a score (annotations,
  // audio, metronome, BWW), so it is offered only while one is on screen.
  bOpenRightMenu.Visible := (FActiveToolbar = tkNone) and
    (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded;
  if FActiveToolbar <> tkNone then
  begin
    pLeftMenu.Visible := False;
    pRightMenu.Visible := False;
  end; // if
end; // UpdateToolbarVisibility

//***************************************************************************
//
// OPERATION : Make the given tool bar the only one visible, or hide all tool
//             bars when AKind is tkNone.
//
//             Leaving the annotations tool bar saves the annotations and
//             ends annotating mode. Opening the metronome applies the
//             score's remembered metronome settings; closing it stores the
//             settings against the score and stops it.
//
// I/P       : AKind : TToolbarKind - The tool bar to show.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ShowToolbar(const AKind: TToolbarKind);
begin
  if (FActiveToolbar = tkAnnotations) and (AKind <> tkAnnotations) then
  begin
    SaveAnnotationsIfNeeded;
  end; // if

  if (FActiveToolbar = tkPlayAudio) and (AKind <> tkPlayAudio) and
     (FAudio <> nil) then
  begin
    FAudio.Unload;
    FLoadedAudioIndex := -1;
  end; // if

  if (FActiveToolbar = tkMetronome) and (AKind <> tkMetronome) and
     (FMetronome <> nil) then
  begin
    SaveScoreMetronome;
    FMetronomeScoreId := -1;
    FMetronome.Stop;
  end; // if

  if (FActiveToolbar <> tkMetronome) and (AKind = tkMetronome) then
  begin
    ApplyScoreMetronome;
  end; // if

  annotating := AKind = tkAnnotations;
  FActiveToolbar := AKind;
  SetAnnotating;

  if (AKind = tkNone) and (FPdfViewer <> nil) and
     FPdfViewer.IsDocumentLoaded and
     (not (csDestroying in ComponentState)) then
  begin
    FPdfViewer.SetFocus;
  end; // if
end; // ShowToolbar

//***************************************************************************
//
// OPERATION : Enable or disable undo/redo according to history and mode.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateUndoRedoButtons;
begin
  bUndo.Enabled := annotating and (FAnnotations <> nil) and FAnnotations.CanUndo;
  bRedo.Enabled := annotating and (FAnnotations <> nil) and FAnnotations.CanRedo;
end; // UpdateUndoRedoButtons

//***************************************************************************
//
// OPERATION : Refresh undo/redo buttons when the annotation model changes.
//
// I/P       : Sender : TObject - The annotations model.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.AnnotationsChanged(Sender: TObject);
begin
  UpdateUndoRedoButtons;
end; // AnnotationsChanged

//***************************************************************************
//
// OPERATION : Release the page-turn hook and the viewer.
//
// I/P       : Sender : TObject - The form being destroyed.
//
// O/P       : None
//
//***************************************************************************

//***************************************************************************
//
// OPERATION : Finish startup once the form has a real client size, show the
//             About splash, then open any PDF passed on the command line.
//
// I/P       : Sender : TObject - The form.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.FormShow(Sender: TObject);
begin
  if FStartupReady then
  begin
    Exit;
  end; // if

  FStartupReady := True;
  // Defer so the first layout/resize finishes before the splash and Pdfium.
  TThread.ForceQueue(nil,
    procedure
    begin
      if csDestroying in ComponentState then
      begin
        Exit;
      end; // if
      ShowStartupAbout;
      // A PDF named on the command line wins over the previous session.
      if not ProcessCommandLineParams then
      begin
        RestoreLastSession;
      end; // if
    end);
end; // FormShow
procedure TfMain.FormDestroy(Sender: TObject);
begin
  SaveFormSizePosition(self, progConfig, 'Main\Form');
  SaveAnnotationSettings;
  SaveLastSession;

  SaveAnnotationsIfNeeded;
  SaveScoreMetronome;

  if FMetronome <> nil then
  begin
    progConfig.WriteInteger('Metronome', 'Tempo', FMetronome.Tempo);
    progConfig.WriteInteger('Metronome', 'StressEvery',
      FMetronome.StressEvery);
  end; // if
  FreeAndNil(FMetronome);
  FreeAndNil(FAudio);
  FreeAndNil(FMarkupOverlay);
  FreeAndNil(FPageTurn);
  FreeAndNil(FFoot);
  FreeAndNil(FPdfViewer);
  FreeAndNil(FAnnotations);
end; // FormDestroy

//***************************************************************************
//
// OPERATION : Show Manage Scores and open the score the user picks there.
//
//             A score opened from here remembers Manage Scores as the
//             screen to return to with Escape.
//
// I/P       : ASelectScoreId : Int64 = -1 - scores.id to select when the
//             form opens; -1 keeps the form's own first-row selection.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ManageScores(const ASelectScoreId: Int64 = -1);
var
  fManageScores : TfManageScores;

begin
  fManageScores := TfManageScores.Create(Self);
  try
    if ASelectScoreId >= 0 then
    begin
      fManageScores.SelectScore(ASelectScoreId);
    end; // if
    if ((fManageScores.ShowModal = mrOk) and
        (fManageScores.SelectedFilePath <> '')) then
    begin
      OpenStandalonePdf(fManageScores.SelectedFilePath, rsManageScores);
    end; // if
  finally
    FreeAndNil(fManageScores);
  end; // try
end; // ManageScores

//***************************************************************************
//
// OPERATION :
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ManageAudio;
var
  fManageAudio : TfManageAudio;

begin
  fManageAudio := TfManageAudio.Create(Self);
  try
    if ((fManageAudio.ShowModal = mrOk) and
        (fManageAudio.SelectedFilePath <> '')) then
    begin
      OpenStandalonePdf(fManageAudio.SelectedFilePath);
    end; // if
  finally
    FreeAndNil(fManageAudio);
  end; // try
end; // ManageAudio

//***************************************************************************
//
// OPERATION : Show Manage Sets and play the set the user picks there.
//
//             A set opened from here remembers Manage Sets as the screen to
//             return to with Escape.
//
// I/P       : ASelectSetId : Int64 = 0 - sets.id to select when the form
//             opens; 0 keeps the form's own first-row selection.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ManageSets(const ASelectSetId: Int64 = 0);
var
  fManageSets : TfManageSets;

begin
  fManageSets := TfManageSets.Create(Self);
  try
    if ASelectSetId <> 0 then
    begin
      fManageSets.SelectSet(ASelectSetId);
    end; // if
    if (fManageSets.ShowModal = mrOk) and (fManageSets.SelectedSetId <> 0) then
    begin
      OpenSetSession(fManageSets.SelectedSetId, 0, rsManageSets);
      if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded then
      begin
        BringToFront;
        Activate;
        FPdfViewer.SetFocus;
      end; // if
    end; // if
  finally
    FreeAndNil(fManageSets);
  end; // try
end; // ManageSets

//***************************************************************************
//
// OPERATION : Go back to the screen the document on show was opened from,
//             with the current score or set selected there.
//
//             Does nothing when no document is shown, or it was not opened
//             from Manage Scores or Manage Sets (e.g. dropped onto the
//             window or named on the command line).
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ReturnToOrigin;
begin
  if (FPdfViewer = nil) or (not FPdfViewer.IsDocumentLoaded) then
  begin
    Exit;
  end; // if

  case FReturnTo of
    rsManageScores:
    begin
      ManageScores(CurrentScoreId);
    end; // rsManageScores
    rsManageSets:
    begin
      ManageSets(FSetId);
    end; // rsManageSets
  end; // case
end; // ReturnToOrigin

//***************************************************************************
//
// OPERATION : Handle Escape on the main screen, one layer at a time.
//
//             An open side menu is closed first, then an open tool bar
//             (through its own close button, so annotations are saved and
//             audio stopped as usual). With neither open, the user is taken
//             back to Manage Scores or Manage Sets, whichever the document
//             on show was opened from.
//
//             The key is always consumed: FMX would otherwise pass Escape
//             to the first Cancel button, even a hidden one on a closed
//             tool bar.
//
//             F5, F6 and F7 open the annotations, audio and metronome tool
//             bars while a score is on screen (see OpenToolbarFromKey).
//             F1, F2 and F3 close any open tool bar and open Manage Scores,
//             Manage Sets or Manage Audio (see OpenManageFromKey).
//
// I/P       : Sender : TObject - The form.
//
//             Key / KeyChar / Shift - Keystroke details.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.FormKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  if ((Shift * [ssShift, ssAlt, ssCtrl, ssCommand]) = []) and
     (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded then
  begin
    case Key of
      vkF1:
      begin
        OpenManageFromKey(1);
        Key := 0;
        KeyChar := #0;
        Exit;
      end; // vkF1
      vkF2:
      begin
        OpenManageFromKey(2);
        Key := 0;
        KeyChar := #0;
        Exit;
      end; // vkF2
      vkF3:
      begin
        OpenManageFromKey(3);
        Key := 0;
        KeyChar := #0;
        Exit;
      end; // vkF3
      vkF5:
      begin
        OpenToolbarFromKey(tkAnnotations);
        Key := 0;
        KeyChar := #0;
        Exit;
      end; // vkF5
      vkF6:
      begin
        OpenToolbarFromKey(tkPlayAudio);
        Key := 0;
        KeyChar := #0;
        Exit;
      end; // vkF6
      vkF7:
      begin
        OpenToolbarFromKey(tkMetronome);
        Key := 0;
        KeyChar := #0;
        Exit;
      end; // vkF7
    end; // case
  end; // if

  if (Key <> vkEscape) or
     ((Shift * [ssShift, ssAlt, ssCtrl, ssCommand]) <> []) then
  begin
    Exit;
  end; // if

  Key := 0;
  KeyChar := #0;

  if pLeftMenu.Visible or pRightMenu.Visible then
  begin
    HideLeftMenu;
    HideRightMenu;
    Exit;
  end; // if

  case FActiveToolbar of
    tkAnnotations:
    begin
      bCloseAnnotationsClick(bCloseAnnotations);
    end; // tkAnnotations
    tkMetronome:
    begin
      bCloseMetronomeClick(bCloseMetronome);
    end; // tkMetronome
    tkPlayAudio:
    begin
      bClosePlayAudioClick(bClosePlayAudio);
    end; // tkPlayAudio
    tkNone:
    begin
      ReturnToOrigin;
    end; // tkNone
  end; // case
end; // FormKeyDown

//***************************************************************************
//
// OPERATION : Open a tool bar from its function key.
//
//             Does nothing when that tool bar is already open. Otherwise
//             the same button handler as the right-hand menu is used, so an
//             open tool bar is closed first in the usual way: annotations
//             are saved and any move or shape still being dragged is
//             cancelled, audio is unloaded, and the metronome is stopped.
//             If the new tool bar cannot open (for example the score has no
//             linked audio), the tool bar that was open is left as it was.
//
// I/P       : AKind : TToolbarKind - The tool bar the key asks for.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OpenToolbarFromKey(const AKind: TToolbarKind);
begin
  if FActiveToolbar = AKind then
  begin
    Exit;
  end; // if

  case AKind of
    tkAnnotations:
    begin
      bAnnotateClick(bAnnotate);
    end; // tkAnnotations
    tkPlayAudio:
    begin
      bPlayAudioClick(bPlayAudio);
    end; // tkPlayAudio
    tkMetronome:
    begin
      bMetronomeClick(bMetronome);
    end; // tkMetronome
  end; // case
end; // OpenToolbarFromKey

//***************************************************************************
//
// OPERATION : Open a Manage screen from its function key.
//
//             Any open tool bar is closed first through its own close
//             button, so annotations are saved, audio is stopped and the
//             metronome is stopped, just as when the tool bar is closed
//             by hand. The Manage screen is then opened the same way as
//             its button on the left-hand menu. Cancelling there leaves
//             the score on screen, with the tool bar still closed.
//
// I/P       : AWhich : Integer - 1 = Manage Scores, 2 = Manage Sets,
//             3 = Manage Audio.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OpenManageFromKey(const AWhich: Integer);
begin
  case FActiveToolbar of
    tkAnnotations:
    begin
      bCloseAnnotationsClick(bCloseAnnotations);
    end; // tkAnnotations
    tkMetronome:
    begin
      bCloseMetronomeClick(bCloseMetronome);
    end; // tkMetronome
    tkPlayAudio:
    begin
      bClosePlayAudioClick(bClosePlayAudio);
    end; // tkPlayAudio
  end; // case

  HideLeftMenu;
  HideRightMenu;

  case AWhich of
    1:
    begin
      bScoresClick(bScores);
    end; // 1
    2:
    begin
      bSetsClick(bSets);
    end; // 2
    3:
    begin
      bAudioClick(bAudio);
    end; // 3
  end; // case
end; // OpenManageFromKey

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.OpenSettings;
begin
  if (not Assigned(fSettings)) then
  begin
    fSettings := TfSettings.Create(Self);
  end; // if
  try
    fSettings.ShowModal;
  finally
    FreeAndNil(fSettings);
  end; // try
end;

//***************************************************************************
//
// OPERATION : Show the About form as a startup splash for about 3 seconds.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ShowStartupAbout;
begin
  if not Assigned(fAbout) then
  begin
    fAbout := TfAbout.Create(Self);
  end; // if
  try
    fAbout.ShowAsSplash(3000);
  finally
    FreeAndNil(fAbout);
  end; // try

  if (progConfig.ReadString('Files', 'PDF Dir', '') = '') then
  begin
    OpenSettings;
  end;
end; // ShowStartupAbout

//***************************************************************************
//
// OPERATION : Show the About form from the menu until the user dismisses it.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.AboutInfo;
begin
  if (not Assigned(fAbout)) then
  begin
    fAbout := TfAbout.Create(Self);
  end; // if
  try
    fAbout.ShowModal;
  finally
    FreeAndNil(fAbout);
  end; // try
end; // AboutInfo

//***************************************************************************
//
// OPERATION :
//
// I/P       :
//
// O/P       :
//
//***************************************************************************
procedure TfMain.bAboutClick(Sender: TObject);
begin
  HideLeftMenu;
  AboutInfo;
end; // bAboutClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bAnnotateClick(Sender: TObject);
begin
  HideRightMenu;
  if (FPdfViewer = nil) or (not FPdfViewer.IsDocumentLoaded) then
  begin
    ShowMessage('Open a score before annotating.');
    Exit;
  end; // if

  if FScoreId < 0 then
  begin
    FScoreId := FindScoreIdByPdfPath(FCurrentPdfPath);
  end; // if

  if FScoreId < 0 then
  begin
    ShowMessage('This score is not in the catalog. Annotations will not be saved until it is added under Manage Scores.');
  end; // if

  ShowToolbar(tkAnnotations);
end; // bAnnotateClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bOpenRightMenuClick(Sender: TObject);
begin
  if pRightMenu.Visible then
  begin
    HideRightMenu;
  end // if
  else
  begin
    HideLeftMenu;
    UpdatePlayAudioButton;
    pRightMenu.Position.X := bOpenRightMenu.Position.X +
      bOpenRightMenu.Width - pRightMenu.Width;
    pRightMenu.Position.Y := bOpenRightMenu.Position.Y +
      bOpenRightMenu.Height + 5;
    pRightMenu.Visible := True;
    pRightMenu.BringToFront;
    bOpenRightMenu.BringToFront;
  end; // else
end; // bOpenRightMenuClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bAudioClick(Sender: TObject);
begin
  HideLeftMenu;
  ManageAudio;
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
procedure TfMain.bBWWClick(Sender: TObject);
begin
  // For the future, if/when this program might handle BWW format files
end;

//***************************************************************************
//
//  OPERATION : Save all annotations (if any were added) and close the toolbar
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bCloseAnnotationsClick(Sender: TObject);
begin
  SaveAnnotationsIfNeeded;
  ShowToolbar(tkNone);
end; // bCloseAnnotationsClick

//***************************************************************************
//
// OPERATION : Close the metronome tool bar.
//
// I/P       : Sender : TObject - The close button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.bCloseMetronomeClick(Sender: TObject);
begin
  ShowToolbar(tkNone);
end; // bCloseMetronomeClick

//***************************************************************************
//
//  OPERATION : Following a prompt, allow erasure of all annotations on the
//              current page
//
//              A button to clear all annotations on a multi-page document
//              (only visible if the PDF is actually a multi-page document)
//              can be added later.
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bEraseAllClick(Sender: TObject);
begin
  if (FAnnotations = nil) or (FMarkupOverlay = nil) then
  begin
    Exit;
  end; // if

  if FMarkupOverlay.PageIndex < 0 then
  begin
    Exit;
  end; // if

  if TDialogServiceSync.MessageDialog(
       'Clear all annotations on this page?',
       TMsgDlgType.mtConfirmation,
       [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
       TMsgDlgBtn.mbNo, 0) <> mrYes then
  begin
    Exit;
  end; // if

  FAnnotations.ClearPage(FMarkupOverlay.PageIndex);
  FMarkupOverlay.Refresh;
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
procedure TfMain.bExitClick(Sender: TObject);
begin
  HideLeftMenu;
  Close;
end; // bExitClick

//***************************************************************************
//
// OPERATION : Choose a .pdl package and open the import form for it.
//
// I/P       : Sender : TObject - The Import menu button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.bImportClick(Sender: TObject);
var
  fileName: string;
  importForm: TfImport;

begin
  HideLeftMenu;
  if not ChooseOpenPdlFile(Self, fileName) then
  begin
    Exit;
  end; // if

  importForm := TfImport.Create(Self);
  try
    if importForm.LoadPackage(fileName) then
    begin
      importForm.ShowModal;
    end; // if
  finally
    FreeAndNil(importForm);
  end; // try
end; // bImportClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bMetronomeClick(Sender: TObject);
begin
  HideRightMenu;
  ShowToolbar(tkMetronome);
end; // bMetronomeClick

//***************************************************************************
//
// OPERATION : Load the metronome settings last used with the score on
//             screen into the metronome, and remember that score as the
//             one the settings belong to.
//
//             A score that has never been used with the metronome has no
//             remembered speed (NULL); it then gets the speed from its
//             tempo field (scores.tempo, e.g. "96" or "96 bpm"), or, when
//             that is empty or holds no usable number, the speed the
//             metronome was last set to. A stress setting that has never
//             been stored is likewise left as it is. When the metronome is
//             playing it carries straight on with the new settings.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ApplyScoreMetronome;
var
  value: Variant;
  bpm: Integer;

begin
  FMetronomeScoreId := -1;
  if (FMetronome = nil) or (FPdfViewer = nil) or
     (not FPdfViewer.IsDocumentLoaded) then
  begin
    Exit;
  end; // if

  FMetronomeScoreId := CurrentScoreId;
  if FMetronomeScoreId < 0 then
  begin
    Exit;
  end; // if

  value := DataModule1.connection.ExecSQLScalar(
    'SELECT metronomeTempo FROM scores WHERE id = :pId',
    [FMetronomeScoreId]);
  if not VarIsNull(value) then
  begin
    FMetronome.Tempo := value;
  end // if
  else
  begin
    // First use with this score: start from the tempo written on it.
    value := DataModule1.connection.ExecSQLScalar(
      'SELECT tempo FROM scores WHERE id = :pId', [FMetronomeScoreId]);
    if (not VarIsNull(value)) and TryParseTempo(VarToStr(value), bpm) then
    begin
      FMetronome.Tempo := bpm;
    end; // if
  end; // else

  value := DataModule1.connection.ExecSQLScalar(
    'SELECT metronomeStressEvery FROM scores WHERE id = :pId',
    [FMetronomeScoreId]);
  if not VarIsNull(value) then
  begin
    FMetronome.StressEvery := value;
  end; // if
end; // ApplyScoreMetronome

//***************************************************************************
//
// OPERATION : Store the metronome's current settings against the score they
//             are being used with.
//
//             Does nothing when the metronome is closed, or the PDF on
//             screen is not in the catalogue.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SaveScoreMetronome;
begin
  if (FMetronome = nil) or (FMetronomeScoreId < 0) then
  begin
    Exit;
  end; // if

  DataModule1.connection.ExecSQL(
    'UPDATE scores SET metronomeTempo = :pTempo, ' +
    'metronomeStressEvery = :pStress WHERE id = :pId',
    [FMetronome.Tempo, FMetronome.StressEvery, FMetronomeScoreId]);
end; // SaveScoreMetronome

//***************************************************************************
//
// OPERATION : Show the left menu panel under the menu button, or hide it if
//             it is already showing.
//
// I/P       : Sender : TObject - The menu button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.bOpenLeftMenuClick(Sender: TObject);
begin
  if pLeftMenu.Visible then
  begin
    HideLeftMenu;
  end // if
  else
  begin
    HideRightMenu;
    pLeftMenu.Position.X := bOpenLeftMenu.Position.X;
    pLeftMenu.Position.Y := bOpenLeftMenu.Position.Y +
      bOpenLeftMenu.Height + 5;
    pLeftMenu.Visible := True;
    pLeftMenu.BringToFront;
    bOpenLeftMenu.BringToFront;
  end; // else
end; // bOpenLeftMenuClick

//***************************************************************************
//
// OPERATION : Hide the left menu panel, and return keyboard focus to the PDF
//             viewer when a document is open.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.HideLeftMenu;
begin
  if not pLeftMenu.Visible then
  begin
    Exit;
  end; // if

  pLeftMenu.Visible := False;
  if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded and
     (not (csDestroying in ComponentState)) then
  begin
    FPdfViewer.SetFocus;
  end; // if
end; // HideLeftMenu

//***************************************************************************
//
// OPERATION : Hide the right menu panel, and return keyboard focus to the PDF
//             viewer when a document is open.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.HideRightMenu;
begin
  if not pRightMenu.Visible then
  begin
    Exit;
  end; // if

  pRightMenu.Visible := False;
  if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded and
     (not (csDestroying in ComponentState)) then
  begin
    FPdfViewer.SetFocus;
  end; // if
end; // HideRightMenu

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bScoresClick(Sender: TObject);
begin
  HideLeftMenu;
  ManageScores;
end; // bPDFsClick

//***************************************************************************
//
// OPERATION : Open the play-audio tool bar for the score on screen, loaded
//             with the audio last chosen for it (or its default audio).
//
//             When the chosen file cannot be loaded but other audio is
//             linked, the tool bar still opens so another can be chosen.
//
// I/P       : Sender : TObject - The play-audio button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.bPlayAudioClick(Sender: TObject);
begin
  HideRightMenu;
  if not FillAudioChoices(False) then
  begin
    Exit;
  end; // if

  if (not LoadSelectedAudio(False)) and (Length(FAudioIds) <= 2) then
  begin
    Exit;
  end; // if

  ShowToolbar(tkPlayAudio);
end; // bPlayAudioClick

//***************************************************************************
//
// OPERATION : Load the audio chosen in the combo box.
//
//             "-- Default --" moves the selection to the default audio and
//             clears the remembered choice, so the score follows its default
//             link from then on. Any other entry is remembered for the
//             score. Playback carries on with the new file if it was playing.
//
// I/P       : Sender : TObject - The audio combo box.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.cbAudioChange(Sender: TObject);
var
  idx: Integer;
  useDefault: Boolean;
  wasPlaying: Boolean;

begin
  if FFillingAudio or (FAudio = nil) then
  begin
    Exit;
  end; // if

  idx := cbAudio.ItemIndex;
  if (idx < 0) or (idx > High(FAudioIds)) then
  begin
    Exit;
  end; // if

  useDefault := idx = 0;
  if useDefault then
  begin
    idx := FDefaultAudioIndex;
    FFillingAudio := True;
    try
      cbAudio.ItemIndex := idx;
    finally
      FFillingAudio := False;
    end; // try
  end; // if

  if idx <> FLoadedAudioIndex then
  begin
    wasPlaying := FAudio.IsPlaying;
    if not LoadSelectedAudio(False) then
    begin
      if FLoadedAudioIndex > 0 then
      begin
        FFillingAudio := True;
        try
          cbAudio.ItemIndex := FLoadedAudioIndex;
        finally
          FFillingAudio := False;
        end; // try
      end; // if
      Exit;
    end; // if

    if wasPlaying then
    begin
      FAudio.TogglePlayPause;
    end; // if
  end; // if

  if useDefault then
  begin
    RememberAudioChoice(-1);
  end // if
  else
  begin
    RememberAudioChoice(FAudioIds[idx]);
  end; // else
end; // cbAudioChange

//***************************************************************************
//
// OPERATION : Return the catalogue id of the PDF on screen, looking it up if
//             it has not been matched yet.
//
// I/P       : None
//
// O/P       : Int64 - scores.id, or a negative value when no PDF is open or
//             it is not in the catalogue.
//
//***************************************************************************
function TfMain.CurrentScoreId: Int64;
begin
  if (FScoreId < 0) and (FCurrentPdfPath <> '') then
  begin
    FScoreId := FindScoreIdByPdfPath(FCurrentPdfPath);
  end; // if
  Result := FScoreId;
end; // CurrentScoreId

//***************************************************************************
//
// OPERATION : Count the audio files linked to the PDF on screen.
//
// I/P       : None
//
// O/P       : Integer - Number of links, or 0 when no catalogued PDF is open.
//
//***************************************************************************
function TfMain.LinkedAudioCount: Integer;
var
  scoreId: Int64;

begin
  Result := 0;
  if (FPdfViewer = nil) or (not FPdfViewer.IsDocumentLoaded) then
  begin
    Exit;
  end; // if

  scoreId := CurrentScoreId;
  if scoreId < 0 then
  begin
    Exit;
  end; // if

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT COUNT(*) AS linkCount FROM linking WHERE idScore = :idScore';
  DataModule1.query.ParamByName('idScore').AsLargeInt := scoreId;
  DataModule1.query.Open;
  try
    Result := DataModule1.query.FieldByName('linkCount').AsInteger;
  finally
    DataModule1.query.Close;
  end; // try
end; // LinkedAudioCount

//***************************************************************************
//
// OPERATION : Fill the audio combo box with the audio files linked to the
//             PDF on screen, and select the one to play.
//
//             Item 0 is "-- Default --"; the linked files follow, the
//             default one first (the file flagged as default, or else the
//             earliest link). The audio last chosen for the score is
//             selected if it is still linked, otherwise the default. The
//             combo box is only enabled when there is a choice to make.
//             Explains the problem to the user when there is nothing to
//             play, unless ASilent is set.
//
// I/P       : ASilent : Boolean - True to suppress the explanatory messages
//             (used when switching audio automatically).
//
// O/P       : Boolean - True when at least one linked audio file was found.
//
//***************************************************************************
function TfMain.FillAudioChoices(const ASilent: Boolean): Boolean;
var
  scoreId: Int64;
  lastId: Int64;
  lastValue: Variant;
  selectIndex: Integer;
  i: Integer;

begin
  Result := False;
  FLoadedAudioIndex := -1;
  FDefaultAudioIndex := -1;
  SetLength(FAudioIds, 0);
  FFillingAudio := True;
  try
    cbAudio.Items.Clear;
  finally
    FFillingAudio := False;
  end; // try

  if (FPdfViewer = nil) or (not FPdfViewer.IsDocumentLoaded) then
  begin
    if not ASilent then
    begin
      ShowMessage('Open a score before playing its audio.');
    end; // if
    Exit;
  end; // if

  scoreId := CurrentScoreId;
  if scoreId < 0 then
  begin
    if not ASilent then
    begin
      ShowMessage('This score is not in the catalog, so it has no linked audio.');
    end; // if
    Exit;
  end; // if

  FFillingAudio := True;
  cbAudio.BeginUpdate;
  try
    cbAudio.Items.Add('-- Default --');
    FAudioIds := [-1];

    DataModule1.query.Close;
    DataModule1.query.SQL.Text :=
      'SELECT audio.id, audio.title FROM linking ' +
      'JOIN audio ON audio.id = linking.idAudio ' +
      'WHERE linking.idScore = :idScore ' +
      'ORDER BY linking.defaultAudio DESC, linking.id';
    DataModule1.query.ParamByName('idScore').AsLargeInt := scoreId;
    DataModule1.query.Open;
    try
      while not DataModule1.query.Eof do
      begin
        cbAudio.Items.Add(DataModule1.query.FieldByName('title').AsString);
        FAudioIds := FAudioIds +
          [DataModule1.query.FieldByName('id').AsLargeInt];
        DataModule1.query.Next;
      end; // while
    finally
      DataModule1.query.Close;
    end; // try

    if Length(FAudioIds) < 2 then
    begin
      cbAudio.Items.Clear;
      SetLength(FAudioIds, 0);
      if not ASilent then
      begin
        ShowMessage('No audio is linked to this score.');
      end; // if
      Exit;
    end; // if

    FDefaultAudioIndex := 1;
    selectIndex := FDefaultAudioIndex;
    lastValue := DataModule1.connection.ExecSQLScalar(
      'SELECT idLastAudio FROM scores WHERE id = :pId', [scoreId]);
    if not VarIsNull(lastValue) then
    begin
      lastId := lastValue;
      for i := 1 to High(FAudioIds) do
      begin
        if FAudioIds[i] = lastId then
        begin
          selectIndex := i;
          Break;
        end; // if
      end; // for
    end; // if

    cbAudio.ItemIndex := selectIndex;
    cbAudio.Enabled := Length(FAudioIds) > 2;
  finally
    cbAudio.EndUpdate;
    FFillingAudio := False;
  end; // try

  Result := True;
end; // FillAudioChoices

//***************************************************************************
//
// OPERATION : Turn a stored audio path into a full path, relative paths
//             being under the configured Audio folder.
//
// I/P       : AStoredPath : string - audio.path as stored.
//
// O/P       : string - Full path of the audio file.
//
//***************************************************************************
function TfMain.AudioFullPath(const AStoredPath: string): string;
var
  rootDir: string;

begin
  rootDir := progConfig.ReadString('Files', 'Audio Dir',
    TPath.GetDocumentsPath);
  if TPath.IsRelativePath(AStoredPath) then
  begin
    Result := TPath.Combine(rootDir, AStoredPath);
  end // if
  else
  begin
    Result := AStoredPath;
  end; // else
end; // AudioFullPath

//***************************************************************************
//
// OPERATION : Load the audio file selected in the combo box into the
//             transport, ready to play.
//
//             When the file cannot be found, the transport is left as it
//             was. Explains the problem to the user unless ASilent is set.
//
// I/P       : ASilent : Boolean - True to suppress the explanatory messages.
//
// O/P       : Boolean - True when the file was loaded.
//
//***************************************************************************
function TfMain.LoadSelectedAudio(const ASilent: Boolean): Boolean;
var
  idx: Integer;
  fullPath: string;

begin
  Result := False;
  idx := cbAudio.ItemIndex;
  if (idx < 1) or (idx > High(FAudioIds)) then
  begin
    Exit;
  end; // if

  if not EnsureAudioFile(FAudioIds[idx], fullPath) then
  begin
    if not ASilent then
    begin
      ShowMessage('The linked audio file could not be found.');
    end; // if
    Exit;
  end; // if

  FLoadedAudioIndex := -1;
  if not FAudio.LoadFile(fullPath) then
  begin
    Exit;
  end; // if

  FLoadedAudioIndex := idx;
  Result := True;
end; // LoadSelectedAudio

//***************************************************************************
//
// OPERATION : Remember, for the score on screen, the audio chosen in the
//             combo box, so it is selected again next time.
//
// I/P       : AAudioId : Int64 - audio.id, or a negative value to forget
//             the choice and use the default linked audio.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.RememberAudioChoice(const AAudioId: Int64);
var
  scoreId: Int64;

begin
  scoreId := CurrentScoreId;
  if scoreId < 0 then
  begin
    Exit;
  end; // if

  if AAudioId < 0 then
  begin
    DataModule1.connection.ExecSQL(
      'UPDATE scores SET idLastAudio = NULL WHERE id = :pId', [scoreId]);
  end // if
  else
  begin
    DataModule1.connection.ExecSQL(
      'UPDATE scores SET idLastAudio = :pAudio WHERE id = :pId',
      [AAudioId, scoreId]);
  end; // else
end; // RememberAudioChoice

//***************************************************************************
//
// OPERATION : Show the details of the audio file selected in the combo box,
//             as recorded in the audio table.
//
// I/P       : Sender : TObject - The audio transport.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.AudioInformation(Sender: TObject);
var
  idx: Integer;
  q: TFDQuery;
  info: TStringList;
  instruments: TStringList;
  storedPath: string;
  fullPath: string;

  function Shown(const AValue: string): string;
  begin
    Result := Trim(AValue);
    if Result = '' then
    begin
      Result := '-';
    end; // if
  end; // Shown

begin
  idx := cbAudio.ItemIndex;
  if (idx < 1) or (idx > High(FAudioIds)) then
  begin
    Exit;
  end; // if

  // Refresh the stored path and hash before the details are read.
  EnsureAudioFile(FAudioIds[idx], fullPath);

  q := TFDQuery.Create(nil);
  info := TStringList.Create;
  instruments := TStringList.Create;
  try
    q.Connection := DataModule1.connection;
    q.SQL.Text :=
      'SELECT title, alternateTitle, performer, chanter, bagpipes, drums, ' +
      'harmonies, otherInstruments, notes, path, fileHash ' +
      'FROM audio WHERE id = :pId';
    q.ParamByName('pId').AsLargeInt := FAudioIds[idx];
    q.Open;
    if q.IsEmpty then
    begin
      ShowMessage('This audio file is no longer in the catalog.');
      Exit;
    end; // if

    // The flags are stored as 0/1 in a column declared BOOLEAN, which
    // FireDAC does not map to a boolean field, so read them as integers.
    if q.FieldByName('chanter').AsBoolean then
    begin
      instruments.Add('Chanter');
    end; // if
    if q.FieldByName('bagpipes').AsBoolean then
    begin
      instruments.Add('Bagpipes');
    end; // if
    if q.FieldByName('drums').AsBoolean then
    begin
      instruments.Add('Drums');
    end; // if
    if q.FieldByName('harmonies').AsBoolean then
    begin
      instruments.Add('Harmonies');
    end; // if
    if q.FieldByName('otherInstruments').AsBoolean then
    begin
      instruments.Add('Other');
    end; // if

    storedPath := Trim(q.FieldByName('path').AsString);

    info.Add('Name: ' + Shown(q.FieldByName('title').AsString));
    info.Add('Alternative name/s: ' +
      Shown(q.FieldByName('alternateTitle').AsString));
    info.Add('Performer/s: ' + Shown(q.FieldByName('performer').AsString));
    info.Add('Instruments: ' +
      Shown(string.Join(', ', instruments.ToStringArray)));
    if idx = FDefaultAudioIndex then
    begin
      info.Add('Default audio for this score: Yes');
    end // if
    else
    begin
      info.Add('Default audio for this score: No');
    end; // else
    info.Add('');
    info.Add('Notes:');
    info.Add(Shown(q.FieldByName('notes').AsString));
    info.Add('');
    info.Add('File name: ' + Shown(storedPath));
    if storedPath <> '' then
    begin
      info.Add('Full path: ' + AudioFullPath(storedPath));
    end; // if
    info.Add('File hash: ' + Shown(q.FieldByName('fileHash').AsString));

    PromptChoice('Audio details', info.Text, ['Close']);
  finally
    instruments.Free;
    info.Free;
    q.Free;
  end; // try
end; // AudioInformation

//***************************************************************************
//
// OPERATION : Enable the play-audio button only when the PDF on screen has
//             at least one linked audio file.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdatePlayAudioButton;
begin
  bPlayAudio.Enabled := LinkedAudioCount > 0;
end; // UpdatePlayAudioButton

//***************************************************************************
//
// OPERATION : Redo the last undone annotation edit and refresh the overlay.
//
// I/P       : Sender : TObject - The redo button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.bRedoClick(Sender: TObject);
begin
  if (FAnnotations = nil) or (not FAnnotations.CanRedo) then
  begin
    Exit;
  end; // if

  FAnnotations.Redo;
  if FMarkupOverlay <> nil then
  begin
    FMarkupOverlay.Refresh;
  end; // if
end; // bRedoClick

procedure TfMain.bSetsClick(Sender: TObject);
begin
  HideLeftMenu;
  ManageSets;
end; // bSetsClick



procedure TfMain.bSettingsClick(Sender: TObject);
begin
  HideLeftMenu;
  OpenSettings;
end; // bSettingsClick

//***************************************************************************
//
// OPERATION : Apply a chosen colour to new pen strokes and the colour box.
//
// I/P       : AColor : TAlphaColor - Colour for subsequent strokes.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ApplyAnnotationColour(AColor: TAlphaColor);
var
  rgb: TAlphaColorRec;
  pen: TAlphaColorRec;

begin
  rgb.Color := AColor;
  rgb.A := $FF;
  FAnnotationColour := rgb.Color;

  if FMarkupOverlay <> nil then
  begin
    pen.Color := rgb.Color;
    pen.A := CurrentOpacityAlpha;
    FMarkupOverlay.PenColor := pen.Color;
  end; // if

  UpdateColourButton;
end; // ApplyAnnotationColour

//***************************************************************************
//
// OPERATION : Map the opacity combo selection to an alpha byte.
//
// I/P       : None
//
// O/P       : Byte - 255 (100%), 128 (50%), or 64 (25%).
//
//***************************************************************************
function TfMain.CurrentOpacityAlpha: Byte;
begin
  case FOpacityLevel of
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
end; // CurrentOpacityAlpha

//***************************************************************************
//
// OPERATION : Initialise the colour toolbar button for new pen / shape / text marks.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SetupColourButton;
begin
  if FAnnotationColour = 0 then
  begin
    FAnnotationColour := TAlphaColors.Red;
  end; // if

  if sbColour <> nil then
  begin
    sbColour.Hint := 'Annotation colour and opacity';
    sbColour.ShowHint := True;
    sbColour.OnClick := sbColourClick;
    sbColour.Text := '';

    if FInkPreview = nil then
    begin
      FInkPreview := TMarkupInkPreview.Create(sbColour);
      FInkPreview.Parent := sbColour;
      FInkPreview.Align := TAlignLayout.Client;
      FInkPreview.Margins.Left := 3;
      FInkPreview.Margins.Top := 3;
      FInkPreview.Margins.Right := 3;
      FInkPreview.Margins.Bottom := 3;
      FInkPreview.HitTest := False;
      FInkPreview.SetKind(pkToolbar);
    end; // if
  end; // if

  UpdateColourButton;
end; // SetupColourButton

//***************************************************************************
//
// OPERATION : Show the current annotation colour and opacity on the toolbar
//             preview button.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateColourButton;
begin
  if (sbColour = nil) or (FInkPreview = nil) then
  begin
    Exit;
  end; // if

  FInkPreview.SetInk(FAnnotationColour, CurrentOpacityAlpha);
end; // UpdateColourButton
//***************************************************************************
//
// OPERATION : Press the markup tool buttons for the saved/current tool and
//             push that tool into the overlay when capturing.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ApplyAnnotationToolButtons;
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  if sbErase.IsPressed then
  begin
    FMarkupOverlay.Tool := pmtErase;
  end // if
  else if sbText.IsPressed then
  begin
    FMarkupOverlay.Tool := pmtText;
  end // else if
  else if sbMove.IsPressed then
  begin
    FMarkupOverlay.Tool := pmtMove;
  end // else if
  else if sbShape.IsPressed then
  begin
    FMarkupOverlay.Tool := pmtShape;
  end // else if
  else
  begin
    sbPen.IsPressed := True;
    sbErase.IsPressed := False;
    sbText.IsPressed := False;
    sbMove.IsPressed := False;
    sbShape.IsPressed := False;
    if FMarkupOverlay <> nil then
    begin
      FMarkupOverlay.Tool := pmtPen;
    end; // if
  end; // else
end; // ApplyAnnotationToolButtons

//***************************************************************************
//
// OPERATION : Restore last-used annotation colour, opacity, and tool.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.LoadAnnotationSettings;
var
  colour: Integer;
  tool: Integer;

begin
  FOpacityLevel := progConfig.ReadInteger('Annotations', 'OpacityLevel', 0);
  if (FOpacityLevel < 0) or (FOpacityLevel > 2) then
  begin
    FOpacityLevel := 0;
  end; // if

  colour := progConfig.ReadInteger('Annotations', 'Colour', Integer(TAlphaColors.Red));
  FAnnotationColour := TAlphaColor(colour);
  if (FAnnotationColour = TAlphaColors.Null) or (FAnnotationColour = 0) then
  begin
    FAnnotationColour := TAlphaColors.Red;
  end; // if

  sbPen.IsPressed := False;
  sbErase.IsPressed := False;
  sbText.IsPressed := False;
  sbMove.IsPressed := False;
  sbShape.IsPressed := False;

  tool := progConfig.ReadInteger('Annotations', 'Tool', Integer(pmtPen));
  case TScoreMarkupTool(tool) of
    pmtErase:
      begin
        sbErase.IsPressed := True;
      end; // pmtErase
    pmtText:
      begin
        sbText.IsPressed := True;
      end; // pmtText
    pmtMove:
      begin
        sbMove.IsPressed := True;
      end; // pmtMove
    pmtShape:
      begin
        sbShape.IsPressed := True;
      end; // pmtShape
  else
    begin
      sbPen.IsPressed := True;
    end; // else
  end; // case

  ApplyAnnotationColour(FAnnotationColour);
end; // LoadAnnotationSettings

//***************************************************************************
//
// OPERATION : Persist the current annotation colour, opacity, and tool.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SaveAnnotationSettings;
var
  tool: Integer;

begin
  progConfig.WriteInteger('Annotations', 'OpacityLevel', FOpacityLevel);
  progConfig.WriteInteger('Annotations', 'Colour', Integer(FAnnotationColour));

  if sbErase.IsPressed then
  begin
    tool := Integer(pmtErase);
  end // if
  else if sbText.IsPressed then
  begin
    tool := Integer(pmtText);
  end // else if
  else if sbMove.IsPressed then
  begin
    tool := Integer(pmtMove);
  end // else if
  else if sbShape.IsPressed then
  begin
    tool := Integer(pmtShape);
  end // else if
  else
  begin
    tool := Integer(pmtPen);
  end; // else
  progConfig.WriteInteger('Annotations', 'Tool', tool);
end; // SaveAnnotationSettings

//***************************************************************************
//
// OPERATION : Open the combined colour and opacity picker and apply the
//             chosen ink.
//
// I/P       : Sender : TObject - The colour toolbar button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.sbColourClick(Sender: TObject);
var
  dlg: TfColour;
  colour: TAlphaColor;
  level: Integer;
  mode: TMarkupInkMode;

begin
  colour := FAnnotationColour;
  level := FOpacityLevel;
  mode := imBlock;
  if FMarkupOverlay <> nil then
  begin
    case FMarkupOverlay.Tool of
      pmtText:
        begin
          mode := imText;
        end; // pmtText
      pmtPen:
        begin
          mode := imLine;
        end; // pmtPen
    end; // case
  end; // if
  dlg := TfColour.Create(Self);
  try
    if dlg.Execute(colour, level, mode) then
    begin
      FOpacityLevel := level;
      ApplyAnnotationColour(colour);
      SaveAnnotationSettings;
    end; // if
  finally
    FreeAndNil(dlg);
  end; // try
end; // sbColourClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
//
// OPERATION : Undo the last annotation edit and refresh the overlay.
//
// I/P       : Sender : TObject - The undo button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.bUndoClick(Sender: TObject);
begin
  if (FAnnotations = nil) or (not FAnnotations.CanUndo) then
  begin
    Exit;
  end; // if

  FAnnotations.Undo;
  if FMarkupOverlay <> nil then
  begin
    FMarkupOverlay.Refresh;
  end; // if
end; // bUndoClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bClosePlayAudioClick(Sender: TObject);
begin
  ShowToolbar(tkNone);
end; // bClosePlayAudioClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.cpDrvReceiveData(Sender: TObject; DataPtr: Pointer;
  DataSize: DWORD);
begin
  if Assigned(FFoot) then
  begin
    FFoot.FeedData(DataPtr, DataSize);
  end; // if
end; // cpDrvReceiveData

//***************************************************************************
//
// OPERATION : Create the FMX PDF viewer and the tap/swipe page-turn hook.
//
//             TPdfViewer always adds a right-aligned page-index scrollbar
//             as a child control. Pages are turned by footswitch, keys and
//             touch, so that bar is hidden and the page image takes the
//             full width.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.CreatePdfViewer;
var
  i: Integer;

begin
  FPdfViewer := TPdfViewer.Create(Self);
  FPdfViewer.Parent := Self;
  FPdfViewer.Align := TAlignLayout.Client;
  FPdfViewer.BackgroundColor := TAlphaColors.White;
  for i := 0 to FPdfViewer.ControlsCount - 1 do
  begin
    if FPdfViewer.Controls[i] is TScrollBar then
    begin
      FPdfViewer.Controls[i].Visible := False;
    end; // if
  end; // for
  FPdfViewer.OnPageChanged := OnPdfViewerPageChanged;
  FPdfViewer.OnClick := OnPdfViewerPageChanged;
  FPdfViewer.SendToBack;
  tbAnnotations.BringToFront;
  tbMetronome.BringToFront;
  tbPlayAudio.BringToFront;
  bOpenLeftMenu.BringToFront;
  bOpenRightMenu.BringToFront;
  pLeftMenu.BringToFront;
  pRightMenu.BringToFront;

  FPageTurn := TScorePageTurnTouch.Create(FPdfViewer);
  FPageTurn.OnTurnForward := PageTurnForward;
  FPageTurn.OnTurnBack := PageTurnBack;
  FPdfViewer.OnKeyDown := PdfViewerKeyDown;
end; // CreatePdfViewer

//***************************************************************************
//
// OPERATION : Create the transparent markup overlay above the PDF page.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.CreateMarkupOverlay;
begin
  FMarkupOverlay := TScoreMarkupOverlay.Create(Self);
  FMarkupOverlay.Parent := FPdfViewer;
  FMarkupOverlay.Align := TAlignLayout.Client;
  FMarkupOverlay.HitTest := False;
  FMarkupOverlay.Viewer := FPdfViewer;
  FMarkupOverlay.Annotations := FAnnotations;
  FMarkupOverlay.OnTextPlace := MarkupTextPlace;
  FMarkupOverlay.PageIndex := -1;
  FMarkupOverlay.BringToFront;
end; // CreateMarkupOverlay

//***************************************************************************
//
// OPERATION : Resolve the catalog score and load its annotations JSON into
//             the in-memory model for the open PDF.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.LoadAnnotationsForCurrentPdf;
begin
  FScoreId := -1;
  FAnnotations.Clear;

  if FCurrentPdfPath <> '' then
  begin
    FScoreId := FindScoreIdByPdfPath(FCurrentPdfPath);
    if FScoreId >= 0 then
    begin
      LoadScoreAnnotations(FScoreId, FAnnotations);
    end; // if
  end; // if

  SyncMarkupOverlayPage;
end; // LoadAnnotationsForCurrentPdf

//***************************************************************************
//
// OPERATION : Point the markup overlay at the viewer's current page and
//             repaint strokes.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SyncMarkupOverlayPage;
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded then
  begin
    FMarkupOverlay.PageIndex := FPdfViewer.CurrentPageIndex;
  end // if
  else
  begin
    FMarkupOverlay.PageIndex := -1;
  end; // else

  FMarkupOverlay.Refresh;
end; // SyncMarkupOverlayPage

//***************************************************************************
//
// OPERATION : Persist dirty annotations JSON for the current catalog score.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SaveAnnotationsIfNeeded;
begin
  if (FAnnotations = nil) or (not FAnnotations.Dirty) then
  begin
    Exit;
  end; // if

  if FScoreId < 0 then
  begin
    FScoreId := FindScoreIdByPdfPath(FCurrentPdfPath);
  end; // if

  if FScoreId < 0 then
  begin
    ShowMessage('Annotations were not saved because this score is not in the catalog.');
    Exit;
  end; // if

  SaveScoreAnnotations(FScoreId, FAnnotations);
end; // SaveAnnotationsIfNeeded

//***************************************************************************
//
// OPERATION : Load a PDF when one is passed as the first command-line
//             parameter.
//
// I/P       : None
//
// O/P       : Boolean - True when a PDF was named on the command line and
//             opened.
//
//***************************************************************************
function TfMain.ProcessCommandLineParams: Boolean;
var
  LFilePath: string;

begin
  Result := False;
  if ParamCount > 0 then
  begin
    LFilePath := ParamStr(1);

    if TFile.Exists(LFilePath) and
      (TPath.GetExtension(LFilePath).ToLower = '.pdf') then
    begin
      OpenStandalonePdf(LFilePath);
      Result := True;
    end; // if
  end; // if
end; // ProcessCommandLineParams

//***************************************************************************
//
// OPERATION : Remember what is on screen (a single PDF or a set and the
//             item within it, plus the page, and the screen Escape returns
//             to) so the next start can reopen it.
//
//             Nothing is written when no document is loaded, so an earlier
//             saved session is not lost by a failed load.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SaveLastSession;
var
  inSet: Boolean;

begin
  if (FPdfViewer = nil) or (not FPdfViewer.IsDocumentLoaded) or
     (FCurrentPdfPath = '') then
  begin
    Exit;
  end; // if

  inSet := InSetSession and (FSetItemIndex >= 0) and
    (FSetItemIndex < Length(FSetItems)) and
    SameText(FSetItems[FSetItemIndex].PdfPath, FCurrentPdfPath);

  if inSet then
  begin
    progConfig.WriteString('Session', 'Mode', 'Set');
    progConfig.WriteString('Session', 'SetId', IntToStr(FSetId));
    progConfig.WriteInteger('Session', 'SetItemIndex', FSetItemIndex);
  end // if
  else
  begin
    progConfig.WriteString('Session', 'Mode', 'Pdf');
  end; // else
  progConfig.WriteString('Session', 'PdfPath', FCurrentPdfPath);
  progConfig.WriteInteger('Session', 'PageIndex',
    FPdfViewer.CurrentPageIndex);

  case FReturnTo of
    rsManageScores:
    begin
      progConfig.WriteString('Session', 'ReturnTo', 'ManageScores');
    end; // rsManageScores
    rsManageSets:
    begin
      progConfig.WriteString('Session', 'ReturnTo', 'ManageSets');
    end; // rsManageSets
  else
    begin
      progConfig.WriteString('Session', 'ReturnTo', '');
    end; // else
  end; // case
end; // SaveLastSession

//***************************************************************************
//
// OPERATION : Reopen the set or PDF that was on screen when the program last
//             ran, on the page it was showing.
//
//             Does nothing when there is no saved session, or when the saved
//             PDF is no longer on disk.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.RestoreLastSession;
var
  mode: string;
  pdfPath: string;
  setId: Int64;
  pageIndex: Integer;
  returnName: string;
  returnTo: TReturnScreen;
  scoreId: Int64;
  repairedPath: string;

begin
  mode := progConfig.ReadString('Session', 'Mode', '');
  pdfPath := progConfig.ReadString('Session', 'PdfPath', '');
  pageIndex := progConfig.ReadInteger('Session', 'PageIndex', 0);

  returnName := progConfig.ReadString('Session', 'ReturnTo', '');
  if SameText(returnName, 'ManageScores') then
  begin
    returnTo := rsManageScores;
  end // if
  else if SameText(returnName, 'ManageSets') then
  begin
    returnTo := rsManageSets;
  end // else if
  else
  begin
    returnTo := rsNone;
  end; // else

  if SameText(mode, 'Set') then
  begin
    setId := StrToInt64Def(progConfig.ReadString('Session', 'SetId', ''), 0);
    OpenSetSession(setId,
      progConfig.ReadInteger('Session', 'SetItemIndex', 0), returnTo);
    // The set's PDF at that position may have changed since; only restore
    // the page when it is still the same document.
    if (not InSetSession) or (not SameText(FCurrentPdfPath, pdfPath)) then
    begin
      Exit;
    end; // if
  end // if
  else if SameText(mode, 'Pdf') and (pdfPath <> '') then
  begin
    if TFile.Exists(pdfPath) then
    begin
      OpenStandalonePdf(pdfPath, returnTo);
    end // if
    else
    begin
      // The remembered file may have been moved. Find the catalogue row
      // that still holds that path, then repair the path from the hash.
      scoreId := FindScoreIdByStoredFullPath(pdfPath);
      if (scoreId < 0) or (not EnsureScoreFile(scoreId, repairedPath)) then
      begin
        Exit;
      end; // if
      OpenStandalonePdf(repairedPath, returnTo);
    end; // else
  end // else if
  else
  begin
    Exit;
  end; // else

  if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded and
     (pageIndex > 0) and (pageIndex < FPdfViewer.PageCount) then
  begin
    FPdfViewer.CurrentPageIndex := pageIndex;
  end; // if
end; // RestoreLastSession

//***************************************************************************
//
//  OPERATION : Enable pen drawing on the overlay (sticky mode)
//
//              While IsPressed, mouse down and drag in the overlay area will
//              produce lines (in segments?)
//
//              Width and colour of lines may be added with additional draw buttons later
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.sbPenClick(Sender: TObject);
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  sbPen.IsPressed := True;
  sbErase.IsPressed := False;
  sbText.IsPressed := False;
  sbMove.IsPressed := False;
  sbShape.IsPressed := False;
  FMarkupOverlay.Tool := pmtPen;
  SaveAnnotationSettings;
end; // sbPenClick

//***************************************************************************
//
// OPERATION : Switch to filled-rectangle shape mode (sticky mode).
//
// I/P       : Sender : TObject - The shape speed button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.sbShapeClick(Sender: TObject);
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  sbShape.IsPressed := True;
  sbPen.IsPressed := False;
  sbErase.IsPressed := False;
  sbText.IsPressed := False;
  sbMove.IsPressed := False;
  FMarkupOverlay.Tool := pmtShape;
  SaveAnnotationSettings;
end; // sbShapeClick

//***************************************************************************
//
//  OPERATION : Switch to overlay erase mode (sticky mode).
//
//              Erase the nearest item (or an item whose X and Y span contain
//              the mouse/touch point on click.
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.sbEraseClick(Sender: TObject);
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  sbErase.IsPressed := True;
  sbPen.IsPressed := False;
  sbText.IsPressed := False;
  sbMove.IsPressed := False;
  sbShape.IsPressed := False;
  FMarkupOverlay.Tool := pmtErase;
  SaveAnnotationSettings;
end; // sbEraseClick

//***************************************************************************
//
// OPERATION : Switch to overlay move mode (select and drag annotations).
//
// I/P       : Sender : TObject - The move speed button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.sbMoveClick(Sender: TObject);
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  sbMove.IsPressed := True;
  sbPen.IsPressed := False;
  sbErase.IsPressed := False;
  sbText.IsPressed := False;
  sbShape.IsPressed := False;
  FMarkupOverlay.Tool := pmtMove;
  SaveAnnotationSettings;
end; // sbMoveClick

//***************************************************************************
//
// OPERATION : Switch to overlay text-placement mode (sticky mode).
//
// I/P       : Sender : TObject - The text speed button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.sbTextClick(Sender: TObject);
begin
  if FMarkupOverlay = nil then
  begin
    Exit;
  end; // if

  sbText.IsPressed := True;
  sbPen.IsPressed := False;
  sbErase.IsPressed := False;
  sbMove.IsPressed := False;
  sbShape.IsPressed := False;
  FMarkupOverlay.Tool := pmtText;
  SaveAnnotationSettings;
end; // sbTextClick

//***************************************************************************
//
// OPERATION : Prompt for annotation text at a page point and store it.
//
// I/P       : Sender : TObject - The markup overlay.
//
//             APagePt : TAnnotationPoint - Normalised click position.
//
//             APageHeightPx : Single - Current page display height in pixels.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.MarkupTextPlace(Sender: TObject;
  const APagePt: TAnnotationPoint; APageHeightPx: Single);
var
  textItem: TAnnotationText;
  sizeNorm: Single;

begin
  if (FAnnotations = nil) or (FMarkupOverlay = nil) then
  begin
    Exit;
  end; // if

  if (fTextAnnotation = nil) or (not fTextAnnotation.Execute(FMarkupOverlay.PenColor)) then
  begin
    Exit;
  end; // if

  if APageHeightPx > 0 then
  begin
    sizeNorm := fTextAnnotation.FontSize / APageHeightPx;
  end // if
  else
  begin
    sizeNorm := 0.03;
  end; // else

  textItem := TAnnotationText.Create;
  textItem.Text := fTextAnnotation.EnteredText;
  textItem.Color := FMarkupOverlay.PenColor;
  textItem.Size := sizeNorm;
  textItem.Bold := fTextAnnotation.IsBold;
  textItem.Italic := fTextAnnotation.IsItalic;
  textItem.Underline := fTextAnnotation.IsUnderline;
  textItem.Strikeout := fTextAnnotation.IsStrikeout;
  textItem.X := APagePt.X;
  textItem.Y := APagePt.Y;
  FAnnotations.AddText(FMarkupOverlay.PageIndex, textItem);
  FMarkupOverlay.Refresh;
end; // MarkupTextPlace

//***************************************************************************
//
// OPERATION : Open a PDF file in the viewer and refresh the window title
//             and status line.
//
// I/P       : AFilePath : string - Full path of the PDF to open.
//
// O/P       : None
//

//***************************************************************************
//
// OPERATION : Leave set-playlist mode so a lone PDF uses single-document turns.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ClearSetSession;
begin
  FSetId := 0;
  FSetName := '';
  SetLength(FSetItems, 0);
  FSetItemIndex := -1;
end; // ClearSetSession

//***************************************************************************
//
// OPERATION : Report whether Main is navigating an open set playlist.
//
// I/P       : None
//
// O/P       : Boolean - True when one or more set items are loaded.
//
//***************************************************************************
function TfMain.InSetSession: Boolean;
begin
  Result := Length(FSetItems) > 0;
end; // InSetSession

//***************************************************************************
//
// OPERATION : Open a single PDF and clear any active set playlist.
//
// I/P       : AFilePath : string - Absolute path of the PDF.
//
//             AReturnTo : TReturnScreen = rsNone - The screen Escape returns
//             to while this PDF is shown.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OpenStandalonePdf(const AFilePath: string;
  const AReturnTo: TReturnScreen = rsNone);
begin
  ClearSetSession;
  FReturnTo := AReturnTo;
  LoadPdfFile(AFilePath);
end; // OpenStandalonePdf

//***************************************************************************
//
// OPERATION : Build a set playlist and load its first available PDF.
//
// I/P       : ASetId : Int64 - sets.id chosen in Manage Sets.
//
//             AStartIndex : Integer = 0 - Playlist item to load first.
//
//             AReturnTo : TReturnScreen = rsNone - The screen Escape returns
//             to while this set is shown.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OpenSetSession(const ASetId: Int64;
  const AStartIndex: Integer = 0;
  const AReturnTo: TReturnScreen = rsNone);
var
  fullPath: string;
  title: string;
  scoreId: Int64;
  n: Integer;
  skipped: Integer;

begin
  ClearSetSession;
  if ASetId = 0 then
  begin
    Exit;
  end; // if

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT name FROM sets WHERE id = :id';
  DataModule1.query.ParamByName('id').AsLargeInt := ASetId;
  DataModule1.query.Open;
  try
    if DataModule1.query.IsEmpty then
    begin
      ShowMessage('The selected set could not be found.');
      Exit;
    end; // if
    FSetName := DataModule1.query.FieldByName('name').AsString;
  finally
    DataModule1.query.Close;
  end; // try

  skipped := 0;
  DataModule1.query.SQL.Text :=
    'SELECT si.idScore, s.title ' +
    'FROM set_items si ' +
    'LEFT JOIN scores s ON s.id = si.idScore ' +
    'WHERE si.idSet = :idSet ' +
    'ORDER BY si.itemOrder';
  DataModule1.query.ParamByName('idSet').AsLargeInt := ASetId;
  DataModule1.query.Open;
  try
    while not DataModule1.query.Eof do
    begin
      scoreId := DataModule1.query.FieldByName('idScore').AsLargeInt;
      title := DataModule1.query.FieldByName('title').AsString;
      if EnsureScoreFile(scoreId, fullPath) then
      begin
        n := Length(FSetItems);
        SetLength(FSetItems, n + 1);
        FSetItems[n].ScoreId := scoreId;
        FSetItems[n].PdfPath := fullPath;
        if title <> '' then
        begin
          FSetItems[n].Title := title;
        end // if
        else
        begin
          FSetItems[n].Title := TPath.GetFileNameWithoutExtension(fullPath);
        end; // else
      end // if
      else
      begin
        Inc(skipped);
      end; // else
      DataModule1.query.Next;
    end; // while
  finally
    DataModule1.query.Close;
  end; // try

  if Length(FSetItems) = 0 then
  begin
    ClearSetSession;
    if skipped > 0 then
    begin
      ShowMessage('None of the scores in this set could be found on disk.');
    end // if
    else
    begin
      ShowMessage('This set has no scores to open.');
    end; // else
    Exit;
  end; // if

  FSetId := ASetId;
  FReturnTo := AReturnTo;
  if skipped > 0 then
  begin
    ShowMessage(Format(
      '%d set item(s) were skipped because their PDF files were missing.',
      [skipped]));
  end; // if

  if (AStartIndex > 0) and (AStartIndex < Length(FSetItems)) then
  begin
    LoadSetItemAt(AStartIndex, False);
  end // if
  else
  begin
    LoadSetItemAt(0, False);
  end; // else
end; // OpenSetSession

//***************************************************************************
//
// OPERATION : Load one playlist item, optionally landing on its last page.
//
// I/P       : AIndex : Integer - Index into FSetItems.
//
//             AGoToLastPage : Boolean - True when turning back into this PDF.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.LoadSetItemAt(AIndex: Integer; AGoToLastPage: Boolean);
var
  keepAudio: Boolean;
  wasPlaying: Boolean;

begin
  if (AIndex < 0) or (AIndex >= Length(FSetItems)) then
  begin
    Exit;
  end; // if

  keepAudio := FActiveToolbar = tkPlayAudio;
  wasPlaying := keepAudio and (FAudio <> nil) and FAudio.IsPlaying;

  FSetItemIndex := AIndex;
  if not EnsureScoreFile(FSetItems[AIndex].ScoreId,
       FSetItems[AIndex].PdfPath) then
  begin
    ShowMessage('The score file could not be found.');
    Exit;
  end; // if

  FKeepAudioToolbar := keepAudio;
  FKeepAnnotatingToolbar := annotating;
  try
    LoadPdfFile(FSetItems[AIndex].PdfPath);
  finally
    FKeepAudioToolbar := False;
    FKeepAnnotatingToolbar := False;
  end; // try

  if AGoToLastPage and (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded then
  begin
    FPdfViewer.LastPage;
  end; // if
  UpdateStatusBar;

  if keepAudio and (FActiveToolbar = tkPlayAudio) then
  begin
    SwitchAudioToCurrentPdf(wasPlaying);
  end; // if
end; // LoadSetItemAt

//***************************************************************************
//
// OPERATION : Point the open play-audio tool bar at the PDF now on screen.
//
//             Loads the audio last chosen for the new PDF (or its default
//             linked audio) and, when requested, starts it straight away
//             (replacing whatever was playing). If the new PDF has no linked
//             audio, or its only one cannot be loaded, the tool bar is
//             closed quietly.
//
// I/P       : AAutoPlay : Boolean - True to start playing the new audio.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SwitchAudioToCurrentPdf(const AAutoPlay: Boolean);
begin
  if not FillAudioChoices(True) then
  begin
    ShowToolbar(tkNone);
    Exit;
  end; // if

  if not LoadSelectedAudio(True) then
  begin
    if Length(FAudioIds) <= 2 then
    begin
      ShowToolbar(tkNone);
    end // if
    else
    begin
      FAudio.Unload;
    end; // else
    Exit;
  end; // if

  if AAutoPlay then
  begin
    FAudio.TogglePlayPause;
  end; // if
end; // SwitchAudioToCurrentPdf

//***************************************************************************
//
// OPERATION : Move one page through the current PDF, or across set items when
//             at a document edge while a set session is active.
//
// I/P       : ADelta : Integer - +1 forward, -1 back.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.TurnPerformancePage(ADelta: Integer);
begin
  if (FPdfViewer = nil) or (not FPdfViewer.IsDocumentLoaded) then
  begin
    Exit;
  end; // if

  if not InSetSession then
  begin
    if ADelta > 0 then
    begin
      FPdfViewer.NextPage;
    end // if
    else if ADelta < 0 then
    begin
      FPdfViewer.PreviousPage;
    end; // else if
    Exit;
  end; // if

  if ADelta > 0 then
  begin
    if FPdfViewer.CurrentPageIndex < (FPdfViewer.PageCount - 1) then
    begin
      FPdfViewer.NextPage;
    end // if
    else if FSetItemIndex < High(FSetItems) then
    begin
      LoadSetItemAt(FSetItemIndex + 1, False);
    end; // else if
  end // if
  else if ADelta < 0 then
  begin
    if FPdfViewer.CurrentPageIndex > 0 then
    begin
      FPdfViewer.PreviousPage;
    end // if
    else if FSetItemIndex > 0 then
    begin
      LoadSetItemAt(FSetItemIndex - 1, True);
    end; // else if
  end; // else if
end; // TurnPerformancePage

//***************************************************************************
//
// OPERATION : Jump to the first page of the first set item, or the last page
//             of the last set item (long foot-pedal while in a set).
//
// I/P       : AToEnd : Boolean - False = start of set; True = end of set.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.GoToSetBoundary(AToEnd: Boolean);
begin
  if not InSetSession then
  begin
    Exit;
  end; // if

  if AToEnd then
  begin
    LoadSetItemAt(High(FSetItems), True);
  end // if
  else
  begin
    LoadSetItemAt(0, False);
  end; // else
end; // GoToSetBoundary

//***************************************************************************
//
// OPERATION : Touch/swipe forward handler — set-aware page turn.
//
// I/P       : Sender : TObject - The page-turn helper.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.PageTurnForward(Sender: TObject);
begin
  TurnPerformancePage(1);
end; // PageTurnForward

//***************************************************************************
//
// OPERATION : Touch/swipe back handler — set-aware page turn.
//
// I/P       : Sender : TObject - The page-turn helper.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.PageTurnBack(Sender: TObject);
begin
  TurnPerformancePage(-1);
end; // PageTurnBack

//***************************************************************************
//
// OPERATION : Route viewer cursor / page keys through set-aware navigation.
//             Clearing Key stops TPdfViewer.KeyDown from also calling
//             NextPage / PreviousPage on the current document only.
//
// I/P       : Sender : TObject - The PDF viewer.
//
//             Key, KeyChar, Shift - Standard FMX key event arguments.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.PdfViewerKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  if (ssCtrl in Shift) or (ssCommand in Shift) or (ssAlt in Shift) then
  begin
    Exit;
  end; // if

  if (FActiveToolbar = tkPlayAudio) and (FAudio <> nil) and
     ((Key = vkSpace) or (KeyChar = ' ')) then
  begin
    FAudio.TogglePlayPause;
    Key := 0;
    KeyChar := #0;
    Exit;
  end; // if

  if (FActiveToolbar = tkMetronome) and (FMetronome <> nil) and
     ((Key = vkSpace) or (KeyChar = ' ')) then
  begin
    FMetronome.Toggle;
    Key := 0;
    KeyChar := #0;
    Exit;
  end; // if

  case Key of
    vkUp, vkLeft, vkPrior:
    begin
      TurnPerformancePage(-1);
      Key := 0;
    end;
    vkDown, vkRight, vkNext:
    begin
      TurnPerformancePage(1);
      Key := 0;
    end;
    vkHome:
    begin
      if InSetSession then
      begin
        GoToSetBoundary(False);
      end // if
      else if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded then
      begin
        FPdfViewer.FirstPage;
      end; // else if
      Key := 0;
    end;
    vkEnd:
    begin
      if InSetSession then
      begin
        GoToSetBoundary(True);
      end // if
      else if (FPdfViewer <> nil) and FPdfViewer.IsDocumentLoaded then
      begin
        FPdfViewer.LastPage;
      end; // else if
      Key := 0;
    end;
  end; // case
end; // PdfViewerKeyDown
//***************************************************************************
procedure TfMain.LoadPdfFile(const AFilePath: string);
begin
  if FLoadingPdf then
  begin
    Exit;
  end; // if

  if (FPdfViewer = nil) or (csDestroying in ComponentState) then
  begin
    Exit;
  end; // if

  FLoadingPdf := True;
  try
    // Audio belongs to the PDF it was started for; stop it when that changes,
    // unless a set is moving to its next/previous item, which switches the
    // audio itself (see LoadSetItemAt).
    if (FActiveToolbar = tkPlayAudio) and (not FKeepAudioToolbar) then
    begin
      ShowToolbar(tkNone);
    end; // if

    // Annotations are always saved before the PDF changes. The annotations
    // tool bar stays open when a set moves to its next/previous item.
    SaveAnnotationsIfNeeded;
    if annotating and (not FKeepAnnotatingToolbar) then
    begin
      annotating := FALSE;
      SetAnnotating;
    end; // if

    // The metronome stays open (and playing) across a change of PDF; its
    // settings are stored against the outgoing score, and the incoming
    // score's settings are applied once it has loaded.
    if FActiveToolbar = tkMetronome then
    begin
      SaveScoreMetronome;
    end; // if

    if not TFile.Exists(AFilePath) then
    begin
      ShowMessage('File not found: ' + AFilePath);
      Exit;
    end; // if

    try
      FPdfViewer.LoadFromFile(AFilePath);

      FCurrentPdfPath := AFilePath;
      Caption := 'KED PDF Viewer - ' + TPath.GetFileName(AFilePath);
      LoadAnnotationsForCurrentPdf;
      if FActiveToolbar = tkMetronome then
      begin
        ApplyScoreMetronome;
      end; // if
      UpdateStatusBar;
      SetAnnotating;
      SaveLastSession;
      if FStartupReady then
      begin
        FPdfViewer.SetFocus;
      end; // if
    except
      on E: EPdfException do
      begin
        ShowMessage('Error loading PDF: ' + E.Message);
        FAnnotations.Clear;
        FScoreId := -1;
        FMetronomeScoreId := -1;
        SyncMarkupOverlayPage;
        UpdateStatusBar;
        SetAnnotating;
      end; // on
    end; // try
  finally
    FLoadingPdf := False;
  end; // try
end; // LoadPdfFile

//***************************************************************************
//
// OPERATION : Refresh the status line after the visible page changes.
//
// I/P       : Sender : TObject - The viewer that changed page.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OnPdfViewerPageChanged(Sender: TObject);
begin
  if FLoadingPdf or (csDestroying in ComponentState) then
  begin
    Exit;
  end; // if

  SaveAnnotationsIfNeeded;
  SyncMarkupOverlayPage;
  UpdateStatusBar;
  SaveLastSession;
end; // OnPdfViewerPageChanged

//***************************************************************************
//
// OPERATION : Accept a drag from Explorer when the first file is a PDF.
//             This replaces the VCL WM_DROPFILES handler.
//
// I/P       : Data : TDragObject - Drag payload, including file paths.
//
//             Point : TPointF - Pointer position over the form.
//
//             Operation : TDragOperation - Set to copy for a PDF, otherwise
//             none.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.DragOver(const Data: TDragObject; const Point: TPointF;
  var Operation: TDragOperation);
begin
  if (Length(Data.Files) > 0) and
    (TPath.GetExtension(Data.Files[0]).ToLower = '.pdf') then
  begin
    Operation := TDragOperation.Copy;
  end // if
  else
  begin
    Operation := TDragOperation.None;
  end; // else
end; // DragOver

//***************************************************************************
//
// OPERATION : Load a PDF dropped onto the form.
//
// I/P       : Data : TDragObject - Drag payload, including file paths.
//
//             Point : TPointF - Drop position over the form.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.DragDrop(const Data: TDragObject; const Point: TPointF);
begin
  if Length(Data.Files) > 0 then
  begin
    if TPath.GetExtension(Data.Files[0]).ToLower = '.pdf' then
    begin
      OpenStandalonePdf(Data.Files[0]);
    end // if
    else
    begin
      ShowMessage('Please drop PDF files only.');
    end; // else
  end; // if
end; // DragDrop

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.FootPedal(Sender: TObject; Pedal: TFootswitchPedal);
begin
  if (FPdfViewer = nil) or (FPdfViewer.Document = nil) or
     (not FPdfViewer.Document.IsLoaded) then
  begin
    Exit;
  end; // if

  case Pedal of
    fpPrevShort:
      TurnPerformancePage(-1);
    fpNextShort:
      TurnPerformancePage(1);
    fpPrevLong:
      begin
        if InSetSession then
        begin
          GoToSetBoundary(False);
        end // if
        else
        begin
          FPdfViewer.FirstPage;
        end; // else
      end;
    fpNextLong:
      begin
        if InSetSession then
        begin
          GoToSetBoundary(True);
        end // if
        else
        begin
          FPdfViewer.LastPage;
        end; // else
      end;
  end; // case
end; // FootPedal

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.FootStatusChanged(Sender: TObject);
begin
  UpdateStatusBar;
end; // FootStatusChanged

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
function TfMain.FootswitchStatusText: string;
begin
  if (FFoot <> nil) and FFoot.Linked then
  begin
    Result := Format('Footswitch: %s  fw %s',
      [FFoot.ActivePort, FFoot.FirmwareVersion])
  end // if
  else
  begin
    Result := 'Footswitch: searching...';
  end; // else
end; // FootswitchStatusText

//***************************************************************************
//
// OPERATION : Size a status label to the width of its current text.
//
//             FMX labels keep their design width unless AutoSize updates,
//             which does not happen reliably for a label that starts hidden.
//
// I/P       : ALabel : TLabel - Status label to fit.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.FitStatusLabel(ALabel: TLabel);
var
  layout: TTextLayout;
  textWidth: Single;

begin
  if (ALabel = nil) or (not ALabel.Visible) then
  begin
    Exit;
  end; // if

  layout := TTextLayoutManager.DefaultTextLayout.Create;
  try
    layout.BeginUpdate;
    try
      layout.Font.Assign(ALabel.TextSettings.Font);
      layout.Text := ALabel.Text;
      layout.WordWrap := False;
      layout.MaxSize := TPointF.Create(10000, ALabel.Height);
    finally
      layout.EndUpdate;
    end; // try
    textWidth := layout.TextWidth;
  finally
    layout.Free;
  end; // try

  ALabel.WordWrap := False;
  ALabel.Width := textWidth + 4;
end; // FitStatusLabel

//***************************************************************************
//
// OPERATION : Refresh the score status line.
//
//             FMX TStatusBar has no panels, so set, file, page, and
//             footswitch each use their own label. PDF version is omitted.
//             Set sessions show set, then file, then page. A single score
//             shows file, then page. Footswitch stays on the right.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateStatusBar;
var
  LFileName: string;

begin
  StatusFootswitch.Text := FootswitchStatusText;
  FitStatusLabel(StatusFootswitch);

  if ((FCurrentPdfPath = '') or
      (FPdfViewer.Document = nil) or
      (not FPdfViewer.Document.IsLoaded)) then
  begin
    StatusFile.Text := 'No document loaded';
    StatusSet.Visible := False;
    StatusPiece.Visible := False;
    StatusPage.Visible := False;
    StatusFile.Margins.Left := 10;
    FitStatusLabel(StatusFile);
    Exit;
  end; // if

  LFileName := TPath.GetFileName(FCurrentPdfPath);
  StatusFile.Text := Format('File: %s', [LFileName]);
  StatusPage.Visible := True;
  StatusPage.Text := Format('Page %d/%d',
    [FPdfViewer.CurrentPageIndex + 1, FPdfViewer.PageCount]);

  if InSetSession then
  begin
    StatusSet.Visible := True;
    StatusPiece.Visible := True;
    StatusSet.Text := Format('Set: %s', [FSetName]);
    StatusPiece.Text := Format('Piece: %d/%d', [FSetItemIndex + 1, Length(FSetItems)]);
    StatusFile.Margins.Left := 0;
  end // if
  else
  begin
    StatusSet.Visible := False;
    StatusPiece.Visible := False;
    StatusFile.Margins.Left := 10;
  end; // else

  FitStatusLabel(StatusFile);
  FitStatusLabel(StatusSet);
  FitStatusLabel(StatusPage);
end; // UpdateStatusBar

end. // Main.Form
