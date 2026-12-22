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
    // Linear symbologies, slice 2: UPC-E, Code 93
    [Test] procedure Test_EAN13_EveryDigit_InOddAndEvenParityPositions;
    [Test] procedure Test_Symbology_Slice2ValuesAreAppended;
    [Test] procedure Test_UPCE_Expand_AllBranches;
    [Test] procedure Test_UPCE_Expand_Invalid;
    [Test] procedure Test_UPCE_8Digit_CheckVerified_AllBranches;
    [Test] procedure Test_UPCE_6And7And8Digits_SameSymbol;
    [Test] procedure Test_UPCE_Elements_KnownVector_NumberSystem0;
    [Test] procedure Test_UPCE_Elements_KnownVector_NumberSystem1;
    [Test] procedure Test_UPCE_Elements_PublishedExample_654321;
    [Test] procedure Test_UPCE_Invalid_NoOutput;
    [Test] procedure Test_Code93_Patterns_AreStructurallySound;
    [Test] procedure Test_Code93_Patterns_SpotValues;
    [Test] procedure Test_Code93_CheckChars_Vectors;
    [Test] procedure Test_Code93_CheckChars_UnsupportedIsEmpty;
    [Test] procedure Test_Code93_Elements_KnownVector;
    [Test] procedure Test_Code93_Lowercase_SameAsUpper;
    [Test] procedure Test_Code93_Invalid_NoOutput;
    [Test] procedure Test_Object_Draws_Slice2Symbologies;
    [Test] procedure Test_Object_Invalid_Slice2Symbologies_DrawNothing;
    // Code 93 Full ASCII
    [Test] procedure Test_Code93Full_Ordinal_IsAppended;
    [Test] procedure Test_Code93Full_Expand_MatchesPublishedTable_All128;
    [Test] procedure Test_Code93Full_Expand_RejectsEmptyAndNonAscii;
    [Test] procedure Test_Code93Full_Elements_KnownVector_LowercaseA;
    [Test] procedure Test_Code93Full_Elements_KnownVector_ControlCharacter;
    [Test] procedure Test_Code93Full_PlainCharacters_SameSymbolAsCode93;
    [Test] procedure Test_Code93Full_Asterisk_IsEncodedAsData;
    [Test] procedure Test_Code93_StillUpcasesLowercase;
    [Test] procedure Test_Code93Full_Invalid_NoOutput;
    [Test] procedure Test_Object_Draws_Code93Full;
    [Test] procedure Test_Object_Invalid_Code93Full_DrawsNothing;
    // ITF-14 bearer bars
    [Test] procedure Test_Bearer_DefaultsToFalse;
    [Test] procedure Test_Bearer_Plan_ReturnsTopBottomLeftRight;
    [Test] procedure Test_Bearer_Plan_ThicknessIsTwoModulesMinTwoPixels;
    [Test] procedure Test_Bearer_Plan_BarsSitInsideTheFrame;
    [Test] procedure Test_Bearer_Plan_WithText_FrameStopsAboveTheTextStrip;
    [Test] procedure Test_Bearer_Plan_TinyObject_NoFrameAndBarsUnchanged;
    [Test] procedure Test_Bearer_Plan_NoElements_NoFrame;
    [Test] procedure Test_Bearer_Draw_On_PaintsAllFourEdges;
    [Test] procedure Test_Bearer_Draw_Off_LooksAsBefore;
    [Test] procedure Test_Bearer_OtherSymbologies_Ignore;
    [Test] procedure Test_Bearer_Json_KeyOmittedWhenFalse;
    [Test] procedure Test_Bearer_Json_RoundTrips;
    [Test] procedure Test_Bearer_Json_MissingKeyLoadsFalse;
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
    [Test] procedure Test_UPCE_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_Code93_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_Code93Full_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_ITF14_Bearer_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_ITF14_Bearer_CaptureContainsTheFrame;
    [Test] procedure Test_QR_BarsMatchPreview_ColumnParity;
    [Test] procedure Test_AddOn_BarsMatchPreview_ColumnParity;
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
  Vittix.Report.Serializer,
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

{ --- Linear symbologies, slice 2: UPC-E and Code 93 --- }

const
  // Digit codes as module strings. Odd parity = the standard left-hand code,
  // even parity = the standard G code (checked against widths published for
  // UPC-E: 4 odd = 1-1-3-2, 4 even = 2-3-1-1, ...).
  UpcOdd: array[0..9] of string = ('0001101', '0011001', '0010011', '0111101',
    '0100011', '0110001', '0101111', '0111011', '0110111', '0001011');
  UpcEven: array[0..9] of string = ('0100111', '0110011', '0011011', '0100001',
    '0011101', '0111001', '0000101', '0010001', '0001001', '0010111');

