unit Test.Vittix.Report.Objects.Barcode;

{
  Phase 4H-1: Code128 and EAN-13 barcode symbology tests.

  Deterministic encoding tests use known standard vectors; object-level tests
  exercise the TReportBarcodeObject -> Draw -> symbology dispatch path by
  drawing into a bitmap and asserting rendered output.
}

interface

uses
  DUnitX.TestFramework,
  System.Types,
  Vcl.Graphics,
  Vittix.Report.Objects.Barcode;

type
  [TestFixture]
  TBarcodeTests = class
  private
    function DrawBarcode(ASymbology: TReportBarcodeSymbology;
      const AValue: string): TBitmap;
    function DrawBarcodeAtSize(ASymbology: TReportBarcodeSymbology;
      const AValue: string; AObjectWidth, AObjectHeight: Integer): TBitmap;
    class function FirstDarkX(ABmp: TBitmap; ARow: Integer): Integer;
    class function LastDarkX(ABmp: TBitmap; ARow: Integer): Integer;
    class function DarkColumnCount(ABmp: TBitmap;
      ARowFrom, ARowTo: Integer): Integer;
    class function DarkBounds(ABmp: TBitmap): TRect;
  public
    // Existing behavior (characterization)
    [Test] procedure Test_Code39_Characterization_DrawsBars;
    [Test] procedure Test_Legacy_Characterization_DrawsBars;
    // Code128 encoding
    [Test] procedure Test_Code128B_ABC;
    [Test] procedure Test_Code128C_NumericPairs;
    [Test] procedure Test_Code128_Mixed_AlphaThenLongDigitRun;
    [Test] procedure Test_Code128_OddDigitRun_Trailing;
    [Test] procedure Test_Code128_ShortDigitRun_StaysInB;
    [Test] procedure Test_Code128_UnsupportedCharsDropped;
    [Test] procedure Test_Code128_Empty_IsValidSymbol;
    [Test] procedure Test_Code128_Elements_StartWithBarAndAlternate;
    // EAN-13 encoding
    [Test] procedure Test_EAN13_CheckDigit_Vector;
    [Test] procedure Test_EAN13_12Digit_KnownVector_Elements;
    [Test] procedure Test_EAN13_13Digit_Valid;
    [Test] procedure Test_EAN13_InvalidChecksum_NoOutput;
    [Test] procedure Test_EAN13_InvalidLength_NoOutput;
    [Test] procedure Test_EAN13_NonNumeric_NoOutput;
    // Linear symbologies, slice 1: EAN-8, UPC-A, ITF-14
    [Test] procedure Test_Symbology_NewValuesAreAppended;
    [Test] procedure Test_EAN8_CheckDigit_Vectors;
    [Test] procedure Test_EAN8_CheckDigit_BadInput;
    [Test] procedure Test_EAN8_Elements_KnownVector;
    [Test] procedure Test_EAN8_7And8Digits_SameSymbol;
    [Test] procedure Test_EAN8_Invalid_NoOutput;
    [Test] procedure Test_UPCA_CheckDigit_Vectors;
    [Test] procedure Test_UPCA_CheckDigit_BadInput;
    [Test] procedure Test_UPCA_IsEAN13WithLeadingZero;
    [Test] procedure Test_UPCA_11And12Digits_SameSymbol;
    [Test] procedure Test_UPCA_Invalid_NoOutput;
    [Test] procedure Test_ITF14_CheckDigit_Vector;
    [Test] procedure Test_ITF14_CheckDigit_BadInput;
    [Test] procedure Test_ITF14_Elements_KnownVector;
    [Test] procedure Test_ITF14_13And14Digits_SameSymbol;
    [Test] procedure Test_ITF14_Invalid_NoOutput;
    [Test] procedure Test_Object_Draws_NewSymbologies;
    [Test] procedure Test_Object_Invalid_NewSymbologies_DrawNothing;
    // Object integration
    [Test] procedure Test_Object_Draws_Code128;
    [Test] procedure Test_Object_Draws_EAN13;
    [Test] procedure Test_Object_InvalidEAN13_DrawsNothing;
    [Test] procedure Test_DesignerCreated_Default_IsCode39;
    // Scannability minimums (DP-21)
    [Test] procedure Test_Code39_QuietZones_Present;
    [Test] procedure Test_Code39_EveryBarRenders_AtNarrowWidth;
    [Test] procedure Test_QR_QuietZone_IsFourModules;
  end;

  { DP-31 guard (the preview-vs-PDF barcode test the DP-21 freeze rule
    requires): the export capture must emit bar geometry that matches the
    preview (canvas Draw) pixel-for-pixel - same columns, same quiet zones.
    Pre-DP-31 the capture used its own floor-unit geometry and diverged from
    the canvas' proportional layout. }
  [TestFixture]
  TBarcodeParityTests = class
  private
    class function CanvasBarColumns(ASymbology: TReportBarcodeSymbology;
      const AValue: string; AObjW, AObjH: Integer): TArray<Integer>;
    class function CaptureBarColumns(ASymbology: TReportBarcodeSymbology;
      const AValue: string; AObjW, AObjH: Integer): TArray<Integer>;
    class procedure AssertColumnsEqual(ASymbology: TReportBarcodeSymbology;
      const AValue: string; AObjW, AObjH: Integer);
  public
    [Test] procedure Test_Code39_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_Code39_ShortValue_ColumnParity;
    [Test] procedure Test_Legacy_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_EAN13_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_EAN8_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_UPCA_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_ITF14_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_QR_BarsMatchPreview_ColumnParity;
  end;

implementation

uses
  System.SysUtils,
  System.Generics.Collections,
  System.UITypes,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.Objects,
  Vittix.Report.Model,
  Vittix.Report.Engine,
  Vittix.Report.Bands,
  Vittix.Report.Export.Commands;

{ Draws a barcode object into a fresh white bitmap using its real Draw path.
  Caller owns the returned bitmap. }
function TBarcodeTests.DrawBarcode(ASymbology: TReportBarcodeSymbology;
  const AValue: string): TBitmap;
var
  Obj: TReportBarcodeObject;
  Ctx: TExpressionContext;
begin
  Result := TBitmap.Create;
  try
    Result.SetSize(220, 60);
    Result.Canvas.Brush.Color := clWhite;
    Result.Canvas.FillRect(Rect(0, 0, 220, 60));
    Obj := TReportBarcodeObject.Create;
    try
      Obj.Bounds := Rect(10, 10, 220, 60);
      Obj.Value := AValue;
      Obj.Symbology := ASymbology;
      Obj.ShowText := False;
      Ctx := Default(TExpressionContext);
      Obj.Draw(Result.Canvas, Ctx);
    finally
      Obj.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function CountDarkPixels(ABmp: TBitmap): Integer;
var
  X, Y: Integer;
begin
  // Count only actual bar-colored pixels (default BarColor = clBlack);
  // the object's silver border rectangle must not count as bars.
  Result := 0;
  for Y := 14 to 40 do
    for X := 10 to 219 do
      if ABmp.Canvas.Pixels[X, Y] = clBlack then
        Inc(Result);
end;

{ Draws a barcode object of the given logical size into a fresh white
  bitmap.  The object sits at (10,10)-(10+AObjectWidth, 10+AObjectHeight).
  Caller owns the returned bitmap. }
function TBarcodeTests.DrawBarcodeAtSize(ASymbology: TReportBarcodeSymbology;
  const AValue: string; AObjectWidth, AObjectHeight: Integer): TBitmap;
var
  Obj: TReportBarcodeObject;
  Ctx: TExpressionContext;
begin
  Result := TBitmap.Create;
  try
    Result.SetSize(AObjectWidth + 40, AObjectHeight + 20);
    Result.Canvas.Brush.Color := clWhite;
    Result.Canvas.FillRect(Rect(0, 0, Result.Width, Result.Height));
    Obj := TReportBarcodeObject.Create;
    try
      Obj.Bounds := Rect(10, 10, 10 + AObjectWidth, 10 + AObjectHeight);
      Obj.Value := AValue;
      Obj.Symbology := ASymbology;
      Obj.ShowText := False;
      Ctx := Default(TExpressionContext);
      Obj.Draw(Result.Canvas, Ctx);
    finally
      Obj.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

class function TBarcodeTests.FirstDarkX(ABmp: TBitmap; ARow: Integer): Integer;
var
  X: Integer;
begin
  Result := -1;
  for X := 0 to ABmp.Width - 1 do
    if ABmp.Canvas.Pixels[X, ARow] = clBlack then
      Exit(X);
end;

class function TBarcodeTests.LastDarkX(ABmp: TBitmap; ARow: Integer): Integer;
var
  X: Integer;
begin
  Result := -1;
  for X := ABmp.Width - 1 downto 0 do
    if ABmp.Canvas.Pixels[X, ARow] = clBlack then
      Exit(X);
end;

class function TBarcodeTests.DarkColumnCount(ABmp: TBitmap;
  ARowFrom, ARowTo: Integer): Integer;
var
  X, Y: Integer;
  Dark: Boolean;
begin
  Result := 0;
  for X := 0 to ABmp.Width - 1 do
  begin
    Dark := False;
    for Y := ARowFrom to ARowTo do
      if ABmp.Canvas.Pixels[X, Y] = clBlack then
      begin
        Dark := True;
        Break;
      end;
    if Dark then
      Inc(Result);
  end;
end;

class function TBarcodeTests.DarkBounds(ABmp: TBitmap): TRect;
var
  X, Y: Integer;
  Found: Boolean;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  Found := False;
  for Y := 0 to ABmp.Height - 1 do
    for X := 0 to ABmp.Width - 1 do
      if ABmp.Canvas.Pixels[X, Y] = clBlack then
      begin
        if X < Result.Left then Result.Left := X;
        if Y < Result.Top then Result.Top := Y;
        if X > Result.Right then Result.Right := X;
        if Y > Result.Bottom then Result.Bottom := Y;
        Found := True;
      end;
  if not Found then
    Result := Rect(0, 0, 0, 0);
end;

{ --- Existing behavior (characterization) --- }

procedure TBarcodeTests.Test_Code39_Characterization_DrawsBars;
var
  Bmp: TBitmap;
begin
  // Code39 must keep drawing bars for its supported character set.
  Bmp := DrawBarcode(bsCode39, 'ABC123');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100);
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Legacy_Characterization_DrawsBars;
var
  Bmp: TBitmap;
