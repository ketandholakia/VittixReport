unit Test.Vittix.Expression.DistinctAggregates;

{
  Section 12 item 7, slice 4: COUNTDISTINCT (modern mode), plus pins for the
  conditional-aggregation pattern AGG(IF(condition, value, NULL)), which needs
  no new function.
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
  TNoBookmarkDistinctDataSet = class(TClientDataSet)
  public
    function GetBookmark: TBookmark; override;
  end;

  [TestFixture]
  TDistinctAggregateTests = class
  private
    function Orders: TClientDataSet;
    function Eval(ADataSet: TDataSet; const AExpr: string): Variant;
    procedure Check(const AExpr: string; AExpected: Double);
  public
    // Conditional aggregation: existing behaviour, pinned.
    [Test] procedure Test_Conditional_SumOfPaidRows;
    [Test] procedure Test_Conditional_CountOfLargeRows;
    [Test] procedure Test_Conditional_MedianOfOneRegion;
    // COUNTDISTINCT
    [Test] procedure Test_Distinct_Text_IsCaseInsensitive;
    [Test] procedure Test_Distinct_Numbers;
    [Test] procedure Test_Distinct_DatesAndBooleans;
    [Test] procedure Test_Distinct_NumberAndTextDoNotMix;
    [Test] procedure Test_Distinct_NullsAreNotCounted;
    [Test] procedure Test_Distinct_EmptyIsZero;
    [Test] procedure Test_Distinct_Conditional;
    [Test] procedure Test_Distinct_WithAnotherAggregate_NoSharedCache;
    [Test] procedure Test_Distinct_ArityAndNesting;
    [Test] procedure Test_Distinct_GroupFooter_CountsItsOwnGroup;
    [Test] procedure Test_Distinct_BookmarklessDataSet_IsRejectedUpFront;
    [Test] procedure Test_Distinct_DesignerEditor_ListsIt;
  end;

implementation

function TNoBookmarkDistinctDataSet.GetBookmark: TBookmark;
begin
  raise EDatabaseError.Create('Dataset is unidirectional (no bookmarks)');
end;

function TDistinctAggregateTests.Orders: TClientDataSet;
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('Region', ftString, 10);
  Result.FieldDefs.Add('Amount', ftFloat);
  Result.FieldDefs.Add('Paid', ftInteger);
  Result.FieldDefs.Add('Day', ftDate);
  Result.FieldDefs.Add('Flag', ftBoolean);
  Result.CreateDataSet;
  Result.AppendRecord(['North', 50.0, 1, EncodeDate(2026, 1, 1), True]);
  Result.AppendRecord(['NORTH', 150.0, 0, EncodeDate(2026, 1, 1), False]);
  Result.AppendRecord(['South', 150.0, 1, EncodeDate(2026, 1, 2), True]);
  Result.AppendRecord([Null, 250.0, 1, Null, Null]);
  Result.AppendRecord(['East', Null, 0, EncodeDate(2026, 1, 2), False]);
  Result.First;
end;

function TDistinctAggregateTests.Eval(ADataSet: TDataSet;
  const AExpr: string): Variant;
var
  Ctx: TExpressionContext;
begin
  Ctx := Default(TExpressionContext);
  Ctx.DataSet := ADataSet;
  Result := TReportExpression.Evaluate(AExpr, Ctx, emModern);
end;

procedure TDistinctAggregateTests.Check(const AExpr: string; AExpected: Double);
var
  DS: TClientDataSet;
begin
  DS := Orders;
  try
    Assert.AreEqual(AExpected, Double(Eval(DS, AExpr)), 1E-9, AExpr);
  finally
    DS.Free;
  end;
end;

procedure TDistinctAggregateTests.Test_Conditional_SumOfPaidRows;
begin
  Check('SUM(IF([Paid] = 1, [Amount], NULL))', 450.0);
end;

procedure TDistinctAggregateTests.Test_Conditional_CountOfLargeRows;
begin
  Check('COUNT(IF([Amount] > 100, 1, NULL))', 3.0);
end;

procedure TDistinctAggregateTests.Test_Conditional_MedianOfOneRegion;
begin
  Check('MEDIAN(IF([Region] = ''North'', [Amount], NULL))', 100.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_Text_IsCaseInsensitive;
begin
  // North / NORTH, South, East; the null region is skipped.
  Check('COUNTDISTINCT([Region])', 3.0);
  Check('countdistinct([Region])', 3.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_Numbers;
begin
  Check('COUNTDISTINCT([Amount])', 3.0);      // 50, 150, 250
  Check('COUNTDISTINCT([Paid])', 2.0);
  Check('COUNTDISTINCT([Amount] * 0)', 1.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_DatesAndBooleans;
begin
  Check('COUNTDISTINCT([Day])', 2.0);
  Check('COUNTDISTINCT([Flag])', 2.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_NumberAndTextDoNotMix;
begin
  // A number 1 and a text '1' are different values.
  Check('COUNTDISTINCT(IF([Paid] = 1, 1, ''1''))', 2.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_NullsAreNotCounted;
begin
  Check('COUNTDISTINCT(IF([Paid] = 9, [Region], NULL))', 0.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_EmptyIsZero;
var
  DS: TClientDataSet;
begin
  DS := Orders;
  try
    DS.EmptyDataSet;
    Assert.AreEqual(0.0, Double(Eval(DS, 'COUNTDISTINCT([Region])')), 1E-9);
  finally
    DS.Free;
  end;
end;

procedure TDistinctAggregateTests.Test_Distinct_Conditional;
begin
  Check('COUNTDISTINCT(IF([Paid] = 1, [Region], NULL))', 2.0);  // North, South
end;

procedure TDistinctAggregateTests.Test_Distinct_WithAnotherAggregate_NoSharedCache;
begin
  Check('COUNT([Region]) * 10 + COUNTDISTINCT([Region])', 43.0);
end;

procedure TDistinctAggregateTests.Test_Distinct_ArityAndNesting;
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
  DS := Orders;
  try
    Assert.IsTrue(CodeOf('COUNTDISTINCT([Region], [Paid])') = InvalidArgumentCount, 'arity');
    Assert.IsTrue(CodeOf('COUNTDISTINCT(SUM([Amount]))') = NestedAggregate, 'nested');
  finally
    DS.Free;
  end;
end;

procedure TDistinctAggregateTests.Test_Distinct_GroupFooter_CountsItsOwnGroup;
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
    DS.FieldDefs.Add('C', ftString, 5);
    DS.CreateDataSet;
    DS.AppendRecord(['A', 'x']);
    DS.AppendRecord(['A', 'y']);
    DS.AppendRecord(['A', 'x']);
    DS.AppendRecord(['B', 'x']);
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
    Txt.Expression := 'COUNTDISTINCT([C])';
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
    Assert.AreEqual('2,1', string.Join(',', Got.ToStringArray));
  finally
    Model.Free;
    Got.Free;
    DS.Free;
  end;
end;

procedure TDistinctAggregateTests.Test_Distinct_BookmarklessDataSet_IsRejectedUpFront;
var
  DS: TNoBookmarkDistinctDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  Msg: string;
begin
  DS := TNoBookmarkDistinctDataSet.Create(nil);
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
    Txt.Expression := 'COUNTDISTINCT([V])';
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
      Assert.Contains(Msg, 'FetchOptions.Unidirectional := False');
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TDistinctAggregateTests.Test_Distinct_DesignerEditor_ListsIt;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) +
      'vittixdesigner' + PathDelim + 'Frm.TextExpressionEditor.pas', TEncoding.UTF8);
    Assert.IsTrue(Pos('COUNTDISTINCT(', SL.Text) > 0);
  finally
    SL.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TDistinctAggregateTests);

end.
