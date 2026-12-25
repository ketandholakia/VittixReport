unit Test.Vittix.Expression.StringNumberFunctions;

{
  Modern-mode string and number functions (section 12 item 7, slice 1):
  REPLACE, LEFT, RIGHT, PADLEFT, PADRIGHT, SPLITPART, FLOOR, CEIL, MOD.

  Conventions shared with the existing catalogue: NULL in gives NULL out, a
  wrong-typed or out-of-range argument is a diagnosed error, nothing depends
  on the machine's locale, and legacy mode is untouched.
}

interface

uses
  System.SysUtils,
  System.Variants,
  DUnitX.TestFramework,
  Vittix.Report.Context,
  Vittix.Report.Expressions,
  Vittix.Report.Expression.Mode,
  Vittix.Report.Expression.Evaluator,
  Vittix.Report.Expression.Language,
  Vittix.Report.Expression.Diagnostics;

type
  [TestFixture]
  TStringNumberFunctionTests = class
  private
    FContext: TExpressionContext;
    function Ev(const AExpr: string): Variant;
    function Err(const AExpr: string): string;
  public
    [Setup] procedure Setup;
    { REPLACE }
    [Test] procedure Test_Replace_ReplacesAllOccurrences;
    [Test] procedure Test_Replace_IsCaseSensitive;
    [Test] procedure Test_Replace_EmptyFindReturnsInput;
    [Test] procedure Test_Replace_EmptyReplacementDeletes;
    [Test] procedure Test_Replace_NullPropagates;
    { LEFT / RIGHT }
    [Test] procedure Test_Left_TakesLeadingCharacters;
    [Test] procedure Test_Right_TakesTrailingCharacters;
    [Test] procedure Test_LeftRight_ClampWhenLongerThanString;
    [Test] procedure Test_LeftRight_ZeroGivesEmpty;
    [Test] procedure Test_LeftRight_NegativeIsAnError;
    [Test] procedure Test_LeftRight_NullPropagates;
    { PADLEFT / PADRIGHT }
    [Test] procedure Test_PadLeft_PadsWithTheCharacter;
    [Test] procedure Test_PadRight_PadsWithTheCharacter;
    [Test] procedure Test_Pad_NeverTruncates;
    [Test] procedure Test_Pad_UsesFirstCharacterOfFill;
    [Test] procedure Test_Pad_EmptyFillIsAnError;
    [Test] procedure Test_Pad_NegativeOrHugeWidthIsAnError;
    [Test] procedure Test_Pad_NumberIsPaddedAsText;
    [Test] procedure Test_Pad_NullPropagates;
    { SPLITPART }
    [Test] procedure Test_SplitPart_ReturnsTheNthPart;
    [Test] procedure Test_SplitPart_OutOfRangeIsEmpty;
    [Test] procedure Test_SplitPart_EmptyDelimiterIsAnError;
    [Test] procedure Test_SplitPart_IndexBelowOneIsAnError;
    [Test] procedure Test_SplitPart_KeepsEmptyParts;
    [Test] procedure Test_SplitPart_NullPropagates;
    { FLOOR / CEIL / MOD }
    [Test] procedure Test_Floor_RoundsDown;
    [Test] procedure Test_Ceil_RoundsUp;
    [Test] procedure Test_FloorCeil_NonNumericIsAnError;
    [Test] procedure Test_FloorCeil_NullPropagates;
    [Test] procedure Test_Mod_PositiveOperands;
    [Test] procedure Test_Mod_SignFollowsDividend;
    [Test] procedure Test_Mod_FractionalOperands;
    [Test] procedure Test_Mod_ZeroDivisorIsAnError;
    [Test] procedure Test_Mod_NullPropagates;
    { shared }
    [Test] procedure Test_Arity_IsChecked;
    [Test] procedure Test_Functions_Compose;
    [Test] procedure Test_FunctionNames_AreCaseInsensitive;
    { Delphi and Free Pascal RTLs differ on these; see Vittix.Compat }
    [Test] procedure Test_Round_ScalesUpThenRoundsHalfToEven;
    [Test] procedure Test_Contains_IgnoresCaseOfAccentedLetters;
    [Test] procedure Test_Legacy_DoesNotKnowTheNewFunctions;
  end;

implementation

procedure TStringNumberFunctionTests.Setup;
begin
  FContext := Default(TExpressionContext);
  FContext.ReportTitle := 'Title';
end;

function TStringNumberFunctionTests.Ev(const AExpr: string): Variant;
begin
  Result := TReportExpression.Evaluate(AExpr, FContext, emModern);