begin
  // The default legacy symbology must keep its current (visual) behavior.
  Bmp := DrawBarcode(bsLegacy, 'ABC123');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100);
  finally
    Bmp.Free;
  end;
end;

{ --- Code128 encoding --- }

procedure TBarcodeTests.Test_Code128B_ABC;
var
  V: TArray<Byte>;
begin
  // Start B, A=33, B=34, C=35; checksum = (104+33+2*34+3*35) mod 103 = 1.
  V := Code128EncodeValues('ABC');
  Assert.IsTrue(Length(V) = 5, Format('len=%d', [Length(V)]));
  Assert.IsTrue(V[0] = 104, Format('V0=%d', [V[0]]));
  Assert.IsTrue(V[1] = 33,  Format('V1=%d', [V[1]]));
  Assert.IsTrue(V[2] = 34,  Format('V2=%d', [V[2]]));
  Assert.IsTrue(V[3] = 35,  Format('V3=%d', [V[3]]));
  Assert.IsTrue(V[4] = 1,   Format('V4=%d', [V[4]])); // checksum
end;

procedure TBarcodeTests.Test_Code128C_NumericPairs;
var
  V: TArray<Byte>;
begin
  // 6 digits -> Start C, pairs 12/34/56 (all pairs consumed);
  // checksum = (105 + 12 + 2*34 + 3*56) mod 103 = 44.
  V := Code128EncodeValues('123456');
  Assert.AreEqual(5, Length(V));
  Assert.AreEqual(Integer(105), Integer(V[0]));
  Assert.AreEqual(Integer(12),  Integer(V[1]));
  Assert.AreEqual(Integer(34),  Integer(V[2]));
  Assert.AreEqual(Integer(56),  Integer(V[3]));
  Assert.AreEqual(Integer(44),  Integer(V[4]));
