unit Test.Vittix.Report.StyleFonts;

{
  Bold and italic in named styles and style rules: precedence (object font,
  named style, matching rules in order), measuring and drawing with the same
  font, export, the .vrt keys and the designer dialogs' rows.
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
  TStyleFontTests = class
  private
    function Style(const AName: string; ABold, AItalic: TReportStyleFlag): TReportStyleDef;
    function Rule(const ACond: string; ABold, AItalic: TReportStyleFlag): TStyleRule;
    procedure Setup(AObj: TReportTextObject);
    function Exported(AObj: TReportTextObject;
      AStyles: TArray<TReportStyleDef>): TArray<TFontStyles>;
    function Measured(AObj: TReportTextObject): Integer;
    function Drawn(AObj: TReportTextObject): TBytes;
    procedure CheckMeasureAndDraw(AClass: TReportObjectClass);
  public
    [Test] procedure Test_Style_BoldAndItalicReachTheExport;
    [Test] procedure Test_Off_RemovesALabelsOwnBold;
    [Test] procedure Test_Rules_ApplyOverTheStyleInOrder;
    [Test] procedure Test_Unchanged_KeepsTheEarlierChoice;
    [Test] procedure Test_Text_MeasuresAndDrawsInTheResolvedFont;
    [Test] procedure Test_Memo_MeasuresAndDrawsInTheResolvedFont;
    [Test] procedure Test_Memo_HtmlRunsCarryTheStyle;
    [Test] procedure Test_Json_RoundTrip;
    [Test] procedure Test_Json_UnchangedWritesNoKeys;
    [Test] procedure Test_StyleRows_RoundTripAndRejectBadText;
    [Test] procedure Test_RuleRows_RoundTripAndRejectBadText;
    [Test] procedure Test_FlagCell_CyclesThroughTheThreeValues;
  end;

implementation

const
  CLong = 'report total amount balance forward page summary detail ' +
    'report total amount balance forward page summary detail ' +
    'report total amount balance forward page summary detail ' +
    'report total amount balance forward page summary detail';

function TStyleFontTests.Style(const AName: string;
  ABold, AItalic: TReportStyleFlag): TReportStyleDef;
begin
  Result := Default(TReportStyleDef);
  Result.Name := AName;
  Result.FontColor := clNone;
  Result.Background := clNone;
  Result.BorderColor := clNone;
  Result.Bold := ABold;
  Result.Italic := AItalic;
end;

function TStyleFontTests.Rule(const ACond: string;
  ABold, AItalic: TReportStyleFlag): TStyleRule;
begin
  Result := Default(TStyleRule);
  Result.Condition := ACond;
  Result.FontColor := clNone;
  Result.Background := clNone;
  Result.BorderColor := clNone;
  Result.Bold := ABold;
  Result.Italic := AItalic;
end;

procedure TStyleFontTests.Setup(AObj: TReportTextObject);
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

// Takes ownership of AObj. One entry per data row (two rows).
function TStyleFontTests.Exported(AObj: TReportTextObject;
  AStyles: TArray<TReportStyleDef>): TArray<TFontStyles>;
var
  M: TReportModel;
  Band: TReportBand;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  Pg: TReportExportPage;
  Cmd: TReportExportCommand;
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
          Result := Result + [TReportExportTextCommand(Cmd).FontStyle];
  finally
    Doc.Free;
    M.Free;
    DS.Free;
  end;
end;

function TStyleFontTests.Measured(AObj: TReportTextObject): Integer;
var
  Bmp: TBitmap;
  Ctx: TExpressionContext;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(10, 10);
    Ctx := Default(TExpressionContext);
    Ctx.Styles := [Style('Strong', rsfOn, rsfUnchanged)];
    Result := AObj.MeasuredBottom(Bmp.Canvas, Ctx);
  finally
    Bmp.Free;
  end;
end;

function TStyleFontTests.Drawn(AObj: TReportTextObject): TBytes;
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
    Ctx.Styles := [Style('Strong', rsfOn, rsfUnchanged)];
    AObj.Draw(Bmp.Canvas, Ctx);
    SetLength(Result, 200 * 200 * 3);
    for Y := 0 to 199 do
      Move(Bmp.ScanLine[Y]^, Result[Y * 600], 600);
  finally
    Bmp.Free;
  end;
end;

// An object bolded by its style must measure and draw like one whose own
// font is bold.
procedure TStyleFontTests.CheckMeasureAndDraw(AClass: TReportObjectClass);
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
    Styled.StyleName := 'Strong';
    Native.Font.Style := [fsBold];
    Assert.IsTrue(Measured(Native) > Measured(Plain), 'the sample text must grow when bold');
    Assert.AreEqual(Measured(Native), Measured(Styled), 'measured height');
    Assert.IsTrue(CompareMem(@Drawn(Native)[0], @Drawn(Styled)[0], 200 * 200 * 3),
      'drawn pixels');
  finally
    Plain.Free;
    Styled.Free;
    Native.Free;
  end;
end;

procedure TStyleFontTests.Test_Style_BoldAndItalicReachTheExport;
var
  T: TReportTextObject;
  S: TArray<TFontStyles>;
begin
  T := TReportTextObject.Create;
  Setup(T);
  T.StyleName := 'Strong';
  S := Exported(T, [Style('Strong', rsfOn, rsfOn)]);
  Assert.IsTrue(S[0] = [fsBold, fsItalic]);
end;

procedure TStyleFontTests.Test_Off_RemovesALabelsOwnBold;
var
  L: TReportLabelObject;
  S: TArray<TFontStyles>;
begin
  L := TReportLabelObject.Create;
  L.Bounds := Rect(0, 0, 160, 20);
  L.StyleRules := [Rule('[Id] > 1', rsfOff, rsfUnchanged)];
  S := Exported(L, []);
  Assert.IsTrue(S[0] = [fsBold], 'row 1 keeps the label bold');
  Assert.IsTrue(S[1] = [], 'row 2 is switched off');
end;

procedure TStyleFontTests.Test_Rules_ApplyOverTheStyleInOrder;
var
  T: TReportTextObject;
  S: TArray<TFontStyles>;
begin
  T := TReportTextObject.Create;
  Setup(T);
  T.StyleName := 'Strong';
  T.StyleRules := [Rule('[Id] > 0', rsfOff, rsfOn),
    Rule('[Id] > 1', rsfOn, rsfUnchanged)];
  S := Exported(T, [Style('Strong', rsfOn, rsfUnchanged)]);
  Assert.IsTrue(S[0] = [fsItalic], 'row 1: the rule switches the style''s bold off');
  Assert.IsTrue(S[1] = [fsBold, fsItalic], 'row 2: the later rule switches it on again');
end;

procedure TStyleFontTests.Test_Unchanged_KeepsTheEarlierChoice;
var
  T: TReportTextObject;
  R: TStyleRule;
  S: TArray<TFontStyles>;
begin
  T := TReportTextObject.Create;
  Setup(T);
  R := Rule('[Id] > 0', rsfUnchanged, rsfUnchanged);
  R.StyleName := 'Lean';
  T.StyleName := 'Strong';
  T.StyleRules := [R];
  S := Exported(T, [Style('Strong', rsfOn, rsfUnchanged),
    Style('Lean', rsfUnchanged, rsfOn)]);
  Assert.IsTrue(S[0] = [fsBold, fsItalic]);
end;

procedure TStyleFontTests.Test_Text_MeasuresAndDrawsInTheResolvedFont;
begin
  CheckMeasureAndDraw(TReportTextObject);
end;

procedure TStyleFontTests.Test_Memo_MeasuresAndDrawsInTheResolvedFont;
begin
  CheckMeasureAndDraw(TReportMemoObject);
end;

procedure TStyleFontTests.Test_Memo_HtmlRunsCarryTheStyle;
var
  M: TReportMemoObject;
  Sink: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  Band: TReportBand;
  DS: TClientDataSet;
  Cmd: TReportExportCommand;
  Seen: Boolean;
  Runs: TArray<TReportExportTextRun>;
  I: Integer;
begin
  Model := TReportModel.Create;
  DS := TClientDataSet.Create(nil);
  Sink := TReportExportDocument.Create;
  try
    Model.Styles := [Style('Lean', rsfUnchanged, rsfOn)];
    M := TReportMemoObject.Create;
    M.Bounds := Rect(0, 0, 200, 20);
    M.Text := 'a <b>b</b>';
    M.AllowHTML := True;
    M.StyleName := 'Lean';
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 24;
    Band.Children.Add(M);
    Model.Objects.Add(Band);
    DS.FieldDefs.Add('Id', ftInteger);
    DS.CreateDataSet;
    DS.AppendRecord([1]);
    Engine := TReportEngine.Create(Model, DS);
    try
      Engine.ExportDocument := Sink;
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    Seen := False;
    for Cmd in Sink.Pages[0].Commands do
      if Cmd is TReportExportTextCommand then
      begin
        Runs := TReportExportTextCommand(Cmd).Runs;
        Assert.IsTrue(Length(Runs) > 1);
        for I := 0 to High(Runs) do
          Assert.IsTrue(fsItalic in Runs[I].FontStyle, 'every run is italic');
        Seen := True;
      end;
    Assert.IsTrue(Seen);
  finally
    Sink.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TStyleFontTests.Test_Json_RoundTrip;
var
  M: TReportModel;
  Band: TReportBand;
  T: TReportTextObject;
  Res: TReportLoadResult;
  Got: TReportTextObject;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Strong', rsfOn, rsfOff)];
    T := TReportTextObject.Create;
    T.StyleRules := [Rule('[Id] > 1', rsfOff, rsfOn)];
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Children.Add(T);
    M.Objects.Add(Band);
    Res := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
    try
      Assert.IsTrue(Res.Success);
      Assert.IsTrue(Res.Model.Styles[0].Bold = rsfOn);
      Assert.IsTrue(Res.Model.Styles[0].Italic = rsfOff);
      Got := TReportTextObject(TReportBand(Res.Model.Objects[0]).Children[0]);
      Assert.IsTrue(Got.StyleRules[0].Bold = rsfOff);
      Assert.IsTrue(Got.StyleRules[0].Italic = rsfOn);
    finally
      Res.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TStyleFontTests.Test_Json_UnchangedWritesNoKeys;
var
  M: TReportModel;
  Band: TReportBand;
  T: TReportTextObject;
  J: string;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Strong', rsfUnchanged, rsfUnchanged)];
    T := TReportTextObject.Create;
    T.StyleRules := [Rule('[Id] > 1', rsfUnchanged, rsfUnchanged)];
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Children.Add(T);
    M.Objects.Add(Band);
    J := TReportSerializer.SaveToJSON(M);
    Assert.AreEqual(0, Pos('"Bold"', J));
    Assert.AreEqual(0, Pos('"Italic"', J));
    Assert.AreEqual(0, Pos('"RuleBold"', J));
    Assert.AreEqual(0, Pos('"RuleItalic"', J));
  finally
    M.Free;
  end;
end;

procedure TStyleFontTests.Test_StyleRows_RoundTripAndRejectBadText;
var
  M: TReportModel;
  Rows: TStyleRows;
  Msg: string;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Strong', rsfOn, rsfOff)];
    Rows := StyleRowsFromModel(M);
    Assert.AreEqual('On', Rows[0].Bold);
    Assert.AreEqual('Off', Rows[0].Italic);
    Rows[0].Bold := 'off';
    Rows[0].Italic := '';
    Assert.IsTrue(ValidateStyleRows(Rows, Msg), Msg);
    ApplyStyleRowsToModel(Rows, M);
    Assert.IsTrue(M.Styles[0].Bold = rsfOff);
    Assert.IsTrue(M.Styles[0].Italic = rsfUnchanged);
    Rows[0].Italic := 'maybe';
    Assert.IsFalse(ValidateStyleRows(Rows, Msg));
    Assert.IsTrue(Msg.Contains('maybe'), Msg);
  finally
    M.Free;
  end;
end;

procedure TStyleFontTests.Test_RuleRows_RoundTripAndRejectBadText;
var
  Rows: TRuleRows;
  Rules: TArray<TStyleRule>;
  Msg: string;
begin
  Rows := RuleRowsFromRules([Rule('1=1', rsfOff, rsfOn)]);
  Assert.AreEqual('Off', Rows[0].Bold);
  Assert.AreEqual('On', Rows[0].Italic);
  Rules := RulesFromRuleRows(Rows);
  Assert.IsTrue(Rules[0].Bold = rsfOff);
  Assert.IsTrue(Rules[0].Italic = rsfOn);
  Rows[0].Bold := 'maybe';
  Assert.IsFalse(ValidateRuleRows(Rows, [], Msg));
  Assert.IsTrue(Msg.Contains('maybe'), Msg);
end;

procedure TStyleFontTests.Test_FlagCell_CyclesThroughTheThreeValues;
begin
  Assert.AreEqual('On', NextStyleFlagText(''));
  Assert.AreEqual('Off', NextStyleFlagText('on'));
  Assert.AreEqual('', NextStyleFlagText('Off'));
end;

initialization
  TDUnitX.RegisterTestFixture(TStyleFontTests);

end.
