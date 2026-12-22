{*******************************************************************************
  Unit: Audio.Transport

  Audio transport logic (play/pause, stop, from start, repeat, position bar and
  time read-out) that drives a set of controls supplied by the host form, such
  as the play-audio tool bar on the main form. It mirrors PlayAudio.Form, but
  loads a file without starting it.
*******************************************************************************}
unit Audio.Transport;

interface

uses
  System.SysUtils, System.Classes,
  FMX.Types, FMX.Controls, FMX.StdCtrls, FMX.Media;

type
  TAudioTransportState = (
    atsStopped,
    atsPaused,
    atsPlaying
  );

  TAudioTransport = class(TComponent)
  private
    FPlayer: TMediaPlayer;
    FPosition: TTrackBar;
    FTimeLabel: TLabel;
    FInformation: TButton;
    FPlayPause: TButton;
    FStop: TButton;
    FFromStart: TButton;
    FRepeat: TSpeedButton;
    FTimer: TTimer;
    FFilePath: string;
    FUpdatingUI: Boolean;
    FOnInformation: TNotifyEvent;
    procedure SetButtons(const AState: TAudioTransportState);
    procedure ResetTransport;
    procedure UpdateProgressUI;
    function FormatMediaTime(const ATime: Int64): string;
    function HasMedia: Boolean;
    procedure TimerTick(Sender: TObject);
    procedure PositionChange(Sender: TObject);
    procedure InformationClick(Sender: TObject);
    procedure PlayPauseClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure FromStartClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; APlayer: TMediaPlayer;
      APosition: TTrackBar; ATimeLabel: TLabel; AInformation, APlayPause,
      AStop, AFromStart: TButton; ARepeat: TSpeedButton); reintroduce;
    destructor Destroy; override;
    function LoadFile(const AFilePath: string): Boolean;
    procedure Unload;
    procedure TogglePlayPause;
    function IsPlaying: Boolean;
    // Raised by the information button; the host knows which audio row is
    // loaded, so it shows the details.
    property OnInformation: TNotifyEvent read FOnInformation
      write FOnInformation;
  end;

implementation

uses
  System.IOUtils,
  FMX.Dialogs,
  Character_Ops;

const
  CTimerIntervalMs = 100;

//***************************************************************************
//
// OPERATION : Create the transport and attach it to the host's controls.
//
//             The transport takes over the OnClick / OnChange events of the
//             supplied buttons and track bar, and creates its own timer.
//
// I/P       : AOwner : TComponent - Owner (normally the host form).
//
//             APlayer : TMediaPlayer - The media player to drive.
//
//             APosition : TTrackBar - Position bar.
//
//             ATimeLabel : TLabel - Elapsed / total time read-out.
//
//             AInformation : TButton - Audio details button (raises
//             OnInformation).
//
//             APlayPause, AStop, AFromStart : TButton - Transport buttons.
//
//             ARepeat : TSpeedButton - Repeat toggle (StaysPressed).
//
// O/P       : None
//
//***************************************************************************
constructor TAudioTransport.Create(AOwner: TComponent; APlayer: TMediaPlayer;
  APosition: TTrackBar; ATimeLabel: TLabel; AInformation, APlayPause,
  AStop, AFromStart: TButton; ARepeat: TSpeedButton);
begin
  inherited Create(AOwner);
  FPlayer := APlayer;
  FPosition := APosition;
  FTimeLabel := ATimeLabel;
  FInformation := AInformation;
  FPlayPause := APlayPause;
  FStop := AStop;
  FFromStart := AFromStart;
  FRepeat := ARepeat;
  FFilePath := '';
  FUpdatingUI := False;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := CTimerIntervalMs;
  FTimer.OnTimer := TimerTick;

  FInformation.OnClick := InformationClick;
  FPlayPause.OnClick := PlayPauseClick;
  FStop.OnClick := StopClick;
  FFromStart.OnClick := FromStartClick;
  FPosition.OnChange := PositionChange;
  FRepeat.StaysPressed := True;

  ResetTransport;
  SetButtons(atsStopped);
end; // Create

//***************************************************************************
//
// OPERATION : Stop playback and detach from the controls.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
destructor TAudioTransport.Destroy;
begin
  FTimer.Enabled := False;
  FInformation.OnClick := nil;
  FPlayPause.OnClick := nil;
  FStop.OnClick := nil;
  FFromStart.OnClick := nil;
  FPosition.OnChange := nil;
  try
    ResetTransport;
  except
    // Ignore shutdown races while the host form is being destroyed.
  end; // try
  inherited Destroy;
