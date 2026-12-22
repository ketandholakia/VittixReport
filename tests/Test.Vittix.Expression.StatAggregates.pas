unit Test.Vittix.Expression.StatAggregates;

{
  Section 12 item 7, slice 3: MEDIAN, VARIANCE / STDDEV (sample, n-1) and
  VARIANCEP / STDDEVP (population, n). Modern expression mode only.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Variants,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.Expression.Mode,
  Vittix.Report.Expression.Language,
  Vittix.Report.Expression.Diagnostics,
  Vittix.Report.Expression.Evaluator,
  Vittix.Report.Expressions,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.Export.Commands;

type
  TNoBookmarkStatDataSet = class(TClientDataSet)
  public
    function GetBookmark: TBookmark; override;
  end;

  [TestFixture]
  TStatAggregateTests = class
  private
    function Table(const AValues: array of Variant): TClientDataSet;
    function Eval(ADataSet: TDataSet; const AExpr: string): Variant;
    procedure CheckValue(const AValues: array of Variant; const AExpr: string;
      AExpected: Double);
    procedure CheckNull(const AValues: array of Variant; const AExpr: string);
  public
    [Test] procedure Test_Median_OddCount_Unsorted;
    [Test] procedure Test_Median_EvenCount_AveragesTheTwoMiddle;
    [Test] procedure Test_Variance_Sample_And_Population;
    [Test] procedure Test_StdDev_Sample_And_Population;
    [Test] procedure Test_Variance_LargeCloseValues_StaysAccurate;
    [Test] procedure Test_NullsAreSkipped;
    [Test] procedure Test_EmptyAndAllNull_AreNull;
    [Test] procedure Test_SingleValue;
    [Test] procedure Test_InnerExpressionIsEvaluatedPerRow;
    [Test] procedure Test_TwoNewAggregates_InOneExpression_DoNotShareACache;
    [Test] procedure Test_CursorIsRestored;
    [Test] procedure Test_NonNumeric_Raises;
    [Test] procedure Test_NestedAndWrongArity_AreRejected;
    [Test] procedure Test_GroupFooter_ShowsItsOwnGroup;
    [Test] procedure Test_BookmarklessDataSet_IsRejectedUpFront;
    [Test] procedure Test_LegacyMode_DoesNotGainTheFunctions;
    [Test] procedure Test_DesignerEditor_ListsThem;
  end;

implementation

function TNoBookmarkStatDataSet.GetBookmark: TBookmark;
begin
  raise EDatabaseError.Create('Dataset is unidirectional (no bookmarks)');
end;

function TStatAggregateTests.Table(const AValues: array of Variant): TClientDataSet;
var
  I: Integer;
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('V', ftFloat);
  Result.FieldDefs.Add('S', ftString, 10);
  Result.CreateDataSet;
  for I := 0 to High(AValues) do
    Result.AppendRecord([AValues[I], 'x']);
  Result.First;
end;

function TStatAggregateTests.Eval(ADataSet: TDataSet; const AExpr: string): Variant;
var
  Ctx: TExpressionContext;
begin
  Ctx := Default(TExpressionContext);
  Ctx.DataSet := ADataSet;
  Result := TReportExpression.Evaluate(AExpr, Ctx, emModern);
end;

procedure TStatAggregateTests.CheckValue(const AValues: array of Variant;
  const AExpr: string; AExpected: Double);
var
  DS: TClientDataSet;
begin
  DS := Table(AValues);
  try
    Assert.AreEqual(AExpected, Double(Eval(DS, AExpr)), 1E-9, AExpr);
  finally
    DS.Free;
  end;
end;

procedure TStatAggregateTests.CheckNull(const AValues: array of Variant;
  const AExpr: string);
var
  DS: TClientDataSet;
begin
  DS := Table(AValues);
  try
    Assert.IsTrue(VarIsNull(Eval(DS, AExpr)), AExpr + ' must be null');
  finally
    DS.Free;
  end;
end;

procedure TStatAggregateTests.Test_Median_OddCount_Unsorted;
begin
  CheckValue([3.0, 1.0, 2.0], 'MEDIAN([V])', 2.0);
  CheckValue([9.0, -4.0, 7.0, 1.0, 5.0], 'median([V])', 5.0);
end;

procedure TStatAggregateTests.Test_Median_EvenCount_AveragesTheTwoMiddle;
begin
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0], 'MEDIAN([V])', 4.5);
  CheckValue([10.0, 2.0, 8.0, 4.0], 'MEDIAN([V])', 6.0);
