unit Vittix.Report.Objects.Barcode;

interface

uses
  System.UITypes, System.Classes,
  System.Math,
  System.SysUtils,
  System.Variants,
  System.Types,
  System.Generics.Collections,
  Data.DB,
  Vcl.Graphics,
  QlpIQrCode,
  QlpQrCode,
  QlpIQrSegment,
  QlpQrSegment,
  QlpQRCodeGenLibTypes,
  Vittix.Report.Objects,
  Vittix.Report.Context,
  Vittix.Report.Expressions,
  Vittix.Report.Utils;

type
  TReportBarcodeSymbology = (bsLegacy, bsCode39, bsCode128, bsEAN13, bsQR,
    bsEAN8, bsUPCA, bsITF14, bsUPCE, bsCode93, bsCode93Full);

  { QR error correction level. Ordinals are persisted numerically — do not
    reorder. }
  TReportQRErrorCorrection = (qrLow, qrMedium, qrQuartile, qrHigh);

  { 2D module matrix for matrix symbologies (QR). Row-major; Dark[Y * Size + X]
    is True when the module at column X, row Y is dark.  Mask is the QR
    pattern number (0..7) chosen by the encoder; Version the QR version. }
  TBarcodeModuleMatrix = record
    Size: Integer;
    Version: Integer;
    Mask: Integer;
    Dark: array of Boolean;
    function IsDark(AX, AY: Integer): Boolean;
  end;

  TReportBarcodeObject = class(TReportObject)
  private
    FValue: string;
    FDataField: string;
    FSymbology: TReportBarcodeSymbology;
    FErrorCorrection: TReportQRErrorCorrection;
    FShowText: Boolean;
    FBearerBar: Boolean;
    FBarColor: TColor;
    FBackgroundColor: TColor;
  public
    constructor Create; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    procedure CaptureExportCommands(const Context: TExpressionContext;
      const ASink: IReportExportCaptureSink); override;
    class function DisplayName: string; override;
  published
    property Value: string read FValue write FValue;
    property DataField: string read FDataField write FDataField;
    { DP-21: new objects default to the scannable Code39 symbology.  Loading
      keeps a document's stored value; documents without an explicit
      'Symbology' key still load as bsLegacy (loader default), so existing
      report files render exactly as before. }
    property Symbology: TReportBarcodeSymbology read FSymbology write FSymbology default bsCode39;
    { QR only — ignored by the 1D symbologies. }
    property ErrorCorrection: TReportQRErrorCorrection
      read FErrorCorrection write FErrorCorrection default qrMedium;
    property ShowText: Boolean read FShowText write FShowText default True;
    { ITF-14 only: draws a bearer-bar frame around the bars (ignored for other
      symbologies). Written to the file only when True. }
    property BearerBar: Boolean read FBearerBar write FBearerBar default False;
    property BarColor: TColor read FBarColor write FBarColor default clBlack;
    property BackgroundColor: TColor read FBackgroundColor write FBackgroundColor default clWhite;
  end;

{
  Element-pattern helpers shared by the canvas draw path and the engine's
  export-command capture path.

  An "element pattern" is a string of digit characters '1'..'4' giving the
  width of each successive barcode element in modules, alternating bar and
  space, always starting with a bar.  Empty result = input invalid for the
  symbology (nothing is drawn).
}

{ Encodes AValue as a sequence of Code128 symbol values (start code, data,
  checksum; stop symbol excluded).  Characters outside ASCII 32..126 are
  dropped, mirroring the Code39 normalization convention. }
function Code128EncodeValues(const AValue: string): TArray<Byte>;

{ Returns the EAN-13 check digit (0..9) for a 12-digit string, or -1 if the
  input is not exactly 12 digits. }
function EAN13CheckDigit(const ATwelveDigits: string): Integer;

{ Check digits (0..9) for the 7-digit EAN-8 body, the 11-digit UPC-A body and
  the 13-digit ITF-14 (GTIN-14) body; -1 if the input is not exactly that many
  digits. }
function EAN8CheckDigit(const ASevenDigits: string): Integer;
function UPCACheckDigit(const AElevenDigits: string): Integer;
function ITF14CheckDigit(const AThirteenDigits: string): Integer;

{ Expands a 6-digit UPC-E body to the 11-digit UPC-A body for number system
  ANumberSystem (0 or 1); '' for any other input. }
function UPCEExpandToUPCA(const ASixDigits: string;
  ANumberSystem: Integer): string;

{ Code 93: the 9-module bar/space pattern ('1' = bar) of one of the 43
  standard characters or of '*' (start/stop); '' for anything else. }
function Code93PatternBits(AChar: Char): string;

{ ITF-14 bearer bars. Plans the four frame rectangles (top, bottom, left,
  right) around the bars for the object rectangle R and moves ABarTop /
  ABarBottom inside the frame. Returns no rectangles, and leaves ABarTop /
  ABarBottom untouched, when the elements are empty or the object is too
  small for a frame. Shared by the canvas drawer and the export capture. }
function PlanITF14Bearer(const R: TRect; AShowText: Boolean;
  const AElements: string; ADrawW: Integer;
  var ABarTop, ABarBottom: Integer): TArray<TRect>;

{ Code 93 Full ASCII: expands every character of AData (ASCII 0..127) to its
  one- or two-symbol sequence, written in the notation used by
  Code93CheckChars: a plain symbol is its own character, and the four special
  prefix symbols are a = ($), b = (%), c = (/), d = (+). '' for an empty string
  or a character above 127. }
function Code93FullAsciiExpand(const AData: string): string;

{ The two Code 93 check characters (C then K) for AData; '' when AData is
  empty or holds a character outside the 43 standard ones. }
function Code93CheckChars(const AData: string): string;

{ Encodes AValue for ASymbology as an element pattern (see above).  Supports
  bsCode128, bsEAN13, bsEAN8, bsUPCA and bsITF14; returns '' for other/invalid
  inputs. }
function EncodeBarcodeElements(ASymbology: TReportBarcodeSymbology;
  const AValue: string): string;

{ Total module count of an element pattern. }
function BarcodeElementTotalUnits(const AElements: string): Integer;

{ QR helpers ---------------------------------------------------------------- }

{ Encodes AValue (UTF-8 byte mode, automatic version and segment selection)
  as a module matrix.  Empty input yields an empty matrix (Size = 0). }
function EncodeQRMatrix(const AValue: string;
  AEcc: TReportQRErrorCorrection): TBarcodeModuleMatrix;

{
  Converts a module matrix into merged row-run rectangles fitted into the
  barcode object's drawable area, centered, with a 2-module quiet zone on
  every side.  Shared by the canvas draw path and the engine export-capture
  path so both produce identical geometry.  Returns an empty array when the
  matrix is empty.
}
function QRMatrixToRects(const AMatrix: TBarcodeModuleMatrix;
  const R: TRect; BarTop, BarBottom, DrawW: Integer): TArray<TRect>;

implementation

uses
  Vittix.Report.Export.Commands;

{$IFDEF DEBUG}
procedure DebugLogDataFieldIssue(AObj: TReportObject; const ADataField, AReason: string;
  ADataSet: TDataSet);
begin
  if not Assigned(AObj) then
    Exit;
  Vittix.Report.Utils.DebugLogDataFieldIssue(AObj.ClassName, AObj.Name, ADataField, AReason, ADataSet);
end;
{$ENDIF}

{ ================= QR matrix ================= }

function TBarcodeModuleMatrix.IsDark(AX, AY: Integer): Boolean;
begin
  Result := (AX >= 0) and (AY >= 0) and (AX < Size) and (AY < Size) and
            Dark[AY * Size + AX];
end;

function EncodeQRMatrix(const AValue: string;
  AEcc: TReportQRErrorCorrection): TBarcodeModuleMatrix;
var
  Qr: IQrCode;
  LibEcc: TQrCode.TEcc;
  Segs: TQRCodeGenLibGenericArray<IQrSegment>;
  X, Y: Integer;