end; // Destroy

//***************************************************************************
//
// OPERATION : Set the buttons for the given transport state.
//
// I/P       : AState : TAudioTransportState - Stopped, paused or playing.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.SetButtons(const AState: TAudioTransportState);
begin
  case AState of
    atsPaused, atsStopped:
    begin
      FPlayPause.Text := CHAR_FA_PLAY;
      FStop.Enabled := False;
      FFromStart.Enabled := True;
    end; // atsPaused, atsStopped

    atsPlaying:
    begin
      FPlayPause.Text := CHAR_FA_PAUSE;
      FStop.Enabled := True;
      FFromStart.Enabled := False;
    end; // atsPlaying
  end; // case
end; // SetButtons

//***************************************************************************
//
// OPERATION : Format a media timestamp as m:ss (or h:mm:ss when needed).
//
// I/P       : ATime : Int64 - TMediaPlayer time in 100 ns units.
//
// O/P       : string - Display text.
//
//***************************************************************************
function TAudioTransport.FormatMediaTime(const ATime: Int64): string;
var
  totalSec: Int64;
  h, m, s: Int64;

begin
  if ATime <= 0 then
  begin
    Result := '0:00';
    Exit;
  end; // if

  totalSec := ATime div MediaTimeScale;
  h := totalSec div 3600;
  m := (totalSec div 60) mod 60;
  s := totalSec mod 60;

  if h > 0 then
  begin
    Result := Format('%d:%.2d:%.2d', [h, m, s]);
  end // if
  else
  begin
    Result := Format('%d:%.2d', [m, s]);
  end; // else
end; // FormatMediaTime

//***************************************************************************
//
// OPERATION : Report whether the media player has a loaded media object.
//
// I/P       : None
//
// O/P       : Boolean
//
//***************************************************************************
function TAudioTransport.HasMedia: Boolean;
begin
  Result := (FPlayer.Media <> nil);
end; // HasMedia

//***************************************************************************
//
// OPERATION : Stop playback, clear the file, and reset the bar and label.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.ResetTransport;
begin
  FTimer.Enabled := False;
  if FPlayer.State = TMediaState.Playing then
  begin
    FPlayer.Stop;
  end; // if

  try
    FPlayer.Clear;
  except
    // Some platforms reject Clear when empty
  end; // try

  FUpdatingUI := True;
  try
    FPosition.Value := 0;
    FPosition.Max := 1;
    FTimeLabel.Text := '0:00 / 0:00';
  finally
    FUpdatingUI := False;
  end; // try
end; // ResetTransport

//***************************************************************************
//
// OPERATION : Refresh the position bar and time label from the player, and
//             handle the end of the file (stop, or restart when Repeat is
//             pressed).
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.UpdateProgressUI;
var
  cur: Int64;
  dur: Int64;

begin
  if not HasMedia then
  begin
    Exit;
  end; // if

  dur := FPlayer.Duration;
  cur := FPlayer.CurrentTime;
  if dur <= 0 then
  begin
    dur := 1;
  end; // if

  FUpdatingUI := True;
  try
    FPosition.Max := dur;
    FPosition.Value := cur;
    FTimeLabel.Text := FormatMediaTime(cur) + ' / ' + FormatMediaTime(dur);
  finally
    FUpdatingUI := False;
  end; // try

  if (FPlayer.State <> TMediaState.Playing) and (cur >= dur) and
     (FPlayer.Duration > 0) then
  begin
    FTimer.Enabled := False;
    SetButtons(atsStopped);

    if FRepeat.IsPressed then
    begin
      FPlayer.CurrentTime := 0;
      TogglePlayPause;
    end; // if
  end; // if
end; // UpdateProgressUI