// Builds a UPC-E module string for the six digits with a parity pattern such
// as 'EOEEOO' (E = even code, O = odd code).
function UpceBits(const ADigits, AParity: string): string;
var
  I: Integer;
begin
  Result := '101';
  for I := 1 to 6 do
    if AParity[I] = 'E' then
      Result := Result + UpcEven[Ord(ADigits[I]) - 48]
    else
      Result := Result + UpcOdd[Ord(ADigits[I]) - 48];
  Result := Result + '010101';
end;

// Code 93 reference table, value order 0..46 (0-9, A-Z, - . space $ / + %,
// then the four shift characters), as published on the Code 93 page.
function Code93RefBits(AIndex: Integer): string;
const
  T: array[0..46] of string = (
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
begin
  Result := T[AIndex];
end;

function Code93RefIndex(AChar: Char): Integer;
const
  Chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%';
begin
  Result := Pos(AChar, Chars) - 1;
end;

procedure TBarcodeTests.Test_EAN13_EveryDigit_InOddAndEvenParityPositions;
var
  D, I: Integer;
  Body, Full, Bits, R, Expect: string;
  Sum: Integer;
  function RightCode(ADigit: Integer): string;
  var
    K: Integer;
  begin
    // The right-hand code is the bit complement of the odd-parity code.
    Result := '';
    for K := 1 to 7 do
      if UpcOdd[ADigit][K] = '1' then Result := Result + '0' else Result := Result + '1';
  end;
begin
  // First digit 1 selects parity LLGLGG for the six left digits, so every
  // digit D below is encoded in the even-parity (G) positions 3, 5 and 6.
  // Expected bits come from the tables
  // in this unit, which are the published digit codes.
  for D := 0 to 9 do
  begin
    Body := '1' + '34' + IntToStr(D) + '5' + IntToStr(D) + IntToStr(D) + '78901';
    Sum := 0;
    for I := 1 to 12 do
      if Odd(I) then Inc(Sum, Ord(Body[I]) - 48)
      else Inc(Sum, 3 * (Ord(Body[I]) - 48));
    Full := Body + IntToStr((10 - Sum mod 10) mod 10);
    Bits := '101' + UpcOdd[3] + UpcOdd[4] + UpcEven[D] + UpcOdd[5] +
      UpcEven[D] + UpcEven[D] + '01010';
    for I := 8 to 13 do
      Bits := Bits + RightCode(Ord(Full[I]) - 48);
    Bits := Bits + '101';
    Expect := RunLengths(Bits);
    Assert.AreEqual(Expect, EncodeBarcodeElements(bsEAN13, Full),
      'digit ' + IntToStr(D) + ' in ' + Full);
  end;
end;

procedure TBarcodeTests.Test_Symbology_Slice2ValuesAreAppended;
begin
  Assert.AreEqual(7, Ord(bsITF14));
  Assert.AreEqual(8, Ord(bsUPCE));
  Assert.AreEqual(9, Ord(bsCode93));
end;

procedure TBarcodeTests.Test_UPCE_Expand_AllBranches;
begin
  // Zero-suppression rule per last digit (0-2, 3, 4, 5-9).
  Assert.AreEqual('01200000345', UPCEExpandToUPCA('123450', 0));
  Assert.AreEqual('04210000526', UPCEExpandToUPCA('425261', 0));
  Assert.AreEqual('01220000345', UPCEExpandToUPCA('123452', 0) );
  Assert.AreEqual('01230000045', UPCEExpandToUPCA('123453', 0));
  Assert.AreEqual('01234000005', UPCEExpandToUPCA('123454', 0));
  Assert.AreEqual('01234500005', UPCEExpandToUPCA('123455', 0));
  Assert.AreEqual('01234500009', UPCEExpandToUPCA('123459', 0));
  // Published example: UPC-E 654321 <-> UPC-A 065100004327 / 165100004324.
  Assert.AreEqual('06510000432', UPCEExpandToUPCA('654321', 0));
  Assert.AreEqual('16510000432', UPCEExpandToUPCA('654321', 1));
end;

procedure TBarcodeTests.Test_UPCE_Expand_Invalid;
begin
  Assert.AreEqual('', UPCEExpandToUPCA('12345', 0), 'too short');
  Assert.AreEqual('', UPCEExpandToUPCA('1234567', 0), 'too long');
  Assert.AreEqual('', UPCEExpandToUPCA('12345A', 0), 'non-numeric');
  Assert.AreEqual('', UPCEExpandToUPCA('123456', 2), 'number system');
end;

procedure TBarcodeTests.Test_UPCE_8Digit_CheckVerified_AllBranches;
begin
  // 8-digit input = number system + 6 digits + UPC-A check digit.
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCE, '01234505'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCE, '04252614'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCE, '01234523'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCE, '01234531'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCE, '01234543'));
  Assert.AreNotEqual('', EncodeBarcodeElements(bsUPCE, '01234558'));
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '01234506'), 'wrong check');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '04252615'), 'wrong check');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '01234550'), 'wrong check');
end;