begin
  Result.Size := 0;
  Result.Version := 0;
  Result.Mask := -1;
  Result.Dark := nil;
  if AValue = '' then
    Exit;

  case AEcc of
    qrLow:      LibEcc := TQrCode.TEcc.eccLow;
    qrQuartile: LibEcc := TQrCode.TEcc.eccQuartile;
    qrHigh:     LibEcc := TQrCode.TEcc.eccHigh;
  else
    LibEcc := TQrCode.TEcc.eccMedium;
  end;

  // Byte mode via UTF-8; the library picks the smallest valid version and
  // optimizes numeric/alphanumeric segments automatically.  ECC boosting
  // is disabled so the requested error correction level is honored exactly.
  Segs := TQrSegment.MakeSegments(AValue, TEncoding.UTF8);
  Qr := TQrCode.EncodeSegments(Segs, LibEcc, 1, 40, -1, False);

  Result.Size := Qr.Size;
  Result.Version := Qr.Version;
  Result.Mask := Qr.Mask;
  SetLength(Result.Dark, Result.Size * Result.Size);
  for Y := 0 to Result.Size - 1 do
    for X := 0 to Result.Size - 1 do
      Result.Dark[Y * Result.Size + X] := Qr.GetModule(X, Y);
end;

function QRMatrixToRects(const AMatrix: TBarcodeModuleMatrix;
  const R: TRect; BarTop, BarBottom, DrawW: Integer): TArray<TRect>;
var
  X, Y, RunStart, RunLen: Integer;
  AvailableW, AvailableH, TotalModules, Module, Side, Quiet: Integer;
  OriginX, OriginY, MaxX: Integer;
begin
  Result := nil;
  if AMatrix.Size <= 0 then
    Exit;

  // Square modules fitted into the available area, with a 4-module quiet
  // zone on every side (DP-21: the QR spec requires 4; the code used to
  // reserve 2, and only on the vertical axis).  Centered within the
  // drawable area.
  AvailableW := DrawW - 4;                       // existing 4px object inset
  AvailableH := Max(1, BarBottom - BarTop);
  TotalModules := AMatrix.Size + 8;              // matrix + 4-module quiet zone per side
  Module := Max(1, Min(AvailableW, AvailableH) div TotalModules);
  Side := Module * AMatrix.Size;
  Quiet := 4 * Module;
  OriginX := R.Left + 4 + (DrawW - Side) div 2;
  OriginY := BarTop + (AvailableH - Side) div 2;
  MaxX := R.Left + 4 + DrawW;

  // Merge consecutive dark modules per row into single rectangles.
  for Y := 0 to AMatrix.Size - 1 do
  begin
    X := 0;
    while X < AMatrix.Size do
    begin
      if not AMatrix.IsDark(X, Y) then
      begin
        Inc(X);
        Continue;
      end;
      RunStart := X;
      while (X < AMatrix.Size) and AMatrix.IsDark(X, Y) do
        Inc(X);
      RunLen := X - RunStart;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Rect(
        Min(OriginX + RunStart * Module + Quiet, MaxX),
        Min(OriginY + Y * Module + Quiet, BarBottom),
        Min(OriginX + (RunStart + RunLen) * Module + Quiet, MaxX),
        Min(OriginY + (Y + 1) * Module + Quiet, BarBottom));
    end;
  end;
end;

function ShouldPrintBarcodeObject(AObj: TReportObject;
  const Context: TExpressionContext): Boolean;
var
  PWResult: Variant;
begin
  Result := False;
  if not Assigned(AObj) then
    Exit;

  if not AObj.Visible then
    Exit;

  if Trim(AObj.PrintWhen) = '' then
  begin
    Result := True;
    Exit;
  end;

  try
    PWResult := TReportExpression.Evaluate(AObj.PrintWhen, Context);
  except
    Exit(False);
  end;

  if VarIsNull(PWResult) or VarIsEmpty(PWResult) then
    Exit(False);

  Result := ConditionVariantToBool(PWResult);
end;

function Code39Pattern(Ch: Char): string;
begin
  case Ch of
    '0': Result := 'nnnwwnwnn';
    '1': Result := 'wnnwnnnnw';
    '2': Result := 'nnwwnnnnw';
    '3': Result := 'wnwwnnnnn';
    '4': Result := 'nnnwwnnnw';
    '5': Result := 'wnnwwnnnn';
    '6': Result := 'nnwwwnnnn';
    '7': Result := 'nnnwnnwnw';
    '8': Result := 'wnnwnnwnn';
    '9': Result := 'nnwwnnwnn';
    'A': Result := 'wnnnnwnnw';
    'B': Result := 'nnwnnwnnw';
    'C': Result := 'wnwnnwnnn';
    'D': Result := 'nnnnwwnnw';
    'E': Result := 'wnnnwwnnn';
    'F': Result := 'nnwnwwnnn';
    'G': Result := 'nnnnnwwnw';
    'H': Result := 'wnnnnwwnn';
    'I': Result := 'nnwnnwwnn';
    'J': Result := 'nnnnwwwnn';
    'K': Result := 'wnnnnnnww';
    'L': Result := 'nnwnnnnww';
    'M': Result := 'wnwnnnnwn';
    'N': Result := 'nnnnwnnww';
    'O': Result := 'wnnnwnnwn';
    'P': Result := 'nnwnwnnwn';
    'Q': Result := 'nnnnnnwww';
    'R': Result := 'wnnnnnwwn';
    'S': Result := 'nnwnnnwwn';
    'T': Result := 'nnnnwnwwn';
    'U': Result := 'wwnnnnnnw';
    'V': Result := 'nwwnnnnnw';
    'W': Result := 'wwwnnnnnn';
    'X': Result := 'nwnnwnnnw';
    'Y': Result := 'wwnnwnnnn';
    'Z': Result := 'nwwnwnnnn';
    '-': Result := 'nwnnnnwnw';
    '.': Result := 'wwnnnnwnn';
    ' ': Result := 'nwwnnnwnn';
    '$': Result := 'nwnwnwnnn';
    '/': Result := 'nwnwnnnwn';
    '+': Result := 'nwnnnwnwn';
    '%': Result := 'nnnwnwnwn';
    '*': Result := 'nwnnwnwnn';
  else
    Result := '';
  end;
end;

function NormalizeCode39Text(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := UpCase(S[I]);
    if (Ch <> '*') and (Code39Pattern(Ch) <> '') then
      Result := Result + Ch;
  end;
  Result := '*' + Result + '*';
end;

const
  { DP-21 / M-9: quiet zones (blank margins) reserved on both sides of a
    symbol, in narrow-module units, so a scanner can lock onto the code
    edges.  QR uses exactly 4 modules per the spec; the 1D symbologies get
    the same minimum.  Both the canvas drawers and the export capture
    (TReportBarcodeObject.CaptureExportCommands) lay the bars out with this
    shared geometry since DP-31. }
  BARCODE_QUIET_UNITS = 4;

{ DP-31 / M-13: the shared bar layouts used by BOTH the canvas drawers and
  the export capture - one geometry, so the preview and the Vector PDF agree
  column for column.  (The capture used to run its own floor-unit layout
  that diverged visibly from the canvas; see the DP-21 finding.) }

function LayoutLegacyBarRects(const S: string; const R: TRect;
  BarTop, BarBottom, DrawW: Integer): TArray<TRect>;
var
  I, B, TotalSlots, CumSlots, X0, XStart, XEnd: Integer;
  Ch: Char;
begin
  SetLength(Result, 0);
  TotalSlots := Length(S) * 8;
  if TotalSlots <= 0 then
    Exit;
  Inc(TotalSlots, 2 * BARCODE_QUIET_UNITS); // DP-21: side quiet zones

  X0 := R.Left + 4;
  CumSlots := BARCODE_QUIET_UNITS;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    for B := 0 to 6 do
    begin
      XStart := X0 + Round(CumSlots * DrawW / TotalSlots);
      Inc(CumSlots);
      XEnd := X0 + Round(CumSlots * DrawW / TotalSlots);
      if ((Ord(Ch) shr B) and 1) = 1 then
      begin
        if XEnd <= XStart then
          XEnd := XStart + 1; // DP-21: bars never round to zero width
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] :=
          Rect(XStart, BarTop, Min(XEnd, X0 + DrawW), BarBottom);
      end;
      if XEnd >= X0 + DrawW then
        Exit;
    end;
    Inc(CumSlots); // inter-character gap slot
  end;