end;

function TStringNumberFunctionTests.Err(const AExpr: string): string;
begin
  try
    TReportExpression.Evaluate(AExpr, FContext, emModern);
    Result := '';
  except
    on E: EVittixExpressionError do
      Result := E.Message;
    on E: Exception do
      Result := E.ClassName + ': ' + E.Message;
  end;
end;

{ ---------------- REPLACE ---------------- }

procedure TStringNumberFunctionTests.Test_Replace_ReplacesAllOccurrences;
begin
  Assert.AreEqual('a-b-c', string(Ev('REPLACE(''a b c'', '' '', ''-'')')));
  Assert.AreEqual('xxbxx', string(Ev('REPLACE(''aabaa'', ''a'', ''x'')')));
end;

procedure TStringNumberFunctionTests.Test_Replace_IsCaseSensitive;
begin
  Assert.AreEqual('xbx', string(Ev('REPLACE(''AbA'', ''A'', ''x'')')));
  Assert.AreEqual('AbA', string(Ev('REPLACE(''AbA'', ''a'', ''x'')')),
    'a lower-case search must not match upper-case text');
end;

procedure TStringNumberFunctionTests.Test_Replace_EmptyFindReturnsInput;
begin
  Assert.AreEqual('abc', string(Ev('REPLACE(''abc'', '''', ''x'')')),
    'an empty search string must not loop or insert');
end;

procedure TStringNumberFunctionTests.Test_Replace_EmptyReplacementDeletes;
begin
  Assert.AreEqual('ac', string(Ev('REPLACE(''abc'', ''b'', '''')')));
end;

procedure TStringNumberFunctionTests.Test_Replace_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('REPLACE(NULL, ''a'', ''b'')')));
  Assert.IsTrue(VarIsNull(Ev('REPLACE(''a'', NULL, ''b'')')));
  Assert.IsTrue(VarIsNull(Ev('REPLACE(''a'', ''a'', NULL)')));
end;

{ ---------------- LEFT / RIGHT ---------------- }

procedure TStringNumberFunctionTests.Test_Left_TakesLeadingCharacters;
begin
  Assert.AreEqual('abc', string(Ev('LEFT(''abcdef'', 3)')));
end;

procedure TStringNumberFunctionTests.Test_Right_TakesTrailingCharacters;
begin
  Assert.AreEqual('def', string(Ev('RIGHT(''abcdef'', 3)')));
end;

procedure TStringNumberFunctionTests.Test_LeftRight_ClampWhenLongerThanString;
begin
  Assert.AreEqual('abc', string(Ev('LEFT(''abc'', 10)')));
  Assert.AreEqual('abc', string(Ev('RIGHT(''abc'', 10)')));
end;

procedure TStringNumberFunctionTests.Test_LeftRight_ZeroGivesEmpty;
begin
  Assert.AreEqual('', string(Ev('LEFT(''abc'', 0)')));
  Assert.AreEqual('', string(Ev('RIGHT(''abc'', 0)')));
end;

procedure TStringNumberFunctionTests.Test_LeftRight_NegativeIsAnError;
begin
  Assert.Contains(Err('LEFT(''abc'', -1)'), 'negative');
  Assert.Contains(Err('RIGHT(''abc'', -1)'), 'negative');
end;

procedure TStringNumberFunctionTests.Test_LeftRight_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('LEFT(NULL, 2)')));
  Assert.IsTrue(VarIsNull(Ev('RIGHT(''abc'', NULL)')));
end;

{ ---------------- PADLEFT / PADRIGHT ---------------- }

procedure TStringNumberFunctionTests.Test_PadLeft_PadsWithTheCharacter;
begin
  Assert.AreEqual('00042', string(Ev('PADLEFT(''42'', 5, ''0'')')));
end;

procedure TStringNumberFunctionTests.Test_PadRight_PadsWithTheCharacter;
begin
  Assert.AreEqual('42...', string(Ev('PADRIGHT(''42'', 5, ''.'')')));
end;

procedure TStringNumberFunctionTests.Test_Pad_NeverTruncates;
begin
  Assert.AreEqual('abcdef', string(Ev('PADLEFT(''abcdef'', 3, ''0'')')));
  Assert.AreEqual('abcdef', string(Ev('PADRIGHT(''abcdef'', 3, ''0'')')));
end;

procedure TStringNumberFunctionTests.Test_Pad_UsesFirstCharacterOfFill;
begin
  Assert.AreEqual('xxab', string(Ev('PADLEFT(''ab'', 4, ''xyz'')')));
