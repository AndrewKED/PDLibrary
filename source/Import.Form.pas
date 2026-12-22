unit Import.Form;

//  Import form: shows what a .pdl package holds (and how each item compares
//  with this library), lets the user choose how differences are handled, and
//  runs the import when accepted.

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs,
  FMX.Controls.Presentation, FMX.StdCtrls, FMX.Layouts, FMX.Memo.Types,
  FMX.ScrollBox, FMX.Memo, FMX.ListBox,

  Pdl.Importer;

type
  TfImport = class(TForm)
    gbPackageContents: TGroupBox;
    gbImportOptions: TGroupBox;
    layMain: TLayout;
    pButtons: TLayout;
    bAccept: TButton;
    bCancel: TButton;
    memContents: TMemo;
    lDetails: TLabel;
    cbDetails: TComboBox;
    lAnnotations: TLabel;
    cbAnnotations: TComboBox;
    cbPageTurns: TCheckBox;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure bAcceptClick(Sender: TObject);
  private
    FImporter: TPdlImporter;
    function BuildOptions: TImportOptions;
  public
    function LoadPackage(const AFileName: string): Boolean;
  end; // TfImport

implementation

{$R *.fmx}

uses
  System.IOUtils,
  FMX.DialogService.Sync,

  Import.Prompt;

//***************************************************************************
//
// OPERATION : Fill the option lists with their defaults.
//
// I/P       : Sender : TObject - The form.
//
// O/P       : None
//
//***************************************************************************
procedure TfImport.FormCreate(Sender: TObject);
begin
  cbDetails.Items.Add('Ask me for each item');
  cbDetails.Items.Add('Keep my details');
  cbDetails.Items.Add('Use the incoming details');
  cbDetails.ItemIndex := 0;

  cbAnnotations.Items.Add('Ask me for each score');
  cbAnnotations.Items.Add('Ignore incoming annotations');
  cbAnnotations.Items.Add('Add incoming to mine');
  cbAnnotations.Items.Add('Replace mine with incoming');
  cbAnnotations.ItemIndex := 0;

  cbPageTurns.IsChecked := False;
end; // FormCreate

//***************************************************************************
//
// OPERATION : Free the importer.
//
// I/P       : Sender : TObject - The form.
//
// O/P       : None
//
//***************************************************************************
procedure TfImport.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FImporter);
end; // FormDestroy

//***************************************************************************
//
// OPERATION : Open a package and show its contents.
//
//             Shows a message and returns False when the file cannot be
//             imported (not a package, damaged, or from a newer version).
//
// I/P       : AFileName : string - Path of the .pdl file.
//
// O/P       : Boolean - True when the package was read.
//
//***************************************************************************
function TfImport.LoadPackage(const AFileName: string): Boolean;
begin
  Result := False;
  FreeAndNil(FImporter);
  try
    FImporter := TPdlImporter.Create(AFileName);
    memContents.Lines.Text := FImporter.Describe;
    Caption := 'Import package - ' + TPath.GetFileName(AFileName);
    bAccept.Enabled := not FImporter.IsDamaged;
    Result := True;
  except
    on E: Exception do
    begin
      FreeAndNil(FImporter);
      FMX.Dialogs.ShowMessage('The package could not be opened.' +
        sLineBreak + sLineBreak + E.Message);
    end; // on
  end; // try
end; // LoadPackage

//***************************************************************************
//
// OPERATION : Read the import options chosen on the form.
//
// I/P       : None
//
// O/P       : TImportOptions - The chosen options.
//
//***************************************************************************
function TfImport.BuildOptions: TImportOptions;
begin
  case cbDetails.ItemIndex of
    1:
      begin
        Result.Details := idmKeepMine;
      end; // 1
    2:
      begin
        Result.Details := idmUseIncoming;
      end; // 2
  else
    begin
      Result.Details := idmAsk;
    end; // else
  end; // case

  case cbAnnotations.ItemIndex of
    1:
      begin
        Result.Annotations := iamIgnore;
      end; // 1
    2:
      begin
        Result.Annotations := iamAdd;
      end; // 2
    3:
      begin
        Result.Annotations := iamReplace;
      end; // 3
  else
    begin
      Result.Annotations := iamAsk;
    end; // else
  end; // case

  Result.ReplacePageTurns := cbPageTurns.IsChecked;
end; // BuildOptions

//***************************************************************************
//
// OPERATION : Run the import and show the report.
//
//             Cancelling a question rolls everything back and closes the
//             form. Any other failure is reported and the form stays open;
//             nothing is changed in either case.
//
// I/P       : Sender : TObject - The Accept button.
//
// O/P       : None
//
//***************************************************************************
procedure TfImport.bAcceptClick(Sender: TObject);
var
  report: string;

begin
  if FImporter = nil then
  begin
    Exit;
  end; // if

  bAccept.Enabled := False;
  try
    try
      report := FImporter.Run(BuildOptions,
        function(const ATitle, AText: string;
          const AButtons: TArray<string>): Integer
        begin
          Result := PromptChoice(ATitle, AText, AButtons);
        end); // function
      ShowImportReport('Import report', report);
      ModalResult := mrOk;
    except
      on E: EImportCancelled do
      begin
        FMX.Dialogs.ShowMessage('Import cancelled. Nothing was changed.');
        ModalResult := mrCancel;
      end; // on
      on E: Exception do
      begin
        FMX.Dialogs.ShowMessage('The import failed and nothing was changed.' +
          sLineBreak + sLineBreak + E.Message);
      end; // on
    end; // try
  finally
    bAccept.Enabled := not FImporter.IsDamaged;
  end; // try
end; // bAcceptClick

end. // Import.Form