end;

procedure TBarcodeTests.Test_Code128_Mixed_AlphaThenLongDigitRun;
var
  V: TArray<Byte>;
begin
  // B('AB') C(12 34 56 78) B('CD'):
  // checksum = (104 + 33 + 2*34 + 3*99 + 4*12 + 5*34 + 6*56 + 7*78
  //             + 8*100 + 9*35 + 10*36) mod 103 = 90.
  V := Code128EncodeValues('AB12345678CD');
  Assert.AreEqual(12, Length(V));
  Assert.AreEqual(Integer(104), Integer(V[0]));
  Assert.AreEqual(Integer(99),  Integer(V[3]));
  Assert.AreEqual(Integer(12),  Integer(V[4]));
  Assert.AreEqual(Integer(78),  Integer(V[7]));
  Assert.AreEqual(Integer(100), Integer(V[8]));
  Assert.AreEqual(Integer(90),  Integer(V[11]));
end;

procedure TBarcodeTests.Test_Code128_OddDigitRun_Trailing;
var
  V: TArray<Byte>;
begin
  // '12345' -> Start C, 12, 34, Code B, '5'(21);
  // checksum = (105 + 12 + 2*34 + 3*100 + 4*21) mod 103 = 54.
  V := Code128EncodeValues('12345');
  Assert.AreEqual(6, Length(V));
  Assert.AreEqual(Integer(105), Integer(V[0]));
  Assert.AreEqual(Integer(12),  Integer(V[1]));
  Assert.AreEqual(Integer(34),  Integer(V[2]));
  Assert.AreEqual(Integer(100), Integer(V[3]));
  Assert.AreEqual(Integer(21),  Integer(V[4]));
  Assert.AreEqual(Integer(54),  Integer(V[5]));
end;

procedure TBarcodeTests.Test_Code128_ShortDigitRun_StaysInB;
var
  V: TArray<Byte>;