end;

procedure DrawLegacyBarcode(C: TCanvas; const S: string; const R: TRect; BarTop,
  BarBottom, DrawW: Integer);
var
  Rects: TArray<TRect>;
  I: Integer;
begin
  C.Brush.Color := C.Pen.Color;
  Rects := LayoutLegacyBarRects(S, R, BarTop, BarBottom, DrawW);
  for I := 0 to High(Rects) do
    C.FillRect(Rects[I]);
end;

function LayoutCode39BarRects(const S: string; const R: TRect;
  BarTop, BarBottom, DrawW: Integer): TArray<TRect>;
var
  Encoded, Pattern: string;
  I, J, ModuleUnits, TotalUnits, CumUnits, X0, XStart, XEnd: Integer;
begin
  SetLength(Result, 0);
  Encoded := NormalizeCode39Text(S);
  TotalUnits := 0;
  for I := 1 to Length(Encoded) do
  begin
    Pattern := Code39Pattern(Encoded[I]);
    for J := 1 to Length(Pattern) do
      if Pattern[J] = 'w' then
        Inc(TotalUnits, 3)
      else
        Inc(TotalUnits);
    if I < Length(Encoded) then
      Inc(TotalUnits);
  end;
  if TotalUnits <= 0 then
    Exit;
  Inc(TotalUnits, 2 * BARCODE_QUIET_UNITS); // DP-21: side quiet zones

  X0 := R.Left + 4;
  CumUnits := BARCODE_QUIET_UNITS;
  for I := 1 to Length(Encoded) do
  begin
    Pattern := Code39Pattern(Encoded[I]);
    for J := 1 to Length(Pattern) do
    begin
      if Pattern[J] = 'w' then
        ModuleUnits := 3
      else
        ModuleUnits := 1;
      XStart := X0 + Round(CumUnits * DrawW / TotalUnits);
      Inc(CumUnits, ModuleUnits);
      XEnd := X0 + Round(CumUnits * DrawW / TotalUnits);
      if Odd(J) then
      begin
        if XEnd <= XStart then
          XEnd := XStart + 1; // DP-21: bars never round to zero width
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] :=
          Rect(XStart, BarTop, Min(XEnd, X0 + DrawW), BarBottom);
      end;
      if XEnd >= X0 + DrawW then
        Exit;
    end;
    if I < Length(Encoded) then
      Inc(CumUnits); // inter-character gap
  end;
end;

procedure DrawCode39Barcode(C: TCanvas; const S: string; const R: TRect; BarTop,
  BarBottom, DrawW: Integer);
var
  Rects: TArray<TRect>;
  I: Integer;
begin
  C.Brush.Color := C.Pen.Color;
  Rects := LayoutCode39BarRects(S, R, BarTop, BarBottom, DrawW);
  for I := 0 to High(Rects) do
    C.FillRect(Rects[I]);
end;

{ ================= Code 128 ================= }

function Code128Pattern(AValue: Integer): string;
{
  Standard Code 128 module widths per symbol value (0..106), six elements
  each; 106 is the 7-element stop symbol.  Sum of widths = 11 (13 for stop).
}
begin
  case AValue of
    0:    Result := '212222';
    1:    Result := '222122';
    2:    Result := '222221';
    3:    Result := '121223';
    4:    Result := '121322';
    5:    Result := '131222';
    6:    Result := '122213';
    7:    Result := '122312';
    8:    Result := '132212';
    9:    Result := '221213';
    10:   Result := '221312';
    11:   Result := '231212';
    12:   Result := '112232';
    13:   Result := '122132';
    14:   Result := '122231';
    15:   Result := '113222';
    16:   Result := '123122';
    17:   Result := '123221';
    18:   Result := '223211';
    19:   Result := '221132';
    20:   Result := '221231';
    21:   Result := '213212';
    22:   Result := '223112';
    23:   Result := '312131';
    24:   Result := '311222';
    25:   Result := '321122';
    26:   Result := '321221';
    27:   Result := '312212';
    28:   Result := '322112';
    29:   Result := '322211';
    30:   Result := '212123';
    31:   Result := '212321';
    32:   Result := '232121';
    33:   Result := '111323';
    34:   Result := '131123';
    35:   Result := '131321';
    36:   Result := '112313';
    37:   Result := '132113';
    38:   Result := '132311';
    39:   Result := '211313';
    40:   Result := '231113';
    41:   Result := '231311';
    42:   Result := '112133';
    43:   Result := '112331';
    44:   Result := '132131';
    45:   Result := '113123';
    46:   Result := '113321';
    47:   Result := '133121';
    48:   Result := '313121';
    49:   Result := '211331';
    50:   Result := '231131';
    51:   Result := '213113';
    52:   Result := '213311';
    53:   Result := '213131';
    54:   Result := '311123';
    55:   Result := '311321';
    56:   Result := '331121';
    57:   Result := '312113';
    58:   Result := '312311';
    59:   Result := '332111';
    60:   Result := '314111';
    61:   Result := '221411';
    62:   Result := '431111';
    63:   Result := '111224';
    64:   Result := '111422';
    65:   Result := '121124';
    66:   Result := '121421';
    67:   Result := '141122';
    68:   Result := '141221';
    69:   Result := '112214';
    70:   Result := '112412';
    71:   Result := '122114';
    72:   Result := '122411';
    73:   Result := '142112';
    74:   Result := '142211';
    75:   Result := '241211';
    76:   Result := '221114';
    77:   Result := '413111';
    78:   Result := '241112';
    79:   Result := '134111';
    80:   Result := '111242';
    81:   Result := '121142';
    82:   Result := '121242';
    83:   Result := '114212';
    84:   Result := '124112';
    85:   Result := '124211';
    86:   Result := '411212';
    87:   Result := '421112';
    88:   Result := '421211';
    89:   Result := '212141';
    90:   Result := '214121';
    91:   Result := '412121';
    92:   Result := '111143';
    93:   Result := '111341';
    94:   Result := '131141';
    95:   Result := '114113';
    96:   Result := '114311';
    97:   Result := '411113';
    98:   Result := '411311';
    99:   Result := '113141';   { Code C }
    100:  Result := '114131';   { Code B }
    101:  Result := '311141';
    102:  Result := '411131';
    103:  Result := '211412';   { Start A }
    104:  Result := '211214';   { Start B }
    105:  Result := '211232';   { Start C }
    106:  Result := '2331112';  { Stop }
  else
    Result := '';
  end;
end;

function Code128EncodeValues(const AValue: string): TArray<Byte>;
var
  CleanText: string;
  SymbolValues: TList<Byte>;
  CharIdx, TextLen, RunLen, Pairs, PairIdx, PairValue, Checksum: Integer;
  InCodeC: Boolean;
