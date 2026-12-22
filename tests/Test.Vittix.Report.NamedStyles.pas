unit Test.Vittix.Report.NamedStyles;

{
  Named styles (section 12 item 8, slice 2).

  A report may define named styles (Name + optional font / background / border
  colour, clNone = unset). A text object can point at one with StyleName to get
  its baseline look, and a style rule can name one to apply it when its
  condition matches. Order of resolution for each colour:

    object's own colour
      -> the object's StyleName style
      -> the legacy single conditions
      -> each matching StyleRules rule in order: its style, then its own colours

  An unknown or empty style name is ignored. Names compare case-insensitively;
  the first of two same-named styles wins.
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
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TNamedStyleTests = class
  private
    function Style(const AName: string; AFont, ABack, ABorder: TColor): TReportStyleDef;
    function NewLabel: TReportLabelObject;
    procedure Run(AStyles: TArray<TReportStyleDef>; ATargets: array of TReportTextObject;
      ARows: Integer; out AFontColors, AFills: TArray<TColor>);
    function JsonOf(AStyles: TArray<TReportStyleDef>;
      ATarget: TReportTextObject): string;
  public
    [Test] procedure Test_Model_StylesDefaultToNone;
    [Test] procedure Test_FindStyle_IsCaseInsensitive;
    [Test] procedure Test_FindStyle_UnknownIsFalse;
    [Test] procedure Test_FindStyle_FirstDuplicateWins;
    [Test] procedure Test_StyleName_AppliesBaselineColours;
    [Test] procedure Test_OneStyle_RestylesEveryObjectUsingIt;
    [Test] procedure Test_StyleName_UnsetColorLeavesBase;
    [Test] procedure Test_StyleName_UnknownIsIgnored;
    [Test] procedure Test_StyleName_IsCaseInsensitive;
    [Test] procedure Test_LegacyCondition_OverridesTheStyle;
    [Test] procedure Test_RuleStyle_AppliesWhenTheRuleMatches;
    [Test] procedure Test_RuleInlineColour_OverridesItsStyle;
    [Test] procedure Test_RuleUnknownStyle_StillAppliesInlineColours;
    [Test] procedure Test_Json_RoundTripKeepsStylesAndReferences;
    [Test] procedure Test_Json_NoStylesWritesNoKeys;
  end;

implementation

function TNamedStyleTests.Style(const AName: string;
  AFont, ABack, ABorder: TColor): TReportStyleDef;
begin
  Result := Default(TReportStyleDef);
  Result.Name := AName;
  Result.FontColor := AFont;
  Result.Background := ABack;
  Result.BorderColor := ABorder;
end;

function TNamedStyleTests.NewLabel: TReportLabelObject;
begin
  Result := TReportLabelObject.Create;
  Result.Name := 'lbl';
  Result.Bounds := Rect(0, 0, 200, 20);
  Result.Text := 'x';
  Result.Font.Color := clBlack;
  Result.Transparent := False;
  Result.Background := clWhite;
end;

procedure TNamedStyleTests.Run(AStyles: TArray<TReportStyleDef>;
  ATargets: array of TReportTextObject; ARows: Integer;
  out AFontColors, AFills: TArray<TColor>);
var
  M: TReportModel;
  Band: TReportBand;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  Pg: TReportExportPage;
  Cmd: TReportExportCommand;
  T: TReportTextObject;
  I: Integer;
begin
  AFontColors := nil;
  AFills := nil;
  M := TReportModel.Create;
  M.Styles := AStyles;
  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := 24;
  for T in ATargets do
    Band.Children.Add(T);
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
          AFills := AFills + [TReportExportFillRectangleCommand(Cmd).FillColor];
      end;
  finally
    E.DetachDataSet;
    E.Free;
    Doc.Free;
    M.Free;
    DS.Free;
  end;
end;

function TNamedStyleTests.JsonOf(AStyles: TArray<TReportStyleDef>;
  ATarget: TReportTextObject): string;
var
  M: TReportModel;
  Band: TReportBand;
begin
  M := TReportModel.Create;
  try
    M.Styles := AStyles;
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 24;
    Band.Children.Add(ATarget);
    M.Objects.Add(Band);
    Result := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
end;

procedure TNamedStyleTests.Test_Model_StylesDefaultToNone;
var
  M: TReportModel;
begin
  M := TReportModel.Create;
  try
    Assert.AreEqual(0, Integer(Length(M.Styles)));
  finally
    M.Free;
  end;
end;

procedure TNamedStyleTests.Test_FindStyle_IsCaseInsensitive;
var
  M: TReportModel;
  S: TReportStyleDef;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Warn', clRed, clNone, clNone)];
    Assert.IsTrue(M.FindStyle('warn', S));
    Assert.AreEqual(Integer(clRed), Integer(S.FontColor));
  finally
    M.Free;
  end;
end;

procedure TNamedStyleTests.Test_FindStyle_UnknownIsFalse;
var
  M: TReportModel;
  S: TReportStyleDef;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Warn', clRed, clNone, clNone)];
    Assert.IsFalse(M.FindStyle('Other', S));
    Assert.IsFalse(M.FindStyle('', S));
  finally
    M.Free;
  end;
end;

procedure TNamedStyleTests.Test_FindStyle_FirstDuplicateWins;
var
  M: TReportModel;
  S: TReportStyleDef;
begin
  M := TReportModel.Create;
  try
    M.Styles := [Style('Warn', clRed, clNone, clNone), Style('WARN', clBlue, clNone, clNone)];
    Assert.IsTrue(M.FindStyle('Warn', S));
    Assert.AreEqual(Integer(clRed), Integer(S.FontColor));
  finally
    M.Free;
  end;
end;

procedure TNamedStyleTests.Test_StyleName_AppliesBaselineColours;
var
  L: TReportLabelObject;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  L.StyleName := 'Warn';
  Run([Style('Warn', clRed, clYellow, clNone)], [L], 2, F, B);
  Assert.AreEqual(Integer(clRed), Integer(F[0]));
  Assert.AreEqual(Integer(clYellow), Integer(B[0]));
end;

procedure TNamedStyleTests.Test_OneStyle_RestylesEveryObjectUsingIt;
var
  L1, L2: TReportLabelObject;
  F, B: TArray<TColor>;
begin
  L1 := NewLabel;
  L1.Name := 'a';
  L1.StyleName := 'Warn';
  L2 := NewLabel;
  L2.Name := 'b';
  L2.Bounds := Rect(210, 0, 400, 20);
  L2.StyleName := 'Warn';
  Run([Style('Warn', clRed, clNone, clNone)], [L1, L2], 1, F, B);
  Assert.AreEqual(2, Integer(Length(F)));
  Assert.AreEqual(Integer(clRed), Integer(F[0]));
  Assert.AreEqual(Integer(clRed), Integer(F[1]));
end;

procedure TNamedStyleTests.Test_StyleName_UnsetColorLeavesBase;
var
  L: TReportLabelObject;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  L.Font.Color := clNavy;
  L.StyleName := 'BackOnly';
  Run([Style('BackOnly', clNone, clYellow, clNone)], [L], 1, F, B);
  Assert.AreEqual(Integer(clNavy), Integer(F[0]));
  Assert.AreEqual(Integer(clYellow), Integer(B[0]));
end;

procedure TNamedStyleTests.Test_StyleName_UnknownIsIgnored;
var
  L: TReportLabelObject;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  L.StyleName := 'Missing';
  Run([Style('Warn', clRed, clNone, clNone)], [L], 1, F, B);
  Assert.AreEqual(1, Integer(Length(F)), 'the report must still print');
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
end;

procedure TNamedStyleTests.Test_StyleName_IsCaseInsensitive;
var
  L: TReportLabelObject;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  L.StyleName := 'WARN';
  Run([Style('warn', clRed, clNone, clNone)], [L], 1, F, B);
  Assert.AreEqual(Integer(clRed), Integer(F[0]));
end;

procedure TNamedStyleTests.Test_LegacyCondition_OverridesTheStyle;
var
  L: TReportLabelObject;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  L.StyleName := 'Warn';
  L.FontColorCondition := '[Id] > 1';
  L.FontColorOnTrue := clGreen;
  Run([Style('Warn', clRed, clNone, clNone)], [L], 2, F, B);
  Assert.AreEqual(Integer(clRed), Integer(F[0]), 'style is the baseline');
  Assert.AreEqual(Integer(clGreen), Integer(F[1]), 'the legacy condition overrides it');
end;

procedure TNamedStyleTests.Test_RuleStyle_AppliesWhenTheRuleMatches;
var
  L: TReportLabelObject;
  R: TStyleRule;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  R := Default(TStyleRule);
  R.Condition := '[Id] > 1';
  R.StyleName := 'Warn';
  R.FontColor := clNone;
  R.Background := clNone;
  R.BorderColor := clNone;
  L.StyleRules := [R];
  Run([Style('Warn', clRed, clYellow, clNone)], [L], 2, F, B);
  Assert.AreEqual(Integer(clBlack), Integer(F[0]));
  Assert.AreEqual(Integer(clRed), Integer(F[1]));
  Assert.AreEqual(Integer(clYellow), Integer(B[1]));
end;

procedure TNamedStyleTests.Test_RuleInlineColour_OverridesItsStyle;
var
  L: TReportLabelObject;
  R: TStyleRule;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  R := Default(TStyleRule);
  R.Condition := '[Id] > 0';
  R.StyleName := 'Warn';
  R.FontColor := clBlue;
  R.Background := clNone;
  R.BorderColor := clNone;
  L.StyleRules := [R];
  Run([Style('Warn', clRed, clYellow, clNone)], [L], 1, F, B);
  Assert.AreEqual(Integer(clBlue), Integer(F[0]), 'inline font colour wins over the style');
  Assert.AreEqual(Integer(clYellow), Integer(B[0]), 'the style still supplies the background');
end;

procedure TNamedStyleTests.Test_RuleUnknownStyle_StillAppliesInlineColours;
var
  L: TReportLabelObject;
  R: TStyleRule;
  F, B: TArray<TColor>;
begin
  L := NewLabel;
  R := Default(TStyleRule);
  R.Condition := '[Id] > 0';
  R.StyleName := 'Missing';
  R.FontColor := clBlue;
  R.Background := clNone;
  R.BorderColor := clNone;
  L.StyleRules := [R];
  Run([], [L], 1, F, B);
  Assert.AreEqual(Integer(clBlue), Integer(F[0]));
end;

procedure TNamedStyleTests.Test_Json_RoundTripKeepsStylesAndReferences;
var
  L: TReportLabelObject;
  R: TStyleRule;
  Res: TReportLoadResult;
  O, C: TReportObject;
  Got: TReportTextObject;
begin
  L := NewLabel;
  L.StyleName := 'Warn';
  R := Default(TStyleRule);
  R.Condition := '[Id] > 1';
  R.StyleName := 'Good';
  R.FontColor := clNone;
  R.Background := clNone;
  R.BorderColor := clNone;
  L.StyleRules := [R];
  Res := TReportSerializer.LoadFromJSONEx(JsonOf(
    [Style('Warn', clRed, clNone, clBlue), Style('Good', clNone, clLime, clNone)], L));
  try
    Assert.IsTrue(Res.Success);
    Assert.AreEqual(2, Integer(Length(Res.Model.Styles)));
    Assert.AreEqual('Warn', Res.Model.Styles[0].Name);
    Assert.AreEqual(Integer(clRed), Integer(Res.Model.Styles[0].FontColor));
    Assert.AreEqual(Integer(clNone), Integer(Res.Model.Styles[0].Background));
    Assert.AreEqual(Integer(clBlue), Integer(Res.Model.Styles[0].BorderColor));
    Assert.AreEqual('Good', Res.Model.Styles[1].Name);
    Assert.AreEqual(Integer(clLime), Integer(Res.Model.Styles[1].Background));
    Got := nil;
    for O in Res.Model.Objects do
      if O is TReportBand then
        for C in TReportBand(O).Children do
          if C is TReportTextObject then
            Got := TReportTextObject(C);
    Assert.IsNotNull(Got);
    Assert.AreEqual('Warn', Got.StyleName);
    Assert.AreEqual(1, Integer(Length(Got.StyleRules)));
    Assert.AreEqual('Good', Got.StyleRules[0].StyleName);
  finally
    Res.Free;
  end;
end;

procedure TNamedStyleTests.Test_Json_NoStylesWritesNoKeys;
var
  J: string;
begin
  J := JsonOf([], NewLabel);
  Assert.AreEqual(0, Pos('"Styles"', J));
  Assert.AreEqual(0, Pos('"StyleName"', J),
    'files that use no styles must stay byte-compatible with older readers');
  Assert.AreEqual(0, Pos('"RuleStyle"', J));
end;

initialization
  TDUnitX.RegisterTestFixture(TNamedStyleTests);

end.
