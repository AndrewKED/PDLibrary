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
  FMX.Forms, FMX.ListBox,
  FMX.Dialogs,
  FMX.DialogService.Sync,
  DX.Pdf.Viewer.FMX,
  DX.Pdf.Document,
  Pdf.PageTurn.Touch,
  Pdf.Markup.Overlay,
  Score.Annotations,
  Footswitch.Serial, Audio.Transport, Metronome.Transport;

type
  TSetSessionItem = record
    ScoreId: Int64;
    PdfPath: string;
    Title: string;
  end;

  // The tool bar currently shown under the right menu (at most one at a time).
  TToolbarKind = (tkNone, tkAnnotations, tkMetronome, tkPlayAudio);

  TfMain = class(TForm)
    StatusBar: TStatusBar;
    StatusLabel: TLabel;
    bOpenLeftMenu: TButton;
    OpenDialog: TOpenDialog;
    cpDrv: TCommPortDriver;
    timEvents: TTimer;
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
    sbOpacity: TButton;
    pLeftMenu: TPanel;
    bPDFs: TButton;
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
    bImport: TButton;
    Label11: TLabel;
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
    procedure sbOpacityClick(Sender: TObject);
    procedure bPDFsClick(Sender: TObject);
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
  private
    annotating : Boolean;
    FActiveToolbar: TToolbarKind;
    FAudio: TAudioTransport;
    FMetronome: TMetronomeTransport;
    FPdfViewer: TPdfViewer;
    FCurrentPdfPath: string;
    FPageTurn: TPdfPageTurnTouch;
    FFoot: TFootswitchSerial;
    FAnnotations: TScoreAnnotations;
    FMarkupOverlay: TPdfMarkupOverlay;
    FScoreId: Int64;
    FAnnotationColour: TAlphaColor;
    FOpacityLevel: Integer;
    FSetId: Int64;
    FSetName: string;
    FSetItems: TArray<TSetSessionItem>;
    FSetItemIndex: Integer;
    FStartupReady: Boolean;
    FLoadingPdf: Boolean;
    FKeepAudioToolbar: Boolean;
    FKeepAnnotatingToolbar: Boolean;
    procedure SetAnnotating;
    procedure ShowToolbar(const AKind: TToolbarKind);
    procedure UpdateToolbarVisibility;
    procedure HideLeftMenu;
    procedure HideRightMenu;
    function CurrentScoreId: Int64;
    function LinkedAudioCount: Integer;
    function ResolveDefaultAudio(out APath: string;
      out ATitle: string; const ASilent: Boolean = False): Boolean;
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
    procedure SetupOpacityButton;
    procedure UpdateColourButton;
    procedure UpdateOpacityButton;
    procedure LoadAnnotationSettings;
    procedure SaveAnnotationSettings;
    procedure ApplyAnnotationToolButtons;
    procedure UpdateStatusBar;
    procedure OnPdfViewerPageChanged(Sender: TObject);
    procedure OpenSettings;
    procedure AboutInfo;
    procedure ShowStartupAbout;
    procedure ManagePDFs;
    procedure ManageAudio;
    procedure ManageSets;
    procedure FootPedal(Sender: TObject; Pedal: TFootswitchPedal);
    procedure FootStatusChanged(Sender: TObject);
    function FootswitchStatusText: string;
    procedure ClearSetSession;
    function InSetSession: Boolean;
    procedure OpenStandalonePdf(const AFilePath: string);
    procedure OpenSetSession(const ASetId: Int64;
      const AStartIndex: Integer = 0);
    procedure SaveLastSession;
    procedure RestoreLastSession;
    procedure LoadSetItemAt(AIndex: Integer; AGoToLastPage: Boolean);
    procedure TurnPerformancePage(ADelta: Integer);
    procedure GoToSetBoundary(AToEnd: Boolean);
    procedure PageTurnForward(Sender: TObject);
    procedure PageTurnBack(Sender: TObject);
    procedure PdfViewerKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: WideChar; Shift: TShiftState);
    function ResolveScorePdfPath(const AStoredPath: string;
      out AFullPath: string): Boolean;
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
  System.IOUtils,
  Data.DB,
  FireDAC.Stan.Param,
  Configuration, Data,
  Settings.Form,
  ManagePDFs.Form, ManageAudio.Form, ManageSets.Form,
  About.Form, TextAnnotation.Form, Opacity.Form, Colour.Form,
  Font_Ops, Form_Ops;

