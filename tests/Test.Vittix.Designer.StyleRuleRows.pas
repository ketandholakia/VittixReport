unit Test.Vittix.Designer.StyleRuleRows;

{
  Pure logic behind the designer's Style Rules dialog (conditional formatting
  slice 3b): row conversion, validation, warnings, moving and the summary.
}

interface

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Graphics,
  DUnitX.TestFramework,
  Vittix.Report.Context,
  Vittix.Report.Expression.Mode,
  Vittix.Report.Objects,
  Frm.Styles.Helpers,
  Frm.StyleRules.Helpers;

type
  [TestFixture]
  TStyleRuleRowTests = class
  private
    function Row(const ACond, AStyle, AFont, ABack, ABorder: string): TRuleRow;
    function Styles(const ANames: array of string): TArray<TReportStyleDef>;
  public
    [Test] procedure Test_FromRules_Empty;
    [Test] procedure Test_FromRules_FormatsColoursAndStyle;
    [Test] procedure Test_ToRules_ParsesColoursAndTrimsCondition;
    [Test] procedure Test_ToRules_UnsetColoursBecomeNone;
    [Test] procedure Test_Rules_RoundTrip;
    [Test] procedure Test_Rules_OrderIsPreserved;
    [Test] procedure Test_Validate_EmptyListIsValid;
    [Test] procedure Test_Validate_ValidRows;
    [Test] procedure Test_Validate_BadColourNamesRow;
    [Test] procedure Test_Validate_UnknownStyleNamesRow;
    [Test] procedure Test_Validate_StyleNameIgnoresCase;
    [Test] procedure Test_Validate_EmptyStyleIsFine;
    [Test] procedure Test_Warnings_NoneForGoodRows;
    [Test] procedure Test_Warnings_EmptyConditionNamesRow;
    [Test] procedure Test_Warnings_UnparseableConditionOnlyInModernMode;
    [Test] procedure Test_Move_UpAndDown;
    [Test] procedure Test_Move_OutOfRangeIsIgnored;
    [Test] procedure Test_Summary_Counts;
  end;

implementation

function TStyleRuleRowTests.Row(const ACond, AStyle, AFont, ABack,
  ABorder: string): TRuleRow;
begin
  Result.Condition := ACond;
  Result.StyleName := AStyle;
  Result.FontColor := AFont;
  Result.Background := ABack;
  Result.BorderColor := ABorder;
end;

function TStyleRuleRowTests.Styles(const ANames: array of string): TArray<TReportStyleDef>;
var
  I: Integer;
begin
  SetLength(Result, Length(ANames));
  for I := 0 to High(ANames) do
  begin
    Result[I] := Default(TReportStyleDef);
    Result[I].Name := ANames[I];
    Result[I].FontColor := clNone;
    Result[I].Background := clNone;
    Result[I].BorderColor := clNone;
  end;
end;

procedure TStyleRuleRowTests.Test_FromRules_Empty;
begin
  Assert.AreEqual(0, Integer(Length(RuleRowsFromRules(nil))));
end;

procedure TStyleRuleRowTests.Test_FromRules_FormatsColoursAndStyle;
var
  R: TStyleRule;
  Rows: TRuleRows;
begin
  R := Default(TStyleRule);
  R.Condition := '[Id] > 1';
  R.StyleName := 'Warn';
  R.FontColor := TColor($0000FF);
  R.Background := clNone;
  R.BorderColor := TColor($563412);
  Rows := RuleRowsFromRules([R]);
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual('[Id] > 1', Rows[0].Condition);
  Assert.AreEqual('Warn', Rows[0].StyleName);
  Assert.AreEqual('#FF0000', Rows[0].FontColor);
  Assert.AreEqual('', Rows[0].Background);
  Assert.AreEqual('#123456', Rows[0].BorderColor);
end;

procedure TStyleRuleRowTests.Test_ToRules_ParsesColoursAndTrimsCondition;
var
  R: TArray<TStyleRule>;
begin
  R := RulesFromRuleRows([Row('  [Id] > 1  ', ' Warn ', '#FF0000', 'clLime', '#123456')]);
  Assert.AreEqual(1, Integer(Length(R)));
  Assert.AreEqual('[Id] > 1', R[0].Condition);
  Assert.AreEqual('Warn', R[0].StyleName);
  Assert.AreEqual(Integer($0000FF), Integer(R[0].FontColor));
  Assert.AreEqual(Integer(clLime), Integer(R[0].Background));
  Assert.AreEqual(Integer($563412), Integer(R[0].BorderColor));
end;

procedure TStyleRuleRowTests.Test_ToRules_UnsetColoursBecomeNone;
var
  R: TArray<TStyleRule>;
begin
  R := RulesFromRuleRows([Row('[Id] > 1', '', '', '', '')]);
  Assert.AreEqual(Integer(clNone), Integer(R[0].FontColor));
  Assert.AreEqual(Integer(clNone), Integer(R[0].Background));
  Assert.AreEqual(Integer(clNone), Integer(R[0].BorderColor));
  Assert.AreEqual('', R[0].StyleName);
end;

procedure TStyleRuleRowTests.Test_Rules_RoundTrip;
var
  R: TArray<TStyleRule>;
  Rows: TRuleRows;
