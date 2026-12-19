unit Data;

interface

uses
  System.SysUtils, System.Classes, FireDAC.Stan.Intf, FireDAC.Stan.Option,
  FireDAC.Stan.Error, FireDAC.UI.Intf, FireDAC.Phys.Intf, FireDAC.Stan.Def,
  FireDAC.Stan.Pool, FireDAC.Stan.Async, FireDAC.Phys, FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteDef, FireDAC.Stan.ExprFuncs, FireDAC.FMXUI.Wait,
  FireDAC.Stan.Param, FireDAC.DatS, FireDAC.DApt.Intf, FireDAC.DApt,
  FireDAC.Phys.SQLiteWrapper.Stat, Data.DB, FireDAC.Comp.DataSet,
  FireDAC.Comp.Client, FireDAC.VCLUI.Wait;

type
  TDataModule1 = class(TDataModule)
    connection: TFDConnection;
    query: TFDQuery;
    FDPhysSQLiteDriverLink1: TFDPhysSQLiteDriverLink;
    procedure DataModuleCreate(Sender: TObject);
  private
    { Private declarations }
    procedure Connect;
    procedure UpgradeDatabase;

  public
    { Public declarations }
  end;

var
  DataModule1: TDataModule1;

implementation

uses
  System.IOUtils, FMX.DialogService.Sync,

  Constants, Migrations;

{%CLASSGROUP 'FMX.Controls.TControl'}

{$R *.dfm}

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TDataModule1.Connect;
begin
  connection.Params.Clear;
  connection.Params.Add('DriverID=SQLite');
  connection.Params.Add('Database=' +
    TPath.GetPublicPath + TPath.DirectorySeparatorChar +
    ORIGINATOR + TPath.DirectorySeparatorChar +
    PROGRAM_NAME + TPath.DirectorySeparatorChar +
    'content.db'
  );
  connection.Params.Add('ForeignKeys=True');

  connection.LoginPrompt := FALSE;
  connection.Connected := TRUE;
end; // Connect

//***************************************************************************
//
// OPERATION : Bring the database schema up to date (see Migrations.pas).
//
//             If the upgrade fails, or the database belongs to a newer
//             version of the program, the reason is shown and the program
//             stops: it must not run against a database it does not
//             understand.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TDataModule1.UpgradeDatabase;
begin
  try
    MigrateDatabase(connection);
  except
    on E: Exception do
    begin
      TDialogServiceSync.ShowMessage(
        PROGRAM_NAME + ' cannot open its database.' + sLineBreak +
        sLineBreak + E.Message);
      Halt(1);
    end; // on
  end; // try
end; // UpgradeDatabase

//***************************************************************************
//
//  OPERATION :
//
//  I/P       :
//
//  O/P       :
//
//***************************************************************************
procedure TDataModule1.DataModuleCreate(Sender: TObject);
begin
  Connect;
  UpgradeDatabase;
end;

end.