begin
  // Two digits: no Code C switch.
  // checksum = (104 + 17 + 2*18) mod 103 = 54.
  V := Code128EncodeValues('12');
  Assert.AreEqual(4, Length(V));
  Assert.AreEqual(Integer(104), Integer(V[0]));
  Assert.AreEqual(Integer(17),  Integer(V[1]));
  Assert.AreEqual(Integer(18),  Integer(V[2]));
  Assert.AreEqual(Integer(54),  Integer(V[3]));
end;

procedure TBarcodeTests.Test_Code128_UnsupportedCharsDropped;
var
  V: TArray<Byte>;
begin
  // 'é' (outside ASCII 32..126) is dropped; 'a'=65, 'b'=66;
  // checksum = (104 + 65 + 2*66) mod 103 = 95.
  V := Code128EncodeValues('aéb');
  Assert.AreEqual(4, Length(V));
  Assert.AreEqual(Integer(65), Integer(V[1]));
  Assert.AreEqual(Integer(66), Integer(V[2]));
  Assert.AreEqual(Integer(95), Integer(V[3]));
end;

procedure TBarcodeTests.Test_Code128_Empty_IsValidSymbol;
var
  V: TArray<Byte>;
begin
  // Empty input yields a valid Start B symbol; checksum = 104 mod 103 = 1.
  V := Code128EncodeValues('');
  Assert.IsTrue(Length(V) = 2, Format('len=%d', [Length(V)]));
  Assert.IsTrue(V[0] = 104, Format('V0=%d', [V[0]]));
  Assert.IsTrue(V[1] = 1,   Format('V1=%d', [V[1]]));
end;

procedure TBarcodeTests.Test_Code128_Elements_StartWithBarAndAlternate;
var
  Elements: string;
  I, Total: Integer;
begin
  // Full element pattern for '123456' (Start C 12 34 56 checksum 44 stop):
  // 211232 + 112232 + 131123 + 331121 + 132131 + 2331112.
  Elements := EncodeBarcodeElements(bsCode128, '123456');
  Assert.AreEqual('2112321122321311233311211321312331112', Elements);
  // Structural invariants: starts with a bar, widths 1..4, even element count
  // (bar/space alternation ends with the stop's final bar -> odd count
  // including it; here just verify character domain).
  Assert.IsTrue(Length(Elements) > 0);
  Assert.IsTrue(Odd(Length(Elements))); // bars at odd positions
  Total := 0;
  for I := 1 to Length(Elements) do
  begin
    Assert.IsTrue((Elements[I] >= '1') and (Elements[I] <= '4'));
    Inc(Total, Ord(Elements[I]) - 48);
  end;
  Assert.AreEqual(Total, BarcodeElementTotalUnits(Elements));
end;

{ --- EAN-13 encoding --- }

procedure TBarcodeTests.Test_EAN13_CheckDigit_Vector;
begin
  // Known EAN-13 vector 4006381333931: check digit is 1.
  Assert.AreEqual(1, EAN13CheckDigit('400638133393'));
end;

procedure TBarcodeTests.Test_EAN13_12Digit_KnownVector_Elements;
begin
  // 400638133393 + computed check digit 1.  First digit 4 -> parity ABAABB.
  // Left:  0(G) 0(L) 6(G) 3(G) 8(L) 1(L);  Right: 3 3 3 9 3 1 (R codes).
  // The element pattern run-length-encodes the WHOLE symbol, so bars merge
  // across guard/digit boundaries (e.g. the start guard's closing bar merges
  // with the first data bar).  Expected widths below decode to:
  //   101 | 0001101 0100111 0101111 0111101 0001001 0110011 |
  //   01010 | 1000010 1000010 1000010 1110100 1000010 1100110 | 101
  Assert.AreEqual(
    '11132111123111414113121122211111141114111411311214112221111',
    EncodeBarcodeElements(bsEAN13, '400638133393'));
end;

procedure TBarcodeTests.Test_EAN13_13Digit_Valid;
begin
  // Supplying the full 13 digits (valid checksum) gives the same symbol.
  Assert.AreEqual(
    EncodeBarcodeElements(bsEAN13, '400638133393'),
    EncodeBarcodeElements(bsEAN13, '4006381333931'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsEAN13, '4006381333931'));
end;

procedure TBarcodeTests.Test_EAN13_InvalidChecksum_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN13, '4006381333932'));
end;

procedure TBarcodeTests.Test_EAN13_InvalidLength_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN13, '40063'));
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN13, '40063813339311'));
end;

procedure TBarcodeTests.Test_EAN13_NonNumeric_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN13, '40063813339A'));
end;

{ --- Linear symbologies, slice 1 --- }

