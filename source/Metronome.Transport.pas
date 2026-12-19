{*******************************************************************************
  Unit: Metronome.Transport

  A simple metronome. The click is a short sound generated in memory (no audio
  file needed) and played on a background thread that schedules each beat from
  the high-resolution performance counter, so the beat does not drift or wobble
  with the user interface.

  TMetronomeTransport wires the engine to a set of controls supplied by the
  host form: play and stop buttons, tempo -/+ buttons, a tempo slider and a
  read-out. Windows only (uses PlaySound).
*******************************************************************************}
unit Metronome.Transport;

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs,
  FMX.Types, FMX.Controls, FMX.StdCtrls;

const
  METRONOME_MIN_TEMPO = 20;
  METRONOME_MAX_TEMPO = 300;
  METRONOME_DEFAULT_TEMPO = 100;

type
  TMetronomeThread = class(TThread)
  private
    FTempo: Integer;
    FWav: TBytes;
    FWake: TEvent;
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create(const AWav: TBytes; const ATempo: Integer);
    destructor Destroy; override;
    property Tempo: Integer read FTempo write FTempo;
  end;

  TMetronomeTransport = class(TComponent)
  private
    FPlay: TButton;
    FStop: TButton;
    FMinus: TButton;
    FPlus: TButton;
    FSlider: TTrackBar;
    FTempoLabel: TLabel;
    FThread: TMetronomeThread;
    FClickWav: TBytes;
    FTempo: Integer;
    FUpdatingUI: Boolean;
    procedure SetTempo(const AValue: Integer);
    procedure SetButtons;
    procedure PlayClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure MinusClick(Sender: TObject);
    procedure PlusClick(Sender: TObject);
    procedure SliderChange(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; APlay, AStop, AMinus,
      APlus: TButton; ASlider: TTrackBar; ATempoLabel: TLabel); reintroduce;
    destructor Destroy; override;
    procedure Start;
    procedure Stop;
    procedure Toggle;
    function IsRunning: Boolean;
    property Tempo: Integer read FTempo write SetTempo;
  end;

implementation

uses
  System.Math,
  Winapi.Windows, Winapi.MMSystem;

const
  CClickSampleRate = 44100;
  CClickMs = 35;
  CClickFreqHz = 1200;

//***************************************************************************
//
// OPERATION : Build a short in-memory WAV file containing a woodblock-style
//             click: a decaying tone with one overtone.
//
// I/P       : None
//
// O/P       : TBytes - A complete 16-bit mono PCM WAV file.
//
//***************************************************************************
function BuildClickWav: TBytes;
type
  TWavHeader = packed record
    RiffId: array[0..3] of AnsiChar;
    RiffSize: Cardinal;
    WaveId: array[0..3] of AnsiChar;
    FmtId: array[0..3] of AnsiChar;
    FmtSize: Cardinal;
    AudioFormat: Word;
    Channels: Word;
    SampleRate: Cardinal;
    ByteRate: Cardinal;
    BlockAlign: Word;
    BitsPerSample: Word;
    DataId: array[0..3] of AnsiChar;
    DataSize: Cardinal;
  end;

var
  header: TWavHeader;
  sampleCount: Integer;
  i: Integer;
  t: Double;
  envelope: Double;
  value: Double;
  sample: SmallInt;

begin
  sampleCount := (CClickSampleRate * CClickMs) div 1000;

  header.RiffId := 'RIFF';
  header.RiffSize := SizeOf(TWavHeader) - 8 + Cardinal(sampleCount * 2);
  header.WaveId := 'WAVE';
  header.FmtId := 'fmt ';
  header.FmtSize := 16;
  header.AudioFormat := 1;
  header.Channels := 1;
  header.SampleRate := CClickSampleRate;
  header.ByteRate := CClickSampleRate * 2;
  header.BlockAlign := 2;
  header.BitsPerSample := 16;
  header.DataId := 'data';
  header.DataSize := Cardinal(sampleCount * 2);

  SetLength(Result, SizeOf(TWavHeader) + sampleCount * 2);
  Move(header, Result[0], SizeOf(TWavHeader));

  for i := 0 to sampleCount - 1 do
  begin
    t := i / CClickSampleRate;
    envelope := Exp(-t / 0.006);
    value := (Sin(2 * Pi * CClickFreqHz * t) +
      0.5 * Sin(2 * Pi * CClickFreqHz * 2 * t)) / 1.5;
    sample := SmallInt(Round(value * envelope * 0.9 * 32767));
    Move(sample, Result[SizeOf(TWavHeader) + i * 2], 2);
  end; // for
