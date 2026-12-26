unit Test.Vittix.Designer.StyleRows;

{
  Pure logic behind the designer's Report > Styles dialog (conditional
  formatting slice 3a): colour text conversion, row validation, and the
  model round trip.
}

interface

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Graphics,
  DUnitX.TestFramework,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Frm.Styles.Helpers;

type
  [TestFixture]
  TStyleRowTests = class
  private
    function Row(const AName, AFont, ABack, ABorder: string): TStyleRow;
  public
    [Test] procedure Test_ColorToText_NoneIsEmpty;
    [Test] procedure Test_ColorToText_IsRrggbb;
    [Test] procedure Test_ColorToText_ResolvesSystemColors;
    [Test] procedure Test_TextToColor_EmptyIsNone;
    [Test] procedure Test_TextToColor_Hex;
    [Test] procedure Test_TextToColor_HexIsCaseAndBlankTolerant;
    [Test] procedure Test_TextToColor_DelphiName;
    [Test] procedure Test_TextToColor_RejectsGarbage;
    [Test] procedure Test_Color_RoundTrips;
    [Test] procedure Test_Validate_EmptyListIsValid;
    [Test] procedure Test_Validate_ValidRows;
    [Test] procedure Test_Validate_BlankNameIsRejectedWithRowNumber;
    [Test] procedure Test_Validate_DuplicateNameIgnoresCase;
    [Test] procedure Test_Validate_BadColourIsRejectedWithRowNumber;
    [Test] procedure Test_FromModel_NoStylesGivesNoRows;
    [Test] procedure Test_FromModel_FormatsColours;
    [Test] procedure Test_Apply_ReplacesStyles;
    [Test] procedure Test_Apply_TrimsNamesAndUnsetBecomesNone;
    [Test] procedure Test_Apply_EmptyRowsClearsStyles;
    [Test] procedure Test_FromModel_AfterApply_RoundTrips;
  end;

implementation

function TStyleRowTests.Row(const AName, AFont, ABack, ABorder: string): TStyleRow;
begin
  Result.Name := AName;
  Result.FontColor := AFont;
  Result.Background := ABack;
  Result.BorderColor := ABorder;
end;

procedure TStyleRowTests.Test_ColorToText_NoneIsEmpty;
begin
  Assert.AreEqual('', ColorToStyleText(clNone));
end;

procedure TStyleRowTests.Test_ColorToText_IsRrggbb;
begin
  Assert.AreEqual('#FF0000', ColorToStyleText(TColor($0000FF)));
  Assert.AreEqual('#123456', ColorToStyleText(TColor($563412)));
  Assert.AreEqual('#000000', ColorToStyleText(TColor(0)));
end;

procedure TStyleRowTests.Test_ColorToText_ResolvesSystemColors;
begin
  Assert.AreEqual(1, Integer(Pos('#', ColorToStyleText(clWindowText))));
  Assert.AreEqual(7, Integer(Length(ColorToStyleText(clWindow))));
end;

procedure TStyleRowTests.Test_TextToColor_EmptyIsNone;
var
  C: TColor;
begin
  Assert.IsTrue(TryStyleTextToColor('', C));
  Assert.AreEqual(Integer(clNone), Integer(C));
  Assert.IsTrue(TryStyleTextToColor('   ', C));
  Assert.AreEqual(Integer(clNone), Integer(C));
end;

procedure TStyleRowTests.Test_TextToColor_Hex;
var
  C: TColor;
begin
  Assert.IsTrue(TryStyleTextToColor('#FF0000', C));
  Assert.AreEqual(Integer($0000FF), Integer(C));
  Assert.IsTrue(TryStyleTextToColor('#123456', C));
  Assert.AreEqual(Integer($563412), Integer(C));
end;

procedure TStyleRowTests.Test_TextToColor_HexIsCaseAndBlankTolerant;
var
  C: TColor;
begin
  Assert.IsTrue(TryStyleTextToColor('  #ff00aa ', C));
  Assert.AreEqual(Integer($AA00FF), Integer(C));
end;

procedure TStyleRowTests.Test_TextToColor_DelphiName;
var
  C: TColor;
begin
  Assert.IsTrue(TryStyleTextToColor('clRed', C));
  Assert.AreEqual(Integer(clRed), Integer(C));
  Assert.IsTrue(TryStyleTextToColor('clnavy', C));
  Assert.AreEqual(Integer(clNavy), Integer(C));
end;

procedure TStyleRowTests.Test_TextToColor_RejectsGarbage;
var
  C: TColor;
begin
  Assert.IsFalse(TryStyleTextToColor('red?', C));
  Assert.IsFalse(TryStyleTextToColor('#12', C));
  Assert.IsFalse(TryStyleTextToColor('#GGGGGG', C));
  Assert.IsFalse(TryStyleTextToColor('#1234567', C));
  Assert.IsFalse(TryStyleTextToColor('clNotAColour', C));
end;

procedure TStyleRowTests.Test_Color_RoundTrips;
const
  CColors: array[0..6] of Integer = (
    $000000, $FFFFFF, $0000FF, $00FF00, $FF0000, $123456, $ABCDEF);
var
  C: TColor;
  V: Integer;
begin
  for V in CColors do
  begin
    Assert.IsTrue(TryStyleTextToColor(ColorToStyleText(TColor(V)), C));
    Assert.AreEqual(V, Integer(C));
  end;