// Independent reference: run-length encodes a '0'/'1' module string the same
// way the element pattern is defined (widths, bar first).
function RunLengths(const ABits: string): string;
var
  I, Run: Integer;
begin
  Result := '';
  Run := 0;
  for I := 1 to Length(ABits) do
  begin
    Inc(Run);
    if (I = Length(ABits)) or (ABits[I] <> ABits[I + 1]) then
    begin
      Result := Result + IntToStr(Run);
      Run := 0;
    end;
  end;
end;

procedure TBarcodeTests.Test_Symbology_NewValuesAreAppended;
begin
  // The file stores the symbology as its ordinal, so existing values must not
  // move and new ones go at the end.
  Assert.AreEqual(0, Ord(bsLegacy));
  Assert.AreEqual(1, Ord(bsCode39));
  Assert.AreEqual(2, Ord(bsCode128));
  Assert.AreEqual(3, Ord(bsEAN13));
  Assert.AreEqual(4, Ord(bsQR));
  Assert.AreEqual(5, Ord(bsEAN8));
  Assert.AreEqual(6, Ord(bsUPCA));
  Assert.AreEqual(7, Ord(bsITF14));
end;

procedure TBarcodeTests.Test_EAN8_CheckDigit_Vectors;
begin
  Assert.AreEqual(0, EAN8CheckDigit('1234567'));
  Assert.AreEqual(4, EAN8CheckDigit('9638507'));
end;

procedure TBarcodeTests.Test_EAN8_CheckDigit_BadInput;
begin
  Assert.AreEqual(-1, EAN8CheckDigit('123456'));
  Assert.AreEqual(-1, EAN8CheckDigit('12345678'));
  Assert.AreEqual(-1, EAN8CheckDigit('123456A'));
end;

procedure TBarcodeTests.Test_EAN8_Elements_KnownVector;
var
  Bits, Elements: string;
begin
  // 96385074: left 9 6 3 8 in L codes, right 5 0 7 4 in R codes.
  Bits := '101' +
    '0001011' + '0101111' + '0111101' + '0110111' +
    '01010' +
    '1001110' + '1110010' + '1000100' + '1011100' +
    '101';
  Elements := EncodeBarcodeElements(bsEAN8, '96385074');
  Assert.AreEqual(RunLengths(Bits), Elements);
  Assert.AreEqual(67, BarcodeElementTotalUnits(Elements));
end;

procedure TBarcodeTests.Test_EAN8_7And8Digits_SameSymbol;
begin
  Assert.AreEqual(EncodeBarcodeElements(bsEAN8, '96385074'),
    EncodeBarcodeElements(bsEAN8, '9638507'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsEAN8, '9638507'));
end;

procedure TBarcodeTests.Test_EAN8_Invalid_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN8, '96385075'), 'wrong check digit');
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN8, '963850'), 'too short');
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN8, '963850744'), 'too long');
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN8, '9638A07'), 'non-numeric');
  Assert.AreEqual('', EncodeBarcodeElements(bsEAN8, ''), 'empty');
end;

procedure TBarcodeTests.Test_UPCA_CheckDigit_Vectors;
begin
  Assert.AreEqual(2, UPCACheckDigit('03600029145'));
  Assert.AreEqual(5, UPCACheckDigit('01234567890'));
end;

procedure TBarcodeTests.Test_UPCA_CheckDigit_BadInput;
begin
  Assert.AreEqual(-1, UPCACheckDigit('0360002914'));
  Assert.AreEqual(-1, UPCACheckDigit('036000291452'));
  Assert.AreEqual(-1, UPCACheckDigit('0360002914X'));
end;

procedure TBarcodeTests.Test_UPCA_IsEAN13WithLeadingZero;
var
  Elements: string;
begin
  // A UPC-A symbol is an EAN-13 symbol whose first digit is 0.
  Elements := EncodeBarcodeElements(bsUPCA, '036000291452');
  Assert.AreEqual(EncodeBarcodeElements(bsEAN13, '0036000291452'), Elements);
  Assert.AreEqual(95, BarcodeElementTotalUnits(Elements));
end;

procedure TBarcodeTests.Test_UPCA_11And12Digits_SameSymbol;
begin
  Assert.AreEqual(EncodeBarcodeElements(bsUPCA, '036000291452'),
    EncodeBarcodeElements(bsUPCA, '03600029145'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCA, '03600029145'));
end;

procedure TBarcodeTests.Test_UPCA_Invalid_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCA, '036000291453'), 'wrong check digit');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCA, '0360002914'), 'too short');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCA, '0360002914522'), 'too long');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCA, '0360002914X'), 'non-numeric');
end;

procedure TBarcodeTests.Test_ITF14_CheckDigit_Vector;
begin
  Assert.AreEqual(5, ITF14CheckDigit('1061414100041'));