end;

procedure TStatAggregateTests.Test_Variance_Sample_And_Population;
begin
  // Classic data set: mean 5, sum of squared deviations 32.
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0], 'VARIANCEP([V])', 4.0);
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0], 'VARIANCE([V])', 32 / 7);
end;

procedure TStatAggregateTests.Test_StdDev_Sample_And_Population;
begin
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0], 'STDDEVP([V])', 2.0);
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0], 'STDDEV([V])', Sqrt(32 / 7));
end;

procedure TStatAggregateTests.Test_Variance_LargeCloseValues_StaysAccurate;
begin
  // A naive sum-of-squares formula loses all precision here.
  CheckValue([1000000004.0, 1000000007.0, 1000000013.0, 1000000016.0],
    'VARIANCE([V])', 30.0);
  CheckValue([1000000004.0, 1000000007.0, 1000000013.0, 1000000016.0],
    'VARIANCEP([V])', 22.5);
end;

procedure TStatAggregateTests.Test_NullsAreSkipped;
begin
  CheckValue([2.0, Null, 4.0, Null, 6.0], 'MEDIAN([V])', 4.0);
  CheckValue([2.0, Null, 4.0, Null, 6.0], 'VARIANCE([V])', 4.0);
end;

procedure TStatAggregateTests.Test_EmptyAndAllNull_AreNull;
const
  Funcs: array[0..4] of string = ('MEDIAN([V])', 'VARIANCE([V])',
    'STDDEV([V])', 'VARIANCEP([V])', 'STDDEVP([V])');
var
  F: string;
begin
  for F in Funcs do
  begin
    CheckNull([], F);
    CheckNull([Null, Null], F);
  end;
end;

procedure TStatAggregateTests.Test_SingleValue;
begin
  CheckValue([7.0], 'MEDIAN([V])', 7.0);
  CheckValue([7.0], 'VARIANCEP([V])', 0.0);
  CheckValue([7.0], 'STDDEVP([V])', 0.0);
  CheckNull([7.0], 'VARIANCE([V])');
  CheckNull([7.0], 'STDDEV([V])');
end;

procedure TStatAggregateTests.Test_InnerExpressionIsEvaluatedPerRow;
begin
  CheckValue([1.0, 2.0, 3.0], 'MEDIAN([V] * 10)', 20.0);
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0], 'VARIANCEP([V] * 2)', 16.0);
end;

procedure TStatAggregateTests.Test_TwoNewAggregates_InOneExpression_DoNotShareACache;
begin
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0],
    'MEDIAN([V]) + VARIANCEP([V])', 8.5);
  CheckValue([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0],
    'STDDEVP([V]) * 10 + SUM([V])', 60.0);
end;

procedure TStatAggregateTests.Test_CursorIsRestored;
var
  DS: TClientDataSet;
begin
  DS := Table([3.0, 1.0, 2.0]);
  try
    DS.RecNo := 2;
    Eval(DS, 'MEDIAN([V])');
    Assert.AreEqual(2, DS.RecNo);
  finally
    DS.Free;
  end;
end;

procedure TStatAggregateTests.Test_NonNumeric_Raises;
var
  DS: TClientDataSet;
begin
  DS := Table([1.0, 2.0]);
  try
    Assert.WillRaise(
      procedure begin Eval(DS, 'MEDIAN([S])'); end, EVittixExpressionError);
    Assert.WillRaise(
      procedure begin Eval(DS, 'STDDEV([S])'); end, EVittixExpressionError);
  finally
    DS.Free;
  end;
end;

procedure TStatAggregateTests.Test_NestedAndWrongArity_AreRejected;
var
  DS: TClientDataSet;

  function CodeOf(const AExpr: string): TExpressionDiagnosticCode;
  begin
    Result := SyntaxError;
    try
      Eval(DS, AExpr);
      Assert.Fail('expected an error for ' + AExpr);
    except
      on E: EVittixExpressionError do
        Result := E.Code;
    end;
  end;

begin
  DS := Table([1.0, 2.0]);
  try
    Assert.IsTrue(CodeOf('STDDEV(SUM([V]))') = NestedAggregate, 'nested');
    Assert.IsTrue(CodeOf('MEDIAN([V], [V])') = InvalidArgumentCount, 'arity');
    Assert.IsTrue(CodeOf('VARIANCE()') = InvalidArgumentCount, 'no argument');
  finally
    DS.Free;
  end;
end;

procedure TStatAggregateTests.Test_GroupFooter_ShowsItsOwnGroup;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  P: Integer;
  Got: TStringList;