procedure TBarcodeTests.Test_UPCE_6And7And8Digits_SameSymbol;
var
  E: string;
begin
  E := EncodeBarcodeElements(bsUPCE, '04252614');
  Assert.AreNotEqual('', E);
  Assert.AreEqual(E, EncodeBarcodeElements(bsUPCE, '0425261'));
  Assert.AreEqual(E, EncodeBarcodeElements(bsUPCE, '425261'));
  Assert.AreEqual(51, BarcodeElementTotalUnits(E));
end;

procedure TBarcodeTests.Test_UPCE_Elements_KnownVector_NumberSystem0;
begin
  // UPC-A 042100005264 = UPC-E 425261, number system 0, check 4: EOEEOO.
  Assert.AreEqual(RunLengths(UpceBits('425261', 'EOEEOO')),
    EncodeBarcodeElements(bsUPCE, '04252614'));
end;

procedure TBarcodeTests.Test_UPCE_Elements_KnownVector_NumberSystem1;
begin
  // Number system 1 uses the inverse parity of system 0: check 1 -> EEOEOO
  // for system 0, so OOEOEE for system 1. 1425261 expands to 14210000526,
  // check digit 1.
  Assert.AreEqual(RunLengths(UpceBits('425261', 'OOEOEE')),
    EncodeBarcodeElements(bsUPCE, '14252611'));
  Assert.AreEqual(EncodeBarcodeElements(bsUPCE, '14252611'),
    EncodeBarcodeElements(bsUPCE, '1425261'));
end;

procedure TBarcodeTests.Test_UPCE_Elements_PublishedExample_654321;
begin
  // The published module widths for UPC-E 654321 (parity EOEOEO, check 7):
  // 1-1-1 4-1-1-1 1-2-3-1 2-3-1-1 1-4-1-1 2-2-1-2 2-2-2-1 1-1-1-1-1-1
  Assert.AreEqual(
    '111' + '4111' + '1231' + '2311' + '1411' + '2212' + '2221' + '111111',
    EncodeBarcodeElements(bsUPCE, '06543217'));
end;

procedure TBarcodeTests.Test_UPCE_Invalid_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '2425261'), 'number system 2');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '42526'), 'too short');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '042526145'), 'too long');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, '0425A61'), 'non-numeric');
  Assert.AreEqual('', EncodeBarcodeElements(bsUPCE, ''), 'empty');
end;

procedure TBarcodeTests.Test_Code93_Patterns_AreStructurallySound;
var
  Chars, Bits, Seen: string;
  I, J, Bars, Spaces: Integer;
begin
  Chars := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%*';
  Seen := '|';
  for I := 1 to Length(Chars) do
  begin
    Bits := Code93PatternBits(Chars[I]);
    Assert.AreEqual(9, Length(Bits), 'length of ' + Chars[I]);
    Assert.AreEqual('1', Bits[1], 'starts with a bar: ' + Chars[I]);
    Assert.AreEqual('0', Bits[9], 'ends with a space: ' + Chars[I]);
    Bars := 0;
    Spaces := 0;
    for J := 1 to 9 do
      if (J = 1) or (Bits[J] <> Bits[J - 1]) then
        if Bits[J] = '1' then Inc(Bars) else Inc(Spaces);
    Assert.AreEqual(3, Bars, 'three bars: ' + Chars[I]);
    Assert.AreEqual(3, Spaces, 'three spaces: ' + Chars[I]);
    Assert.AreEqual(0, Pos('|' + Bits + '|', Seen), 'unique: ' + Chars[I]);
    Seen := Seen + Bits + '|';
  end;
end;

procedure TBarcodeTests.Test_Code93_Patterns_SpotValues;
var
  I: Integer;
  Chars: string;
begin
  Assert.AreEqual('100010100', Code93PatternBits('0'));
  Assert.AreEqual('110101000', Code93PatternBits('A'));
  Assert.AreEqual('110101110', Code93PatternBits('%'));
  Assert.AreEqual('111010010', Code93PatternBits(' '));
  Assert.AreEqual('101011110', Code93PatternBits('*'), 'start/stop');
  Assert.AreEqual('', Code93PatternBits('a'), 'unsupported');
  // The whole 43-character table against the independent reference.
  Chars := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%';
  for I := 1 to Length(Chars) do
    Assert.AreEqual(Code93RefBits(I - 1), Code93PatternBits(Chars[I]),
      'pattern of ' + Chars[I]);
end;