begin
  // Keep only Code Set B supported characters (ASCII 32..126); other
  // characters are dropped, mirroring the Code39 normalization convention.
  CleanText := '';
  for CharIdx := 1 to Length(AValue) do
    if (Ord(AValue[CharIdx]) >= 32) and (Ord(AValue[CharIdx]) <= 126) then
      CleanText := CleanText + AValue[CharIdx];
  TextLen := Length(CleanText);

  SymbolValues := TList<Byte>.Create;
  try
    if TextLen = 0 then
    begin
      // Valid (if useless) empty symbol: Start B only; the checksum appended
      // below equals the start value.
      SymbolValues.Add(104);
    end
    else
    begin
      // Count the leading digit run to decide the start code set: a run of
      // at least 4 digits begins in Code C (digit-pair compaction).
      RunLen := 0;
      while (1 + RunLen <= TextLen) and
            (CleanText[1 + RunLen] >= '0') and (CleanText[1 + RunLen] <= '9') do
        RunLen := RunLen + 1;
      if RunLen >= 4 then
      begin
        SymbolValues.Add(105); // Start C
        InCodeC := True;
      end
      else
      begin
        SymbolValues.Add(104); // Start B
        InCodeC := False;
      end;

      CharIdx := 1;
      while CharIdx <= TextLen do
      begin
        // Count the digit run at CharIdx.
        RunLen := 0;
        while (CharIdx + RunLen <= TextLen) and
              (CleanText[CharIdx + RunLen] >= '0') and
              (CleanText[CharIdx + RunLen] <= '9') do
          RunLen := RunLen + 1;

        if InCodeC then
        begin
          if RunLen < 2 then
          begin
            // Not enough digits for a pair: switch back to Code B.
            SymbolValues.Add(100); // Code B
            InCodeC := False;
          end
          else
          begin
            Pairs := RunLen div 2;
            for PairIdx := 1 to Pairs do
            begin
              PairValue := (Ord(CleanText[CharIdx]) - 48) * 10 +
                           (Ord(CleanText[CharIdx + 1]) - 48);
              SymbolValues.Add(PairValue);
              CharIdx := CharIdx + 2;
            end;
            if (Pairs = 0) or (RunLen mod 2 = 1) then
            begin
              // A single digit (or an odd leftover) goes back to Code B.
              SymbolValues.Add(100); // Code B
              InCodeC := False;
            end;
          end;
        end
        else
        begin
          if RunLen >= 4 then
          begin
            SymbolValues.Add(99); // Code C
            InCodeC := True;
          end
          else
          begin
            SymbolValues.Add(Ord(CleanText[CharIdx]) - 32);
            CharIdx := CharIdx + 1;
          end;
        end;
      end;
    end;

    // Checksum: sum(start + i * value_i) mod 103.
    Checksum := 0;
    for CharIdx := 0 to SymbolValues.Count - 1 do
      if CharIdx = 0 then
        Checksum := Checksum + SymbolValues[0]
      else
        Checksum := Checksum + CharIdx * SymbolValues[CharIdx];
    SymbolValues.Add(Checksum mod 103);

    Result := SymbolValues.ToArray;
  finally
    SymbolValues.Free;
  end;
end;

{ ================= EAN-13 ================= }

function EAN13GCode(ADigit: Integer): string;
begin
  // Left "odd parity" (G) digit patterns, 7 modules each.
  case ADigit of
    0: Result := '0001101';
    1: Result := '0011001';
    2: Result := '0010011';
    3: Result := '0111101';
    4: Result := '0100011';
    5: Result := '0110001';
    6: Result := '0101111';
    7: Result := '0111011';
    8: Result := '0110111';
    9: Result := '0001011';
  else
    Result := '';
  end;
end;

function EAN13LCode(ADigit: Integer): string;
begin
  // Left "even parity" (L) digit patterns, 7 modules each.
  case ADigit of
    0: Result := '0100111';
    1: Result := '0110011';
    2: Result := '0011011';
    3: Result := '0100001';
    4: Result := '0011101';
    5: Result := '0111001';
    6: Result := '0000101';
    7: Result := '0010001';
    8: Result := '0001001';
    9: Result := '0010111';
  else
    Result := '';
  end;
end;

function EAN13RCode(ADigit: Integer): string;
begin
  // Right digit patterns, 7 modules each.
  case ADigit of
    0: Result := '1110010';
    1: Result := '1100110';
    2: Result := '1101100';
    3: Result := '1000010';
    4: Result := '1011100';
    5: Result := '1001110';
    6: Result := '1010000';
    7: Result := '1000100';
    8: Result := '1001000';
    9: Result := '1110100';
  else
    Result := '';
  end;
end;

function EAN13ParityPattern(AFirstDigit: Integer): string;
begin
  // Parity of the six left digits, selected by the first (implicit) digit.
  case AFirstDigit of
    0: Result := 'AAAAAA';
    1: Result := 'AABABB';
    2: Result := 'AABBAB';
    3: Result := 'AABBBA';
    4: Result := 'ABAABB';
    5: Result := 'ABBAAB';
    6: Result := 'ABBBAA';
    7: Result := 'ABABAB';
    8: Result := 'ABABBA';
    9: Result := 'ABBABA';
  else
    Result := '';
  end;
end;

function EAN13CheckDigit(const ATwelveDigits: string): Integer;
var
  I, Sum: Integer;
begin
  Result := -1;
  if Length(ATwelveDigits) <> 12 then
    Exit;
  Sum := 0;
  for I := 1 to 12 do
  begin
    if (ATwelveDigits[I] < '0') or (ATwelveDigits[I] > '9') then
      Exit;
    if Odd(I) then
      Inc(Sum, Ord(ATwelveDigits[I]) - 48)
    else
      Inc(Sum, 3 * (Ord(ATwelveDigits[I]) - 48));
  end;
  Result := (10 - (Sum mod 10)) mod 10;
end;

function BitsToElementPattern(const ABits: string): string;
var
  I, Run: Integer;
begin
  // Run-length encode a bit pattern ('0'/'1') into element widths 1..4,
  // starting with a bar (the input must start with '1').
  Result := '';
  Run := 0;
  for I := 1 to Length(ABits) do
  begin
    Inc(Run);
    if (I = Length(ABits)) or (ABits[I] <> ABits[I + 1]) then
    begin
      if Run > 4 then
        Exit(''); // EAN-13 never produces runs wider than 4 modules
      Result := Result + Chr(48 + Run);
      Run := 0;
    end;
  end;
end;

{ GS1 check digit for a body of AExpectedLen digits: weights 3,1,3,... from
  the RIGHT of the body, i.e. 3 on the odd positions counted from the left
  when the body length is odd (7, 11 and 13 digits all are). -1 for any other
  input. }
function GS1BodyCheckDigit(const ADigits: string; AExpectedLen: Integer): Integer;
var
  I, Sum: Integer;
begin
  Result := -1;
  if Length(ADigits) <> AExpectedLen then
    Exit;
  Sum := 0;
  for I := 1 to Length(ADigits) do
  begin
    if (ADigits[I] < '0') or (ADigits[I] > '9') then
      Exit;
    if Odd(I) then
      Inc(Sum, 3 * (Ord(ADigits[I]) - 48))
    else
      Inc(Sum, Ord(ADigits[I]) - 48);
  end;
  Result := (10 - Sum mod 10) mod 10;
end;

function EAN8CheckDigit(const ASevenDigits: string): Integer;
begin
  Result := GS1BodyCheckDigit(ASevenDigits, 7);
end;

function UPCACheckDigit(const AElevenDigits: string): Integer;
begin
  Result := GS1BodyCheckDigit(AElevenDigits, 11);
end;

function ITF14CheckDigit(const AThirteenDigits: string): Integer;
begin
  Result := GS1BodyCheckDigit(AThirteenDigits, 13);
end;

{ Returns the digits of AValue completed with its check digit, or '' when AValue
  is not all digits, is neither ABodyLen nor ABodyLen+1 long, or carries a wrong
  check digit. }
function CompleteGS1Digits(const AValue: string; ABodyLen: Integer): string;
var
  Body: string;
  Check: Integer;
begin
  Result := '';
  if (Length(AValue) <> ABodyLen) and (Length(AValue) <> ABodyLen + 1) then
    Exit;
  Body := Copy(AValue, 1, ABodyLen);
  Check := GS1BodyCheckDigit(Body, ABodyLen);
  if Check < 0 then
    Exit; // non-digit in the body
  if Length(AValue) = ABodyLen then
    Exit(Body + Chr(48 + Check));
  if (AValue[ABodyLen + 1] = Chr(48 + Check)) then
    Result := AValue;
end;

function EAN13EncodeElements(const AValue: string): string;
var
  Digits, Bits, Left: string;
  I, Check: Integer;
  Parity: string;
