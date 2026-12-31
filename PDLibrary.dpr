program PDLibrary;

{$R *.dres}

uses
  System.StartUpCopy,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  FMX.Forms,
  FMX.Dialogs,
  Main.Form in 'Source\Main.Form.pas' {fMain},
  Menu.Form in 'Source\Menu.Form.pas' {fMenu},
  Score.PageTurn.Touch in 'Source\Score.PageTurn.Touch.pas',
  DX.Pdf.API in 'E:\DC12\DX.Pdfium4D\src\DX.Pdf.API.pas',
  DX.Pdf.Document in 'E:\DC12\DX.Pdfium4D\src\DX.Pdf.Document.pas',
  DX.Pdf.Viewer.Core in 'E:\DC12\DX.Pdfium4D\src\DX.Pdf.Viewer.Core.pas',
  DX.Pdf.Viewer.FMX in 'E:\DC12\DX.Pdfium4D\src\DX.Pdf.Viewer.FMX.pas',
  DX.Pdf.Renderer.FMX in 'E:\DC12\DX.Pdfium4D\src\DX.Pdf.Renderer.FMX.pas',
  Font_Ops in '..\..\DUnits12\Font_Ops.pas',
  Configuration in 'Source\Configuration.pas',
  File_Ops in '..\..\DUnits12\File_Ops.pas',
  Constants in 'Source\Constants.pas',
  Data in 'Source\Data.pas' {DataModule1: TDataModule},
  SelectAudio.Form in 'source\SelectAudio.Form.pas' {fSelectAudio},
  Settings.Form in 'Source\Settings.Form.pas' {fSettings},
  Form_Ops in '..\..\DUnits12\Form_Ops.pas',
  Hash_Ops in '..\..\DUnits12\Hash_Ops.pas',
  FMX.Grid_Ops in '..\..\DUnits12\FMX.Grid_Ops.pas',
  Str_Ops in '..\..\DUnits12\Str_Ops.pas',
  About.Form in 'source\About.Form.pas' {fAbout},
  App_Ops in '..\..\DUnits12\App_Ops.pas',
  Footswitch.Serial in 'source\Footswitch.Serial.pas',
  ScoreAudioLinking.Form in 'source\ScoreAudioLinking.Form.pas' {fScoreAudioLinking},
  SetEdit.Form in 'source\SetEdit.Form.pas' {fSetEdit},
  PlayAudio.Form in 'source\PlayAudio.Form.pas' {fPlayAudio},
  Score.Annotations in 'source\Score.Annotations.pas',
  Score.Markup.Overlay in 'source\Score.Markup.Overlay.pas',
  Score.InkPreview in 'source\Score.InkPreview.pas',
  TextAnnotation.Form in 'source\TextAnnotation.Form.pas' {fTextAnnotation},
  Opacity.Form in 'source\Opacity.Form.pas' {fOpacity},
  Colour.Form in 'source\Colour.Form.pas' {fColour},
  NameSearch.Form in 'source\NameSearch.Form.pas' {fNameSearch},
  AudioFilter.Form in 'source\AudioFilter.Form.pas' {fAudioFilter},
  Character_Ops in '..\..\DUnits12\Character_Ops.pas',
  SelectPDFs.Form in 'source\SelectPDFs.Form.pas' {fSelectPDF},
  ScorePreview.Form in 'source\ScorePreview.Form.pas' {fScorePreview},
  ManageScores.Form in 'source\ManageScores.Form.pas' {fManageScores},
  ManageAudio.Form in 'source\ManageAudio.Form.pas' {fManageAudio},
  ManageSets.Form in 'source\ManageSets.Form.pas' {fManageSets},
  Form.Nested in 'source\Form.Nested.pas',
  Audio.Transport in 'source\Audio.Transport.pas',
  Metronome.Transport in 'source\Metronome.Transport.pas',
  Migrations in 'source\Migrations.pas',
  DBMigration_Ops in '..\..\DUnits12\DBMigration_Ops.pas',
  Pdl.Select in 'source\Pdl.Select.pas',
  Catalogue.Files in 'source\Catalogue.Files.pas',
  Pdl.Package in 'source\Pdl.Package.pas',
  Pdl.Importer in 'source\Pdl.Importer.pas',
  Import.Prompt in 'source\Import.Prompt.pas',
  Import.Form in 'source\Import.Form.pas' {fImport},
  ScoreFilter.Form in 'source\ScoreFilter.Form.pas' {fScoreFilter};

{$R *.res}
var
  fontStream : TResourceStream;
  hMutex: THandle;

begin
  hMutex := CreateMutex(nil, False, 'Local\' + ORIGINATOR + '_' + PROGRAM_NAME);

//  GlobalUseSkia := TRUE;
//
//  fontStream := TResourceStream.Create(HInstance, 'FA_6_PRO_SOLID', RT_RCDATA);
//  try
//    TSkDefaultProviders.RegisterTypeface(fontStream);
//  finally
//    fontStream.Free;
//  end; // try

(*
This works to have only one copy of the program run.  If you want the
program to reshow the form then you will have to search the windows list.
You could use API FindWindow, the Author says this routine is not reliable,
The third Approach is to search the windows lists looking for the FileName
of the executable if found then send a message to the window to become
visible.
*)
  if (WaitForSingleObject (hMutex, 0) <> wait_TimeOut) then
  begin
    Application.Initialize;
    Application.CreateForm(TfMain, fMain);
  Application.CreateForm(TDataModule1, DataModule1);
  Application.CreateForm(TfTextAnnotation, fTextAnnotation);
  Application.CreateForm(TfAudioFilter, fAudioFilter);
  Application.CreateForm(TfManageScores, fManageScores);
  Application.CreateForm(TfManageAudio, fManageAudio);
  Application.CreateForm(TfManageSets, fManageSets);
  Application.CreateForm(TfScoreFilter, fScoreFilter);
  Application.Run;
  end // if
  else
  begin
    MessageDlg(
      'Another copy of the ' + PROGRAM_NAME + ' software is already running.',
      TMsgDlgType.mtInformation, [TMsgDlgBtn.mbOK], 0
    );
  end; // else
end.