procedure TBarcodeTests.Test_Code93_CheckChars_Vectors;
begin
  // TEST93: C = '+' (41), K = '6'.
  Assert.AreEqual('+6', Code93CheckChars('TEST93'));
  Assert.AreEqual('00', Code93CheckChars('0'));
  Assert.AreEqual('AU', Code93CheckChars('A'));
end;

procedure TBarcodeTests.Test_Code93_CheckChars_UnsupportedIsEmpty;
begin
  Assert.AreEqual('', Code93CheckChars(''));
  Assert.AreEqual('', Code93CheckChars('AB*C'));
end;

procedure TBarcodeTests.Test_Code93_Elements_KnownVector;
var
  Bits, Data: string;
  I: Integer;
  Elements: string;
begin
  Data := 'TEST93+6';
  Bits := '101011110'; // start '*'
  for I := 1 to Length(Data) do
    Bits := Bits + Code93RefBits(Code93RefIndex(Data[I]));
  Bits := Bits + '101011110' + '1'; // stop '*' + termination bar
  Elements := EncodeBarcodeElements(bsCode93, 'TEST93');
  Assert.AreEqual(RunLengths(Bits), Elements);
  Assert.AreEqual(9 * (6 + 4) + 1, BarcodeElementTotalUnits(Elements));
end;

procedure TBarcodeTests.Test_Code93_Lowercase_SameAsUpper;
begin
  Assert.AreNotEqual('', EncodeBarcodeElements(bsCode93, 'TEST93'));
  Assert.AreEqual(EncodeBarcodeElements(bsCode93, 'TEST93'),
    EncodeBarcodeElements(bsCode93, 'test93'));
end;

procedure TBarcodeTests.Test_Code93_Invalid_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsCode93, ''), 'empty');
  Assert.AreEqual('', EncodeBarcodeElements(bsCode93, 'TE*ST'), 'start/stop char in data');
  Assert.AreEqual('', EncodeBarcodeElements(bsCode93, 'AB~C'), 'unsupported char');
end;

procedure TBarcodeTests.Test_Object_Draws_Slice2Symbologies;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsUPCE, '04252614');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100, 'UPC-E');
  finally
    Bmp.Free;
  end;
  Bmp := DrawBarcode(bsCode93, 'TEST93');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100, 'Code 93');
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Object_Invalid_Slice2Symbologies_DrawNothing;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsUPCE, '04252615');
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp), 'UPC-E');
  finally
    Bmp.Free;
  end;
  Bmp := DrawBarcode(bsCode93, 'AB~C');
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp), 'Code 93');
  finally
    Bmp.Free;
  end;
end;

const
  // Published Code 93 Full ASCII table, one entry per ASCII code 0..127.
  // ($) (%) (/) (+) are the four special symbols that prefix a letter.
  CODE93_FULL_REF: array[0..127] of string = (
    '(%)U', '($)A', '($)B', '($)C', '($)D', '($)E', '($)F', '($)G',
    '($)H', '($)I', '($)J', '($)K', '($)L', '($)M', '($)N', '($)O',
    '($)P', '($)Q', '($)R', '($)S', '($)T', '($)U', '($)V', '($)W',
    '($)X', '($)Y', '($)Z', '(%)A', '(%)B', '(%)C', '(%)D', '(%)E',
    ' ', '(/)A', '(/)B', '(/)C', '$', '%', '(/)F', '(/)G',
    '(/)H', '(/)I', '(/)J', '+', '(/)L', '-', '.', '/',
    '0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', '(/)Z', '(%)F', '(%)G', '(%)H', '(%)I', '(%)J',
    '(%)V', 'A', 'B', 'C', 'D', 'E', 'F', 'G',
    'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O',
    'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W',
    'X', 'Y', 'Z', '(%)K', '(%)L', '(%)M', '(%)N', '(%)O',
    '(%)W', '(+)A', '(+)B', '(+)C', '(+)D', '(+)E', '(+)F', '(+)G',
    '(+)H', '(+)I', '(+)J', '(+)K', '(+)L', '(+)M', '(+)N', '(+)O',
    '(+)P', '(+)Q', '(+)R', '(+)S', '(+)T', '(+)U', '(+)V', '(+)W',
    '(+)X', '(+)Y', '(+)Z', '(%)P', '(%)Q', '(%)R', '(%)S', '(%)T');

// Converts the published notation to the unit's: ($)->a, (%)->b, (/)->c, (+)->d.
function Code93FullRefSymbols(AAscii: Integer): string;
var
  S: string;
begin
  S := CODE93_FULL_REF[AAscii];
  if (Length(S) = 4) and (S[1] = '(') then
  begin
    case S[2] of
      '$': Result := 'a';
      '%': Result := 'b';
      '/': Result := 'c';
    else
      Result := 'd';
    end;
    Result := Result + S[4];
  end
  else
    Result := S;