end;

procedure TStringNumberFunctionTests.Test_Pad_EmptyFillIsAnError;
begin
  Assert.Contains(Err('PADLEFT(''a'', 4, '''')'), 'fill');
  Assert.Contains(Err('PADRIGHT(''a'', 4, '''')'), 'fill');
end;

procedure TStringNumberFunctionTests.Test_Pad_NegativeOrHugeWidthIsAnError;
begin
  Assert.Contains(Err('PADLEFT(''a'', -1, ''0'')'), 'width');
  Assert.Contains(Err('PADRIGHT(''a'', 100000000, ''0'')'), 'width');
end;

procedure TStringNumberFunctionTests.Test_Pad_NumberIsPaddedAsText;
begin
  Assert.AreEqual('007', string(Ev('PADLEFT(7, 3, ''0'')')));
end;

procedure TStringNumberFunctionTests.Test_Pad_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('PADLEFT(NULL, 3, ''0'')')));
  Assert.IsTrue(VarIsNull(Ev('PADRIGHT(''a'', NULL, ''0'')')));
  Assert.IsTrue(VarIsNull(Ev('PADLEFT(''a'', 3, NULL)')));
end;

{ ---------------- SPLITPART ---------------- }

procedure TStringNumberFunctionTests.Test_SplitPart_ReturnsTheNthPart;
begin
  Assert.AreEqual('a', string(Ev('SPLITPART(''a,b,c'', '','', 1)')));
  Assert.AreEqual('b', string(Ev('SPLITPART(''a,b,c'', '','', 2)')));
  Assert.AreEqual('c', string(Ev('SPLITPART(''a,b,c'', '','', 3)')));
  Assert.AreEqual('y', string(Ev('SPLITPART(''x::y::z'', ''::'', 2)')),
    'the delimiter may be longer than one character');
end;

procedure TStringNumberFunctionTests.Test_SplitPart_OutOfRangeIsEmpty;
begin
  Assert.AreEqual('', string(Ev('SPLITPART(''a,b'', '','', 3)')));
end;

