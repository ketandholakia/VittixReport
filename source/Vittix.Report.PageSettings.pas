unit Vittix.Report.PageSettings;

{
  Vittix.Report.PageSettings
  ==========================
  Value object that describes a report page's physical properties.

  Design notes
  ------------
  • All dimensions are in pixels at 96 DPI (the WinAPI default).
  • TReportModel owns one TReportPageSettings instance.
  • TReportEngine reads page dimensions from this object only — the
    hard-coded 793/1122 constants in the engine are gone.
  • Persisted to/from JSON by TReportSerializer alongside the model.

  Pre-defined paper sizes (96 DPI)
  ---------------------------------
    A4 Portrait  793 × 1122
    A4 Landscape 1122 × 793
    Letter       816 × 1056  (8.5 × 11 in @ 96 DPI)
    Legal        816 × 1344  (8.5 × 14 in @ 96 DPI)
}

interface

uses
  Classes;   // TPersistent

type
  TReportPaperSize = (
    psA4,           // ISO 210 × 297 mm
    psLetter,       // US 8.5 × 11 in
    psLegal,        // US 8.5 × 14 in
    psA3,           // ISO 297 × 420 mm
    psCustom        // pick arbitrary Width/Height
  );

  TReportOrientation = (
    orPortrait,
    orLandscape
  );

  TReportMargins = record
    Left, Top, Right, Bottom: Integer; // pixels
    class function Default: TReportMargins; static;
  end;

  TReportPageSettings = class(TPersistent)
  private
    FPaperSize: TReportPaperSize;
    FOrientation: TReportOrientation;
    FMargins: TReportMargins;
    FCustomWidth: Integer;
    FCustomHeight: Integer;
    FColumnCount: Integer;
    FColumnGap: Integer;

    procedure ApplyPreset;
    procedure SetColumnCount(const V: Integer);
    procedure SetColumnGap(const V: Integer);
    procedure SetPaperSize(const V: TReportPaperSize);
    procedure SetOrientation(const V: TReportOrientation);
    function GetPageWidth: Integer;
    function GetPageHeight: Integer;
    function GetContentWidth: Integer;
    function GetContentHeight: Integer;
    function GetColumnWidth: Integer;
  public
    constructor Create;

    procedure AssignTo(Dest: TPersistent); override;

    { Computed read-only geometry }
    property PageWidth:     Integer read GetPageWidth;
    property PageHeight:    Integer read GetPageHeight;
    property ContentWidth:  Integer read GetContentWidth;   // page - left - right margin
    property ContentHeight: Integer read GetContentHeight;  // page - top - bottom margin
    property ColumnWidth:   Integer read GetColumnWidth;    // content width of one column

  published
    property PaperSize: TReportPaperSize
      read FPaperSize write SetPaperSize default psA4;

    property Orientation: TReportOrientation
      read FOrientation write SetOrientation default orPortrait;

{$IFDEF FPC}
  public // FPC cannot publish a record property
{$ENDIF}
    property Margins: TReportMargins
      read FMargins write FMargins;
{$IFDEF FPC}
  published
{$ENDIF}

    { Only meaningful when PaperSize = psCustom }
    property CustomWidth:  Integer read FCustomWidth  write FCustomWidth  default 793;
    property CustomHeight: Integer read FCustomHeight write FCustomHeight default 1122;

    { Columns that data rows, detail rows, group and column headers and group
      footers flow through, down then across. 1 (the default) is a plain
      report. Only the report's page settings are used, not a band's. }
    property ColumnCount: Integer read FColumnCount write SetColumnCount default 1;
    { Space between columns, in page units. Used when ColumnCount > 1. }
    property ColumnGap: Integer read FColumnGap write SetColumnGap default 16;
  end;

implementation

// ---------------------------------------------------------------------------
// TReportMargins
// ---------------------------------------------------------------------------