end;

// Symbol values 0..46 of a symbols string in the unit's notation.
function Code93FullValues(const ASymbols: string): TArray<Integer>;
var
  I, P: Integer;
begin
  SetLength(Result, Length(ASymbols));
  for I := 1 to Length(ASymbols) do
    case ASymbols[I] of
      'a': Result[I - 1] := 43;
      'b': Result[I - 1] := 44;
      'c': Result[I - 1] := 45;
      'd': Result[I - 1] := 46;
    else
      begin
        P := Code93RefIndex(ASymbols[I]);
        Result[I - 1] := P;
      end;
    end;
end;

procedure TBarcodeTests.Test_Code93Full_Ordinal_IsAppended;
begin
  Assert.AreEqual(9, Ord(bsCode93));
  Assert.AreEqual(10, Ord(bsCode93Full));
end;

procedure TBarcodeTests.Test_Code93Full_Expand_MatchesPublishedTable_All128;
var
  I: Integer;
begin
  for I := 0 to 127 do
    Assert.AreEqual(Code93FullRefSymbols(I), Code93FullAsciiExpand(Chr(I)),
      'ASCII ' + IntToStr(I));
end;

procedure TBarcodeTests.Test_Code93Full_Expand_RejectsEmptyAndNonAscii;
begin
  Assert.AreEqual('', Code93FullAsciiExpand(''));
  Assert.AreEqual('', Code93FullAsciiExpand('ab' + Chr(128)));
  Assert.AreEqual('', Code93FullAsciiExpand(Chr(955)));
end;

procedure TBarcodeTests.Test_Code93Full_Elements_KnownVector_LowercaseA;
var
  Bits: string;
begin
  // 'a' = (+)A, symbol values 46 and 10. C = (10*1 + 46*2) mod 47 = 8,
  // K = (8*1 + 10*2 + 46*3) mod 47 = 25.
  Bits := '101011110' + Code93RefBits(46) + Code93RefBits(10) +
    Code93RefBits(8) + Code93RefBits(25) + '101011110' + '1';
  Assert.AreEqual(RunLengths(Bits), EncodeBarcodeElements(bsCode93Full, 'a'));
  Assert.AreEqual(9 * (2 + 4) + 1,
    BarcodeElementTotalUnits(EncodeBarcodeElements(bsCode93Full, 'a')));
end;

procedure TBarcodeTests.Test_Code93Full_Elements_KnownVector_ControlCharacter;
var
  Bits: string;