procedure TStringNumberFunctionTests.Test_SplitPart_EmptyDelimiterIsAnError;
begin
  Assert.Contains(Err('SPLITPART(''a,b'', '''', 1)'), 'delimiter');
end;

procedure TStringNumberFunctionTests.Test_SplitPart_IndexBelowOneIsAnError;
begin
  Assert.Contains(Err('SPLITPART(''a,b'', '','', 0)'), 'index');
  Assert.Contains(Err('SPLITPART(''a,b'', '','', -2)'), 'index');
end;

procedure TStringNumberFunctionTests.Test_SplitPart_KeepsEmptyParts;
begin
  Assert.AreEqual('', string(Ev('SPLITPART(''a,,c'', '','', 2)')));
  Assert.AreEqual('c', string(Ev('SPLITPART(''a,,c'', '','', 3)')));
end;

procedure TStringNumberFunctionTests.Test_SplitPart_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('SPLITPART(NULL, '','', 1)')));
  Assert.IsTrue(VarIsNull(Ev('SPLITPART(''a'', NULL, 1)')));
  Assert.IsTrue(VarIsNull(Ev('SPLITPART(''a'', '','', NULL)')));
end;

{ ---------------- FLOOR / CEIL / MOD ---------------- }

procedure TStringNumberFunctionTests.Test_Floor_RoundsDown;
begin
  Assert.AreEqual(2.0, Double(Ev('FLOOR(2.9)')), 0.0001);
  Assert.AreEqual(-3.0, Double(Ev('FLOOR(-2.1)')), 0.0001);
  Assert.AreEqual(5.0, Double(Ev('FLOOR(5)')), 0.0001);
end;

procedure TStringNumberFunctionTests.Test_Ceil_RoundsUp;
begin
  Assert.AreEqual(3.0, Double(Ev('CEIL(2.1)')), 0.0001);
  Assert.AreEqual(-2.0, Double(Ev('CEIL(-2.9)')), 0.0001);
  Assert.AreEqual(5.0, Double(Ev('CEIL(5)')), 0.0001);
end;

procedure TStringNumberFunctionTests.Test_FloorCeil_NonNumericIsAnError;
begin
  Assert.Contains(Err('FLOOR(''abc'')'), 'numeric');
  Assert.Contains(Err('CEIL(''abc'')'), 'numeric');
end;

procedure TStringNumberFunctionTests.Test_FloorCeil_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('FLOOR(NULL)')));
  Assert.IsTrue(VarIsNull(Ev('CEIL(NULL)')));
end;

procedure TStringNumberFunctionTests.Test_Mod_PositiveOperands;
begin
  Assert.AreEqual(1.0, Double(Ev('MOD(7, 3)')), 0.0001);
  Assert.AreEqual(0.0, Double(Ev('MOD(9, 3)')), 0.0001);
end;

procedure TStringNumberFunctionTests.Test_Mod_SignFollowsDividend;
begin
  Assert.AreEqual(-1.0, Double(Ev('MOD(-7, 3)')), 0.0001);
  Assert.AreEqual(1.0, Double(Ev('MOD(7, -3)')), 0.0001);
end;

procedure TStringNumberFunctionTests.Test_Mod_FractionalOperands;
begin
  Assert.AreEqual(0.5, Double(Ev('MOD(5.5, 1)')), 0.0001);
end;

procedure TStringNumberFunctionTests.Test_Mod_ZeroDivisorIsAnError;
begin
  Assert.Contains(Err('MOD(5, 0)'), 'zero');
end;

procedure TStringNumberFunctionTests.Test_Mod_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('MOD(NULL, 3)')));
  Assert.IsTrue(VarIsNull(Ev('MOD(7, NULL)')));
end;

{ ---------------- shared ---------------- }

procedure TStringNumberFunctionTests.Test_Arity_IsChecked;
begin
  Assert.Contains(Err('REPLACE(''a'', ''b'')'), 'expects 3 arguments');
  Assert.Contains(Err('LEFT(''a'')'), 'expects 2 arguments');
  Assert.Contains(Err('RIGHT(''a'', 1, 2)'), 'expects 2 arguments');
  Assert.Contains(Err('PADLEFT(''a'', 3)'), 'expects 3 arguments');
  Assert.Contains(Err('PADRIGHT(''a'', 3)'), 'expects 3 arguments');
  Assert.Contains(Err('SPLITPART(''a'', '','')'), 'expects 3 arguments');
  Assert.Contains(Err('FLOOR(1, 2)'), 'expects 1 argument');
  Assert.Contains(Err('CEIL()'), 'expects 1 argument');
  Assert.Contains(Err('MOD(1)'), 'expects 2 arguments');
end;

procedure TStringNumberFunctionTests.Test_Functions_Compose;
begin
  Assert.AreEqual('00X', string(Ev('PADLEFT(UPPER(''x''), 3, ''0'')')));
  Assert.AreEqual('b', string(Ev('LEFT(SPLITPART(''a-b-c'', ''-'', 2), 1)')));
  Assert.AreEqual(1.0, Double(Ev('MOD(FLOOR(7.9), 3)')), 0.0001);
end;

procedure TStringNumberFunctionTests.Test_FunctionNames_AreCaseInsensitive;
begin
  Assert.AreEqual('ab', string(Ev('left(''abc'', 2)')));
  Assert.AreEqual('ab', string(Ev('Left(''abc'', 2)')));
end;

procedure TStringNumberFunctionTests.Test_Round_ScalesUpThenRoundsHalfToEven;
begin
  Assert.AreEqual(-2.35, Double(Ev('ROUND(-2.345, 2)')), 1E-9);
  Assert.AreEqual(2.0, Double(Ev('ROUND(2.5, 0)')), 1E-9);
  Assert.AreEqual(4.0, Double(Ev('ROUND(3.5, 0)')), 1E-9);
  Assert.AreEqual(1200.0, Double(Ev('ROUND(1234, -2)')), 1E-9);
end;

procedure TStringNumberFunctionTests.Test_Contains_IgnoresCaseOfAccentedLetters;
begin
  // Upper-case E acute contains lower-case e acute.
  Assert.IsTrue(Boolean(Ev('CONTAINS('''#$00C9'a'', '''#$00E9''')')));
  Assert.IsFalse(Boolean(Ev('CONTAINS('''#$00C9'a'', ''x'')')));
end;

procedure TStringNumberFunctionTests.Test_Legacy_DoesNotKnowTheNewFunctions;
var
  R: string;
begin
  // Legacy mode is deliberately untouched by this work: the catalogue is a
  // modern-mode feature. Whatever legacy does with these names today, it must
  // not start returning the new semantics.
  try
    R := VarToStr(TReportExpression.Evaluate('MOD(7, 3)', FContext, emLegacy));
  except
    R := 'error';
  end;
  Assert.AreNotEqual('1', R, 'legacy must not gain MOD');
end;

initialization
  TDUnitX.RegisterTestFixture(TStringNumberFunctionTests);

end.
