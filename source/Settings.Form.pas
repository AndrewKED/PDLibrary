unit Settings.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
{$IFDEF MSWINDOWS}
  Vcl.Dialogs,
{$ELSE}
  FMX.Dialogs,
{$ENDIF}
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.StdCtrls,
  FMX.Edit, FMX.Controls.Presentation, FMX.Layouts, FMX.Dialogs;

type
  TfSettings = class(TForm)
    gbScoreLocation: TGroupBox;
    ePDFLocation: TEdit;
    bPDFLocation: TButton;
    GroupBox1: TGroupBox;
    eAudioLocation: TEdit;
    bAudioLocation: TButton;
    OpenDialog: TOpenDialog;
    GroupBox2: TGroupBox;
    eLibraryName: TEdit;
    bBack: TButton;
    procedure bPDFLocationClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure bAudioLocationClick(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
  private
    { Private declarations }
  public
    { Public declarations }
  end;

var
  fSettings: TfSettings;

implementation

uses
  System.IOUtils,
  Configuration, Data;

{$R *.fmx}

//***************************************************************************
//
// OPERATION : Report whether a catalogue folder may be changed, telling
//             the user why not when it may not.
//
//             Catalogue paths are stored relative to the configured
//             folders, so a folder cannot be changed once its table has
//             entries. Moving a library is not supported yet.
//
// I/P       : ATable : string - 'scores' or 'audio'.
//
//             AWhat : string - 'score' or 'audio', for the message.
//
// O/P       : Boolean - True when the table is empty.
//
//***************************************************************************
function FolderMayChange(const ATable, AWhat: string): Boolean;
begin
  Result := DataModule1.connection.ExecSQLScalar(
    'SELECT COUNT(*) FROM ' + ATable) = 0;
  if not Result then
  begin
    FMX.Dialogs.ShowMessage(Format('The %s folder cannot be changed while ' +
      'the library contains %s files: their locations are stored relative ' +
      'to this folder.', [AWhat, AWhat]));
  end; // if
end; // FolderMayChange

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TfSettings.bPDFLocationClick(Sender: TObject);
var
  folderDialog : TFileOpenDialog;

begin
  if not FolderMayChange('scores', 'score') then
  begin
    Exit;
  end; // if

  folderDialog := TFileOpenDialog.Create(self);
  try
    folderDialog.Title := 'Select score files location folder';
    folderDialog.Options := [fdoPickfolders];
    folderDialog.DefaultFolder := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
    if (folderDialog.Execute) then
    begin
      ePDFLocation.Text := folderDialog.FileName;
      progConfig.WriteString('Files', 'PDF Dir', folderDialog.FileName);
    end;
  finally
    folderDialog.Free;
  end;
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
procedure TfSettings.bAudioLocationClick(Sender: TObject);
var
  folderDialog : TFileOpenDialog;

begin
  if not FolderMayChange('audio', 'audio') then
  begin
    Exit;
  end; // if

  folderDialog := TFileOpenDialog.Create(self);
  try
    folderDialog.Title := 'Select audio files location folder';
    folderDialog.Options := [fdoPickfolders];
    folderDialog.DefaultFolder := progConfig.ReadString('Files', 'Audio Dir', TPath.GetDocumentsPath);
    if (folderDialog.Execute) then
    begin
      eAudioLocation.Text := folderDialog.FileName;
      progConfig.WriteString('Files', 'Audio Dir', folderDialog.FileName);
    end;
  finally
    folderDialog.Free;
  end;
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
procedure TfSettings.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  progConfig.WriteString('Library', 'Name', eLibraryName.Text);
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
procedure TfSettings.FormCreate(Sender: TObject);
begin
  eLibraryName.Text := LibraryName;
  ePDFLocation.Text := progConfig.ReadString('Files', 'PDF Dir', TPath.GetDocumentsPath);
  eAudioLocation.Text := progConfig.ReadString('Files', 'Audio Dir', TPath.GetMusicPath);
end;

end.