begin
  // TAB (ASCII 9) = ($)I, values 43 and 18. C = (18 + 43*2) mod 47 = 10,
  // K = (10 + 18*2 + 43*3) mod 47 = 175 mod 47 = 34.
  Bits := '101011110' + Code93RefBits(43) + Code93RefBits(18) +
    Code93RefBits(10) + Code93RefBits(34) + '101011110' + '1';
  Assert.AreEqual(RunLengths(Bits), EncodeBarcodeElements(bsCode93Full, #9));
end;

procedure TBarcodeTests.Test_Code93Full_PlainCharacters_SameSymbolAsCode93;
begin
  Assert.AreNotEqual('', EncodeBarcodeElements(bsCode93, 'TEST93'));
  Assert.AreEqual(EncodeBarcodeElements(bsCode93, 'TEST93'),
    EncodeBarcodeElements(bsCode93Full, 'TEST93'));
  Assert.AreEqual(EncodeBarcodeElements(bsCode93, 'A-B. $/+%'),
    EncodeBarcodeElements(bsCode93Full, 'A-B. $/+%'));
end;

procedure TBarcodeTests.Test_Code93Full_Asterisk_IsEncodedAsData;
begin
  // '*' is (/)J in Full ASCII, not the start/stop symbol.
  Assert.AreNotEqual('', EncodeBarcodeElements(bsCode93Full, 'A*B'));
  Assert.AreEqual('', EncodeBarcodeElements(bsCode93, 'A*B'),
    'plain Code 93 still rejects it');
end;

procedure TBarcodeTests.Test_Code93_StillUpcasesLowercase;
begin
  // Existing behaviour must not change: plain Code 93 upcases, Full ASCII
  // encodes lowercase through the (+) prefix.
  Assert.AreEqual(EncodeBarcodeElements(bsCode93, 'ABC'),
    EncodeBarcodeElements(bsCode93, 'abc'));
  Assert.AreNotEqual(EncodeBarcodeElements(bsCode93Full, 'ABC'),
    EncodeBarcodeElements(bsCode93Full, 'abc'));
end;

procedure TBarcodeTests.Test_Code93Full_Invalid_NoOutput;
begin
  Assert.AreEqual('', EncodeBarcodeElements(bsCode93Full, ''), 'empty');
  Assert.AreEqual('', EncodeBarcodeElements(bsCode93Full, 'A' + Chr(200)), 'non-ASCII');
end;

procedure TBarcodeTests.Test_Object_Draws_Code93Full;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsCode93Full, 'Ab-9' + #9 + 'z');
  try
    Assert.IsTrue(CountDarkPixels(Bmp) > 100);
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Object_Invalid_Code93Full_DrawsNothing;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBarcode(bsCode93Full, 'A' + Chr(200));
  try
    Assert.AreEqual(0, CountDarkPixels(Bmp));
  finally
    Bmp.Free;
  end;
end;

const
  ITF_VALUE = '10614141000415';

function BearerElements: string;
begin
  Result := EncodeBarcodeElements(bsITF14, ITF_VALUE);
end;

// Thickness the plan must use: twice the narrow module, at least 2 px.
function ExpectedBearerThickness(const AElements: string; ADrawW: Integer): Integer;
begin
  Result := Round(2 * ADrawW / (BarcodeElementTotalUnits(AElements) + 8));
  if Result < 2 then
    Result := 2;
end;

procedure TBarcodeTests.Test_Bearer_DefaultsToFalse;
var
  Obj: TReportBarcodeObject;
begin
  Obj := TReportBarcodeObject.Create;
  try
    Assert.IsFalse(Obj.BearerBar);
  finally
    Obj.Free;
  end;
end;

procedure TBarcodeTests.Test_Bearer_Plan_ReturnsTopBottomLeftRight;
var
  Plan: TArray<TRect>;
  BT, BB, T: Integer;
  R: TRect;
begin
  R := Rect(10, 10, 310, 74);
  BT := R.Top + 4;
  BB := R.Bottom - 4;
  Plan := PlanITF14Bearer(R, False, BearerElements, 292, BT, BB);
  T := ExpectedBearerThickness(BearerElements, 292);
  Assert.AreEqual(4, Integer(Length(Plan)));
  // The outer edge is 2 px inside the object: Rect(12, 12, 308, 72).
  Assert.AreEqual(Rect(12, 12, 308, 12 + T), Plan[0], 'top');
  Assert.AreEqual(Rect(12, 72 - T, 308, 72), Plan[1], 'bottom');
  Assert.AreEqual(Rect(12, 12 + T, 12 + T, 72 - T), Plan[2], 'left');
  Assert.AreEqual(Rect(308 - T, 12 + T, 308, 72 - T), Plan[3], 'right');
end;

procedure TBarcodeTests.Test_Bearer_Plan_ThicknessIsTwoModulesMinTwoPixels;
var
  Plan: TArray<TRect>;
  BT, BB: Integer;
begin
  // A wide object has a wide module: the frame follows it.
  BT := 14; BB := 70;
  Plan := PlanITF14Bearer(Rect(10, 10, 610, 74), False, BearerElements, 592, BT, BB);
  Assert.AreEqual(ExpectedBearerThickness(BearerElements, 592),
    Plan[0].Bottom - Plan[0].Top);
  Assert.IsTrue(Plan[0].Bottom - Plan[0].Top > 4, 'wider module, thicker frame');
  // A narrow object never goes below 2 px.
  BT := 14; BB := 70;
  Plan := PlanITF14Bearer(Rect(10, 10, 170, 74), False, BearerElements, 152, BT, BB);
  Assert.AreEqual(2, Plan[0].Bottom - Plan[0].Top);
end;

procedure TBarcodeTests.Test_Bearer_Plan_BarsSitInsideTheFrame;
var
  Plan: TArray<TRect>;
  BT, BB: Integer;
begin
  BT := 14; BB := 70;
  Plan := PlanITF14Bearer(Rect(10, 10, 310, 74), False, BearerElements, 292, BT, BB);
  Assert.AreEqual(Plan[0].Bottom + 1, BT, 'bars start one pixel under the top bar');
  Assert.AreEqual(Plan[1].Top - 1, BB, 'bars end one pixel above the bottom bar');
  // The first bar starts after the 4-module quiet zone, i.e. to the right of
  // the left bearer bar (and the last one ends before the right one).
  Assert.IsTrue(10 + 4 + Round(4 * 292 / (BarcodeElementTotalUnits(BearerElements) + 8))
    >= Plan[2].Right, 'left quiet zone holds the bearer bar');
  Assert.IsTrue(10 + 4 + 292 - Round(4 * 292 / (BarcodeElementTotalUnits(BearerElements) + 8))
    <= Plan[3].Left, 'right quiet zone holds the bearer bar');
end;

procedure TBarcodeTests.Test_Bearer_Plan_WithText_FrameStopsAboveTheTextStrip;
var
  Plan: TArray<TRect>;
  BT, BB: Integer;
begin
  BT := 14; BB := 58;
  Plan := PlanITF14Bearer(Rect(10, 10, 310, 74), True, BearerElements, 292, BT, BB);
  Assert.AreEqual(4, Integer(Length(Plan)));
  Assert.AreEqual(74 - 15, Plan[1].Bottom, 'frame bottom edge');
  Assert.IsTrue(Plan[1].Bottom <= 74 - 14, 'text strip starts at Bottom - 14');
end;

procedure TBarcodeTests.Test_Bearer_Plan_TinyObject_NoFrameAndBarsUnchanged;
var
  Plan: TArray<TRect>;
  BT, BB: Integer;
begin
  BT := 14; BB := 20;
  Plan := PlanITF14Bearer(Rect(10, 10, 310, 24), False, BearerElements, 292, BT, BB);
  Assert.AreEqual(0, Integer(Length(Plan)));
  Assert.AreEqual(14, BT);
  Assert.AreEqual(20, BB);
end;

procedure TBarcodeTests.Test_Bearer_Plan_NoElements_NoFrame;
var
  Plan: TArray<TRect>;
  BT, BB: Integer;
begin
  BT := 14; BB := 70;
  Plan := PlanITF14Bearer(Rect(10, 10, 310, 74), False, '', 292, BT, BB);
  Assert.AreEqual(0, Integer(Length(Plan)));
  Assert.AreEqual(14, BT);
  Assert.AreEqual(70, BB);
end;

function DrawBearerObject(ASymbology: TReportBarcodeSymbology;
  const AValue: string; ABearer: Boolean): TBitmap;
var
  Obj: TReportBarcodeObject;
  Ctx: TExpressionContext;
begin
  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(340, 100);
    Result.Canvas.Brush.Color := clWhite;
    Result.Canvas.FillRect(Rect(0, 0, 340, 100));
    Obj := TReportBarcodeObject.Create;
    try
      Obj.Bounds := Rect(10, 10, 310, 74);
      Obj.Value := AValue;
      Obj.Symbology := ASymbology;
      Obj.ShowText := False;
      Obj.BearerBar := ABearer;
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

procedure TBarcodeTests.Test_Bearer_Draw_On_PaintsAllFourEdges;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBearerObject(bsITF14, ITF_VALUE, True);
  try
    Assert.AreEqual(Integer(clBlack), Integer(Bmp.Canvas.Pixels[150, 13]), 'top bar');
    Assert.AreEqual(Integer(clBlack), Integer(Bmp.Canvas.Pixels[150, 70]), 'bottom bar');
    Assert.AreEqual(Integer(clBlack), Integer(Bmp.Canvas.Pixels[13, 42]), 'left bar');
    Assert.AreEqual(Integer(clBlack), Integer(Bmp.Canvas.Pixels[306, 42]), 'right bar');
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Bearer_Draw_Off_LooksAsBefore;
var
  Bmp: TBitmap;
begin
  Bmp := DrawBearerObject(bsITF14, ITF_VALUE, False);
  try
    Assert.AreNotEqual(Integer(clBlack), Integer(Bmp.Canvas.Pixels[150, 13]), 'no top bar');
    Assert.AreNotEqual(Integer(clBlack), Integer(Bmp.Canvas.Pixels[13, 42]), 'no left bar');
  finally
    Bmp.Free;
  end;
end;

procedure TBarcodeTests.Test_Bearer_OtherSymbologies_Ignore;
var
  A, B: TBitmap;
  X, Y: Integer;
  Same: Boolean;
begin
  A := DrawBearerObject(bsCode128, 'ABC123', False);
  B := DrawBearerObject(bsCode128, 'ABC123', True);
  try
    Same := True;
    for Y := 0 to A.Height - 1 do
      for X := 0 to A.Width - 1 do
        if A.Canvas.Pixels[X, Y] <> B.Canvas.Pixels[X, Y] then
          Same := False;
    Assert.IsTrue(Same, 'BearerBar must not change a non-ITF-14 symbol');
  finally
    B.Free;
    A.Free;
  end;
end;

function BarcodeModelJSON(ABearer: Boolean): string;
var
  M: TReportModel;
  Band: TReportBand;
  Obj: TReportBarcodeObject;
begin
  M := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Band.BandType := btPageHeader;
    Band.Height := 100;
    Obj := TReportBarcodeObject.Create;
    Obj.Symbology := bsITF14;
    Obj.BearerBar := ABearer;
    Band.Children.Add(Obj);
    M.Objects.Add(Band);
    Result := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
end;

function LoadedBarcode(const AJSON: string; out AModel: TReportModel): TReportBarcodeObject;
var
  I, J: Integer;
begin
  Result := nil;
  AModel := TReportSerializer.LoadFromJSON(AJSON);
  for I := 0 to AModel.Objects.Count - 1 do
    if AModel.Objects[I] is TReportBand then
      for J := 0 to TReportBand(AModel.Objects[I]).Children.Count - 1 do
        if TReportBand(AModel.Objects[I]).Children[J] is TReportBarcodeObject then
          Exit(TReportBarcodeObject(TReportBand(AModel.Objects[I]).Children[J]));
end;

procedure TBarcodeTests.Test_Bearer_Json_KeyOmittedWhenFalse;
begin
  Assert.AreEqual(0, Pos('BearerBar', BarcodeModelJSON(False)),
    'files that do not use it stay exactly as before');
  Assert.IsTrue(Pos('"BearerBar"', BarcodeModelJSON(True)) > 0);
end;

procedure TBarcodeTests.Test_Bearer_Json_RoundTrips;
var
  M: TReportModel;
  Obj: TReportBarcodeObject;
begin
  Obj := LoadedBarcode(BarcodeModelJSON(True), M);
  try
    Assert.IsNotNull(Obj);
    Assert.IsTrue(Obj.BearerBar);
  finally
    M.Free;
  end;
end;

procedure TBarcodeTests.Test_Bearer_Json_MissingKeyLoadsFalse;
var
  M: TReportModel;
  Obj: TReportBarcodeObject;
begin
  Obj := LoadedBarcode(BarcodeModelJSON(False), M);
  try
    Assert.IsNotNull(Obj);
    Assert.IsFalse(Obj.BearerBar);
  finally
    M.Free;
  end;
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

var
  GParityBearer: Boolean = False;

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
      Obj.BearerBar := GParityBearer;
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

procedure TBarcodeParityTests.Test_AddOn_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsEAN13, '9780306406157+90000', 300, 80);
  AssertColumnsEqual(bsUPCE, '654321+53', 220, 60);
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
      Obj.BearerBar := GParityBearer;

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

procedure TBarcodeParityTests.Test_UPCE_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsUPCE, '04252614', 240, 64);
end;

