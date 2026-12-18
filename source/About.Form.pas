unit About.Form;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, FMX.StdCtrls,
  FMX.Controls.Presentation, FMX.Objects;

type
  TfAbout = class(TForm)
    Panel1: TPanel;
    Label1: TLabel;
    lVersion: TLabel;
    Image1: TImage;
    Label2: TLabel;
    procedure FormKeyDown(Sender: TObject; var Key: Word; var KeyChar: WideChar;
      Shift: TShiftState);
    procedure FormCreate(Sender: TObject);
    procedure FormClick(Sender: TObject);
  private
    FSplashMode: Boolean;
    timSplash: TTimer;
    procedure SplashTimer(Sender: TObject);
  public
    procedure ShowAsSplash(ADurationMs: Integer);
  end;

var
  fAbout: TfAbout;

implementation

uses
  App_Ops;

{$R *.fmx}

//***************************************************************************
//
// OPERATION : Fill the version label when the About form is created.
//
// I/P       : Sender : TObject - The form being created.
//
// O/P       : None
//
//***************************************************************************
procedure TfAbout.FormCreate(Sender: TObject);
begin
  FSplashMode := False;
  lVersion.Text := 'Version ' + GetApplicationVersion(FALSE);

  // TForm has no OnClick in FMX; click the panel (and pass hits through).
  Label1.HitTest := False;
  Label2.HitTest := False;
  lVersion.HitTest := False;
  Image1.HitTest := False;
  Panel1.OnClick := FormClick;

  timSplash := TTimer.Create(Self);
  timSplash.Enabled := False;
  timSplash.OnTimer := SplashTimer;
end; // FormCreate

//***************************************************************************
//
// OPERATION : Close the About form on any key, as before.
//
// I/P       : Sender : TObject - The form.
//
//             Key, KeyChar, Shift - Standard FMX key arguments.
//
// O/P       : None
//
//***************************************************************************
procedure TfAbout.FormKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: WideChar; Shift: TShiftState);
begin
  Close;
end; // FormKeyDown

//***************************************************************************
//
// OPERATION : Dismiss the startup splash early when the panel is clicked.
//
// I/P       : Sender : TObject - The form.
//
// O/P       : None
//
//***************************************************************************
procedure TfAbout.FormClick(Sender: TObject);
begin
  if FSplashMode then
  begin
    Close;
  end; // if
end; // FormClick

//***************************************************************************
//
// OPERATION : Close the startup splash when the display interval elapses.
//
// I/P       : Sender : TObject - The splash timer.
//
// O/P       : None
//
//***************************************************************************
procedure TfAbout.SplashTimer(Sender: TObject);
begin
  timSplash.Enabled := False;
  if FSplashMode then
  begin
    Close;
  end; // if
end; // SplashTimer

//***************************************************************************
//
// OPERATION : Show About as a startup splash that closes after ADurationMs
//             (or earlier if the user clicks or presses a key).
//
// I/P       : ADurationMs : Integer - How long to keep the splash visible.
//
// O/P       : None
//
//***************************************************************************
procedure TfAbout.ShowAsSplash(ADurationMs: Integer);
begin
  FSplashMode := True;
  if ADurationMs < 1 then
  begin
    ADurationMs := 3000;
  end; // if
  timSplash.Interval := ADurationMs;
  timSplash.Enabled := True;
  try
    ShowModal;
  finally
    timSplash.Enabled := False;
    FSplashMode := False;
  end; // try
end; // ShowAsSplash

end.