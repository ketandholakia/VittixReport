unit Vittix.Report.PrintMapping;

{
  Vittix.Report.PrintMapping
  ==========================
  GAP-005 / P3 — the single destination-rectangle mapping for printer output.

  Before this unit, each printer path computed its destination rectangle
  independently, and the only aspect-preserving implementation was private to
  Vittix.Report.Export.PDF (with its "fit" mode unreachable dead code).

  `prsFullStretch` reproduces the previous behaviour EXACTLY
  (`Rect(0, 0, ADeviceWidth, ADeviceHeight)`), so adopting this unit changes no
  printed geometry. `prsFitPreserveAspectCentered` is available for an explicit,
  separately-approved behaviour change; it is not used by any default path.

  The mapping functions are pure: no globals, no device access, no side effects,
  so they can be verified without a printer. The print job options (page range,
  copies, collate) follow the same split: ResolvePrintPages and
  NormalizePrintCopies are pure; only ApplyPrintJobOptions/RestorePrintJobOptions
  touch the global TPrinter.
}

interface

uses
  SysUtils,
  Types;

type
  TReportPrintScaleMode = (
    { Stretch the page to fill the device rectangle. Current default everywhere. }
    prsFullStretch,
    { Fit the page inside the device rectangle, preserving aspect, centred. }
    prsFitPreserveAspectCentered
  );