class function TReportMargins.Default: TReportMargins;
begin
  Result.Left   := 40;
  Result.Top    := 40;
  Result.Right  := 40;
  Result.Bottom := 40;
end;

// ---------------------------------------------------------------------------
// Paper presets at 96 DPI — portrait dimensions; landscape swaps W/H.
// ---------------------------------------------------------------------------

type
  TPaperPreset = record W, H: Integer; end;

const
  PRESETS: array[TReportPaperSize] of TPaperPreset = (
    (W: 793;  H: 1122),  // A4
    (W: 816;  H: 1056),  // Letter
    (W: 816;  H: 1344),  // Legal
    (W: 1122; H: 1587),  // A3
    (W: 793;  H: 1122)   // Custom — seed values; overridden by CustomWidth/Height
  );

// ---------------------------------------------------------------------------
// TReportPageSettings
// ---------------------------------------------------------------------------

constructor TReportPageSettings.Create;
begin
  inherited;
  FPaperSize    := psA4;
  FOrientation  := orPortrait;
  FMargins      := TReportMargins.Default;
  FCustomWidth  := 793;
  FCustomHeight := 1122;
  FColumnCount  := 1;
  FColumnGap    := 16;
end;

function TReportPageSettings.GetColumnWidth: Integer;
begin
  Result := ContentWidth;
  if FColumnCount > 1 then
    Result := (Result - (FColumnCount - 1) * FColumnGap) div FColumnCount;
end;

procedure TReportPageSettings.SetColumnCount(const V: Integer);
begin
  FColumnCount := V;
  if FColumnCount < 1 then
    FColumnCount := 1
  else if FColumnCount > 20 then
    FColumnCount := 20;
end;

procedure TReportPageSettings.SetColumnGap(const V: Integer);
begin
  FColumnGap := V;
  if FColumnGap < 0 then
    FColumnGap := 0;
end;

procedure TReportPageSettings.AssignTo(Dest: TPersistent);
var D: TReportPageSettings;
begin
  if Dest is TReportPageSettings then
  begin
    D := TReportPageSettings(Dest);
    D.FPaperSize    := FPaperSize;
    D.FOrientation  := FOrientation;
    D.FMargins      := FMargins;
    D.FCustomWidth  := FCustomWidth;
    D.FCustomHeight := FCustomHeight;
    D.FColumnCount  := FColumnCount;
    D.FColumnGap    := FColumnGap;
  end
  else
    inherited;
end;

procedure TReportPageSettings.ApplyPreset;
begin
  // Nothing to mutate — geometry is computed on the fly in the property getters.
end;

procedure TReportPageSettings.SetPaperSize(const V: TReportPaperSize);
begin
  FPaperSize := V;
  ApplyPreset;
end;

procedure TReportPageSettings.SetOrientation(const V: TReportOrientation);
begin
  FOrientation := V;
end;

function TReportPageSettings.GetPageWidth: Integer;
var W, H: Integer;
begin
  if FPaperSize = psCustom then
  begin
    W := FCustomWidth;
    H := FCustomHeight;
  end
  else
  begin
    W := PRESETS[FPaperSize].W;
    H := PRESETS[FPaperSize].H;
  end;

  if FOrientation = orLandscape then
    Result := H
  else
    Result := W;
end;

function TReportPageSettings.GetPageHeight: Integer;
var W, H: Integer;
begin
  if FPaperSize = psCustom then
  begin
    W := FCustomWidth;
    H := FCustomHeight;
  end
  else
  begin
    W := PRESETS[FPaperSize].W;
    H := PRESETS[FPaperSize].H;
  end;

  if FOrientation = orLandscape then
    Result := W
  else
    Result := H;
end;

function TReportPageSettings.GetContentWidth: Integer;
begin
  Result := PageWidth - FMargins.Left - FMargins.Right;
end;

function TReportPageSettings.GetContentHeight: Integer;
begin
  Result := PageHeight - FMargins.Top - FMargins.Bottom;
end;

end.
