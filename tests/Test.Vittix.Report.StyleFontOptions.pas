unit Test.Vittix.Report.StyleFontOptions;

{
  Font size, underline and strikeout in named styles and style rules:
  precedence, measuring and drawing with the same font, export, the .vrt keys
  and the designer dialogs' rows.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Data.DB,
  Datasnap.DBClient,
  Vcl.Graphics,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands,
  Frm.Styles.Helpers,
  Frm.StyleRules.Helpers;

type
  [TestFixture]
  TStyleFontOptionTests = class
  private
    function Style(const AName: string; ASize: Integer;
      AUnderline: TReportStyleFlag = rsfUnchanged;
      AStrikeOut: TReportStyleFlag = rsfUnchanged): TReportStyleDef;
    function Rule(const ACond: string; ASize: Integer;
      AUnderline: TReportStyleFlag = rsfUnchanged;
      AStrikeOut: TReportStyleFlag = rsfUnchanged): TStyleRule;
    procedure Setup(AObj: TReportTextObject);
    // One "size:style" entry per text command of two data rows.
    function Exported(AObj: TReportTextObject;
      AStyles: TArray<TReportStyleDef>): TArray<TReportExportTextCommand>;
    function Measured(AObj: TReportTextObject): Integer;
    function Drawn(AObj: TReportTextObject): TBytes;
    procedure CheckMeasureAndDraw(AClass: TReportObjectClass);
  public
    [Test] procedure Test_Size_StyleThenLaterRule;
    [Test] procedure Test_Size_UnsetKeepsTheObjectsOwn;
    [Test] procedure Test_UnderlineAndStrikeOut_StyleAndRule;
    [Test] procedure Test_Text_MeasuresAndDrawsInTheResolvedSize;
    [Test] procedure Test_Memo_MeasuresAndDrawsInTheResolvedSize;
    [Test] procedure Test_Memo_HtmlRunsCarrySizeAndUnderline;
    [Test] procedure Test_Json_RoundTrip;
    [Test] procedure Test_Json_UnsetWritesNoKeys;
    [Test] procedure Test_StyleRows_RoundTripAndRejectBadText;
    [Test] procedure Test_RuleRows_RoundTripAndRejectBadText;
  end;

implementation

uses
  System.Generics.Collections;

const
  CLong = 'report total amount balance forward page summary detail ' +
    'report total amount balance forward page summary detail';

var
  // Commands handed to a test, copied out of the export document.
  Kept: TObjectList<TReportExportTextCommand>;

function TStyleFontOptionTests.Style(const AName: string; ASize: Integer;
  AUnderline, AStrikeOut: TReportStyleFlag): TReportStyleDef;
begin
  Result := Default(TReportStyleDef);
  Result.Name := AName;
  Result.FontColor := clNone;
  Result.Background := clNone;
  Result.BorderColor := clNone;
  Result.FontSize := ASize;
  Result.Underline := AUnderline;
  Result.StrikeOut := AStrikeOut;
end;

function TStyleFontOptionTests.Rule(const ACond: string; ASize: Integer;
  AUnderline, AStrikeOut: TReportStyleFlag): TStyleRule;
begin
  Result := Default(TStyleRule);
  Result.Condition := ACond;
  Result.FontColor := clNone;
  Result.Background := clNone;
  Result.BorderColor := clNone;
  Result.FontSize := ASize;
  Result.Underline := AUnderline;
  Result.StrikeOut := AStrikeOut;
end;

procedure TStyleFontOptionTests.Setup(AObj: TReportTextObject);
begin
  AObj.Bounds := Rect(0, 0, 160, 20);
  AObj.Text := CLong;
  AObj.Font.Name := 'Tahoma';
  AObj.Font.Size := 10;
  AObj.Font.Style := [];
  AObj.WordWrap := True;
  AObj.AutoSize := True;
  if AObj is TReportMemoObject then
    TReportMemoObject(AObj).AutoHeight := True;
end;

// Takes ownership of AObj.
function TStyleFontOptionTests.Exported(AObj: TReportTextObject;
  AStyles: TArray<TReportStyleDef>): TArray<TReportExportTextCommand>;
var
  M: TReportModel;
  Band: TReportBand;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  Pg: TReportExportPage;
  Cmd: TReportExportCommand;
  Copied, Src: TReportExportTextCommand;
begin
  Result := nil;
  M := TReportModel.Create;
  DS := TClientDataSet.Create(nil);
  Doc := TReportExportDocument.Create;
  try
    M.ExpressionLanguageVersion := 1;
    M.Styles := AStyles;
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 24;
    Band.Children.Add(AObj);
    M.Objects.Add(Band);
    DS.FieldDefs.Add('Id', ftInteger);
    DS.CreateDataSet;
    DS.AppendRecord([1]);
    DS.AppendRecord([2]);
    DS.First;
    E := TReportEngine.Create(M, DS);
    try
      E.ExportDocument := Doc;
      E.Prepare;
    finally
      E.Free;
    end;
    for Pg in Doc.Pages do
      for Cmd in Pg.Commands do
        if Cmd is TReportExportTextCommand then
        begin
          Src := TReportExportTextCommand(Cmd);
          Copied := TReportExportTextCommand.Create;
          Copied.FontSize := Src.FontSize;
          Copied.FontStyle := Src.FontStyle;
          Copied.Runs := Copy(Src.Runs);
          Kept.Add(Copied);
          Result := Result + [Copied];
        end;
  finally
    Doc.Free;
    M.Free;
    DS.Free;
  end;
end;

function TStyleFontOptionTests.Measured(AObj: TReportTextObject): Integer;
var
  Bmp: TBitmap;
  Ctx: TExpressionContext;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(10, 10);
    Ctx := Default(TExpressionContext);
    Ctx.Styles := [Style('Big', 16)];
    Result := AObj.MeasuredBottom(Bmp.Canvas, Ctx);
  finally
    Bmp.Free;
  end;
end;

function TStyleFontOptionTests.Drawn(AObj: TReportTextObject): TBytes;
var
  Bmp: TBitmap;
  Ctx: TExpressionContext;
  Y: Integer;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(200, 200);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(Rect(0, 0, 200, 200));
    AObj.Bounds := Rect(0, 0, 160, 180);
    Ctx := Default(TExpressionContext);
    Ctx.Styles := [Style('Big', 16)];
    AObj.Draw(Bmp.Canvas, Ctx);
    SetLength(Result, 200 * 200 * 3);
    for Y := 0 to 199 do
      Move(Bmp.ScanLine[Y]^, Result[Y * 600], 600);
  finally
    Bmp.Free;
  end;
end;

// An object sized by its style must measure and draw like one whose own font
// has that size.
procedure TStyleFontOptionTests.CheckMeasureAndDraw(AClass: TReportObjectClass);
var
  Plain, Styled, Native: TReportTextObject;
begin
  Plain := TReportTextObject(AClass.Create);
  Styled := TReportTextObject(AClass.Create);
  Native := TReportTextObject(AClass.Create);
  try
    Setup(Plain);
    Setup(Styled);
    Setup(Native);
    Styled.StyleName := 'Big';
    Native.Font.Size := 16;
    Assert.IsTrue(Measured(Native) > Measured(Plain), 'the sample text must grow');
    Assert.AreEqual(Measured(Native), Measured(Styled), 'measured height');
    Assert.IsTrue(CompareMem(@Drawn(Native)[0], @Drawn(Styled)[0], 200 * 200 * 3),
      'drawn pixels');
  finally
    Plain.Free;
    Styled.Free;
    Native.Free;
  end;
end;

procedure TStyleFontOptionTests.Test_Size_StyleThenLaterRule;
var
  T: TReportTextObject;
  C: TArray<TReportExportTextCommand>;
begin
  T := TReportTextObject.Create;
  Setup(T);
  T.StyleName := 'Big';
  T.StyleRules := [Rule('[Id] > 1', 20)];
  C := Exported(T, [Style('Big', 14)]);
  Assert.AreEqual(14, C[0].FontSize);
  Assert.AreEqual(20, C[1].FontSize);
end;

procedure TStyleFontOptionTests.Test_Size_UnsetKeepsTheObjectsOwn;
var
  T: TReportTextObject;
  R: TStyleRule;
  C: TArray<TReportExportTextCommand>;
begin
  T := TReportTextObject.Create;
  Setup(T);
  R := Rule('[Id] > 1', 0);
  R.StyleName := 'Big';
  T.StyleRules := [R];
  C := Exported(T, [Style('Big', 14)]);
  Assert.AreEqual(10, C[0].FontSize);
  Assert.AreEqual(14, C[1].FontSize, 'the rule''s named style sets it');
end;

procedure TStyleFontOptionTests.Test_UnderlineAndStrikeOut_StyleAndRule;
var
  T: TReportTextObject;
  C: TArray<TReportExportTextCommand>;
begin
  T := TReportTextObject.Create;
  Setup(T);
  T.StyleName := 'Marked';
  T.StyleRules := [Rule('[Id] > 1', 0, rsfOff, rsfOn)];
  C := Exported(T, [Style('Marked', 0, rsfOn)]);
  Assert.IsTrue(C[0].FontStyle = [fsUnderline], 'row 1');
  Assert.IsTrue(C[1].FontStyle = [fsStrikeOut], 'row 2');
end;

procedure TStyleFontOptionTests.Test_Text_MeasuresAndDrawsInTheResolvedSize;
begin
  CheckMeasureAndDraw(TReportTextObject);
end;

procedure TStyleFontOptionTests.Test_Memo_MeasuresAndDrawsInTheResolvedSize;
begin
  CheckMeasureAndDraw(TReportMemoObject);
end;

procedure TStyleFontOptionTests.Test_Memo_HtmlRunsCarrySizeAndUnderline;
var
  M: TReportMemoObject;
  C: TArray<TReportExportTextCommand>;
  I: Integer;
begin
  M := TReportMemoObject.Create;
  Setup(M);
  M.Text := 'a <b>b</b>';
  M.AllowHTML := True;
  M.StyleName := 'Big';
  C := Exported(M, [Style('Big', 14, rsfOn)]);
  Assert.IsTrue(Length(C[0].Runs) > 1);
  for I := 0 to High(C[0].Runs) do
  begin
    Assert.AreEqual(14, C[0].Runs[I].FontSize);
    Assert.IsTrue(fsUnderline in C[0].Runs[I].FontStyle);
  end;
end;

procedure TStyleFontOptionTests.Test_Json_RoundTrip;
var
  M: TReportModel;
  Band: TReportBand;
  T: TReportTextObject;
  Res: TReportLoadResult;
  Got: TReportTextObject;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Big', 14, rsfOn, rsfOff)];
    T := TReportTextObject.Create;
    T.StyleRules := [Rule('[Id] > 1', 18, rsfOff, rsfOn)];
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Children.Add(T);
    M.Objects.Add(Band);
    Res := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
    try
      Assert.IsTrue(Res.Success);
      Assert.AreEqual(14, Res.Model.Styles[0].FontSize);
      Assert.IsTrue(Res.Model.Styles[0].Underline = rsfOn);
      Assert.IsTrue(Res.Model.Styles[0].StrikeOut = rsfOff);
      Got := TReportTextObject(TReportBand(Res.Model.Objects[0]).Children[0]);
      Assert.AreEqual(18, Got.StyleRules[0].FontSize);
      Assert.IsTrue(Got.StyleRules[0].Underline = rsfOff);
      Assert.IsTrue(Got.StyleRules[0].StrikeOut = rsfOn);
    finally
      Res.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TStyleFontOptionTests.Test_Json_UnsetWritesNoKeys;
var
  M: TReportModel;
  Band: TReportBand;
  T: TReportTextObject;
  J: string;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Big', 0)];
    T := TReportTextObject.Create;
    T.StyleRules := [Rule('[Id] > 1', 0)];
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Children.Add(T);
    M.Objects.Add(Band);
    J := TReportSerializer.SaveToJSON(M);
    Assert.AreEqual(0, Pos('"RuleFontSize"', J));
    Assert.AreEqual(0, Pos('"Underline"', J));
    Assert.AreEqual(0, Pos('"StrikeOut"', J));
    Assert.AreEqual(0, Pos('"RuleUnderline"', J));
    Assert.AreEqual(0, Pos('"RuleStrikeOut"', J));
  finally
    M.Free;
  end;
end;

procedure TStyleFontOptionTests.Test_StyleRows_RoundTripAndRejectBadText;
const
  CBad: array[0..2] of string = ('big', '0', '500');
var
  M: TReportModel;
  Rows: TStyleRows;
  Msg: string;
  Bad: string;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Big', 14, rsfOn, rsfOff)];
    Rows := StyleRowsFromModel(M);
    Assert.AreEqual('14', Rows[0].FontSize);
    Assert.AreEqual('On', Rows[0].Underline);
    Assert.AreEqual('Off', Rows[0].StrikeOut);
    Rows[0].FontSize := ' 9 ';
    Rows[0].Underline := '';
    Rows[0].StrikeOut := 'on';
    Assert.IsTrue(ValidateStyleRows(Rows, Msg), Msg);
    ApplyStyleRowsToModel(Rows, M);
    Assert.AreEqual(9, M.Styles[0].FontSize);
    Assert.IsTrue(M.Styles[0].Underline = rsfUnchanged);
    Assert.IsTrue(M.Styles[0].StrikeOut = rsfOn);
    for Bad in CBad do
    begin
      Rows[0].FontSize := Bad;
      Assert.IsFalse(ValidateStyleRows(Rows, Msg), Bad);
      Assert.IsTrue(Msg.Contains(Bad), Msg);
    end;
  finally
    M.Free;
  end;
end;

procedure TStyleFontOptionTests.Test_RuleRows_RoundTripAndRejectBadText;
var
  Rows: TRuleRows;
  Rules: TArray<TStyleRule>;
  Msg: string;
begin
  Rows := RuleRowsFromRules([Rule('1=1', 12, rsfOff, rsfOn)]);
  Assert.AreEqual('12', Rows[0].FontSize);
  Assert.AreEqual('Off', Rows[0].Underline);
  Assert.AreEqual('On', Rows[0].StrikeOut);
  Rules := RulesFromRuleRows(Rows);
  Assert.AreEqual(12, Rules[0].FontSize);
  Assert.IsTrue(Rules[0].Underline = rsfOff);
  Assert.IsTrue(Rules[0].StrikeOut = rsfOn);
  Rows[0].FontSize := 'big';
  Assert.IsFalse(ValidateRuleRows(Rows, [], Msg));
  Assert.IsTrue(Msg.Contains('big'), Msg);
  Rows[0].FontSize := '';
  Rows[0].StrikeOut := 'maybe';
  Assert.IsFalse(ValidateRuleRows(Rows, [], Msg));
  Assert.IsTrue(Msg.Contains('maybe'), Msg);
end;

initialization
  Kept := TObjectList<TReportExportTextCommand>.Create(True);
  TDUnitX.RegisterTestFixture(TStyleFontOptionTests);

finalization
  Kept.Free;

end.