//***************************************************************************
//
// OPERATION : Load an audio file ready to play, without starting it.
//
// I/P       : AFilePath : string - Full path of the audio file.
//
// O/P       : Boolean - True when the file was opened.
//
//***************************************************************************
function TAudioTransport.LoadFile(const AFilePath: string): Boolean;
begin
  Result := False;
  ResetTransport;
  SetButtons(atsStopped);
  FFilePath := '';

  if not TFile.Exists(AFilePath) then
  begin
    ShowMessage('File not found: ' + AFilePath);
    Exit;
  end; // if

  FPlayer.FileName := AFilePath;
  if not HasMedia then
  begin
    ShowMessage('Unable to open audio file:' + sLineBreak + AFilePath);
    Exit;
  end; // if

  FFilePath := AFilePath;
  FUpdatingUI := True;
  try
    FPosition.Min := 0;
    FPosition.Max := FPlayer.Duration;
    if FPosition.Max <= 0 then
    begin
      FPosition.Max := 1;
    end; // if
    FPosition.Value := 0;
    FTimeLabel.Text := '0:00 / ' + FormatMediaTime(FPlayer.Duration);
  finally
    FUpdatingUI := False;
  end; // try

  Result := True;
end; // LoadFile

//***************************************************************************
//
// OPERATION : Stop playback and unload the current file.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.Unload;
begin
  ResetTransport;
  SetButtons(atsStopped);
  FFilePath := '';
end; // Unload

//***************************************************************************
//
// OPERATION : Report whether audio is currently playing.
//
// I/P       : None
//
// O/P       : Boolean
//
//***************************************************************************
function TAudioTransport.IsPlaying: Boolean;
begin
  Result := FPlayer.State = TMediaState.Playing;
end; // IsPlaying

//***************************************************************************
//
// OPERATION : Pause when playing, otherwise start or resume from the current
//             position (restarting from the beginning at the end of the file).
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.TogglePlayPause;
begin
  if FPlayer.State = TMediaState.Playing then
  begin
    FPlayer.Stop;
    FTimer.Enabled := False;
    UpdateProgressUI;
    SetButtons(atsPaused);
    Exit;
  end; // if

  if not HasMedia then
  begin
    if FFilePath = '' then
    begin
      Exit;
    end; // if
    FPlayer.FileName := FFilePath;
    if not HasMedia then
    begin
      Exit;
    end; // if
  end; // if

  if FPlayer.CurrentTime >= FPlayer.Duration then
  begin
    FPlayer.CurrentTime := 0;
  end; // if
  FPlayer.Play;
  FTimer.Enabled := True;
  SetButtons(atsPlaying);
end; // TogglePlayPause

//***************************************************************************
//
// OPERATION : Keep the position bar and time label in sync while playing.
//
// I/P       : Sender : TObject - The timer.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.TimerTick(Sender: TObject);
begin
  UpdateProgressUI;
end; // TimerTick

//***************************************************************************
//
// OPERATION : Seek when the user moves the position bar (not when the timer
//             updates it).
//
// I/P       : Sender : TObject - The position bar.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.PositionChange(Sender: TObject);
begin
  if FUpdatingUI or (not HasMedia) then
  begin
    Exit;
  end; // if

  FPlayer.CurrentTime := Round(FPosition.Value);
  FTimeLabel.Text := FormatMediaTime(FPlayer.CurrentTime) + ' / ' +
    FormatMediaTime(FPlayer.Duration);
end; // PositionChange

//***************************************************************************
//
// OPERATION : Play/pause button handler.
//
// I/P       : Sender : TObject - The button.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.PlayPauseClick(Sender: TObject);
begin
  TogglePlayPause;
end; // PlayPauseClick

//***************************************************************************
//
// OPERATION : Information button handler: pass the request to the host,
//             which shows the details of the loaded audio row.
//
// I/P       : Sender : TObject - The information button.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.InformationClick(Sender: TObject);
begin
  if Assigned(FOnInformation) then
  begin
    FOnInformation(Self);
  end; // if
end; // InformationClick

//***************************************************************************
//
// OPERATION : Stop and rewind to the start of the file.
//
// I/P       : Sender : TObject - The stop button.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.StopClick(Sender: TObject);
begin
  if not HasMedia then
  begin
    Exit;
  end; // if

  FPlayer.Stop;
  FPlayer.CurrentTime := 0;
  FTimer.Enabled := False;
  SetButtons(atsStopped);
  UpdateProgressUI;
end; // StopClick

//***************************************************************************
//
// OPERATION : Rewind to the start of the file without changing play state.
//
// I/P       : Sender : TObject - The from-start button.
//
// O/P       : None
//
//***************************************************************************
procedure TAudioTransport.FromStartClick(Sender: TObject);
begin
  if not HasMedia then
  begin
    Exit;
  end; // if

  FPlayer.CurrentTime := 0;
  UpdateProgressUI;
end; // FromStartClick

end. // Audio.Transport