procedure TBarcodeParityTests.Test_Code93_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsCode93, 'TEST93', 300, 64);
end;

procedure TBarcodeParityTests.Test_Code93Full_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsCode93Full, 'Ab-9' + #9 + 'z', 400, 64);
end;

procedure TBarcodeParityTests.Test_ITF14_Bearer_BarsMatchPreview_ColumnParity;
begin
  GParityBearer := True;
  try
    AssertColumnsEqual(bsITF14, '10614141000415', 300, 64);
  finally
    GParityBearer := False;
  end;
end;

procedure TBarcodeParityTests.Test_ITF14_Bearer_CaptureContainsTheFrame;
var
  Plan: TArray<TRect>;
  Elements: string;
  BarTop, BarBottom, I, K, Found: Integer;
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Obj: TReportBarcodeObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Cmd: TReportExportCommand;
  Fill: TReportExportFillRectangleCommand;
begin
  Elements := EncodeBarcodeElements(bsITF14, '10614141000415');
  BarTop := 14;
  BarBottom := 70;
  Plan := PlanITF14Bearer(Rect(10, 10, 310, 74), False, Elements, 292,
    BarTop, BarBottom);
  Assert.AreEqual(4, Integer(Length(Plan)), 'the plan must have a frame');

  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    DS.AppendRecord(['row1']);
    DS.First;
    Model := TReportModel.Create;
    try
      Obj := TReportBarcodeObject.Create;
      Obj.Bounds := Rect(10, 10, 310, 74);
      Obj.Value := '10614141000415';
      Obj.Symbology := bsITF14;
      Obj.ShowText := False;
      Obj.BarColor := clBlack;
      Obj.BearerBar := True;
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
          Found := 0;
          for I := 0 to High(Plan) do
            for Cmd in Doc.Pages[0].Commands do
              if Cmd is TReportExportFillRectangleCommand then
              begin
                Fill := TReportExportFillRectangleCommand(Cmd);
                if (Fill.FillColor = clBlack) and
                   (Fill.Bounds.Width = Plan[I].Width) and
                   (Fill.Bounds.Height = Plan[I].Height) then
                begin
                  Inc(Found);
                  Break;
                end;
              end;
          K := Found;
          Assert.AreEqual(4, K, 'export must carry all four frame rectangles');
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

procedure TBarcodeParityTests.Test_QR_BarsMatchPreview_ColumnParity;
begin
  AssertColumnsEqual(bsQR, 'HELLO', 150, 120);
end;

initialization
  TDUnitX.RegisterTestFixture(TBarcodeTests);
  TDUnitX.RegisterTestFixture(TBarcodeParityTests);

end.
