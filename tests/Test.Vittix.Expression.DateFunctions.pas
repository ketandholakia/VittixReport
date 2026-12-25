unit Test.Vittix.Expression.DateFunctions;

{
  Modern-mode date functions (section 12 item 7, slice 2):
  DATEADD(date, n, unit), DATEDIFF(date1, date2, unit), FORMATDATE(date, pattern).

  unit is 'd' (days), 'm' (months) or 'y' (years), case-insensitive.
  DATEDIFF counts calendar boundaries crossed (like SQL Server DATEDIFF), not
  elapsed time. FORMATDATE uses fixed English/invariant settings, so output is
  identical on every machine and in preview, print and export.
}

interface

uses
  System.SysUtils,
  System.DateUtils,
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
  TDateFunctionTests = class
  private
    FContext: TExpressionContext;
    function Ev(const AExpr: string): Variant;
    function Err(const AExpr: string): string;
    function EvDate(const AExpr: string): TDateTime;
    procedure SetReportDate(AYear, AMonth, ADay: Word;
      AHour: Word = 13; AMin: Word = 45; ASec: Word = 30);
  public
    [Setup] procedure Setup;
    { DATEADD }
    [Test] procedure Test_DateAdd_Days;
    [Test] procedure Test_DateAdd_Days_KeepsTimeOfDay;
    [Test] procedure Test_DateAdd_NegativeDays;
    [Test] procedure Test_DateAdd_Months;
    [Test] procedure Test_DateAdd_Months_ClampsToEndOfMonth;
    [Test] procedure Test_DateAdd_Years;
    [Test] procedure Test_DateAdd_Years_LeapDayClamps;
    [Test] procedure Test_DateAdd_FractionalCountIsTruncated;
    [Test] procedure Test_DateAdd_UnitIsCaseInsensitive;
    [Test] procedure Test_DateAdd_BadUnitIsAnError;
    [Test] procedure Test_DateAdd_NonDateIsAnError;
    [Test] procedure Test_DateAdd_NonNumericCountIsAnError;
    [Test] procedure Test_DateAdd_NullPropagates;
    { DATEDIFF }
    [Test] procedure Test_DateDiff_Days;
    [Test] procedure Test_DateDiff_NegativeWhenSecondIsEarlier;
    [Test] procedure Test_DateDiff_Months_CountsCalendarBoundaries;
    [Test] procedure Test_DateDiff_Years_CountsCalendarBoundaries;
    [Test] procedure Test_DateDiff_SameDateIsZero;
    [Test] procedure Test_DateDiff_BadUnitIsAnError;
    [Test] procedure Test_DateDiff_NonDateIsAnError;
    [Test] procedure Test_DateDiff_NullPropagates;
    { FORMATDATE }
    [Test] procedure Test_FormatDate_IsoPattern;
    [Test] procedure Test_FormatDate_DateAndTimePattern;
    [Test] procedure Test_FormatDate_EnglishNames;
    [Test] procedure Test_FormatDate_AmPm;
    [Test] procedure Test_FormatDate_IgnoresMachineLocale;
    [Test] procedure Test_FormatDate_EmptyPatternIsAnError;
    [Test] procedure Test_FormatDate_NonDateIsAnError;
    [Test] procedure Test_FormatDate_NullPropagates;
    { shared }
    [Test] procedure Test_Arity_IsChecked;
    [Test] procedure Test_Functions_Compose;
    [Test] procedure Test_Legacy_DoesNotKnowTheNewFunctions;
  end;

implementation

procedure TDateFunctionTests.Setup;
begin
  FContext := Default(TExpressionContext);
  FContext.ReportTitle := 'Title';
  SetReportDate(2026, 1, 31);
end;

procedure TDateFunctionTests.SetReportDate(AYear, AMonth, ADay: Word;
  AHour, AMin, ASec: Word);
begin
  FContext.ReportDate := EncodeDateTime(AYear, AMonth, ADay, AHour, AMin, ASec, 0);
end;

function TDateFunctionTests.Ev(const AExpr: string): Variant;
begin
  Result := TReportExpression.Evaluate(AExpr, FContext, emModern);
end;

function TDateFunctionTests.EvDate(const AExpr: string): TDateTime;
begin
  Result := VarToDateTime(Ev(AExpr));
end;

function TDateFunctionTests.Err(const AExpr: string): string;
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

{ ---------------- DATEADD ---------------- }