type
  { Print job options (slice 1): page range, copies, collate. FromPage/ToPage are
    1-based and inclusive; 0 means "open ended". }
  { Slice 2 adds PrinterName and Duplex. Zero/empty means "leave the printer as
    it is", so a record that was only zero-initialised is the default job. }
  TPrintDuplex = (pdDefault, pdSimplex, pdLongEdge, pdShortEdge);

  TPrintJobOptions = record
    FromPage: Integer;
    ToPage: Integer;
    Copies: Integer;
    Collate: Boolean;
    /// <summary>Printer to use, by name (case-insensitive). Empty = the current
    /// printer. An unknown name raises EReportPrintJob before anything prints.</summary>
    PrinterName: string;
    /// <summary>pdDefault leaves the printer's own duplex setting alone.</summary>
    Duplex: TPrintDuplex;
  end;

function DefaultPrintJobOptions: TPrintJobOptions;
function ResolvePrintPages(APageCount: Integer;
  const AOptions: TPrintJobOptions): TArray<Integer>;
function NormalizePrintCopies(ACopies: Integer): Integer;

{ Printer-device side of the job options. Kept apart from the pure functions
  above: these touch the global TPrinter. Apply before Printer.BeginDoc and
  Restore in a finally so a failed job never leaves copies/collate changed for
  the next job in the host application. }
type
  EReportPrintJob = class(Exception);

  { The printer operations the job options need. The real implementation wraps
    the global TPrinter; tests supply a recording fake. }
  IPrintJobDevice = interface
    function GetPrinterNames: TArray<string>;
    function GetPrinterIndex: Integer;
    procedure SetPrinterIndex(AIndex: Integer);
    function GetCopies: Integer;
    procedure SetCopies(AValue: Integer);
    procedure SetCollate(AValue: Boolean);
    function SupportsDuplex: Boolean;
    function GetDuplex: Integer;
    procedure SetDuplex(AValue: Integer);
  end;

  TPrintJobDeviceState = record
    Copies: Integer;
    Valid: Boolean;          // copies/collate were changed
    PrinterChanged: Boolean;
    PrinterIndex: Integer;
    DuplexChanged: Boolean;
    Duplex: Integer;
  end;

/// <summary>dmDuplex value for a duplex choice (DMDUP_SIMPLEX=1, VERTICAL=2 for
/// long edge, HORIZONTAL=3 for short edge); 0 for pdDefault.</summary>
function DuplexToDevMode(ADuplex: TPrintDuplex): Integer;

/// <summary>Index of a printer by name (case-insensitive, trimmed); -1 when the
/// name is empty or unknown.</summary>
function FindPrinterIndex(const ANames: TArray<string>; const AName: string): Integer;

function ApplyPrintJobOptionsTo(const ADevice: IPrintJobDevice;
  const AOptions: TPrintJobOptions): TPrintJobDeviceState;
procedure RestorePrintJobOptionsTo(const ADevice: IPrintJobDevice;
  const AState: TPrintJobDeviceState);

function ApplyPrintJobOptions(const AOptions: TPrintJobOptions): TPrintJobDeviceState;
procedure RestorePrintJobOptions(const AState: TPrintJobDeviceState);

{ Destination rectangle for one page (APageWidth x APageHeight) on a device
  surface of ADeviceWidth x ADeviceHeight.

  Degenerate input never raises: a non-positive device size or (in fit mode) a
  non-positive page size falls back to the full device rectangle. }
function CalculatePrintDestRect(
  APageWidth, APageHeight, ADeviceWidth, ADeviceHeight: Integer;
  AMode: TReportPrintScaleMode = prsFullStretch): TRect;

{ True when a page and the destination device differ by more than ATolerance in
  either dimension.

  Extracted so the "output may be scaled" decision is a pure, testable function
  instead of living inline in a printer path. Callers REPORT the result; they
  must not block on it (see Vittix.Report.Export.PDF: the previous modal dialog
  was removed because it hung non-interactive export). }
function IsPrintSizeMismatch(
  APageWidth, APageHeight, ADeviceWidth, ADeviceHeight, ATolerance: Integer): Boolean;

implementation

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
{$IFDEF FPC}
  WinSpool,
  Vittix.Compat.Printers,
{$ELSE}
  Winapi.WinSpool,
  Printers,
{$ENDIF}
  Math;

function DefaultPrintJobOptions: TPrintJobOptions;
begin
  Result.FromPage := 0;
  Result.ToPage := 0;
  Result.Copies := 1;
  Result.Collate := False;
  Result.PrinterName := '';
  Result.Duplex := pdDefault;
end;

function DuplexToDevMode(ADuplex: TPrintDuplex): Integer;
begin
  case ADuplex of
    pdSimplex:   Result := DMDUP_SIMPLEX;
    pdLongEdge:  Result := DMDUP_VERTICAL;
    pdShortEdge: Result := DMDUP_HORIZONTAL;
  else
    Result := 0;
  end;
end;

function FindPrinterIndex(const ANames: TArray<string>; const AName: string): Integer;
var
  I: Integer;
  Wanted: string;
begin
  Result := -1;
  Wanted := Trim(AName);
  if Wanted = '' then Exit;
  for I := 0 to High(ANames) do
    if SameText(Trim(ANames[I]), Wanted) then
      Exit(I);
end;


function ResolvePrintPages(APageCount: Integer;
  const AOptions: TPrintJobOptions): TArray<Integer>;
var
  First, Last, I: Integer;
begin
  Result := nil;
  if APageCount <= 0 then Exit;
  First := AOptions.FromPage;
  if First < 1 then First := 1;
  Last := AOptions.ToPage;
  if (Last < 1) or (Last > APageCount) then Last := APageCount;
  if First > Last then Exit;
  SetLength(Result, Last - First + 1);
  for I := First to Last do
    Result[I - First] := I - 1;
end;

function NormalizePrintCopies(ACopies: Integer): Integer;
begin
  if ACopies < 1 then Result := 1 else Result := ACopies;
end;

procedure SetDeviceCollate(ACollate: Boolean);
var
  Device, Driver, Port: array[0..255] of Char;
  hDMode: THandle;
  DM: PDeviceMode;
begin
  Printer.GetPrinter(Device, Driver, Port, hDMode);
  if hDMode = 0 then Exit;
  DM := GlobalLock(hDMode);
  if DM = nil then Exit;
  try
    DM^.dmFields := DM^.dmFields or DM_COLLATE;
    if ACollate then
      DM^.dmCollate := DMCOLLATE_TRUE
    else
      DM^.dmCollate := DMCOLLATE_FALSE;
  finally
    GlobalUnlock(hDMode);
  end;
  Printer.SetPrinter(Device, Driver, Port, hDMode);
end;

type
  { The real device: the global TPrinter. }
  TVclPrintDevice = class(TInterfacedObject, IPrintJobDevice)
  public
    function GetPrinterNames: TArray<string>;
    function GetPrinterIndex: Integer;
    procedure SetPrinterIndex(AIndex: Integer);
    function GetCopies: Integer;
    procedure SetCopies(AValue: Integer);
    procedure SetCollate(AValue: Boolean);
    function SupportsDuplex: Boolean;
    function GetDuplex: Integer;
    procedure SetDuplex(AValue: Integer);
  end;

function TVclPrintDevice.GetPrinterNames: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Printer.Printers.Count);
  for I := 0 to High(Result) do
    Result[I] := Printer.Printers[I];