end; // BuildClickWav

{ TMetronomeThread }

//***************************************************************************
//
// OPERATION : Create the (suspended) beat thread.
//
// I/P       : AWav : TBytes - The click sound to play on each beat.
//
//             ATempo : Integer - Beats per minute.
//
// O/P       : None
//
//***************************************************************************
constructor TMetronomeThread.Create(const AWav: TBytes;
  const ATempo: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FWav := AWav;
  FTempo := ATempo;
  FWake := TEvent.Create(nil, True, False, '');
end; // Create

//***************************************************************************
//
// OPERATION : Release the wake-up event.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
destructor TMetronomeThread.Destroy;
begin
  FreeAndNil(FWake);
  inherited Destroy;
end; // Destroy

//***************************************************************************
//
// OPERATION : Wake the thread so it can stop promptly when terminated.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeThread.TerminatedSet;
begin
  inherited TerminatedSet;
  FWake.SetEvent;
end; // TerminatedSet

//***************************************************************************
//
// OPERATION : Play a click on every beat until terminated.
//
//             Each beat is timed from the previous beat's scheduled time (not
//             the time it actually played), so timing errors do not
//             accumulate. The tempo is re-read while waiting, so a tempo
//             change takes effect within about 20 ms, even at slow tempos.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeThread.Execute;
var
  freq: Int64;
  lastClick: Int64;
  target: Int64;
  now: Int64;
  interval: Int64;
  waitMs: Int64;
  tempo: Integer;

begin
  timeBeginPeriod(1);
  try
    QueryPerformanceFrequency(freq);
    QueryPerformanceCounter(now);

    tempo := Max(FTempo, METRONOME_MIN_TEMPO);
    // Start so that the first click is due immediately.
    lastClick := now - (freq * 60) div tempo;

    while not Terminated do
    begin
      tempo := Max(FTempo, METRONOME_MIN_TEMPO);
      interval := (freq * 60) div tempo;
      target := lastClick + interval;
      QueryPerformanceCounter(now);

      if now >= target then
      begin
        PlaySound(PChar(@FWav[0]), 0,
          SND_MEMORY or SND_ASYNC or SND_NODEFAULT);
        if (now - target) > interval then
        begin
          // Fell badly behind (system stall); resynchronise.
          lastClick := now;
        end // if
        else
        begin
          lastClick := target;
        end; // else
      end // if
      else
      begin
        waitMs := ((target - now) * 1000) div freq;
        if waitMs > 3 then
        begin
          FWake.WaitFor(Cardinal(Min(waitMs - 2, 20)));
        end; // if
        // Within about 3 ms of the beat: loop round and spin for accuracy.
      end; // else
    end; // while
  finally
    PlaySound(nil, 0, 0);
    timeEndPeriod(1);
  end; // try
end; // Execute

{ TMetronomeTransport }

//***************************************************************************
//
// OPERATION : Create the metronome and attach it to the host's controls.
//
//             The transport takes over the OnClick / OnChange events of the
//             supplied controls. The slider is configured for 20..300 bpm.
//
// I/P       : AOwner : TComponent - Owner (normally the host form).
//
//             APlay, AStop : TButton - Start and stop buttons.
//
//             AMinus, APlus : TButton - Tempo down / up by 1 bpm.
//
//             ASlider : TTrackBar - Tempo slider.
//
//             ATempoLabel : TLabel - Tempo read-out.
//
// O/P       : None
//
//***************************************************************************
constructor TMetronomeTransport.Create(AOwner: TComponent; APlay, AStop,
  AMinus, APlus: TButton; ASlider: TTrackBar; ATempoLabel: TLabel);
begin
  inherited Create(AOwner);
  FPlay := APlay;
  FStop := AStop;
  FMinus := AMinus;
  FPlus := APlus;
  FSlider := ASlider;
  FTempoLabel := ATempoLabel;
  FClickWav := BuildClickWav;
  FThread := nil;
  FUpdatingUI := False;

  FSlider.Min := METRONOME_MIN_TEMPO;
  FSlider.Max := METRONOME_MAX_TEMPO;
  FSlider.Frequency := 1;
  FSlider.SmallChange := 1;

  FPlay.OnClick := PlayClick;
  FStop.OnClick := StopClick;
  FMinus.OnClick := MinusClick;
  FPlus.OnClick := PlusClick;
  FSlider.OnChange := SliderChange;

  SetTempo(METRONOME_DEFAULT_TEMPO);
  SetButtons;
end; // Create

//***************************************************************************
//
// OPERATION : Stop the metronome and detach from the controls.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
destructor TMetronomeTransport.Destroy;
begin
  FPlay.OnClick := nil;
  FStop.OnClick := nil;
  FMinus.OnClick := nil;
  FPlus.OnClick := nil;
  FSlider.OnChange := nil;
  Stop;
  inherited Destroy;
end; // Destroy

//***************************************************************************
//
// OPERATION : Set the tempo (clamped to 20..300 bpm), and update the slider,
//             read-out and, when running, the beat thread.
//
// I/P       : AValue : Integer - Beats per minute.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.SetTempo(const AValue: Integer);
begin
  FTempo := EnsureRange(AValue, METRONOME_MIN_TEMPO, METRONOME_MAX_TEMPO);

  FUpdatingUI := True;
  try
    FSlider.Value := FTempo;
    FTempoLabel.Text := IntToStr(FTempo) + ' bpm';
  finally
    FUpdatingUI := False;
  end; // try

  if FThread <> nil then
  begin
    FThread.Tempo := FTempo;
  end; // if
end; // SetTempo

//***************************************************************************
//
// OPERATION : Enable the start button when stopped and the stop button when
//             running.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.SetButtons;
begin
  FPlay.Enabled := not IsRunning;
  FStop.Enabled := IsRunning;
end; // SetButtons

//***************************************************************************
//
// OPERATION : Start clicking at the current tempo (no effect if running).
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.Start;
begin
  if IsRunning then
  begin
    Exit;
  end; // if

  FThread := TMetronomeThread.Create(FClickWav, FTempo);
  FThread.Start;
  SetButtons;
end; // Start

//***************************************************************************
//
// OPERATION : Stop clicking (no effect if stopped).
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.Stop;
begin
  if FThread <> nil then
  begin
    FThread.Terminate;
    FThread.WaitFor;
    FreeAndNil(FThread);
  end; // if
  SetButtons;
end; // Stop

//***************************************************************************
//
// OPERATION : Start the metronome if stopped, otherwise stop it.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.Toggle;
begin
  if IsRunning then
  begin
    Stop;
  end // if
  else
  begin
    Start;
  end; // else
end; // Toggle

//***************************************************************************
//
// OPERATION : Report whether the metronome is clicking.
//
// I/P       : None
//
// O/P       : Boolean
//
//***************************************************************************
function TMetronomeTransport.IsRunning: Boolean;
begin
  Result := FThread <> nil;
end; // IsRunning

//***************************************************************************
//
// OPERATION : Start button handler.
//
// I/P       : Sender : TObject - The button.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.PlayClick(Sender: TObject);
begin
  Start;
end; // PlayClick

//***************************************************************************
//
// OPERATION : Stop button handler.
//
// I/P       : Sender : TObject - The button.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.StopClick(Sender: TObject);
begin
  Stop;
end; // StopClick

//***************************************************************************
//
// OPERATION : Slow the tempo by 1 bpm.
//
// I/P       : Sender : TObject - The minus button.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.MinusClick(Sender: TObject);
begin
  SetTempo(FTempo - 1);
end; // MinusClick

//***************************************************************************
//
// OPERATION : Speed up the tempo by 1 bpm.
//
// I/P       : Sender : TObject - The plus button.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.PlusClick(Sender: TObject);
begin
  SetTempo(FTempo + 1);
end; // PlusClick

//***************************************************************************
//
// OPERATION : Follow the slider when the user drags it.
//
// I/P       : Sender : TObject - The slider.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.SliderChange(Sender: TObject);
begin
  if FUpdatingUI then
  begin
    Exit;
  end; // if

  SetTempo(Round(FSlider.Value));
end; // SliderChange

end. // Metronome.Transport
