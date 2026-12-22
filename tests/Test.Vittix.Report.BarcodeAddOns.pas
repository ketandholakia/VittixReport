unit Test.Vittix.Report.BarcodeAddOns;

{
  EAN-2 / EAN-5 add-ons on EAN-13, UPC-A and UPC-E, written into the value
  after a '+'. Expected patterns are built here from the published tables, so
  they do not depend on the unit under test.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Types,
  System.Classes,
  System.Generics.Collections,
  Vcl.Graphics,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Engine,
  Vittix.Report.Export.Commands,
  Vittix.Report.Objects.Barcode;

type
  [TestFixture]
  TBarcodeAddOnTests = class
  private
    procedure CheckAddOn(ASymbology: TReportBarcodeSymbology;
      const AMain, AAddOn, AParity: string);
    procedure CheckNothing(ASymbology: TReportBarcodeSymbology;
      const AValue: string);
    procedure Capture(const AValue: string; AHeight: Integer; AShowText: Boolean;
      ABars: TList<TRect>; ATextRects: TList<TRect>; ATexts: TStringList;
      out AObject: TRect);
  public
    [Test] procedure Test_Ean2_AllFourParities;
    [Test] procedure Test_Ean5_ChecksumParities;
    [Test] procedure Test_UpcA_And_UpcE_TakeAddOns;
    [Test] procedure Test_BadAddOn_DrawsNothing;
    [Test] procedure Test_Ean8_TakesNoAddOn;
    [Test] procedure Test_Code128_PlusIsStillData;
    [Test] procedure Test_Export_ShowText_AddOnBarsAreShorterWithDigitsAbove;
    [Test] procedure Test_Export_NoText_AllBarsFullHeight;
    [Test] procedure Test_Export_LowObject_KeepsFullHeightAndOneText;
  end;

implementation

const
  LCode: array[0..9] of string = ('0001101', '0011001', '0010011', '0111101',
    '0100011', '0110001', '0101111', '0111011', '0110111', '0001011');
  GCode: array[0..9] of string = ('0100111', '0110011', '0011011', '0100001',
    '0011101', '0111001', '0000101', '0010001', '0001001', '0010111');

function ElementsToBits(const AElements: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AElements) do
    if Odd(I) then
      Result := Result + StringOfChar('1', Ord(AElements[I]) - 48)
    else
      Result := Result + StringOfChar('0', Ord(AElements[I]) - 48);
end;

function AddOnBits(const AAddOn, AParity: string): string;
var
  I, D: Integer;
begin
  Result := '1011'; // guard 01011; its leading space belongs to the gap
  for I := 1 to Length(AAddOn) do
  begin
    D := Ord(AAddOn[I]) - 48;
    if I > 1 then
      Result := Result + '01';
    if AParity[I] = 'L' then
      Result := Result + LCode[D]
    else
      Result := Result + GCode[D];
  end;
end;

procedure TBarcodeAddOnTests.CheckAddOn(ASymbology: TReportBarcodeSymbology;
  const AMain, AAddOn, AParity: string);
var
  Main: string;
begin
  Main := ElementsToBits(EncodeBarcodeElements(ASymbology, AMain));
  Assert.IsTrue(Main <> '', 'main symbol ' + AMain);
  Assert.AreEqual(Main + StringOfChar('0', 9) + AddOnBits(AAddOn, AParity),
    ElementsToBits(EncodeBarcodeElements(ASymbology, AMain + '+' + AAddOn)),
    AMain + '+' + AAddOn);
end;

procedure TBarcodeAddOnTests.CheckNothing(ASymbology: TReportBarcodeSymbology;
  const AValue: string);
begin
  Assert.AreEqual('', EncodeBarcodeElements(ASymbology, AValue), AValue);
end;

procedure TBarcodeAddOnTests.Test_Ean2_AllFourParities;
begin
  CheckAddOn(bsEAN13, '9780306406157', '00', 'LL');
  CheckAddOn(bsEAN13, '9780306406157', '53', 'LG');
  CheckAddOn(bsEAN13, '9780306406157', '10', 'GL');
  CheckAddOn(bsEAN13, '978030640615', '03', 'GG'); // 12-digit main
end;

procedure TBarcodeAddOnTests.Test_Ean5_ChecksumParities;
begin
  CheckAddOn(bsEAN13, '9780306406157', '00000', 'GGLLL');  // checksum 0
  CheckAddOn(bsEAN13, '9780306406157', '52495', 'GLGLL');  // 1
  CheckAddOn(bsEAN13, '9780306406157', '05415', 'GLGLL');  // 1
  CheckAddOn(bsEAN13, '9780306406157', '90000', 'LGLGL');  // 7
end;

procedure TBarcodeAddOnTests.Test_UpcA_And_UpcE_TakeAddOns;
begin
  CheckAddOn(bsUPCA, '036000291452', '53', 'LG');
  CheckAddOn(bsUPCA, '036000291452', '52495', 'GLGLL');
  CheckAddOn(bsUPCE, '654321', '53', 'LG');
  CheckAddOn(bsUPCE, '654321', '52495', 'GLGLL');
end;

procedure TBarcodeAddOnTests.Test_BadAddOn_DrawsNothing;
const
  Bad: array[0..8] of string = ('', '9', '123', '1234', '123456', '9000a',
    '90+00', ' 12', '12 ');
var
  S: string;
begin
  for S in Bad do
    CheckNothing(bsEAN13, '9780306406157+' + S);
  CheckNothing(bsEAN13, '+90000');
  CheckNothing(bsEAN13, '9780306406150+90000'); // wrong main check digit
end;

procedure TBarcodeAddOnTests.Test_Ean8_TakesNoAddOn;
begin
  CheckNothing(bsEAN8, '96385074+12');
end;

procedure TBarcodeAddOnTests.Test_Code128_PlusIsStillData;
begin
  Assert.AreNotEqual(EncodeBarcodeElements(bsCode128, 'A'),
    EncodeBarcodeElements(bsCode128, 'A+12'));
end;

procedure TBarcodeAddOnTests.Capture(const AValue: string; AHeight: Integer;
  AShowText: Boolean; ABars: TList<TRect>; ATextRects: TList<TRect>;
  ATexts: TStringList; out AObject: TRect);
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Obj: TReportBarcodeObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Cmd: TReportExportCommand;
  Fill: TReportExportFillRectangleCommand;
  Frame: TRect;
begin
  DS := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  try
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    DS.AppendRecord(['row1']);
    DS.First;

    Obj := TReportBarcodeObject.Create;
    Obj.Bounds := Rect(10, 10, 310, 10 + AHeight);
    Obj.Value := AValue;
    Obj.Symbology := bsEAN13;
    Obj.ShowText := AShowText;
    Obj.BarColor := clBlack;

    Band := TReportBand.Create;
    Band.BandType := btPageHeader;
    Band.Height := 120;
    Band.Children.Add(Obj);
    Model.Objects.Add(Band);

    Doc := TReportExportDocument.Create;
    try
      Engine := TReportEngine.Create(Model, DS, nil, nil);
      try
        Engine.ExportDocument := Doc;
        Engine.Prepare;
      finally
        Engine.Free;
      end;
      AObject := Rect(0, 0, 0, 0);
      for Cmd in Doc.Pages[0].Commands do
        if Cmd is TReportExportFillRectangleCommand then
        begin
          Fill := TReportExportFillRectangleCommand(Cmd);
          Frame := Fill.Bounds;
          if Fill.FillColor = clBlack then
            ABars.Add(Frame)
          else if Frame.Width = 300 then
            AObject := Frame; // the object's background
        end
        else if Cmd is TReportExportTextCommand then
        begin
          ATexts.Add(TReportExportTextCommand(Cmd).Text);
          ATextRects.Add(TReportExportTextCommand(Cmd).Bounds);
        end;
    finally
      Doc.Free;
    end;
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TBarcodeAddOnTests.Test_Export_ShowText_AddOnBarsAreShorterWithDigitsAbove;
const
  MainBars = 30;
  AddBars = 16;
var
  Bars, TextRects: TList<TRect>;
  Texts: TStringList;
  Obj: TRect;
  I: Integer;
begin
  Bars := TList<TRect>.Create;
  TextRects := TList<TRect>.Create;
  Texts := TStringList.Create;
  try
    Capture('9780306406157+90000', 80, True, Bars, TextRects, Texts, Obj);
    Assert.AreEqual(MainBars + AddBars, Integer(Bars.Count));
    for I := 0 to Bars.Count - 1 do
    begin
      Assert.AreEqual(Integer(Obj.Bottom - 16), Integer(Bars[I].Bottom));
      if I < MainBars then
        Assert.AreEqual(Integer(Obj.Top + 4), Integer(Bars[I].Top), 'main bar')
      else
        Assert.AreEqual(Integer(Obj.Top + 16), Integer(Bars[I].Top), 'add-on bar');
    end;
    Assert.AreEqual(2, Integer(Texts.Count));
    Assert.AreEqual('9780306406157', Texts[0]);
    Assert.AreEqual(Integer(Bars[MainBars - 1].Right), Integer(TextRects[0].Right));
    Assert.AreEqual('90000', Texts[1]);
    Assert.AreEqual(Integer(Bars[MainBars].Left), Integer(TextRects[1].Left));
    Assert.AreEqual(Integer(Bars[Bars.Count - 1].Right), Integer(TextRects[1].Right));
    Assert.AreEqual(Integer(Obj.Top + 4), Integer(TextRects[1].Top));
    Assert.AreEqual(Integer(Obj.Top + 16), Integer(TextRects[1].Bottom));
  finally
    Texts.Free;
    TextRects.Free;
    Bars.Free;
  end;
end;

procedure TBarcodeAddOnTests.Test_Export_NoText_AllBarsFullHeight;
var
  Bars, TextRects: TList<TRect>;
  Texts: TStringList;
  Obj, Bar: TRect;
begin
  Bars := TList<TRect>.Create;
  TextRects := TList<TRect>.Create;
  Texts := TStringList.Create;
  try
    Capture('9780306406157+90000', 80, False, Bars, TextRects, Texts, Obj);
    Assert.AreEqual(46, Integer(Bars.Count));
    for Bar in Bars do
    begin
      Assert.AreEqual(Integer(Obj.Top + 4), Integer(Bar.Top));
      Assert.AreEqual(Integer(Obj.Bottom - 4), Integer(Bar.Bottom));
    end;
    Assert.AreEqual(0, Integer(Texts.Count));
  finally
    Texts.Free;
    TextRects.Free;
    Bars.Free;
  end;
end;

procedure TBarcodeAddOnTests.Test_Export_LowObject_KeepsFullHeightAndOneText;
var
  Bars, TextRects: TList<TRect>;
  Texts: TStringList;
  Obj, Bar: TRect;
begin
  Bars := TList<TRect>.Create;
  TextRects := TList<TRect>.Create;
  Texts := TStringList.Create;
  try
    // 24 px of bar height or less leaves no room for digits above the add-on.
    Capture('9780306406157+53', 44, True, Bars, TextRects, Texts, Obj);
    Assert.AreEqual(37, Integer(Bars.Count));
    for Bar in Bars do
      Assert.AreEqual(Integer(Obj.Top + 4), Integer(Bar.Top));
    Assert.AreEqual('9780306406157+53', Texts.CommaText);
  finally
    Texts.Free;
    TextRects.Free;
    Bars.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TBarcodeAddOnTests);

end.