end;

function TVclPrintDevice.GetPrinterIndex: Integer;
begin
  Result := Printer.PrinterIndex;
end;

procedure TVclPrintDevice.SetPrinterIndex(AIndex: Integer);
begin
  Printer.PrinterIndex := AIndex;
end;

function TVclPrintDevice.GetCopies: Integer;
begin
  Result := Printer.Copies;
end;

procedure TVclPrintDevice.SetCopies(AValue: Integer);
begin
  Printer.Copies := AValue;
end;

procedure TVclPrintDevice.SetCollate(AValue: Boolean);
begin
  SetDeviceCollate(AValue);
end;

function TVclPrintDevice.SupportsDuplex: Boolean;
var
  Device, Driver, Port: array[0..255] of Char;
  hDMode: THandle;
begin
  Printer.GetPrinter(Device, Driver, Port, hDMode);
  Result := DeviceCapabilities(Device, Port, DC_DUPLEX, nil, nil) = 1;
end;

function TVclPrintDevice.GetDuplex: Integer;
var
  Device, Driver, Port: array[0..255] of Char;
  hDMode: THandle;
  DM: PDeviceMode;
begin
  Result := 0;
  Printer.GetPrinter(Device, Driver, Port, hDMode);
  if hDMode = 0 then Exit;
  DM := GlobalLock(hDMode);
  if DM = nil then Exit;
  try
    if (DM^.dmFields and DM_DUPLEX) <> 0 then
      Result := DM^.dmDuplex;
  finally
    GlobalUnlock(hDMode);
  end;
end;

procedure TVclPrintDevice.SetDuplex(AValue: Integer);
var
  Device, Driver, Port: array[0..255] of Char;
  hDMode: THandle;
  DM: PDeviceMode;
begin
  Printer.GetPrinter(Device, Driver, Port, hDMode);
  if hDMode = 0 then Exit;
  DM := GlobalLock(hDMode);
  if DM = nil then Exit;
  try
    DM^.dmFields := DM^.dmFields or DM_DUPLEX;
    DM^.dmDuplex := AValue;
  finally
    GlobalUnlock(hDMode);
  end;
  Printer.SetPrinter(Device, Driver, Port, hDMode);
end;

function ApplyPrintJobOptionsTo(const ADevice: IPrintJobDevice;
  const AOptions: TPrintJobOptions): TPrintJobDeviceState;
var
  Copies, Idx, Mode: Integer;
  WantPrinter, WantCopies: Boolean;
  Names: TArray<string>;
