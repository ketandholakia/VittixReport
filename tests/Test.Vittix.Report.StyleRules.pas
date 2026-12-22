unit Test.Vittix.Report.StyleRules;

{
  Conditional style rules on text objects (section 12 item 8, slice 1).

  A text object may carry an ordered list of rules: a condition expression plus
  optional font / background / border colour overrides (clNone = leave alone).
  The existing single-condition fields are evaluated first; then every
  matching rule applies in list order, a later rule overriding an earlier one
  for any colour both set. An invalid or empty condition never applies.

  Colours only: bold / italic are deliberately not part of a rule because they
  would change text measurement.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.Graphics,
  Data.DB,
  Datasnap.DBClient,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TStyleRuleTests = class
  private
    function Rule(const ACond: string; AFont, ABack, ABorder: TColor): TStyleRule;
    { Builds label (or field) with the rules, runs rows Id = 1..ARows and
      returns, per row, the text colour of that row's text command. }
    procedure Run(ATarget: TReportTextObject; ARows: Integer;
      out AFontColors, AFills, ABorders: TArray<TColor>);
    function NewLabel(const AText: string): TReportLabelObject;
    function ColorsToStr(const A: TArray<TColor>): string;
  public
    [Test] procedure Test_StyleRules_DefaultIsEmpty;
    [Test] procedure Test_NoRules_LeavesBaseStyle;
    [Test] procedure Test_Rule_AppliesOnlyToMatchingRows;
    [Test] procedure Test_LaterRule_OverridesEarlierForTheSameProperty;
    [Test] procedure Test_Rules_SetIndependentProperties;
    [Test] procedure Test_UnsetColor_LeavesBaseColor;
    [Test] procedure Test_Rules_RunAfterTheLegacyCondition;
    [Test] procedure Test_InvalidCondition_IsIgnored;
    [Test] procedure Test_EmptyCondition_NeverApplies;
    [Test] procedure Test_BackgroundRule_PaintsAFill;
    [Test] procedure Test_BorderRule_ColoursTheBorder;
    [Test] procedure Test_FieldObject_HonoursRules;
    [Test] procedure Test_Json_RoundTripKeepsRules;
    [Test] procedure Test_Json_NoRulesWritesNoKey;
    [Test] procedure Test_Json_UnsetColorsAreNotWritten;
    [Test] procedure Test_Json_OldFilesLoadWithNoRules;
  end;

implementation

function TStyleRuleTests.Rule(const ACond: string;
  AFont, ABack, ABorder: TColor): TStyleRule;
begin
  Result := Default(TStyleRule);
  Result.Condition := ACond;
  Result.FontColor := AFont;
  Result.Background := ABack;
  Result.BorderColor := ABorder;
end;

function TStyleRuleTests.NewLabel(const AText: string): TReportLabelObject;
begin
  Result := TReportLabelObject.Create;
  Result.Name := 'lbl';
  Result.Bounds := Rect(0, 0, 200, 20);
  Result.Text := AText;
  Result.Font.Color := clBlack;
end;

function TStyleRuleTests.ColorsToStr(const A: TArray<TColor>): string;
var
  C: TColor;
begin
  Result := '';
  for C in A do
    Result := Result + IntToHex(Integer(C), 8) + ' ';
end;

procedure TStyleRuleTests.Run(ATarget: TReportTextObject; ARows: Integer;
  out AFontColors, AFills, ABorders: TArray<TColor>);
var
  M: TReportModel;
  Band: TReportBand;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  Pg: TReportExportPage;
  Cmd: TReportExportCommand;
  I: Integer;
begin
  AFontColors := nil;
  AFills := nil;
  ABorders := nil;
  M := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := 24;
  Band.Children.Add(ATarget);   // the band owns it from here
  M.Objects.Add(Band);
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Id', ftInteger);
  DS.CreateDataSet;
  for I := 1 to ARows do
    DS.AppendRecord([I]);
  DS.First;
  Doc := TReportExportDocument.Create;
  E := TReportEngine.Create(M, DS, nil, nil);
  try
    E.ExportDocument := Doc;
    E.Prepare;
    for Pg in Doc.Pages do
      for Cmd in Pg.Commands do
      begin
        if Cmd is TReportExportTextCommand then
          AFontColors := AFontColors + [TReportExportTextCommand(Cmd).FontColor]
        else if Cmd is TReportExportFillRectangleCommand then
          AFills := AFills + [TReportExportFillRectangleCommand(Cmd).FillColor]
        else if Cmd is TReportExportRectangleCommand then
          ABorders := ABorders + [TReportExportRectangleCommand(Cmd).BorderColor];
      end;
  finally
    E.DetachDataSet;
    E.Free;
    Doc.Free;
    M.Free;
    DS.Free;
  end;
end;

procedure TStyleRuleTests.Test_StyleRules_DefaultIsEmpty;
var
  L: TReportLabelObject;
begin
  L := NewLabel('x');
  try
    Assert.AreEqual(0, Integer(Length(L.StyleRules)));
  finally
    L.Free;
  end;
end;

procedure TStyleRuleTests.Test_NoRules_LeavesBaseStyle;
var
  F, B, R: TArray<TColor>;
begin
  Run(NewLabel('x'), 3, F, B, R);
  Assert.AreEqual(3, Integer(Length(F)));
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
  Assert.AreEqual(Integer(clBlack), Integer(F[2]));
end;

procedure TStyleRuleTests.Test_Rule_AppliesOnlyToMatchingRows;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.StyleRules := [Rule('[Id] > 2', clRed, clNone, clNone)];
  Run(L, 4, F, B, R);
  Assert.AreEqual(4, Integer(Length(F)));
  Assert.AreEqual(Integer(clBlack), Integer(F[0]), ColorsToStr(F));
  Assert.AreEqual(Integer(clBlack), Integer(F[1]));
  Assert.AreEqual(Integer(clRed), Integer(F[2]));
  Assert.AreEqual(Integer(clRed), Integer(F[3]));
end;

procedure TStyleRuleTests.Test_LaterRule_OverridesEarlierForTheSameProperty;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.StyleRules := [
    Rule('[Id] > 1', clRed, clNone, clNone),
    Rule('[Id] > 2', clBlue, clNone, clNone)];
  Run(L, 4, F, B, R);
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
  Assert.AreEqual(Integer(clRed), Integer(F[1]), 'only the first rule matches row 2');
  Assert.AreEqual(Integer(clBlue), Integer(F[2]), 'both match row 3: the later one wins');
  Assert.AreEqual(Integer(clBlue), Integer(F[3]));
end;

procedure TStyleRuleTests.Test_Rules_SetIndependentProperties;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.Transparent := False;
  L.StyleRules := [
    Rule('[Id] > 0', clRed, clNone, clNone),
    Rule('[Id] > 0', clNone, clYellow, clNone)];
  Run(L, 2, F, B, R);
  Assert.AreEqual(Integer(clRed), Integer(F[0]), 'first rule keeps its font colour');
  Assert.AreEqual(Integer(clYellow), Integer(B[0]), 'second rule adds the background');
end;

procedure TStyleRuleTests.Test_UnsetColor_LeavesBaseColor;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.Font.Color := clNavy;
  L.StyleRules := [Rule('[Id] > 0', clNone, clNone, clNone)];
  Run(L, 2, F, B, R);
  Assert.AreEqual(Integer(clNavy), Integer(F[0]));
end;

procedure TStyleRuleTests.Test_Rules_RunAfterTheLegacyCondition;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.FontColorCondition := '[Id] > 0';
  L.FontColorOnTrue := clGreen;
  L.StyleRules := [Rule('[Id] > 2', clBlue, clNone, clNone)];
  Run(L, 4, F, B, R);
  Assert.AreEqual(Integer(clGreen), Integer(F[0]), 'legacy condition still applies');
  Assert.AreEqual(Integer(clGreen), Integer(F[1]));
  Assert.AreEqual(Integer(clBlue), Integer(F[2]), 'a rule refines the legacy result');
  Assert.AreEqual(Integer(clBlue), Integer(F[3]));
end;

procedure TStyleRuleTests.Test_InvalidCondition_IsIgnored;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.StyleRules := [
    Rule('[Id] >>> (', clRed, clNone, clNone),
    Rule('[Id] > 1', clBlue, clNone, clNone)];
  Run(L, 2, F, B, R);
  Assert.AreEqual(2, Integer(Length(F)), 'the report must still print');
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
  Assert.AreEqual(Integer(clBlue), Integer(F[1]), 'later valid rules still run');
end;

procedure TStyleRuleTests.Test_EmptyCondition_NeverApplies;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.StyleRules := [Rule('', clRed, clNone, clNone)];
  Run(L, 2, F, B, R);
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
end;

procedure TStyleRuleTests.Test_BackgroundRule_PaintsAFill;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.Transparent := False;
  L.Background := clWhite;
  L.StyleRules := [Rule('[Id] = 2', clNone, clYellow, clNone)];
  Run(L, 3, F, B, R);
  Assert.AreEqual(3, Integer(Length(B)));
  Assert.AreEqual(Integer(clWhite), Integer(B[0]));
  Assert.AreEqual(Integer(clYellow), Integer(B[1]));
  Assert.AreEqual(Integer(clWhite), Integer(B[2]));
end;

procedure TStyleRuleTests.Test_BorderRule_ColoursTheBorder;
var
  L: TReportLabelObject;
  F, B, R: TArray<TColor>;
begin
  L := NewLabel('x');
  L.BorderVisible := True;
  L.BorderColor := clBlack;
  L.StyleRules := [Rule('[Id] = 2', clNone, clNone, clRed)];
  Run(L, 3, F, B, R);
  Assert.AreEqual(3, Integer(Length(R)), ColorsToStr(R));
  Assert.AreEqual(Integer(clBlack), Integer(R[0]));
  Assert.AreEqual(Integer(clRed), Integer(R[1]));
  Assert.AreEqual(Integer(clBlack), Integer(R[2]));
end;

procedure TStyleRuleTests.Test_FieldObject_HonoursRules;
var
  Fld: TReportFieldObject;
  F, B, R: TArray<TColor>;
begin
  Fld := TReportFieldObject.Create;
  Fld.Name := 'fld';
  Fld.Bounds := Rect(0, 0, 200, 20);
  Fld.DataField := 'Id';
  Fld.Font.Color := clBlack;
  Fld.StyleRules := [Rule('[Id] > 1', clRed, clNone, clNone)];
  Run(Fld, 2, F, B, R);
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
  Assert.AreEqual(Integer(clRed), Integer(F[1]));
end;

function BuildJsonModel(ATarget: TReportTextObject): TReportModel;
var
  Band: TReportBand;
begin
  Result := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := 24;
  Band.Children.Add(ATarget);
  Result.Objects.Add(Band);
end;

procedure TStyleRuleTests.Test_Json_RoundTripKeepsRules;
var
  M: TReportModel;
  L: TReportLabelObject;
  Res: TReportLoadResult;
  O, C: TReportObject;
  Got: TArray<TStyleRule>;
begin
  L := NewLabel('x');
  L.StyleRules := [
    Rule('[Id] > 2', clRed, clNone, clBlue),
    Rule('[Id] = 1', clNone, clYellow, clNone)];
  M := BuildJsonModel(L);
  try
    Res := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(Res.Success);
    Got := nil;
    for O in Res.Model.Objects do
      if O is TReportBand then
        for C in TReportBand(O).Children do
          if C is TReportTextObject then
            Got := TReportTextObject(C).StyleRules;
    Assert.AreEqual(2, Integer(Length(Got)));
    Assert.AreEqual('[Id] > 2', Got[0].Condition);
    Assert.AreEqual(Integer(clRed), Integer(Got[0].FontColor));
    Assert.AreEqual(Integer(clNone), Integer(Got[0].Background));
    Assert.AreEqual(Integer(clBlue), Integer(Got[0].BorderColor));
    Assert.AreEqual('[Id] = 1', Got[1].Condition);
    Assert.AreEqual(Integer(clNone), Integer(Got[1].FontColor));
    Assert.AreEqual(Integer(clYellow), Integer(Got[1].Background));
    Assert.AreEqual(Integer(clNone), Integer(Got[1].BorderColor));
  finally
    Res.Free;
  end;
end;

procedure TStyleRuleTests.Test_Json_NoRulesWritesNoKey;
var
  M: TReportModel;
  J: string;
begin
  M := BuildJsonModel(NewLabel('x'));
  try
    J := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
  Assert.AreEqual(0, Pos('StyleRules', J),
    'files that use no rules must stay byte-compatible with older readers');
end;

procedure TStyleRuleTests.Test_Json_UnsetColorsAreNotWritten;
var
  M: TReportModel;
  L: TReportLabelObject;
  J: string;
begin
  L := NewLabel('x');
  L.StyleRules := [Rule('[Id] > 0', clRed, clNone, clNone)];
  M := BuildJsonModel(L);
  try
    J := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
  Assert.IsTrue(Pos('StyleRules', J) > 0);
  Assert.IsTrue(Pos('"Condition"', J) > 0);
  Assert.AreEqual(0, Pos('"RuleBackground"', J), 'an unset colour is omitted');
  Assert.AreEqual(0, Pos('"RuleBorderColor"', J));
end;

procedure TStyleRuleTests.Test_Json_OldFilesLoadWithNoRules;
var
  M: TReportModel;
  Res: TReportLoadResult;
  O, C: TReportObject;
  Seen: Boolean;
begin
  M := BuildJsonModel(NewLabel('x'));
  try
    Res := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Seen := False;
    for O in Res.Model.Objects do
      if O is TReportBand then
        for C in TReportBand(O).Children do
          if C is TReportTextObject then
          begin
            Seen := True;
            Assert.AreEqual(0, Integer(Length(TReportTextObject(C).StyleRules)));
          end;
    Assert.IsTrue(Seen);
  finally
    Res.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TStyleRuleTests);

end.