begin
  R := RulesFromRuleRows([Row('[Id] > 1', 'Warn', '#FF0000', '', '#123456')]);
  Rows := RuleRowsFromRules(R);
  Assert.AreEqual('#FF0000', Rows[0].FontColor);
  Assert.AreEqual('', Rows[0].Background);
  Assert.AreEqual('#123456', Rows[0].BorderColor);
  Assert.AreEqual('Warn', Rows[0].StyleName);
end;

procedure TStyleRuleRowTests.Test_Rules_OrderIsPreserved;
var
  R: TArray<TStyleRule>;
begin
  R := RulesFromRuleRows([Row('a', '', '', '', ''), Row('b', '', '', '', ''), Row('c', '', '', '', '')]);
  Assert.AreEqual('a', R[0].Condition);
  Assert.AreEqual('b', R[1].Condition);
  Assert.AreEqual('c', R[2].Condition);
end;

procedure TStyleRuleRowTests.Test_Validate_EmptyListIsValid;
var
  Msg: string;
begin
  Assert.IsTrue(ValidateRuleRows(nil, nil, Msg));
end;

procedure TStyleRuleRowTests.Test_Validate_ValidRows;
var
  Msg: string;
begin
  Assert.IsTrue(ValidateRuleRows(
    [Row('[Id] > 1', 'Warn', '#FF0000', '', 'clRed')], Styles(['Warn']), Msg), Msg);
end;

procedure TStyleRuleRowTests.Test_Validate_BadColourNamesRow;
var
  Msg: string;
begin
  Assert.IsFalse(ValidateRuleRows(
    [Row('a', '', '', '', ''), Row('b', '', 'nonsense', '', '')], nil, Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, Msg);
end;

procedure TStyleRuleRowTests.Test_Validate_UnknownStyleNamesRow;
var
  Msg: string;
begin
  Assert.IsFalse(ValidateRuleRows(
    [Row('a', 'Warn', '', '', ''), Row('b', 'Missing', '', '', '')], Styles(['Warn']), Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, Msg);
  Assert.IsTrue(Pos('Missing', Msg) > 0, Msg);
end;

procedure TStyleRuleRowTests.Test_Validate_StyleNameIgnoresCase;
var
  Msg: string;
begin
  Assert.IsTrue(ValidateRuleRows([Row('a', 'WARN', '', '', '')], Styles(['warn']), Msg), Msg);
end;

procedure TStyleRuleRowTests.Test_Validate_EmptyStyleIsFine;
var
  Msg: string;
begin
  Assert.IsTrue(ValidateRuleRows([Row('a', '', '', '', '')], nil, Msg), Msg);
end;

procedure TStyleRuleRowTests.Test_Warnings_NoneForGoodRows;
var
  Msg: string;
begin
  Assert.IsFalse(RuleRowWarnings([Row('[Id] > 1', '', '', '', '')], emModern, Msg), Msg);
end;

procedure TStyleRuleRowTests.Test_Warnings_EmptyConditionNamesRow;
var
  Msg: string;
begin
  Assert.IsTrue(RuleRowWarnings(
    [Row('[Id] > 1', '', '', '', ''), Row('   ', '', '', '', '')], emLegacy, Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, Msg);
end;

procedure TStyleRuleRowTests.Test_Warnings_UnparseableConditionOnlyInModernMode;
var
  Msg: string;
begin
  Assert.IsTrue(RuleRowWarnings([Row('[Id] >>> (', '', '', '', '')], emModern, Msg));
  Assert.IsTrue(Pos('1', Msg) > 0, Msg);
  Assert.IsFalse(RuleRowWarnings([Row('[Id] >>> (', '', '', '', '')], emLegacy, Msg),
    'legacy mode has no diagnostics');
end;

procedure TStyleRuleRowTests.Test_Move_UpAndDown;
var
  Rows: TRuleRows;
  N: Integer;
begin
  Rows := [Row('a', '', '', '', ''), Row('b', '', '', '', ''), Row('c', '', '', '', '')];
  N := MoveRuleRow(Rows, 2, -1);
  Assert.AreEqual(1, N);
  Assert.AreEqual('a', Rows[0].Condition);
  Assert.AreEqual('c', Rows[1].Condition);
  Assert.AreEqual('b', Rows[2].Condition);
  N := MoveRuleRow(Rows, 0, 1);
  Assert.AreEqual(1, N);
  Assert.AreEqual('c', Rows[0].Condition);
  Assert.AreEqual('a', Rows[1].Condition);
end;

procedure TStyleRuleRowTests.Test_Move_OutOfRangeIsIgnored;
var
  Rows: TRuleRows;
begin
  Rows := [Row('a', '', '', '', ''), Row('b', '', '', '', '')];
  Assert.AreEqual(0, MoveRuleRow(Rows, 0, -1));
  Assert.AreEqual(1, MoveRuleRow(Rows, 1, 1));
  Assert.AreEqual(5, MoveRuleRow(Rows, 5, 1));
  Assert.AreEqual('a', Rows[0].Condition);
  Assert.AreEqual('b', Rows[1].Condition);
end;

procedure TStyleRuleRowTests.Test_Summary_Counts;
var
  R: TStyleRule;
begin
  R := Default(TStyleRule);
  Assert.AreEqual('(none)', RulesSummary(nil));
  Assert.AreEqual('1 rule', RulesSummary([R]));
  Assert.AreEqual('3 rules', RulesSummary([R, R, R]));
end;

initialization
  TDUnitX.RegisterTestFixture(TStyleRuleRowTests);

end.