begin
  Result := '';
  Digits := '';
  for I := 1 to Length(AValue) do
    if (AValue[I] >= '0') and (AValue[I] <= '9') then
      Digits := Digits + AValue[I]
    else
      Exit; // non-digit input is invalid for EAN-13

  if Length(Digits) = 12 then
  begin
    Check := EAN13CheckDigit(Digits);
    Digits := Digits + Chr(48 + Check);
  end
  else if Length(Digits) = 13 then
  begin
    if EAN13CheckDigit(Copy(Digits, 1, 12)) <> Ord(Digits[13]) - 48 then
      Exit; // supplied checksum is wrong
  end
  else
    Exit; // wrong length

  Parity := EAN13ParityPattern(Ord(Digits[1]) - 48);
  if Parity = '' then
    Exit;

  Bits := '101'; // start guard
  for I := 2 to 7 do
    if Parity[I - 1] = 'A' then
      Bits := Bits + EAN13GCode(Ord(Digits[I]) - 48)
    else
      Bits := Bits + EAN13LCode(Ord(Digits[I]) - 48);
  Bits := Bits + '01010'; // center guard
  for I := 8 to 13 do
    Bits := Bits + EAN13RCode(Ord(Digits[I]) - 48);
  Bits := Bits + '101';   // end guard

  Result := BitsToElementPattern(Bits);
end;

function UPCEExpandToUPCA(const ASixDigits: string;
  ANumberSystem: Integer): string;
var
  D: string;
  I: Integer;
begin
  Result := '';
  if (Length(ASixDigits) <> 6) or ((ANumberSystem <> 0) and (ANumberSystem <> 1)) then
    Exit;
  for I := 1 to 6 do
    if (ASixDigits[I] < '0') or (ASixDigits[I] > '9') then
      Exit;
  D := ASixDigits;
  // Zero-suppression rule, selected by the last digit.
  case D[6] of
    '0', '1', '2':
      Result := Copy(D, 1, 2) + D[6] + '0000' + Copy(D, 3, 3);
    '3':
      Result := Copy(D, 1, 3) + '00000' + Copy(D, 4, 2);
    '4':
      Result := Copy(D, 1, 4) + '00000' + D[5];
  else
    Result := Copy(D, 1, 5) + '0000' + D[6];
  end;
  Result := Chr(48 + ANumberSystem) + Result;
end;

function UPCEEncodeElements(const AValue: string): string;
const
  // Parity per UPC-A check digit for number system 0 (E = even, O = odd);
  // number system 1 uses the inverse.
  Parity0: array[0..9] of string = ('EEEOOO', 'EEOEOO', 'EEOOEO', 'EEOOOE',
    'EOEEOO', 'EOOEEO', 'EOOOEE', 'EOEOEO', 'EOEOOE', 'EOOEOE');
var
  NS: Integer;
  Six, Body, Parity, Bits: string;
  Check, I, Digit: Integer;
begin
  Result := '';
  case Length(AValue) of
    6:
      begin
        NS := 0;
        Six := AValue;
      end;
    7, 8:
      begin
        if (AValue[1] <> '0') and (AValue[1] <> '1') then
          Exit;
        NS := Ord(AValue[1]) - 48;
        Six := Copy(AValue, 2, 6);
      end;
  else
    Exit;
  end;
  Body := UPCEExpandToUPCA(Six, NS);
  if Body = '' then
    Exit; // non-digit input
  Check := UPCACheckDigit(Body);
  if (Length(AValue) = 8) and (AValue[8] <> Chr(48 + Check)) then
    Exit; // supplied check digit is wrong
  Parity := Parity0[Check];
  Bits := '101'; // start guard
  for I := 1 to 6 do
  begin
    Digit := Ord(Six[I]) - 48;
    // Naming note: in this unit EAN13GCode holds the standard odd-parity
    // patterns and EAN13LCode the even-parity (G) ones.
    if (Parity[I] = 'E') = (NS = 0) then
      Bits := Bits + EAN13LCode(Digit)
    else
      Bits := Bits + EAN13GCode(Digit);
  end;
  Bits := Bits + '010101'; // end guard
  Result := BitsToElementPattern(Bits);
end;

const
  { Code 93 value order 0..46: 0-9, A-Z, - . space $ / + %, then the shift
    characters ($) (%) (/) (+).  Patterns: 1 = bar, 9 modules, bar first. }
  CODE93_CHARS = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%';
  CODE93_START_STOP = '101011110';
  CODE93_PATTERNS: array[0..46] of string = (
    '100010100', '101001000', '101000100', '101000010', '100101000',
    '100100100', '100100010', '101010000', '100010010', '100001010',
    '110101000', '110100100', '110100010', '110010100', '110010010',
    '110001010', '101101000', '101100100', '101100010', '100110100',
    '100011010', '101011000', '101001100', '101000110', '100101100',
    '100010110', '110110100', '110110010', '110101100', '110100110',
    '110010110', '110011010', '101101100', '101100110', '100110110',
    '100111010', '100101110', '111010100', '111010010', '111001010',
    '101101110', '101110110', '110101110', '100100110', '111011010',
    '111010110', '100110010');

function Code93PatternBits(AChar: Char): string;
var
  P: Integer;
begin
  if AChar = '*' then
    Exit(CODE93_START_STOP);
  P := Pos(AChar, CODE93_CHARS);
  if P = 0 then
    Exit('');
  Result := CODE93_PATTERNS[P - 1];
end;

{ Check character values C and K for a data value list; weights run 1..20
  (C) and 1..15 (K) from the right, modulo 47. }
procedure Code93CheckValues(const AValues: TArray<Integer>; out AC, AK: Integer);
var
  I, Sum, W: Integer;
begin
  Sum := 0;
  W := 1;
  for I := High(AValues) downto 0 do
  begin
    Inc(Sum, W * AValues[I]);
    Inc(W);
    if W > 20 then W := 1;
  end;
  AC := Sum mod 47;
  Sum := AC; // weight 1
  W := 2;
  for I := High(AValues) downto 0 do
  begin
    Inc(Sum, W * AValues[I]);
    Inc(W);
    if W > 15 then W := 1;
  end;
  AK := Sum mod 47;
end;

{ Maps AData to symbol values; False for an empty string or a character
  outside the 43 standard ones (lowercase letters are upcased). }
function Code93DataValues(const AData: string;
  out AValues: TArray<Integer>): Boolean;
var
  I, P: Integer;
begin
  Result := False;
  AValues := nil;
  if AData = '' then
    Exit;
  SetLength(AValues, Length(AData));
  for I := 1 to Length(AData) do
  begin
    P := Pos(UpCase(AData[I]), CODE93_CHARS);
    if (P = 0) or (P > 43) then
      Exit;
    AValues[I - 1] := P - 1;
  end;
  Result := True;
end;

function PlanITF14Bearer(const R: TRect; AShowText: Boolean;
  const AElements: string; ADrawW: Integer;
  var ABarTop, ABarBottom: Integer): TArray<TRect>;
var
  Total, T, L, Rt, Tp, Bt, NewTop, NewBottom: Integer;
begin
  Result := nil;
  Total := BarcodeElementTotalUnits(AElements);
  if Total <= 0 then
    Exit;
  // Thickness: two narrow modules (the standard's minimum), at least 2 px.
  T := Round(2 * ADrawW / (Total + 2 * BARCODE_QUIET_UNITS));
  if T < 2 then
    T := 2;
  L := R.Left + 2;
  Rt := R.Right - 2;
  Tp := R.Top + 2;
  if AShowText then
    Bt := R.Bottom - 15   // stop above the 12 px text strip
  else
    Bt := R.Bottom - 2;
  NewTop := Tp + T + 1;
  NewBottom := Bt - T - 1;
  if NewBottom - NewTop < 4 then
    Exit; // too small for a frame: keep the plain bars
  SetLength(Result, 4);
  Result[0] := Rect(L, Tp, Rt, Tp + T);          // top
  Result[1] := Rect(L, Bt - T, Rt, Bt);          // bottom
  Result[2] := Rect(L, Tp + T, L + T, Bt - T);   // left
  Result[3] := Rect(Rt - T, Tp + T, Rt, Bt - T); // right
  ABarTop := NewTop;
  ABarBottom := NewBottom;
