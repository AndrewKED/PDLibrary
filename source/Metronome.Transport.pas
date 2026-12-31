{*******************************************************************************
  Unit: Metronome.Transport

  A simple metronome. The click is a short sound generated in memory (no audio
  file needed). A background thread keeps one wave-out stream open and fills
  its buffers with silence, mixing the click in at the exact sample where each
  beat falls. The sound card's clock therefore sets the tempo, so the beat
  does not drift or wobble with the user interface or the thread scheduler,
  and the audio device is not reopened for every click (which is slow on
  some tablets).

  Optionally the first of every X beats is a stress beat, sounded as a bass
  drum instead of the click. While a stress beat is defined (X >= 2) and the
  metronome is playing, a change of tempo waits until that next stress beat,
  so the current bar finishes at the old speed and the new bar starts at the
  new one.

  TMetronomeTransport wires the engine to a set of controls supplied by the
  host form: play and stop buttons, tempo -/+ buttons, a tempo slider, a
  read-out and a stress-beat spin box. Windows only (uses the waveOut API).
*******************************************************************************}
unit Metronome.Transport;

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs,
  Winapi.MMSystem,
  FMX.Types, FMX.Controls, FMX.StdCtrls, FMX.SpinBox;

const
  METRONOME_MIN_TEMPO = 20;
  METRONOME_MAX_TEMPO = 300;
  METRONOME_DEFAULT_TEMPO = 100;

  // Stress the first of every X beats; 1 means no stress beat.
  METRONOME_MIN_STRESS = 1;
  METRONOME_MAX_STRESS = 16;
  METRONOME_DEFAULT_STRESS = 1;

  // About 23 ms per buffer; six queued gives the driver ~140 ms of slack.
  METRONOME_BUFFER_COUNT = 6;
  METRONOME_BUFFER_SAMPLES = 1024;

// Pick a metronome speed out of free text such as '96', '96 bpm' or
// '6/8 at 96'. False when the text holds no usable number.
function TryParseTempo(const AText: string; out ABpm: Integer): Boolean;

type
  TMetronomeThread = class(TThread)
  private
    // Written by the UI thread, read by the beat thread. FLock covers a
    // tempo or stress change that must wait for the next stress beat.
    FLock: TCriticalSection;
    FTempo: Integer;
    FStressEvery: Integer;
    FPendingTempo: Integer;
    FPendingStress: Integer;
    FAppliedStressEvery: Integer;
    FClick: TArray<SmallInt>;
    FStress: TArray<SmallInt>;
    FWake: TEvent;
    // The driver writes to these while they are queued, so they must stay
    // at fixed addresses for the life of the stream.
    FHeaders: array[0..METRONOME_BUFFER_COUNT - 1] of TWaveHdr;
    FBuffers: array[0..METRONOME_BUFFER_COUNT - 1] of TArray<SmallInt>;
    FSamplePos: Int64;
    FLastBeat: Double;
    FBeatCount: Int64;
    FClickPos: Integer;
    FStressPos: Integer;
    procedure FillBuffer(var ABuffer: TArray<SmallInt>);
    procedure SetTempo(const AValue: Integer);
    procedure SetStressEvery(const AValue: Integer);
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create(const AClick, AStress: TArray<SmallInt>;
      const ATempo, AStressEvery: Integer);
    destructor Destroy; override;
    property Tempo: Integer read FTempo write SetTempo;
    property StressEvery: Integer read FStressEvery write SetStressEvery;
  end;

  TMetronomeTransport = class(TComponent)
  private
    FPlay: TButton;
    FStop: TButton;
    FMinus: TButton;
    FPlus: TButton;
    FSlider: TTrackBar;
    FTempoLabel: TLabel;
    FStressBox: TSpinBox;
    FThread: TMetronomeThread;
    FClick: TArray<SmallInt>;
    FStress: TArray<SmallInt>;
    FTempo: Integer;
    FStressEvery: Integer;
    FUpdatingUI: Boolean;
    procedure SetTempo(const AValue: Integer);
    procedure SetStressEvery(const AValue: Integer);
    procedure StressChange(Sender: TObject);
    procedure SetButtons;
    procedure PlayClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure MinusClick(Sender: TObject);
    procedure PlusClick(Sender: TObject);
    procedure SliderChange(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; APlay, AStop, AMinus,
      APlus: TButton; ASlider: TTrackBar; ATempoLabel: TLabel;
      AStressBox: TSpinBox); reintroduce;
    destructor Destroy; override;
    procedure Start;
    procedure Stop;
    procedure Toggle;
    function IsRunning: Boolean;
    property Tempo: Integer read FTempo write SetTempo;
    property StressEvery: Integer read FStressEvery write SetStressEvery;
  end;