procedure TDateFunctionTests.Test_DateAdd_Days;
begin
  Assert.AreEqual(Double(EncodeDateTime(2026, 2, 1, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 1, ''d'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_Days_KeepsTimeOfDay;
begin
  Assert.AreEqual(Double(EncodeDateTime(2026, 2, 10, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 10, ''d'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_NegativeDays;
begin
  Assert.AreEqual(Double(EncodeDateTime(2025, 12, 31, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], -31, ''d'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_Months;
begin
  SetReportDate(2026, 1, 15);
  Assert.AreEqual(Double(EncodeDateTime(2026, 4, 15, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 3, ''m'')')), 0.00001);
  Assert.AreEqual(Double(EncodeDateTime(2025, 12, 15, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], -1, ''m'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_Months_ClampsToEndOfMonth;
begin
  // 31 January + 1 month is 28 February (not an invalid date, not 3 March).
  Assert.AreEqual(Double(EncodeDateTime(2026, 2, 28, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 1, ''m'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_Years;
begin
  Assert.AreEqual(Double(EncodeDateTime(2027, 1, 31, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 1, ''y'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_Years_LeapDayClamps;
begin
  SetReportDate(2024, 2, 29);
  Assert.AreEqual(Double(EncodeDateTime(2025, 2, 28, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 1, ''y'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_FractionalCountIsTruncated;
begin
  Assert.AreEqual(Double(EncodeDateTime(2026, 2, 1, 13, 45, 30, 0)),
    Double(EvDate('DATEADD([ReportDate], 1.9, ''d'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_UnitIsCaseInsensitive;
begin
  Assert.AreEqual(Double(EvDate('DATEADD([ReportDate], 1, ''d'')')),
    Double(EvDate('DATEADD([ReportDate], 1, ''D'')')), 0.00001);
  Assert.AreEqual(Double(EvDate('DATEADD([ReportDate], 1, ''y'')')),
    Double(EvDate('DATEADD([ReportDate], 1, ''Y'')')), 0.00001);
end;

procedure TDateFunctionTests.Test_DateAdd_BadUnitIsAnError;
begin
  Assert.Contains(Err('DATEADD([ReportDate], 1, ''x'')'), 'unit');
  Assert.Contains(Err('DATEADD([ReportDate], 1, '''')'), 'unit');
end;

procedure TDateFunctionTests.Test_DateAdd_NonDateIsAnError;
begin
  Assert.Contains(Err('DATEADD(''abc'', 1, ''d'')'), 'date value');
  Assert.Contains(Err('DATEADD(5, 1, ''d'')'), 'date value');
end;

procedure TDateFunctionTests.Test_DateAdd_NonNumericCountIsAnError;
begin
  Assert.Contains(Err('DATEADD([ReportDate], ''abc'', ''d'')'), 'numeric');
end;

procedure TDateFunctionTests.Test_DateAdd_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('DATEADD(NULL, 1, ''d'')')));
  Assert.IsTrue(VarIsNull(Ev('DATEADD([ReportDate], NULL, ''d'')')));
  Assert.IsTrue(VarIsNull(Ev('DATEADD([ReportDate], 1, NULL)')));
end;

{ ---------------- DATEDIFF ---------------- }

procedure TDateFunctionTests.Test_DateDiff_Days;
begin
  Assert.AreEqual(30.0,
    Double(Ev('DATEDIFF([ReportDate], DATEADD([ReportDate], 30, ''d''), ''d'')')), 0.0001);
end;

procedure TDateFunctionTests.Test_DateDiff_NegativeWhenSecondIsEarlier;
begin
  Assert.AreEqual(-10.0,
    Double(Ev('DATEDIFF(DATEADD([ReportDate], 10, ''d''), [ReportDate], ''d'')')), 0.0001);
end;

procedure TDateFunctionTests.Test_DateDiff_Months_CountsCalendarBoundaries;
begin
  // 31 Dec 2026 -> 1 Jan 2027 crosses one month boundary although one day apart.
  SetReportDate(2026, 12, 31);
  Assert.AreEqual(1.0,
    Double(Ev('DATEDIFF([ReportDate], DATEADD([ReportDate], 1, ''d''), ''m'')')), 0.0001);
  SetReportDate(2026, 1, 15);
  Assert.AreEqual(14.0,
    Double(Ev('DATEDIFF([ReportDate], DATEADD([ReportDate], 14, ''m''), ''m'')')), 0.0001);
end;

procedure TDateFunctionTests.Test_DateDiff_Years_CountsCalendarBoundaries;
begin
  SetReportDate(2026, 12, 31);
  Assert.AreEqual(1.0,
    Double(Ev('DATEDIFF([ReportDate], DATEADD([ReportDate], 1, ''d''), ''y'')')), 0.0001);
  Assert.AreEqual(3.0,
    Double(Ev('DATEDIFF([ReportDate], DATEADD([ReportDate], 3, ''y''), ''y'')')), 0.0001);
end;

procedure TDateFunctionTests.Test_DateDiff_SameDateIsZero;
begin
  Assert.AreEqual(0.0, Double(Ev('DATEDIFF([ReportDate], [ReportDate], ''d'')')), 0.0001);
  Assert.AreEqual(0.0, Double(Ev('DATEDIFF([ReportDate], [ReportDate], ''m'')')), 0.0001);
  Assert.AreEqual(0.0, Double(Ev('DATEDIFF([ReportDate], [ReportDate], ''y'')')), 0.0001);
end;

procedure TDateFunctionTests.Test_DateDiff_BadUnitIsAnError;
begin
  Assert.Contains(Err('DATEDIFF([ReportDate], [ReportDate], ''x'')'), 'unit');
end;

procedure TDateFunctionTests.Test_DateDiff_NonDateIsAnError;
begin
  Assert.Contains(Err('DATEDIFF(''abc'', [ReportDate], ''d'')'), 'date value');
  Assert.Contains(Err('DATEDIFF([ReportDate], 7, ''d'')'), 'date value');
end;

procedure TDateFunctionTests.Test_DateDiff_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('DATEDIFF(NULL, [ReportDate], ''d'')')));
  Assert.IsTrue(VarIsNull(Ev('DATEDIFF([ReportDate], NULL, ''d'')')));
  Assert.IsTrue(VarIsNull(Ev('DATEDIFF([ReportDate], [ReportDate], NULL)')));
end;

{ ---------------- FORMATDATE ---------------- }

procedure TDateFunctionTests.Test_FormatDate_IsoPattern;
begin
  Assert.AreEqual('2026-01-31', string(Ev('FORMATDATE([ReportDate], ''yyyy-mm-dd'')')));
end;

procedure TDateFunctionTests.Test_FormatDate_DateAndTimePattern;
begin
  Assert.AreEqual('31/01/2026 13:45:30',
    string(Ev('FORMATDATE([ReportDate], ''dd/mm/yyyy hh:nn:ss'')')));
end;

procedure TDateFunctionTests.Test_FormatDate_EnglishNames;
begin
  Assert.AreEqual('Saturday, January 31',
    string(Ev('FORMATDATE([ReportDate], ''dddd, mmmm d'')')));
  Assert.AreEqual('Sat 31 Jan',
    string(Ev('FORMATDATE([ReportDate], ''ddd d mmm'')')));
end;

procedure TDateFunctionTests.Test_FormatDate_AmPm;
begin
  Assert.AreEqual('01:45 PM',
    string(Ev('FORMATDATE([ReportDate], ''hh:nn AM/PM'')')));
end;

procedure TDateFunctionTests.Test_FormatDate_IgnoresMachineLocale;
var
  Saved: TFormatSettings;
begin
  Saved := FormatSettings;
  try
{$IFDEF FPC}
    // FPC cannot load a locale by name; German names test the same thing.
    FormatSettings.LongDayNames[7] := 'Samstag';
    FormatSettings.LongMonthNames[1] := 'Januar';
{$ELSE}
    FormatSettings := TFormatSettings.Create('de-DE');
{$ENDIF}
    Assert.AreEqual('Saturday, January 31',
      string(Ev('FORMATDATE([ReportDate], ''dddd, mmmm d'')')),
      'month and day names must not follow the machine locale');
    Assert.AreEqual('2026-01-31',
      string(Ev('FORMATDATE([ReportDate], ''yyyy-mm-dd'')')));
  finally
    FormatSettings := Saved;
  end;
end;

procedure TDateFunctionTests.Test_FormatDate_EmptyPatternIsAnError;
begin
  Assert.Contains(Err('FORMATDATE([ReportDate], '''')'), 'pattern');
end;

procedure TDateFunctionTests.Test_FormatDate_NonDateIsAnError;
begin
  Assert.Contains(Err('FORMATDATE(''abc'', ''yyyy'')'), 'date value');
  Assert.Contains(Err('FORMATDATE(5, ''yyyy'')'), 'date value');
end;

procedure TDateFunctionTests.Test_FormatDate_NullPropagates;
begin
  Assert.IsTrue(VarIsNull(Ev('FORMATDATE(NULL, ''yyyy'')')));
  Assert.IsTrue(VarIsNull(Ev('FORMATDATE([ReportDate], NULL)')));
end;

{ ---------------- shared ---------------- }

procedure TDateFunctionTests.Test_Arity_IsChecked;
begin
  Assert.Contains(Err('DATEADD([ReportDate], 1)'), 'expects 3 arguments');
  Assert.Contains(Err('DATEDIFF([ReportDate], [ReportDate])'), 'expects 3 arguments');
  Assert.Contains(Err('FORMATDATE([ReportDate])'), 'expects 2 arguments');
end;

procedure TDateFunctionTests.Test_Functions_Compose;
begin
  Assert.AreEqual('2026-02-28',
    string(Ev('FORMATDATE(DATEADD([ReportDate], 1, ''m''), ''yyyy-mm-dd'')')));
  Assert.AreEqual(2027.0, Double(Ev('YEAR(DATEADD([ReportDate], 1, ''y''))')), 0.0001);
  Assert.IsTrue(Boolean(Ev(
    'DATEDIFF([ReportDate], DATEADD([ReportDate], 5, ''d''), ''d'') = 5')));
end;

procedure TDateFunctionTests.Test_Legacy_DoesNotKnowTheNewFunctions;
var
  R: string;
begin
  try
    R := VarToStr(TReportExpression.Evaluate('DATEDIFF(1, 2, ''d'')', FContext, emLegacy));
  except
    R := 'error';
  end;
  Assert.AreNotEqual('1', R, 'legacy must not gain DATEDIFF');
end;

initialization
  TDUnitX.RegisterTestFixture(TDateFunctionTests);

end.