end;

function Code93FullAsciiExpand(const AData: string): string;
var
  I, C: Integer;
  function Prefixed(APrefix: Char; ALetter: Integer): string;
  begin
    Result := APrefix + Chr(Ord('A') + ALetter);
  end;
begin
  Result := '';
  if AData = '' then
    Exit;
  for I := 1 to Length(AData) do
  begin
    C := Ord(AData[I]);
    if C > 127 then
      Exit('');
    case C of
      0:        Result := Result + Prefixed('b', 20);           // (%)U
      1..26:    Result := Result + Prefixed('a', C - 1);        // ($)A..Z
      27..31:   Result := Result + Prefixed('b', C - 27);       // (%)A..E
      33..35:   Result := Result + Prefixed('c', C - 33);       // (/)A..C
      38..42:   Result := Result + Prefixed('c', C - 38 + 5);   // (/)F..J
      44:       Result := Result + Prefixed('c', 11);           // (/)L
      58:       Result := Result + Prefixed('c', 25);           // (/)Z
      59..63:   Result := Result + Prefixed('b', C - 59 + 5);   // (%)F..J
      64:       Result := Result + Prefixed('b', 21);           // (%)V
      91..95:   Result := Result + Prefixed('b', C - 91 + 10);  // (%)K..O
      96:       Result := Result + Prefixed('b', 22);           // (%)W
      97..122:  Result := Result + Prefixed('d', C - 97);       // (+)A..Z
      123..126: Result := Result + Prefixed('b', C - 123 + 15); // (%)P..S
      127:      Result := Result + Prefixed('b', 19);           // (%)T
    else
      // space, $ % + - . / 0-9 A-Z are their own symbols
      Result := Result + Chr(C);
    end;
  end;
end;

function Code93CheckChars(const AData: string): string;
var
  Values: TArray<Integer>;
  C, K: Integer;
  function CharOf(AValue: Integer): Char;
  begin
    // Values 43..46 are the shift characters; they are shown as a..d.
    if AValue <= 42 then
      Result := CODE93_CHARS[AValue + 1]
    else
      Result := Chr(Ord('a') + AValue - 43);
  end;
begin
  if not Code93DataValues(AData, Values) then
    Exit('');
  Code93CheckValues(Values, C, K);
  Result := CharOf(C) + CharOf(K);
end;

function Code93ValuesToElements(const AValues: TArray<Integer>): string;
var
  Values: TArray<Integer>;
  C, K, I: Integer;
  Bits: string;
begin
  Values := AValues;
  Code93CheckValues(Values, C, K);
  Bits := CODE93_START_STOP;
  for I := 0 to High(Values) do
    Bits := Bits + CODE93_PATTERNS[Values[I]];
  Bits := Bits + CODE93_PATTERNS[C] + CODE93_PATTERNS[K] + CODE93_START_STOP + '1';
  Result := BitsToElementPattern(Bits);
end;

function Code93EncodeElements(const AValue: string): string;
var
  Values: TArray<Integer>;
begin
  Result := '';
  if not Code93DataValues(AValue, Values) then
    Exit;
  Result := Code93ValuesToElements(Values);
end;

function Code93FullEncodeElements(const AValue: string): string;
var
  Symbols: string;
  Values: TArray<Integer>;
  I: Integer;
begin
  Result := '';
  Symbols := Code93FullAsciiExpand(AValue);
  if Symbols = '' then
    Exit;
  SetLength(Values, Length(Symbols));
  for I := 1 to Length(Symbols) do
    case Symbols[I] of
      'a': Values[I - 1] := 43;
      'b': Values[I - 1] := 44;
      'c': Values[I - 1] := 45;
      'd': Values[I - 1] := 46;
    else
      Values[I - 1] := Pos(Symbols[I], CODE93_CHARS) - 1;
    end;
  Result := Code93ValuesToElements(Values);
end;

function EAN8EncodeElements(const AValue: string): string;
var
  Digits, Bits: string;
  I: Integer;
begin
  Digits := CompleteGS1Digits(AValue, 7);
  if Digits = '' then
    Exit('');
  Bits := '101'; // start guard
  // Naming note: in this unit EAN13GCode holds the standard left-hand
  // odd-parity ("A" / L) patterns - the EAN-13 left half picks it for parity A.
  for I := 1 to 4 do
    Bits := Bits + EAN13GCode(Ord(Digits[I]) - 48);
  Bits := Bits + '01010'; // center guard
  for I := 5 to 8 do
    Bits := Bits + EAN13RCode(Ord(Digits[I]) - 48);
  Bits := Bits + '101'; // end guard
  Result := BitsToElementPattern(Bits);
end;

function UPCAEncodeElements(const AValue: string): string;
var
  Digits: string;
begin
  // A UPC-A symbol is an EAN-13 symbol whose first digit is 0 (parity AAAAAA).
  Digits := CompleteGS1Digits(AValue, 11);
  if Digits = '' then
    Exit('');
  Result := EAN13EncodeElements('0' + Digits);
end;

function ITF14EncodeElements(const AValue: string): string;
const
  // Narrow (1) / wide (3) element widths of digits 0..9.
  Pat: array[0..9] of string = ('11331', '31113', '13113', '33111', '11313',
    '31311', '13311', '11133', '31131', '13131');
var
  Digits: string;
  P, K: Integer;
begin
  Digits := CompleteGS1Digits(AValue, 13);
  if Digits = '' then
    Exit('');
  Result := '1111'; // start: narrow bar, space, bar, space
  P := 1;
  while P < Length(Digits) do
  begin
    // Interleaved: the first digit of a pair is carried by the bars, the
    // second by the spaces.
    for K := 1 to 5 do
    begin
      Result := Result + Pat[Ord(Digits[P]) - 48][K];
      Result := Result + Pat[Ord(Digits[P + 1]) - 48][K];
    end;
    Inc(P, 2);
  end;
  Result := Result + '311'; // stop: wide bar, narrow space, narrow bar
end;

{ ================= Shared element drawing ================= }

{ EAN-2 / EAN-5 add-on: guard 01011 (its leading space is part of the gap),
  digits from the L/G sets separated by 01. In this unit EAN13GCode holds the
  L (odd parity) patterns and EAN13LCode the G (even parity) ones. }
function AddOnElements(const AAddOn: string): string;
const
  CEan5Parity: array[0..9] of string = ('GGLLL', 'GLGLL', 'GLLGL', 'GLLLG',
    'LGGLL', 'LLGGL', 'LLLGG', 'LGLGL', 'LGLLG', 'LLGLG');
  CEan2Parity: array[0..3] of string = ('LL', 'LG', 'GL', 'GG');
var
  I, Sum: Integer;
  Parity, Bits: string;
begin
  Result := '';
  if (Length(AAddOn) <> 2) and (Length(AAddOn) <> 5) then
    Exit;
  for I := 1 to Length(AAddOn) do
    if not CharInSet(AAddOn[I], ['0'..'9']) then
      Exit;

  if Length(AAddOn) = 2 then
    Parity := CEan2Parity[StrToInt(AAddOn) mod 4]
  else
  begin
    Sum := 0;
    for I := 1 to 5 do
      if Odd(I) then
        Inc(Sum, 3 * (Ord(AAddOn[I]) - 48))
      else
        Inc(Sum, 9 * (Ord(AAddOn[I]) - 48));
    Parity := CEan5Parity[Sum mod 10];
  end;

  Bits := '1011';
  for I := 1 to Length(AAddOn) do
  begin
    if I > 1 then
      Bits := Bits + '01';
    if Parity[I] = 'L' then
      Bits := Bits + EAN13GCode(Ord(AAddOn[I]) - 48)
    else
      Bits := Bits + EAN13LCode(Ord(AAddOn[I]) - 48);
  end;
  Result := BitsToElementPattern(Bits);
end;

{ Splits 'main+addon' for the symbologies that may carry an add-on. }
function SplitAddOn(ASymbology: TReportBarcodeSymbology; const AValue: string;
  out AMain, AAddOn: string): Boolean;