{$R *.fmx}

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
  Caption := 'KED PDF Viewer';

//  LoadResourceFont('FA_6_PRO_SOLID');

  pLeftMenu.Visible := FALSE;
  pRightMenu.Visible := FALSE;

  LoadFormSizePosition(self, progConfig, 'Main\Form');

  FCurrentPdfPath := '';
  FScoreId := -1;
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
    lAudioTime, bAudioPlayPause, bAudioStop, bAudioFromStart, sbAudioRepeat);

  FMetronome := TMetronomeTransport.Create(Self, bMetroPlay, bMetroStop,
    bMetroMinus, bMetroPlus, tbMetroTempo, lMetroTempo);
  FMetronome.Tempo := progConfig.ReadInteger('Metronome', 'Tempo',
    METRONOME_DEFAULT_TEMPO);

  sbPen.GroupName := 'MarkupTools';
  sbErase.GroupName := 'MarkupTools';
  sbText.GroupName := 'MarkupTools';
  sbMove.GroupName := 'MarkupTools';
  sbShape.GroupName := 'MarkupTools';
  SetupColourButton;
  SetupOpacityButton;
  LoadAnnotationSettings;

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
      UpdateOpacityButton;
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
// OPERATION : Show or hide each tool bar so that only the active one is
//             visible, and show the two menu buttons only when no tool bar
//             is active.
//
//             Any open menu panel is hidden while a tool bar is showing.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateToolbarVisibility;
begin
  tbAnnotations.Visible := FActiveToolbar = tkAnnotations;
  tbMetronome.Visible := FActiveToolbar = tkMetronome;
  tbPlayAudio.Visible := FActiveToolbar = tkPlayAudio;

  bOpenLeftMenu.Visible := FActiveToolbar = tkNone;
  bOpenRightMenu.Visible := FActiveToolbar = tkNone;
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
//             ends annotating mode.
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
  end; // if

  if (FActiveToolbar = tkMetronome) and (AKind <> tkMetronome) and
     (FMetronome <> nil) then
  begin
    FMetronome.Stop;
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

  if FMetronome <> nil then
  begin
    progConfig.WriteInteger('Metronome', 'Tempo', FMetronome.Tempo);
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
// OPERATION :
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.ManagePDFs;
var
  fManagePDFs : TfManagePDFs;

begin
  fManagePDFs := TfManagePDFs.Create(Self);
  try
    if ((fManagePDFs.ShowModal = mrOk) and
        (fManagePDFs.SelectedFilePath <> '')) then
    begin
      OpenStandalonePdf(fManagePDFs.SelectedFilePath);
    end; // if
  finally
    FreeAndNil(fManagePDFs);
  end; // try
end; // ManagePDFs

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
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.ManageSets;
var
  fManageSets : TfManageSets;

begin
  fManageSets := TfManageSets.Create(Self);
  try
    if (fManageSets.ShowModal = mrOk) and (fManageSets.SelectedSetId <> 0) then
    begin
      OpenSetSession(fManageSets.SelectedSetId);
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
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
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
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bImportClick(Sender: TObject);
begin
  //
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
procedure TfMain.bMetronomeClick(Sender: TObject);
begin
  HideRightMenu;
  ShowToolbar(tkMetronome);
end; // bMetronomeClick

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
procedure TfMain.bPDFsClick(Sender: TObject);
begin
  HideLeftMenu;
  ManagePDFs;