end;

procedure TBarcodeTests.Test_ITF14_CheckDigit_BadInput;
begin
  Assert.AreEqual(-1, ITF14CheckDigit('106141410004'));
  Assert.AreEqual(-1, ITF14CheckDigit('10614141000415'));
  Assert.AreEqual(-1, ITF14CheckDigit('106141410004X'));
end;

procedure TBarcodeTests.Test_ITF14_Elements_KnownVector;
const
  // Digit patterns as narrow (1) / wide (3) element widths.
  Pat: array[0..9] of string = ('11331', '31113', '13113', '33111', '11313',
    '31311', '13311', '11133', '31131', '13131');
var
  Expected, Elements: string;
  Digits: string;
  P, K: Integer;
begin
  Digits := '10614141000415';
  Expected := '1111'; // start: narrow bar, space, bar, space
  P := 1;
  while P < Length(Digits) do
  begin
    // Interleave: first digit of the pair on the bars, second on the spaces.
    for K := 1 to 5 do
    begin
      Expected := Expected + Pat[Ord(Digits[P]) - 48][K];
      Expected := Expected + Pat[Ord(Digits[P + 1]) - 48][K];
    end;
    Inc(P, 2);
  end;
  Expected := Expected + '311'; // stop: wide bar, narrow space, narrow bar
  Elements := EncodeBarcodeElements(bsITF14, Digits);
  Assert.AreEqual(Expected, Elements);
  Assert.AreEqual(4 + 7 * 18 + 5, BarcodeElementTotalUnits(Elements));
end;

procedure TBarcodeTests.Test_ITF14_13And14Digits_SameSymbol;
begin
  Assert.AreEqual(EncodeBarcodeElements(bsITF14, '10614141000415'),
    EncodeBarcodeElements(bsITF14, '1061414100041'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsITF14, '1061414100041'));
end;

procedure TBarcodeTests.Test_ITF14_Invalid_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsITF14, '10614141000416'), 'wrong check digit');
  Assert.AreEqual('', EncodeBarcodeElements(bsITF14, '106141410004'), 'too short');
  Assert.AreEqual('', EncodeBarcodeElements(bsITF14, '106141410004155'), 'too long');
  Assert.AreEqual('', EncodeBarcodeElements(bsITF14, '1061414100041A'), 'non-numeric');
end;

procedure TBarcodeTests.Test_Object_Draws_NewSymbologies;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsEAN8, '96385074');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100, 'EAN-8');
  finally
    Bmp.Free;
  end;
  Bmp := DrawBarcode(bsUPCA, '036000291452');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100, 'UPC-A');
  finally
    Bmp.Free;
  end;
  Bmp := DrawBarcode(bsITF14, '10614141000415');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100, 'ITF-14');
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Object_Invalid_NewSymbologies_DrawNothing;
var
  Bmp: TBitmap;
begin
  // Like EAN-13: a bad value draws no bars rather than a wrong symbol.
  Bmp := DrawBarcode(bsEAN8, '96385075');
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp), 'EAN-8');
  finally
    Bmp.Free;
  end;
  Bmp := DrawBarcode(bsUPCA, '036000291453');
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp), 'UPC-A');
  finally
    Bmp.Free;
  end;
  Bmp := DrawBarcode(bsITF14, '10614141000416');
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp), 'ITF-14');
  finally
    Bmp.Free;
  end;
end;

{ --- Object integration --- }

procedure TBarcodeTests.Test_Object_Draws_Code128;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsCode128, '123456');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100,
      'Code128 symbology produced no bars through TReportBarcodeObject.Draw');
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Object_Draws_EAN13;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsEAN13, '4006381333931');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100,
      'EAN13 symbology produced no bars through TReportBarcodeObject.Draw');
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Object_InvalidEAN13_DrawsNothing;
var
  Bmp: TBitmap;
begin
  // Invalid checksum -> no bars at all (deterministic no-output behavior).
  Bmp := DrawBarcode(bsEAN13, '4006381333932');
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp));
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_DesignerCreated_Default_IsCode39;
var
  Cls: TReportObjectClass;
  Obj: TReportObject;
  Found: Boolean;
begin
  // DP-21: a newly created barcode must default to a scannable symbology.
  // The designer toolbox instantiates the registered classes, so this is
  // exactly the object a user gets when inserting a barcode.
  Found := False;
  for Cls in GetRegisteredReportObjects do
    if Cls = TReportBarcodeObject then
    begin
      Found := True;
      Obj := Cls.Create;
      try
        Assert.IsTrue(TReportBarcodeObject(Obj).Symbology = bsCode39,
          'a designer-created barcode must default to bsCode39');
      finally
        Obj.Free;
      end;
    end;
  Assert.IsTrue(Found, 'TReportBarcodeObject must be registered for the designer');