implementation

uses
  System.Math,
  Winapi.Windows,
  FMX.EditBox;

const
  CClickSampleRate = 44100;
  CClickMs = 35;
  CClickFreqHz = 1200;
  CStressMs = 250;
  CStressStartHz = 160;
  CStressEndHz = 55;

//***************************************************************************
//
// OPERATION : Pick a metronome speed out of a score's free-text tempo.
//
//             The text is scanned for runs of digits; the first run whose
//             value lies within the metronome's range (20..300 bpm) is
//             used. Numbers outside the range are skipped, so the "6" in
//             "6/8 at 96" is ignored. A range such as "100-120" gives its
//             first figure.
//
// I/P       : AText : string - The tempo as typed, e.g. '96', '96 bpm'.
//
// O/P       : Boolean - True when a usable number was found.
//
//             ABpm : Integer - The speed; 0 when none was found.
//
//***************************************************************************
function TryParseTempo(const AText: string; out ABpm: Integer): Boolean;
var
  i: Integer;
  value: Integer;
  inNumber: Boolean;

begin
  Result := False;
  ABpm := 0;
  value := 0;
  inNumber := False;

  // The extra trailing step closes a number that runs to the end of the text.
  for i := 1 to Length(AText) + 1 do
  begin
    if (i <= Length(AText)) and CharInSet(AText[i], ['0'..'9']) then
    begin
      if value < 100000 then
      begin
        value := value * 10 + Ord(AText[i]) - Ord('0');
      end; // if
      inNumber := True;
    end // if
    else
    begin
      if inNumber and (value >= METRONOME_MIN_TEMPO) and
         (value <= METRONOME_MAX_TEMPO) then
      begin
        ABpm := value;
        Result := True;
        Exit;
      end; // if
      value := 0;
      inNumber := False;
    end; // else
  end; // for
end; // TryParseTempo

//***************************************************************************
//
// OPERATION : Build the samples of a short woodblock-style click: a decaying
//             tone with one overtone.
//
// I/P       : None
//
// O/P       : TArray<SmallInt> - 16-bit mono samples at CClickSampleRate.
//
//***************************************************************************
function BuildClickSamples: TArray<SmallInt>;
var
  sampleCount: Integer;
  i: Integer;
  t: Double;
  envelope: Double;
  value: Double;

begin
  sampleCount := (CClickSampleRate * CClickMs) div 1000;
  SetLength(Result, sampleCount);

  for i := 0 to sampleCount - 1 do
  begin
    t := i / CClickSampleRate;
    envelope := Exp(-t / 0.006);
    value := (Sin(2 * Pi * CClickFreqHz * t) +
      0.5 * Sin(2 * Pi * CClickFreqHz * 2 * t)) / 1.5;
    Result[i] := SmallInt(Round(value * envelope * 0.9 * 32767));
  end; // for
end; // BuildClickSamples

//***************************************************************************
//
// OPERATION : Build the samples of the stress beat: a bass drum.
//
//             The body is a tone sweeping quickly down from about 160 Hz to
//             55 Hz, with its second harmonic added so that it is still
//             heard on small tablet speakers that cannot reproduce deep bass.
//             A short beater "knock" (a high tone plus noise, decaying in a
//             few milliseconds) gives it a clear attack.
//
// I/P       : None
//
// O/P       : TArray<SmallInt> - 16-bit mono samples at CClickSampleRate.
//
//***************************************************************************
function BuildStressSamples: TArray<SmallInt>;
var
  sampleCount: Integer;
  i: Integer;
  t: Double;
  freq: Double;
  phase: Double;
  body: Double;
  knock: Double;
  value: Double;
  seed: Cardinal;
  noise: Double;

begin
  sampleCount := (CClickSampleRate * CStressMs) div 1000;
  SetLength(Result, sampleCount);

  phase := 0;
  seed := 12345;
  for i := 0 to sampleCount - 1 do
  begin
    t := i / CClickSampleRate;
    freq := CStressEndHz + (CStressStartHz - CStressEndHz) * Exp(-t / 0.03);
    phase := phase + 2 * Pi * freq / CClickSampleRate;
    body := (Sin(phase) + 0.35 * Sin(2 * phase)) / 1.35 * Exp(-t / 0.09);

    // Int64 arithmetic and the mask keep this safe with overflow checks on.
    seed := (Int64(seed) * 1103515245 + 12345) and $7FFFFFFF;
    noise := ((seed shr 16) and $7FFF) / 16383.5 - 1.0;
    knock := (0.6 * Sin(2 * Pi * 700 * t) + 0.4 * noise) * Exp(-t / 0.004);

    value := EnsureRange(0.85 * body + 0.35 * knock, -1.0, 1.0);
    Result[i] := SmallInt(Round(value * 0.95 * 32767));
  end; // for