begin
  Result := Default(TPrintJobDeviceState);
  Copies := NormalizePrintCopies(AOptions.Copies);
  WantPrinter := Trim(AOptions.PrinterName) <> '';
  WantCopies := (Copies <> 1) or AOptions.Collate;
  Mode := DuplexToDevMode(AOptions.Duplex);
  // Nothing to change for the default job: leave the printer untouched so the
  // no-options path behaves exactly as before (and works with no printer).
  if not (WantPrinter or WantCopies or (Mode > 0)) then Exit;

  Names := ADevice.GetPrinterNames;
  Idx := -1;
  if WantPrinter then
  begin
    Idx := FindPrinterIndex(Names, AOptions.PrinterName);
    if Idx < 0 then
      raise EReportPrintJob.CreateFmt('Printer "%s" was not found.',
        [Trim(AOptions.PrinterName)]);
  end;
  if Length(Names) = 0 then Exit; // BeginDoc raises the clear error

  try
    if WantPrinter and (Idx <> ADevice.GetPrinterIndex) then
    begin
      Result.PrinterIndex := ADevice.GetPrinterIndex;
      Result.PrinterChanged := True;
      ADevice.SetPrinterIndex(Idx);
    end;
    if WantCopies then
    begin
      Result.Copies := ADevice.GetCopies;
      Result.Valid := True;
      ADevice.SetCollate(AOptions.Collate);
      ADevice.SetCopies(Copies);
    end;
    // Only on printers that report duplex support: failing a job over a
    // missing duplex unit would be worse than printing single-sided.
    if (Mode > 0) and ADevice.SupportsDuplex then
    begin
      Result.Duplex := ADevice.GetDuplex;
      Result.DuplexChanged := True;
      ADevice.SetDuplex(Mode);
    end;
  except
    RestorePrintJobOptionsTo(ADevice, Result);
    raise;
  end;
end;

procedure RestorePrintJobOptionsTo(const ADevice: IPrintJobDevice;
  const AState: TPrintJobDeviceState);
begin
  // Best effort, in reverse order: the device settings belong to the job's
  // printer, so they are reverted before the printer is switched back. A
  // failing step never masks the original print error or skips the next one.
  if AState.DuplexChanged then
    try ADevice.SetDuplex(AState.Duplex); except end;
  if AState.Valid then
    try
      ADevice.SetCollate(False);
      ADevice.SetCopies(AState.Copies);
    except
    end;
  if AState.PrinterChanged then
    try ADevice.SetPrinterIndex(AState.PrinterIndex); except end;
end;

function ApplyPrintJobOptions(const AOptions: TPrintJobOptions): TPrintJobDeviceState;
begin
  Result := ApplyPrintJobOptionsTo(TVclPrintDevice.Create, AOptions);
end;

procedure RestorePrintJobOptions(const AState: TPrintJobDeviceState);
begin
  RestorePrintJobOptionsTo(TVclPrintDevice.Create, AState);
end;


function CalculatePrintDestRect(
  APageWidth, APageHeight, ADeviceWidth, ADeviceHeight: Integer;
  AMode: TReportPrintScaleMode): TRect;
var
  Scale: Double;
  W, H, X, Y: Integer;
begin
  case AMode of
    prsFitPreserveAspectCentered:
      begin
        if (APageWidth <= 0) or (APageHeight <= 0) or
           (ADeviceWidth <= 0) or (ADeviceHeight <= 0) then
        begin
          Result := Rect(0, 0, ADeviceWidth, ADeviceHeight);
          Exit;
        end;

        Scale := ADeviceWidth / APageWidth;
        if (ADeviceHeight / APageHeight) < Scale then
          Scale := ADeviceHeight / APageHeight;

        W := Round(APageWidth * Scale);
        H := Round(APageHeight * Scale);
        X := (ADeviceWidth - W) div 2;
        Y := (ADeviceHeight - H) div 2;
        Result := Rect(X, Y, X + W, Y + H);
      end;
  else
    // Current default: exact previous behaviour, page size is ignored.
    Result := Rect(0, 0, ADeviceWidth, ADeviceHeight);
  end;
end;

function IsPrintSizeMismatch(
  APageWidth, APageHeight, ADeviceWidth, ADeviceHeight, ATolerance: Integer): Boolean;
begin
  Result := (Abs(APageWidth - ADeviceWidth) > ATolerance) or
            (Abs(APageHeight - ADeviceHeight) > ATolerance);
end;

end.