var
  P: Integer;
begin
  P := Pos('+', AValue);
  Result := (P > 0) and (ASymbology in [bsEAN13, bsUPCA, bsUPCE]);
  if Result then
  begin
    AMain := Copy(AValue, 1, P - 1);
    AAddOn := Copy(AValue, P + 1, MaxInt);
  end;
end;

function BarcodeElementTotalUnits(const AElements: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(AElements) do
    Inc(Result, Ord(AElements[I]) - 48);
end;

function EncodeBarcodeElements(ASymbology: TReportBarcodeSymbology;
  const AValue: string): string;
var
  SymbolValues: TArray<Byte>;
  I: Integer;
  Main, AddOn, AddOnPattern: string;
begin
  if SplitAddOn(ASymbology, AValue, Main, AddOn) then
  begin
    Result := EncodeBarcodeElements(ASymbology, Main);
    AddOnPattern := AddOnElements(AddOn);
    if (Result = '') or (AddOnPattern = '') then
      Exit('');
    // Nine light modules between the symbols (GS1 allows 7..12, UPC needs 9).
    Exit(Result + '9' + AddOnPattern);
  end;

  case ASymbology of
    bsCode128:
      begin
        SymbolValues := Code128EncodeValues(AValue);
        Result := '';
        for I := 0 to High(SymbolValues) do
          Result := Result + Code128Pattern(SymbolValues[I]);
        Result := Result + Code128Pattern(106); // stop symbol
      end;
    bsEAN13:
      Result := EAN13EncodeElements(AValue);
    bsEAN8:
      Result := EAN8EncodeElements(AValue);
    bsUPCA:
      Result := UPCAEncodeElements(AValue);
    bsITF14:
      Result := ITF14EncodeElements(AValue);
    bsUPCE:
      Result := UPCEEncodeElements(AValue);
    bsCode93:
      Result := Code93EncodeElements(AValue);
    bsCode93Full:
      Result := Code93FullEncodeElements(AValue);
  else
    Result := '';
  end;
end;

function LayoutElementBarRects(const AElements: string; const R: TRect;
  BarTop, BarBottom, DrawW: Integer): TArray<TRect>;
var
  I, TotalUnits, CumUnits, X0, XStart, XEnd: Integer;
begin
  SetLength(Result, 0);
  TotalUnits := BarcodeElementTotalUnits(AElements);
  if TotalUnits <= 0 then
    Exit;
  Inc(TotalUnits, 2 * BARCODE_QUIET_UNITS); // DP-21: side quiet zones

  X0 := R.Left + 4;
  CumUnits := BARCODE_QUIET_UNITS;
  for I := 1 to Length(AElements) do
  begin
    XStart := X0 + Round(CumUnits * DrawW / TotalUnits);
    Inc(CumUnits, Ord(AElements[I]) - 48);
    XEnd := X0 + Round(CumUnits * DrawW / TotalUnits);
    if Odd(I) then
    begin
      if XEnd <= XStart then
        XEnd := XStart + 1; // DP-21: bars never round to zero width
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] :=
        Rect(XStart, BarTop, Min(XEnd, X0 + DrawW), BarBottom);
    end;
    if XEnd >= X0 + DrawW then
      Exit;
  end;
end;

{ The usual printed look of an add-on: its bars start one text row lower with
  its digits above them, and the main digits stay under the main symbol. False
  (nothing changed) without an add-on, without text, or on a low object. Used
  by the canvas and the export drawer so both lay it out the same way. }
function ApplyAddOnLayout(ASymbology: TReportBarcodeSymbology;
  const AValue: string; AShowText: Boolean; BarTop, BarBottom: Integer;
  var ARects: TArray<TRect>; out AMainText, AAddOnText: string;
  out AMainRight: Integer; out AAddOnTextRect: TRect): Boolean;
const
  CAddOnTextHeight = 12;
var
  I, MainBars: Integer;
begin
  Result := False;
  AMainRight := 0;
  AAddOnTextRect := TRect.Empty;
  if not (AShowText and (BarBottom - BarTop > 2 * CAddOnTextHeight) and
          SplitAddOn(ASymbology, AValue, AMainText, AAddOnText)) then
    Exit;
  // Every symbol starts and ends with a bar.
  MainBars := (Length(EncodeBarcodeElements(ASymbology, AMainText)) + 1) div 2;
  if (MainBars < 1) or (Length(ARects) <= MainBars) then
    Exit;

  for I := MainBars to High(ARects) do
    ARects[I].Top := BarTop + CAddOnTextHeight;
  AMainRight := ARects[MainBars - 1].Right;
  AAddOnTextRect := Rect(ARects[MainBars].Left, BarTop,
    ARects[High(ARects)].Right, BarTop + CAddOnTextHeight);
  Result := True;
end;

procedure DrawBarRects(C: TCanvas; const Rects: TArray<TRect>);
var
  I: Integer;
begin
  C.Brush.Color := C.Pen.Color;
  for I := 0 to High(Rects) do
    C.FillRect(Rects[I]);
end;

procedure DrawQRMatrix(C: TCanvas; const AMatrix: TBarcodeModuleMatrix;
  const R: TRect; BarTop, BarBottom, DrawW: Integer);
var
  Rects: TArray<TRect>;
  I: Integer;
begin
  Rects := QRMatrixToRects(AMatrix, R, BarTop, BarBottom, DrawW);
  for I := 0 to High(Rects) do
  begin
    C.Brush.Color := C.Pen.Color;
    C.FillRect(Rects[I]);
  end;
end;

constructor TReportBarcodeObject.Create;
begin
  inherited;
  Bounds := Rect(10, 10, 220, 60);
  FValue := '1234567890';
  // DP-21: scannable default for new objects; legacy stays loadable and
  // selectable for existing documents.
  FSymbology := bsCode39;
  FErrorCorrection := qrMedium;
  FShowText := True;
  FBarColor := clBlack;
  FBackgroundColor := clWhite;
end;

procedure TReportBarcodeObject.Draw(C: TCanvas; const Context: TExpressionContext);
var
  R: TRect;
  TextRect: TRect;
  S: string;
  Fld: TField;
  BarTop, BarBottom, DrawW: Integer;
  Frame: TArray<TRect>;
  FrameI: Integer;
  Rects: TArray<TRect>;
  HasAddOn: Boolean;
  MainText, AddOnText, Caption: string;
  MainRight: Integer;
  AddOnRect: TRect;