end; // bPDFsClick

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.bPlayAudioClick(Sender: TObject);
var
  audioPath: string;
  audioTitle: string;

begin
  HideRightMenu;
  if not ResolveDefaultAudio(audioPath, audioTitle) then
  begin
    Exit;
  end; // if

  if not FAudio.LoadFile(audioPath) then
  begin
    Exit;
  end; // if

  lAudioTitle.Text := 'Audio : ' + audioTitle;
  ShowToolbar(tkPlayAudio);
end; // bPlayAudioClick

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
// OPERATION : Find the default linked audio file for the PDF on screen and
//             resolve it to an absolute path.
//
//             The file flagged as default is used; if none is flagged, the
//             earliest link is used. Explains the problem to the user when
//             nothing can be played, unless ASilent is set.
//
// I/P       : ASilent : Boolean - True to suppress the explanatory messages
//             (used when switching audio automatically).
//
// O/P       : APath : string - Absolute audio path when Result is True.
//
//             ATitle : string - Audio title when Result is True.
//
//             Boolean - True when a playable audio file was found.
//
//***************************************************************************
function TfMain.ResolveDefaultAudio(out APath: string;
  out ATitle: string; const ASilent: Boolean): Boolean;
var
  scoreId: Int64;
  storedPath: string;
  rootDir: string;

begin
  Result := False;
  APath := '';
  ATitle := '';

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

  DataModule1.query.Close;
  DataModule1.query.SQL.Text :=
    'SELECT audio.title, audio.path FROM linking ' +
    'JOIN audio ON audio.id = linking.idAudio ' +
    'WHERE linking.idScore = :idScore ' +
    'ORDER BY linking.defaultAudio DESC, linking.id LIMIT 1';
  DataModule1.query.ParamByName('idScore').AsLargeInt := scoreId;
  DataModule1.query.Open;
  try
    if DataModule1.query.IsEmpty then
    begin
      if not ASilent then
      begin
        ShowMessage('No audio is linked to this score.');
      end; // if
      Exit;
    end; // if
    ATitle := DataModule1.query.FieldByName('title').AsString;
    storedPath := Trim(DataModule1.query.FieldByName('path').AsString);
  finally
    DataModule1.query.Close;
  end; // try

  if storedPath = '' then
  begin
    if not ASilent then
    begin
      ShowMessage('The linked audio has no file path.');
    end; // if
    Exit;
  end; // if

  rootDir := progConfig.ReadString('Files', 'Audio Dir',
    TPath.GetDocumentsPath);
  if TPath.IsRelativePath(storedPath) then
  begin
    APath := TPath.Combine(rootDir, storedPath);
  end // if
  else
  begin
    APath := storedPath;
  end; // else

  if not TFile.Exists(APath) then
  begin
    if not ASilent then
    begin
      ShowMessage('Audio file not found: ' + APath);
    end; // if
    APath := '';
    Exit;
  end; // if

  Result := True;
end; // ResolveDefaultAudio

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
  UpdateOpacityButton;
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
    sbColour.Hint := 'Annotation colour';
    sbColour.ShowHint := True;
    sbColour.OnClick := sbColourClick;
  end; // if

  UpdateColourButton;
end; // SetupColourButton

//***************************************************************************
//
// OPERATION : Show the current annotation colour on the toolbar colour button.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateColourButton;
var
  rgb: TAlphaColorRec;

begin
  if sbColour = nil then
  begin
    Exit;
  end; // if

  rgb.Color := FAnnotationColour;
  rgb.A := $FF;

  sbColour.Text := #$F0C8;
  sbColour.StyledSettings := sbColour.StyledSettings -
    [TStyledSetting.Family, TStyledSetting.Size, TStyledSetting.FontColor];
  sbColour.TextSettings.Font.Family := 'Font Awesome 6 Pro Solid';
  sbColour.TextSettings.Font.Size := 18;
  sbColour.TextSettings.FontColor := rgb.Color;
  sbColour.FontColor := rgb.Color;