begin
  DS := TClientDataSet.Create(nil);
  Got := TStringList.Create;
  Model := TReportModel.Create;
  try
    DS.FieldDefs.Add('G', ftString, 5);
    DS.FieldDefs.Add('V', ftFloat);
    DS.CreateDataSet;
    DS.AppendRecord(['A', 1.0]);
    DS.AppendRecord(['A', 3.0]);
    DS.AppendRecord(['A', 11.0]);
    DS.AppendRecord(['B', 20.0]);
    DS.AppendRecord(['B', 40.0]);
    DS.First;
    Model.ExpressionLanguageVersion := 1;

    Band := TReportBand.Create;
    Band.BandType := btGroupHeader;
    Band.GroupField := 'G';
    Band.Height := 20;
    Model.Objects.Add(Band);

    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 20;
    Model.Objects.Add(Band);

    Band := TReportBand.Create;
    Band.BandType := btGroupFooter;
    Band.GroupField := 'G';
    Band.Height := 20;
    Txt := TReportTextObject.Create;
    Txt.Expression := 'MEDIAN([V])';
    Txt.Bounds := Rect(10, 2, 200, 18);
    Band.Children.Add(Txt);
    Model.Objects.Add(Band);

    Doc := TReportExportDocument.Create;
    try
      Engine := TReportEngine.Create(Model, DS);
      try
        Engine.ExportDocument := Doc;
        Engine.Prepare;
      finally
        Engine.Free;
      end;
      for P := 0 to Doc.Pages.Count - 1 do
        for Cmd in Doc.Pages[P].Commands do
          if Cmd is TReportExportTextCommand then
            Got.Add(TReportExportTextCommand(Cmd).Text);
    finally
      Doc.Free;
    end;
    Assert.AreEqual('3,30', string.Join(',', Got.ToStringArray));
  finally
    Model.Free;
    Got.Free;
    DS.Free;
  end;
end;

procedure TStatAggregateTests.Test_BookmarklessDataSet_IsRejectedUpFront;
var
  DS: TNoBookmarkStatDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  F, Msg: string;
const
  Funcs: array[0..4] of string = ('MEDIAN([V])', 'VARIANCE([V])',
    'STDDEV([V])', 'VARIANCEP([V])', 'STDDEVP([V])');
begin
  for F in Funcs do
  begin
    DS := TNoBookmarkStatDataSet.Create(nil);
    Model := TReportModel.Create;
    try
      DS.FieldDefs.Add('V', ftFloat);
      DS.CreateDataSet;
      DS.AppendRecord([1.0]);
      DS.First;
      Model.ExpressionLanguageVersion := 1;
      Band := TReportBand.Create;
      Band.BandType := btReportSummary;
      Band.Height := 20;
      Txt := TReportTextObject.Create;
      Txt.Expression := F;
      Band.Children.Add(Txt);
      Model.Objects.Add(Band);

      Engine := TReportEngine.Create(Model, DS, nil);
      try
        Msg := '';
        try
          Engine.Prepare;
        except
          on E: EReportException do
            Msg := E.Message;
        end;
        Assert.Contains(Msg, 'FetchOptions.Unidirectional := False', F);
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
      DS.Free;
    end;
  end;
end;

procedure TStatAggregateTests.Test_LegacyMode_DoesNotGainTheFunctions;
var
  DS: TClientDataSet;
  Ctx: TExpressionContext;
  V: Variant;
begin
  DS := Table([2.0, 4.0, 9.0]);
  try
    Ctx := Default(TExpressionContext);
    Ctx.DataSet := DS;
    V := TReportExpression.Evaluate('MEDIAN([V])', Ctx, emLegacy);
    Assert.AreNotEqual('4', VarToStr(V));
  finally
    DS.Free;
  end;
end;

procedure TStatAggregateTests.Test_DesignerEditor_ListsThem;
var
  SL: TStringList;
  Src: string;
  F: string;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) +
      'vittixdesigner' + PathDelim + 'Frm.TextExpressionEditor.pas', TEncoding.UTF8);
    Src := SL.Text;
  finally
    SL.Free;
  end;
  for F in TArray<string>.Create('MEDIAN(', 'VARIANCE(', 'STDDEV(',
    'VARIANCEP(', 'STDDEVP(') do
    Assert.IsTrue(Pos(F, Src) > 0, 'editor function list needs ' + F);
end;

initialization
  TDUnitX.RegisterTestFixture(TStatAggregateTests);

end.