end;

{ --- Scannability minimums (DP-21) --- }

procedure TBarcodeTests.Test_Code39_QuietZones_Present;
var
  Bmp: TBitmap;
  DrawableLeft, DrawableRight, First, Last: Integer;
begin
  // The bars must not start or end flush with the drawable area: scanners
  // need blank quiet zones on both sides to lock onto the symbol.
  Bmp := DrawBarcode(bsCode39, 'ABC123');
  try
    DrawableLeft := 10 + 4;    // historic bar origin (R.Left + 4)
    DrawableRight := 220 - 4;  // historic bar end (R.Right - 4)
    First := FirstDarkX(Bmp, 20);
    Last := LastDarkX(Bmp, 20);
    Assert.IsTrue(First >= DrawableLeft + 2,
      Format('left quiet zone missing: first bar at x=%d (drawable starts at %d)',
        [First, DrawableLeft]));
    Assert.IsTrue(Last <= DrawableRight - 3,
      Format('right quiet zone missing: last bar ink ends at x=%d (drawable ends at %d)',
        [Last, DrawableRight]));
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Code39_EveryBarRenders_AtNarrowWidth;
var
  Bmp: TBitmap;
  Cols: Integer;
begin
  // At this width several elements round to zero pixels; before the fix
  // some of the 60 bars ('*' + 10 digits + '*': 12 chars x 5 bars) vanished
  // entirely (48 dark columns).  With the 1px minimum every bar keeps ink.
  Bmp := DrawBarcodeAtSize(bsCode39, '1234567890', 100, 50);
  try
    Cols := DarkColumnCount(Bmp, 14, 55);
    Assert.IsTrue(Cols >= 60,
      Format('every bar must keep at least 1px of ink: dark columns=%d, bars=60',
        [Cols]));
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_QR_QuietZone_IsFourModules;
var
  Bmp: TBitmap;
  Matrix: TBarcodeModuleMatrix;
  Bounds: TRect;
  R: TRect;
  Side, Module, DrawW, X0, Quiet: Integer;
begin
  // QR requires a 4-module quiet zone on every side (spec); the renderer
  // reserved only 2.
  Bmp := DrawBarcodeAtSize(bsQR, 'HELLO', 150, 150);
  try
    R := Rect(10, 10, 160, 160);
    Matrix := EncodeQRMatrix('HELLO', qrMedium);
    Bounds := DarkBounds(Bmp);
    Assert.IsTrue((Bounds.Right > Bounds.Left) and (Bounds.Bottom > Bounds.Top),
      'QR must render content');

    Side := Bounds.Right - Bounds.Left + 1;
    Assert.IsTrue((Matrix.Size > 0) and (Side mod Matrix.Size = 0),
      Format('module grid mismatch: side=%d size=%d', [Side, Matrix.Size]));
    Module := Side div Matrix.Size;

    DrawW := (R.Right - R.Left) - 8;
    X0 := R.Left + 4 + (DrawW - Side) div 2;
    Quiet := Bounds.Left - X0;
    Assert.IsTrue(Quiet >= 4 * Module,
      Format('QR quiet zone must be >= 4 modules (%dpx): measured %dpx (module=%d)',
        [4 * Module, Quiet, Module]));
  finally
    Bmp.Free;
  end;
end;


{ TBarcodeParityTests }

class function TBarcodeParityTests.CanvasBarColumns(
  ASymbology: TReportBarcodeSymbology; const AValue: string;
  AObjW, AObjH: Integer): TArray<Integer>;
var
  Obj: TReportBarcodeObject;
  Ctx: TExpressionContext;
  Bmp: TBitmap;
  Row: PByteArray;
  X, Y: Integer;
  List: TList<Integer>;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(AObjW + 40, AObjH + 40);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(Rect(0, 0, Bmp.Width, Bmp.Height));

    Obj := TReportBarcodeObject.Create;
    try
      Obj.Bounds := Rect(10, 10, 10 + AObjW, 10 + AObjH);
      Obj.Value := AValue;
      Obj.Symbology := ASymbology;
      Obj.ShowText := False;
      Obj.BarColor := clBlack;
      Ctx := Default(TExpressionContext);
      Obj.Draw(Bmp.Canvas, Ctx);
    finally
      Obj.Free;
    end;

    List := TList<Integer>.Create;
    try
      // Union of black columns across the whole object area: the bars for the
      // 1D symbologies and the QR modules (which sit below a top quiet zone)
      // are both covered; compared against the capture's bar rectangles.
      for Y := 10 + 2 to 10 + AObjH - 2 do
      begin
        if (Y < 0) or (Y >= Bmp.Height) then
          Continue;
        Row := Bmp.ScanLine[Y];
        for X := 10 + 2 to 10 + AObjW - 2 do
          if (X < Bmp.Width) and
             ((PCardinal(@Row[X * 4])^ and $00FFFFFF) = $00000000) then
            List.Add(X);
      end;
      List.Sort;
      SetLength(Result, 0);
      for X := 0 to List.Count - 1 do
        if (Length(Result) = 0) or (Result[High(Result)] <> List[X]) then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := List[X];
        end;
    finally
      List.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