begin
  HasAddOn := False;
  MainRight := 0;
  if not ShouldPrintBarcodeObject(Self, Context) then
    Exit;

  R := Bounds;
  S := FValue;
  if Trim(FDataField) <> '' then
  begin
{$IFDEF DEBUG}
    if not Assigned(Context.DataSet) and not Assigned(Context.UserDataSet) then
      DebugLogDataFieldIssue(Self, FDataField, 'dataset nil', Context.DataSet)
    else if not SourceActive(Context.DataSet, Context.UserDataSet) then
      DebugLogDataFieldIssue(Self, FDataField, 'dataset inactive', Context.DataSet);
{$ENDIF}
    Fld := nil;
    if Assigned(Context.UserDataSet) then
      S := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField)
    else if TryGetField(Context.DataSet, FDataField, Fld) then
    begin
      try
        S := Fld.AsString; // preserve empty-string field values
      except
{$IFDEF DEBUG}
        DebugLogDataFieldIssue(Self, FDataField, 'field value conversion/read error', Context.DataSet);
{$ENDIF}
        // Keep fallback static value if provider raises.
      end;
    end;
{$IFDEF DEBUG}
    if SourceActive(Context.DataSet, Context.UserDataSet) and
       not Assigned(Context.UserDataSet) and (Fld = nil) then
      DebugLogDataFieldIssue(Self, FDataField, 'field missing', Context.DataSet);
{$ENDIF}
  end;

  C.Brush.Style := bsSolid;
  C.Brush.Color := FBackgroundColor;
  C.Pen.Style := psSolid;
  C.Pen.Color := clSilver;
  C.Rectangle(R);

  BarTop := R.Top + 4;
  if FShowText then
    BarBottom := R.Bottom - 16
  else
    BarBottom := R.Bottom - 4;

  if BarBottom <= BarTop then
    BarBottom := R.Bottom - 4;

  DrawW := Max(1, R.Right - R.Left - 8);

  // ITF-14 bearer bars: plan the frame first; it moves the bars inward.
  Frame := nil;
  if FBearerBar and (FSymbology = bsITF14) then
    Frame := PlanITF14Bearer(R, FShowText, EncodeBarcodeElements(FSymbology, S),
      DrawW, BarTop, BarBottom);

  C.Pen.Color := FBarColor;
  C.Pen.Width := 1;

  case FSymbology of
    bsCode39:
      DrawCode39Barcode(C, S, R, BarTop, BarBottom, DrawW);
    bsCode128, bsEAN13, bsEAN8, bsUPCA, bsITF14, bsUPCE, bsCode93, bsCode93Full:
      begin
        Rects := LayoutElementBarRects(EncodeBarcodeElements(FSymbology, S),
          R, BarTop, BarBottom, DrawW);
        HasAddOn := ApplyAddOnLayout(FSymbology, S, FShowText, BarTop, BarBottom,
          Rects, MainText, AddOnText, MainRight, AddOnRect);
        DrawBarRects(C, Rects);
      end;
    bsQR:
      DrawQRMatrix(C, EncodeQRMatrix(S, FErrorCorrection),
        R, BarTop, BarBottom, DrawW);
  else
    DrawLegacyBarcode(C, S, R, BarTop, BarBottom, DrawW);
  end;

  C.Brush.Color := FBarColor;
  for FrameI := 0 to High(Frame) do
    C.FillRect(Frame[FrameI]);

  if FShowText then
  begin
    C.Brush.Style := bsClear;
    NormalizeFontToReferenceDPI(C.Font);
    C.Font.Size := 8;
    C.Font.Style := [];
    C.Font.Color := clBlack;
    TextRect := Rect(R.Left + 2, R.Bottom - 14, R.Right - 2, R.Bottom - 2);
    Caption := S;
    if HasAddOn then
    begin
      TextRect.Right := MainRight;
      Caption := MainText;
      C.TextRect(AddOnRect,
        AddOnText, [tfSingleLine, tfCenter, tfVerticalCenter]);
    end;
    C.TextRect(TextRect,
      Caption, [tfSingleLine, tfCenter, tfVerticalCenter, tfEndEllipsis]);
  end;
end;

procedure TReportBarcodeObject.CaptureExportCommands(const Context: TExpressionContext;
  const ASink: IReportExportCaptureSink);
var
  R, BarRect: TRect;
  Origin: TPoint;
  BarTop, BarBottom, DrawW: Integer;
  S: string;
  Fld: TField;
  Rects: TArray<TRect>;
  Frame: TArray<TRect>;
  I: Integer;
  FillCmd: TReportExportFillRectangleCommand;
  RectCmd: TReportExportRectangleCommand;
  TextCmd: TReportExportTextCommand;
  HasAddOn: Boolean;
  MainText, AddOnText: string;
  MainRight: Integer;
  AddOnRect: TRect;
begin
  HasAddOn := False;
  MainRight := 0;
  if not Assigned(ASink) then
    Exit;

  Origin := ASink.GetCaptureOrigin;
  R := Bounds;
  OffsetRect(R, Origin.X, Origin.Y);

  // Value resolution mirrors the canvas Draw path (static fallback value
  // plus optional data-field binding).
  S := FValue;
  if Trim(FDataField) <> '' then
  begin
    Fld := nil;
    if Assigned(Context.UserDataSet) then
      S := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField)
    else if TryGetField(Context.DataSet, FDataField, Fld) then
    begin
      try
        S := Fld.AsString; // preserve empty-string field values
      except
        // Keep fallback static value if provider raises.
      end;
    end;
  end;

  FillCmd := TReportExportFillRectangleCommand.Create;
  FillCmd.Bounds := R;
  FillCmd.FillColor := FBackgroundColor;
  ASink.AddCommand(FillCmd);

  RectCmd := TReportExportRectangleCommand.Create;
  RectCmd.Bounds := R;
  RectCmd.BorderColor := clSilver;
  RectCmd.BorderWidth := 1;
  ASink.AddCommand(RectCmd);

  BarTop := R.Top + 4;
  if FShowText then
    BarBottom := R.Bottom - 16
  else
    BarBottom := R.Bottom - 4;

  if BarBottom <= BarTop then
    BarBottom := R.Bottom - 4;

  DrawW := Max(1, R.Right - R.Left - 8);

  // ITF-14 bearer bars: the same plan as the canvas drawer.
  Frame := nil;
  if FBearerBar and (FSymbology = bsITF14) then
    Frame := PlanITF14Bearer(R, FShowText, EncodeBarcodeElements(FSymbology, S),
      DrawW, BarTop, BarBottom);

  // DP-31 / M-13: one shared layout per symbology (the same functions the
  // canvas drawers use), so the captured bars match the preview exactly.
  case FSymbology of
    bsCode39:
      Rects := LayoutCode39BarRects(S, R, BarTop, BarBottom, DrawW);
    bsCode128, bsEAN13, bsEAN8, bsUPCA, bsITF14, bsUPCE, bsCode93, bsCode93Full:
      begin
        Rects := LayoutElementBarRects(EncodeBarcodeElements(FSymbology, S),
          R, BarTop, BarBottom, DrawW);
        HasAddOn := ApplyAddOnLayout(FSymbology, S, FShowText, BarTop, BarBottom,
          Rects, MainText, AddOnText, MainRight, AddOnRect);
      end;
    bsQR:
      Rects := QRMatrixToRects(EncodeQRMatrix(S, FErrorCorrection),
        R, BarTop, BarBottom, DrawW);
  else
    Rects := LayoutLegacyBarRects(S, R, BarTop, BarBottom, DrawW);
  end;

  for I := 0 to High(Rects) do
  begin
    BarRect := Rects[I];
    if (BarRect.Right <= BarRect.Left) or (BarRect.Bottom <= BarRect.Top) then
      Continue;
    FillCmd := TReportExportFillRectangleCommand.Create;
    FillCmd.Bounds := BarRect;
    FillCmd.FillColor := FBarColor;
    ASink.AddCommand(FillCmd);
  end;

  for I := 0 to High(Frame) do
  begin
    FillCmd := TReportExportFillRectangleCommand.Create;
    FillCmd.Bounds := Frame[I];
    FillCmd.FillColor := FBarColor;
    ASink.AddCommand(FillCmd);
  end;

  if FShowText then
  begin
    TextCmd := TReportExportTextCommand.Create;
    TextCmd.Bounds := Rect(R.Left + 2, R.Bottom - 14, R.Right - 2, R.Bottom - 2);
    TextCmd.Text := S;
    TextCmd.FontName := 'Arial';
    TextCmd.FontSize := 8;
    TextCmd.FontStyle := [];
    TextCmd.FontColor := clBlack;
    TextCmd.HAlign := taCenter;
    TextCmd.WordWrap := False;
    if HasAddOn then
    begin
      TextCmd.Bounds := Rect(R.Left + 2, R.Bottom - 14, MainRight, R.Bottom - 2);
      TextCmd.Text := MainText;
    end;
    ASink.AddCommand(TextCmd);

    if HasAddOn then
    begin
      TextCmd := TReportExportTextCommand.Create;
      TextCmd.Bounds := AddOnRect;
      TextCmd.Text := AddOnText;
      TextCmd.FontName := 'Arial';
      TextCmd.FontSize := 8;
      TextCmd.FontStyle := [];
      TextCmd.FontColor := clBlack;
      TextCmd.HAlign := taCenter;
      TextCmd.WordWrap := False;
      ASink.AddCommand(TextCmd);
    end;
  end;
end;

class function TReportBarcodeObject.DisplayName: string;
begin
  Result := 'Barcode';
end;

initialization
  RegisterReportObject(TReportBarcodeObject);

end.