end; // UpdateColourButton

//***************************************************************************
//
// OPERATION : Initialise the opacity toolbar button for new pen / shape / text marks.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.UpdateOpacityButton;
var
  note: TAlphaColorRec;
  rgb: TAlphaColorRec;

begin
  if sbOpacity = nil then
  begin
    Exit;
  end; // if

  sbOpacity.Text := #$F8CF;
  sbOpacity.StyledSettings := sbOpacity.StyledSettings -
    [TStyledSetting.Family, TStyledSetting.Size, TStyledSetting.FontColor];
  sbOpacity.TextSettings.Font.Family := 'Font Awesome 6 Pro Solid';
  sbOpacity.TextSettings.Font.Size := 18;

  rgb.Color := FAnnotationColour;
  note.R := rgb.R;
  note.G := rgb.G;
  note.B := rgb.B;
  note.A := CurrentOpacityAlpha;
  sbOpacity.TextSettings.FontColor := note.Color;
  sbOpacity.FontColor := note.Color;
end; // UpdateOpacityButton

//***************************************************************************
//
// OPERATION : Initialise the opacity toolbar button and default level.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SetupOpacityButton;
begin
  if sbOpacity <> nil then
  begin
    sbOpacity.Hint := 'Annotation opacity';
    sbOpacity.ShowHint := True;
    sbOpacity.OnClick := sbOpacityClick;
  end; // if

  UpdateOpacityButton;
end; // SetupOpacityButton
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
  case TPdfMarkupTool(tool) of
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
  UpdateOpacityButton;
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
// OPERATION : Open the centred opacity picker and apply the chosen level.
//
// I/P       : Sender : TObject - The opacity toolbar button.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.sbOpacityClick(Sender: TObject);
var
  dlg: TfOpacity;
  level: Integer;
  colour: TAlphaColor;

begin
  colour := FAnnotationColour;
  level := FOpacityLevel;
  dlg := TfOpacity.Create(Self);
  try
    if dlg.Execute(colour, level) then
    begin
      FOpacityLevel := level;
      ApplyAnnotationColour(colour);
      UpdateOpacityButton;
      SaveAnnotationSettings;
    end; // if
  finally
    FreeAndNil(dlg);
  end; // try
end; // sbOpacityClick

//***************************************************************************
//
// OPERATION : Open the centred fixed-palette colour picker and apply the choice.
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

begin
  colour := FAnnotationColour;
  dlg := TfColour.Create(Self);
  try
    if dlg.Execute(colour) then
    begin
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

  FPageTurn := TPdfPageTurnTouch.Create(FPdfViewer);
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
  FMarkupOverlay := TPdfMarkupOverlay.Create(Self);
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
//             item within it, plus the page) so the next start can reopen it.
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

begin
  mode := progConfig.ReadString('Session', 'Mode', '');
  pdfPath := progConfig.ReadString('Session', 'PdfPath', '');
  pageIndex := progConfig.ReadInteger('Session', 'PageIndex', 0);

  if SameText(mode, 'Set') then
  begin
    setId := StrToInt64Def(progConfig.ReadString('Session', 'SetId', ''), 0);
    OpenSetSession(setId,
      progConfig.ReadInteger('Session', 'SetItemIndex', 0));
    // The set's PDF at that position may have changed since; only restore
    // the page when it is still the same document.
    if (not InSetSession) or (not SameText(FCurrentPdfPath, pdfPath)) then
    begin
      Exit;
    end; // if
  end // if
  else if SameText(mode, 'Pdf') and (pdfPath <> '') and
          TFile.Exists(pdfPath) then
  begin
    OpenStandalonePdf(pdfPath);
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
// OPERATION : Resolve a stored score path against the configured PDF folder.
//
// I/P       : AStoredPath : string - Relative or absolute path from scores.path.
//
//             AFullPath : string - Receives the absolute path when Result is True.
//
// O/P       : Boolean - True when the resolved file exists.
//
//***************************************************************************
function TfMain.ResolveScorePdfPath(const AStoredPath: string;
  out AFullPath: string): Boolean;