class function TBarcodeParityTests.CaptureBarColumns(
  ASymbology: TReportBarcodeSymbology; const AValue: string;
  AObjW, AObjH: Integer): TArray<Integer>;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Obj: TReportBarcodeObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Cmd: TReportExportCommand;
  Fill: TReportExportFillRectangleCommand;
  X, Shift: Integer;
  List: TList<Integer>;
begin
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    DS.AppendRecord(['row1']);
    DS.First;

    Model := TReportModel.Create;
    try
      Obj := TReportBarcodeObject.Create;
      Obj.Bounds := Rect(10, 10, 10 + AObjW, 10 + AObjH);
      Obj.Value := AValue;
      Obj.Symbology := ASymbology;
      Obj.ShowText := False;
      Obj.BarColor := clBlack;

      Band := TReportBand.Create;
      Band.BandType := btPageHeader;
      Band.Height := 200;
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Doc := TReportExportDocument.Create;
      try
        Engine := TReportEngine.Create(Model, DS, nil, nil);
        try
          Engine.ExportDocument := Doc;
          Engine.Prepare;

          List := TList<Integer>.Create;
          try
            Shift := Model.PageSettings.Margins.Left;
            for Cmd in Doc.Pages[0].Commands do
              if Cmd is TReportExportFillRectangleCommand then
              begin
                Fill := TReportExportFillRectangleCommand(Cmd);
                if Fill.FillColor = clBlack then
                  for X := Fill.Bounds.Left - Shift to Fill.Bounds.Right - 1 - Shift do
                    List.Add(X);
              end;
            List.Sort;
            SetLength(Result, 0);
            for X := 0 to List.Count - 1 do
              if (Length(Result) = 0) or (Result[High(Result)] <> List[X]) then
              begin
                SetLength(Result, Length(Result) + 1);
                Result[High(Result)] := List[X];
              end;
          finally
            List.Free;
          end;
        finally
          Engine.Free;
        end;
      finally
        Doc.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

class procedure TBarcodeParityTests.AssertColumnsEqual(
  ASymbology: TReportBarcodeSymbology; const AValue: string;
  AObjW, AObjH: Integer);
var
  Expected, Actual: TArray<Integer>;
  I: Integer;
  DiffMsg: string;
begin
  Expected := CanvasBarColumns(ASymbology, AValue, AObjW, AObjH);
  Actual := CaptureBarColumns(ASymbology, AValue, AObjW, AObjH);

  Assert.IsTrue(Length(Expected) > 0,
    'fixture must draw bar ink on the preview side');

  DiffMsg := Format('preview columns=%d, PDF capture columns=%d',
    [Length(Expected), Length(Actual)]);
  if Length(Expected) <> Length(Actual) then
    Assert.AreEqual(Length(Expected), Length(Actual), DiffMsg);

  for I := 0 to High(Expected) do
    if Expected[I] <> Actual[I] then
    begin
      Assert.AreEqual(Expected[I], Actual[I],
        Format('bar column %d of %d differs (%s)',
          [I + 1, Length(Expected), DiffMsg]));
      Break;
    end;
end;

procedure TBarcodeParityTests.Test_Code39_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsCode39, '1234567890', 240, 64);
end;

procedure TBarcodeParityTests.Test_Code39_ShortValue_ColumnParity;
begin
  AssertColumnsEqual(bsCode39, 'ABC-123', 200, 64);
end;

procedure TBarcodeParityTests.Test_Legacy_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsLegacy, '1234567890', 240, 64);
end;

procedure TBarcodeParityTests.Test_EAN13_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsEAN13, '4006381333931', 240, 64);
end;

procedure TBarcodeParityTests.Test_EAN8_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsEAN8, '96385074', 240, 64);
end;

procedure TBarcodeParityTests.Test_UPCA_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsUPCA, '036000291452', 240, 64);
end;

procedure TBarcodeParityTests.Test_ITF14_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsITF14, '10614141000415', 300, 64);
end;

procedure TBarcodeParityTests.Test_QR_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsQR, 'HELLO', 150, 120);
end;

initialization
  TDUnitX.RegisterTestFixture(TBarcodeTests);
  TDUnitX.RegisterTestFixture(TBarcodeParityTests);

end.