end; // BuildStressSamples

{ TMetronomeThread }

//***************************************************************************
//
// OPERATION : Create the (suspended) beat thread.
//
// I/P       : AClick : TArray<SmallInt> - The click to sound on each beat.
//
//             AStress : TArray<SmallInt> - The sound for a stress beat.
//
//             ATempo : Integer - Beats per minute.
//
//             AStressEvery : Integer - Stress the first of every this many
//             beats; 1 or less means no stress beat.
//
// O/P       : None
//
//***************************************************************************
constructor TMetronomeThread.Create(const AClick, AStress: TArray<SmallInt>;
  const ATempo, AStressEvery: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  Priority := tpHigher;
  FClick := AClick;
  FStress := AStress;
  FTempo := ATempo;
  FStressEvery := AStressEvery;
  FPendingTempo := 0;
  FPendingStress := 0;
  FAppliedStressEvery := AStressEvery;
  FLock := TCriticalSection.Create;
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
  FreeAndNil(FLock);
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
// OPERATION : Request a new tempo.
//
//             While a stress beat is defined, the change waits until the
//             next stress beat, so the bar in progress finishes at the old
//             speed. With no stress beat the new tempo is used from the
//             next buffer, as before. A later request replaces one that is
//             still waiting.
//
// I/P       : AValue : Integer - Beats per minute.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeThread.SetTempo(const AValue: Integer);
begin
  FLock.Enter;
  try
    if FStressEvery >= 2 then
    begin
      FPendingTempo := AValue;
    end // if
    else
    begin
      FTempo := AValue;
      FPendingTempo := 0;
    end; // else
  finally
    FLock.Leave;
  end; // try
end; // SetTempo

//***************************************************************************
//
// OPERATION : Request a new stress setting.
//
//             If a tempo change is already waiting for the next stress
//             beat, the stress change waits with it, so both take effect
//             together when the new bar starts. Otherwise the change is
//             applied straight away (the next beat becomes the stress
//             beat). Setting the stress to 1, so that no stress beat
//             remains, also applies any waiting tempo at once.
//
// I/P       : AValue : Integer - Stress the first of every this many beats;
//             1 means no stress beat.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeThread.SetStressEvery(const AValue: Integer);
begin
  FLock.Enter;
  try
    if AValue <= 1 then
    begin
      FStressEvery := AValue;
      FPendingStress := 0;
      if FPendingTempo <> 0 then
      begin
        FTempo := FPendingTempo;
        FPendingTempo := 0;
      end; // if
    end // if
    else if FPendingTempo <> 0 then
    begin
      FPendingStress := AValue;
    end // else if
    else
    begin
      FStressEvery := AValue;
      FPendingStress := 0;
    end; // else
  finally
    FLock.Leave;
  end; // try
end; // SetStressEvery

//***************************************************************************
//
// OPERATION : Fill one buffer with the next stretch of the metronome sound:
//             silence, with the click (or, on a stress beat, the bass drum)
//             starting on the sample where each beat falls.
//
//             Beats are counted in samples from the previous beat, so the
//             tempo is exact and does not drift. With no stress beat, the
//             tempo and stress setting are re-read for every buffer, so a
//             change is heard within a buffer or two. With a stress beat,
//             a waiting tempo (and any stress change waiting with it) is
//             applied on the next stress beat, which starts the new bar at
//             the new speed. After a big tempo change the next beat could
//             already be in the past; it is then played straight away and
//             timing restarts from there. When the stress setting changes
//             immediately, the next beat becomes the stress beat.
//
//             The two sounds are mixed, so a bass drum still ringing when
//             the next click starts is not cut off.
//
// I/P       : ABuffer : TArray<SmallInt> - The buffer to fill (its length
//             is the number of samples written).
//
// O/P       : ABuffer - The filled buffer.
//
//***************************************************************************
procedure TMetronomeThread.FillBuffer(var ABuffer: TArray<SmallInt>);
var
  samplesPerBeat: Double;
  stressEvery: Integer;
  tempo: Integer;
  isStress: Boolean;
  settingsWaiting: Boolean;
  i: Integer;
  mixed: Integer;

begin
  FLock.Enter;
  try
    tempo := FTempo;
    stressEvery := FStressEvery;
  finally
    FLock.Leave;
  end; // try

  samplesPerBeat := (CClickSampleRate * 60.0) /
                    Max(tempo, METRONOME_MIN_TEMPO);
  if stressEvery <> FAppliedStressEvery then
  begin
    FAppliedStressEvery := stressEvery;
    FBeatCount := 0;
  end; // if

  for i := 0 to High(ABuffer) do
  begin
    if FSamplePos >= FLastBeat + samplesPerBeat then
    begin
      FLastBeat := FLastBeat + samplesPerBeat;
      if FSamplePos - FLastBeat >= samplesPerBeat then
      begin
        FLastBeat := FSamplePos;
      end; // if

      isStress := (stressEvery > 1) and ((FBeatCount mod stressEvery) = 0);

      // The bar in progress has finished: take on a waiting tempo, and a
      // waiting stress setting, as this stress beat starts the new bar.
      // Re-read under the lock, because the request may have arrived after
      // this buffer started.
      settingsWaiting := False;
      if isStress then
      begin
        FLock.Enter;
        try
          settingsWaiting := (FPendingTempo <> 0) or (FPendingStress <> 0);
        finally
          FLock.Leave;
        end; // try
      end; // if

      if settingsWaiting then
      begin
        FLock.Enter;
        try
          if FPendingTempo <> 0 then
          begin
            FTempo := FPendingTempo;
            FPendingTempo := 0;
          end; // if
          if FPendingStress <> 0 then
          begin
            FStressEvery := FPendingStress;
            FPendingStress := 0;
          end; // if
          tempo := FTempo;
          stressEvery := FStressEvery;
        finally
          FLock.Leave;
        end; // try

        samplesPerBeat := (CClickSampleRate * 60.0) /
                          Max(tempo, METRONOME_MIN_TEMPO);
        FAppliedStressEvery := stressEvery;
        FBeatCount := 0;
        isStress := stressEvery > 1;
      end; // if

      if isStress then
      begin
        FStressPos := 0;
      end // if
      else
      begin
        FClickPos := 0;
      end; // else
      Inc(FBeatCount);
    end; // if

    mixed := 0;
    if FClickPos < Length(FClick) then
    begin
      mixed := mixed + FClick[FClickPos];
      Inc(FClickPos);
    end; // if
    if FStressPos < Length(FStress) then
    begin
      mixed := mixed + FStress[FStressPos];
      Inc(FStressPos);
    end; // if
    ABuffer[i] := SmallInt(EnsureRange(mixed, Low(SmallInt), High(SmallInt)));
    Inc(FSamplePos);
  end; // for
end; // FillBuffer

//***************************************************************************
//
// OPERATION : Stream the metronome sound until terminated.
//
//             Opens the default wave-out device once and keeps a ring of
//             buffers queued on it. The device signals FWake each time it
//             finishes a buffer; that buffer is refilled and queued again.
//             If no audio device can be opened the thread simply ends and
//             nothing is heard.
//
// I/P       : None
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeThread.Execute;
var
  format: TWaveFormatEx;
  waveOut: HWAVEOUT;
  i: Integer;
  nextIndex: Integer;

begin
  FillChar(format, SizeOf(format), 0);
  format.wFormatTag := WAVE_FORMAT_PCM;
  format.nChannels := 1;
  format.nSamplesPerSec := CClickSampleRate;
  format.wBitsPerSample := 16;
  format.nBlockAlign := SizeOf(SmallInt);
  format.nAvgBytesPerSec := CClickSampleRate * SizeOf(SmallInt);
  format.cbSize := 0;

  if waveOutOpen(@waveOut, WAVE_MAPPER, @format, DWORD_PTR(FWake.Handle), 0,
                 CALLBACK_EVENT) <> MMSYSERR_NOERROR then
  begin
    Exit;
  end; // if

  try
    FSamplePos := 0;
    FBeatCount := 0;
    FClickPos := Length(FClick);
    FStressPos := Length(FStress);
    // Start so that the first click falls on the very first sample.
    FLastBeat := -(CClickSampleRate * 60.0) /
                 Max(FTempo, METRONOME_MIN_TEMPO);

    for i := 0 to METRONOME_BUFFER_COUNT - 1 do
    begin
      SetLength(FBuffers[i], METRONOME_BUFFER_SAMPLES);
      FillChar(FHeaders[i], SizeOf(TWaveHdr), 0);
      FHeaders[i].lpData := @FBuffers[i][0];
      FHeaders[i].dwBufferLength := METRONOME_BUFFER_SAMPLES *
                                    SizeOf(SmallInt);
      waveOutPrepareHeader(waveOut, @FHeaders[i], SizeOf(TWaveHdr));
      FillBuffer(FBuffers[i]);
      waveOutWrite(waveOut, @FHeaders[i], SizeOf(TWaveHdr));
    end; // for

    // Buffers finish in the order they were queued.
    nextIndex := 0;
    while not Terminated do
    begin
      FWake.WaitFor(100);
      FWake.ResetEvent;
      while (not Terminated) and
            ((FHeaders[nextIndex].dwFlags and WHDR_DONE) <> 0) do
      begin
        FillBuffer(FBuffers[nextIndex]);
        waveOutWrite(waveOut, @FHeaders[nextIndex], SizeOf(TWaveHdr));
        nextIndex := (nextIndex + 1) mod METRONOME_BUFFER_COUNT;
      end; // while
    end; // while
  finally
    waveOutReset(waveOut);
    for i := 0 to METRONOME_BUFFER_COUNT - 1 do
    begin
      if (FHeaders[i].dwFlags and WHDR_PREPARED) <> 0 then
      begin
        waveOutUnprepareHeader(waveOut, @FHeaders[i], SizeOf(TWaveHdr));
      end; // if
    end; // for
    waveOutClose(waveOut);
  end; // try
end; // Execute

{ TMetronomeTransport }

//***************************************************************************
//
// OPERATION : Create the metronome and attach it to the host's controls.
//
//             The transport takes over the OnClick / OnChange events of the
//             supplied controls. The slider is configured for 20..300 bpm
//             and the stress spin box for 1..16 beats.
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
//             AStressBox : TSpinBox - Stress the first of every this many
//             beats (1 = no stress beat).
//
// O/P       : None
//
//***************************************************************************
constructor TMetronomeTransport.Create(AOwner: TComponent; APlay, AStop,
  AMinus, APlus: TButton; ASlider: TTrackBar; ATempoLabel: TLabel;
  AStressBox: TSpinBox);
begin
  inherited Create(AOwner);
  FPlay := APlay;
  FStop := AStop;
  FMinus := AMinus;
  FPlus := APlus;
  FSlider := ASlider;
  FTempoLabel := ATempoLabel;
  FStressBox := AStressBox;
  FClick := BuildClickSamples;
  FStress := BuildStressSamples;
  FThread := nil;
  FUpdatingUI := False;

  FSlider.Min := METRONOME_MIN_TEMPO;
  FSlider.Max := METRONOME_MAX_TEMPO;
  FSlider.Frequency := 1;
  FSlider.SmallChange := 1;

  FStressBox.Min := METRONOME_MIN_STRESS;
  FStressBox.Max := METRONOME_MAX_STRESS;
  FStressBox.Increment := 1;

  FPlay.OnClick := PlayClick;
  FStop.OnClick := StopClick;
  FMinus.OnClick := MinusClick;
  FPlus.OnClick := PlusClick;
  FSlider.OnChange := SliderChange;
  FStressBox.OnChange := StressChange;

  SetTempo(METRONOME_DEFAULT_TEMPO);
  SetStressEvery(METRONOME_DEFAULT_STRESS);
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
  FStressBox.OnChange := nil;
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
// OPERATION : Set how often the stress beat sounds (clamped to 1..16), and
//             update the spin box and, when running, the beat thread.
//
// I/P       : AValue : Integer - Stress the first of every this many beats;
//             1 means no stress beat.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.SetStressEvery(const AValue: Integer);
begin
  FStressEvery := EnsureRange(AValue, METRONOME_MIN_STRESS,
                              METRONOME_MAX_STRESS);

  FUpdatingUI := True;
  try
    FStressBox.Value := FStressEvery;
  finally
    FUpdatingUI := False;
  end; // try

  if FThread <> nil then
  begin
    FThread.StressEvery := FStressEvery;
  end; // if
end; // SetStressEvery

//***************************************************************************
//
// OPERATION : Follow the stress spin box when the user changes it.
//
// I/P       : Sender : TObject - The spin box.
//
// O/P       : None
//
//***************************************************************************
procedure TMetronomeTransport.StressChange(Sender: TObject);
begin
  if FUpdatingUI then
  begin
    Exit;
  end; // if

  SetStressEvery(Round(FStressBox.Value));
end; // StressChange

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

  FThread := TMetronomeThread.Create(FClick, FStress, FTempo, FStressEvery);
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