var
  rootDir: string;
  storedPath: string;

begin
  Result := False;
  AFullPath := '';
  storedPath := Trim(AStoredPath);
  if storedPath = '' then
  begin
    Exit;
  end; // if

  rootDir := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  if TPath.IsRelativePath(storedPath) then
  begin
    AFullPath := TPath.Combine(rootDir, storedPath);
  end // if
  else
  begin
    AFullPath := storedPath;
  end; // else

  Result := TFile.Exists(AFullPath);
  if not Result then
  begin
    AFullPath := '';
  end; // if
end; // ResolveScorePdfPath

//***************************************************************************
//
// OPERATION : Open a single PDF and clear any active set playlist.
//
// I/P       : AFilePath : string - Absolute path of the PDF.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OpenStandalonePdf(const AFilePath: string);
begin
  ClearSetSession;
  LoadPdfFile(AFilePath);
end; // OpenStandalonePdf

//***************************************************************************
//
// OPERATION : Build a set playlist and load its first available PDF.
//
// I/P       : ASetId : Int64 - sets.id chosen in Manage Sets.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.OpenSetSession(const ASetId: Int64;
  const AStartIndex: Integer);
var
  storedPath: string;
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
    'SELECT si.idScore, s.title, s.path ' +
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
      storedPath := Trim(DataModule1.query.FieldByName('path').AsString);
      if ResolveScorePdfPath(storedPath, fullPath) then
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
//             Loads the new PDF's default linked audio and, when requested,
//             starts it straight away (replacing whatever was playing). If
//             the new PDF has no playable linked audio, the tool bar is
//             closed quietly.
//
// I/P       : AAutoPlay : Boolean - True to start playing the new audio.
//
// O/P       : None
//
//***************************************************************************
procedure TfMain.SwitchAudioToCurrentPdf(const AAutoPlay: Boolean);
var
  audioPath: string;
  audioTitle: string;

begin
  if not ResolveDefaultAudio(audioPath, audioTitle, True) then
  begin
    ShowToolbar(tkNone);
    Exit;
  end; // if

  if not FAudio.LoadFile(audioPath) then
  begin
    ShowToolbar(tkNone);
    Exit;
  end; // if

  lAudioTitle.Text := 'Audio : ' + audioTitle;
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
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfMain.UpdateStatusBar;
var
  LFileName: string;
  LPdfVersion: string;
  LPdfAInfo: string;
  LStatusText: string;

begin
  if ((FCurrentPdfPath = '') or
      (FPdfViewer.Document = nil) or
      (not FPdfViewer.Document.IsLoaded)) then
  begin
    StatusLabel.Text := FootswitchStatusText;
    Exit;
  end; // if

  LFileName := TPath.GetFileName(FCurrentPdfPath);
  LPdfVersion := FPdfViewer.Document.GetFileVersionString;
  LPdfAInfo := FPdfViewer.Document.GetPdfAInfo;

  if InSetSession then
  begin
    LStatusText := Format('Set: %s - %d/%d | %s',
      [FSetName, FSetItemIndex + 1, Length(FSetItems), LFileName]);
  end // if
  else
  begin
    LStatusText := Format('File: %s', [LFileName]);
  end; // else

  LStatusText := LStatusText + Format('  |  PDF Version: %s', [LPdfVersion]);

  if LPdfAInfo <> '' then
  begin
    LStatusText := LStatusText + '  |  ' + LPdfAInfo;
  end; // if

  LStatusText := LStatusText + Format('  |  Page %d/%d  |  %s',
    [FPdfViewer.CurrentPageIndex + 1, FPdfViewer.PageCount,
     FootswitchStatusText]);

  StatusLabel.Text := LStatusText;
end; // UpdateStatusBar
end. // Main.Form