end;

procedure TStyleRowTests.Test_Validate_EmptyListIsValid;
var
  Msg: string;
begin
  Assert.IsTrue(ValidateStyleRows(nil, Msg));
end;

procedure TStyleRowTests.Test_Validate_ValidRows;
var
  Msg: string;
begin
  Assert.IsTrue(ValidateStyleRows(
    [Row('Warn', '#FF0000', '', ''), Row('Good', '', 'clLime', '#000000')], Msg), Msg);
end;

procedure TStyleRowTests.Test_Validate_BlankNameIsRejectedWithRowNumber;
var
  Msg: string;
begin
  Assert.IsFalse(ValidateStyleRows(
    [Row('Warn', '#FF0000', '', ''), Row('  ', '#00FF00', '', '')], Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, Msg);
end;

procedure TStyleRowTests.Test_Validate_DuplicateNameIgnoresCase;
var
  Msg: string;
begin
  Assert.IsFalse(ValidateStyleRows(
    [Row('Warn', '#FF0000', '', ''), Row(' warn ', '#00FF00', '', '')], Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, Msg);
end;

procedure TStyleRowTests.Test_Validate_BadColourIsRejectedWithRowNumber;
var
  Msg: string;
begin
  Assert.IsFalse(ValidateStyleRows(
    [Row('A', '', '', ''), Row('B', '', 'nonsense', '')], Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, Msg);
end;

procedure TStyleRowTests.Test_FromModel_NoStylesGivesNoRows;
var
  M: TReportModel;
begin
  M := TReportModel.Create;
  try
    Assert.AreEqual(0, Integer(Length(StyleRowsFromModel(M))));
    Assert.AreEqual(0, Integer(Length(StyleRowsFromModel(nil))));
  finally
    M.Free;
  end;
end;

procedure TStyleRowTests.Test_FromModel_FormatsColours;
var
  M: TReportModel;
  R: TStyleRows;
  S: TReportStyleDef;
begin
  M := TReportModel.Create;
  try
    S := Default(TReportStyleDef);
    S.Name := 'Warn';
    S.FontColor := TColor($0000FF);
    S.Background := clNone;
    S.BorderColor := TColor($563412);
    M.Styles := [S];
    R := StyleRowsFromModel(M);
    Assert.AreEqual(1, Integer(Length(R)));
    Assert.AreEqual('Warn', R[0].Name);
    Assert.AreEqual('#FF0000', R[0].FontColor);
    Assert.AreEqual('', R[0].Background);
    Assert.AreEqual('#123456', R[0].BorderColor);
  finally
    M.Free;
  end;
end;

procedure TStyleRowTests.Test_Apply_ReplacesStyles;
var
  M: TReportModel;
  S: TReportStyleDef;
begin
  M := TReportModel.Create;
  try
    S := Default(TReportStyleDef);
    S.Name := 'Old';
    S.FontColor := clNone;
    S.Background := clNone;
    S.BorderColor := clNone;
    M.Styles := [S];
    ApplyStyleRowsToModel([Row('Warn', '#FF0000', '', ''), Row('Good', '', '#00FF00', '')], M);
    Assert.AreEqual(2, Integer(Length(M.Styles)));
    Assert.AreEqual('Warn', M.Styles[0].Name);
    Assert.AreEqual(Integer($0000FF), Integer(M.Styles[0].FontColor));
    Assert.AreEqual('Good', M.Styles[1].Name);
    Assert.AreEqual(Integer($00FF00), Integer(M.Styles[1].Background));
  finally
    M.Free;
  end;
end;

procedure TStyleRowTests.Test_Apply_TrimsNamesAndUnsetBecomesNone;
var
  M: TReportModel;
begin
  M := TReportModel.Create;
  try
    ApplyStyleRowsToModel([Row('  Warn  ', '#FF0000', '', '')], M);
    Assert.AreEqual('Warn', M.Styles[0].Name);
    Assert.AreEqual(Integer(clNone), Integer(M.Styles[0].Background));
    Assert.AreEqual(Integer(clNone), Integer(M.Styles[0].BorderColor));
  finally
    M.Free;
  end;
end;

procedure TStyleRowTests.Test_Apply_EmptyRowsClearsStyles;
var
  M: TReportModel;
  S: TReportStyleDef;
begin
  M := TReportModel.Create;
  try
    S := Default(TReportStyleDef);
    S.Name := 'Old';
    M.Styles := [S];
    ApplyStyleRowsToModel(nil, M);
    Assert.AreEqual(0, Integer(Length(M.Styles)));
  finally
    M.Free;
  end;
end;

procedure TStyleRowTests.Test_FromModel_AfterApply_RoundTrips;
var
  M: TReportModel;
  R: TStyleRows;
begin
  M := TReportModel.Create;
  try
    ApplyStyleRowsToModel([Row('Warn', '#FF0000', '', '#123456'), Row('Good', '', '#00FF00', '')], M);
    R := StyleRowsFromModel(M);
    Assert.AreEqual(2, Integer(Length(R)));
    Assert.AreEqual('#FF0000', R[0].FontColor);
    Assert.AreEqual('#123456', R[0].BorderColor);
    Assert.AreEqual('#00FF00', R[1].Background);
    Assert.AreEqual('', R[1].FontColor);
  finally
    M.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TStyleRowTests);

end.
