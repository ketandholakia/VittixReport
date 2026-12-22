unit Test.Vittix.Expression.RunningTotals;

{
  Section 12 item 7: RUNNINGSUM / RUNNINGCOUNT (restart at each group) and
  REPORTRUNNINGSUM (from the first row). Modern mode only. The value follows
  the data row, not what has been printed.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Variants,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.Expression.Mode,
  Vittix.Report.Expressions,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.Export.Commands;

type
  TMoveCountingDataSet = class(TClientDataSet)
  protected
    procedure DoAfterScroll; override;
  public
    Moves: Integer;
  end;

  TNoBookmarkRunningDataSet = class(TClientDataSet)
  public
    function GetBookmark: TBookmark; override;
  end;

  [TestFixture]
  TRunningTotalTests = class
  private
    function Rows: TClientDataSet;
    function Band(AModel: TReportModel; AType: TReportBandType; const AExpr: string;
      AHeight: Integer = 20): TReportBand;
    function Run(AModel: TReportModel; ADataSet: TDataSet;
      ATwoPass: Boolean = True): string;
    function Grouped(const AMaster, AFooter, ASummary: string): string;
    function EvalAt(ADataSet: TDataSet; const AExpr: string;
      ARow, AGroupStartRow: Integer): Variant;
  public
    [Test] procedure Test_Eval_SumsUpToTheRow;
    [Test] procedure Test_Eval_StartsAtTheGroupStartRow;
    [Test] procedure Test_Eval_OutsideDataRows_IsNull;
    [Test] procedure Test_Eval_RestoresTheCursor;
    [Test] procedure Test_Rows_RunningSum_RestartsPerGroup;
    [Test] procedure Test_Rows_RunningCount_SkipsNulls;
    [Test] procedure Test_Rows_ReportRunningSum_NeverRestarts;
    [Test] procedure Test_GroupFooter_StopsAtItsOwnGroup;
    [Test] procedure Test_Summary_CoversTheWholeReport;
    [Test] procedure Test_NestedGroups_EachLevelUsesItsOwnStart;
    [Test] procedure Test_NoGroups_AndConditionalInner;
    [Test] procedure Test_PageBreaks_SameValuesWithOneAndTwoPasses;
    [Test] procedure Test_LargeData_DoesNotRereadForEveryRow;
    [Test] procedure Test_BookmarklessDataSet_IsRejectedUpFront;
    [Test] procedure Test_DesignerEditor_ListsThem;
    [Test] procedure Test_DetailBandRows_AreNull;
  end;

implementation

procedure TMoveCountingDataSet.DoAfterScroll;
begin
  Inc(Moves);
  inherited;
end;

function TNoBookmarkRunningDataSet.GetBookmark: TBookmark;
begin
  raise EDatabaseError.Create('Dataset is unidirectional (no bookmarks)');
end;

// Group A: 1, 2, null, 4   Group B: 10, 20
function TRunningTotalTests.Rows: TClientDataSet;
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('G', ftString, 5);
  Result.FieldDefs.Add('V', ftFloat);
  Result.CreateDataSet;
  Result.AppendRecord(['A', 1.0]);
  Result.AppendRecord(['A', 2.0]);
  Result.AppendRecord(['A', Null]);
  Result.AppendRecord(['A', 4.0]);
  Result.AppendRecord(['B', 10.0]);
  Result.AppendRecord(['B', 20.0]);
  Result.First;
end;

function TRunningTotalTests.Band(AModel: TReportModel; AType: TReportBandType;
  const AExpr: string; AHeight: Integer): TReportBand;
var
  Txt: TReportTextObject;
begin
  Result := TReportBand.Create;
  Result.BandType := AType;
  Result.Height := AHeight;
  if AExpr <> '' then
  begin
    Txt := TReportTextObject.Create;
    Txt.Expression := AExpr;
    Txt.Bounds := Rect(10, 2, 300, 18);
    Result.Children.Add(Txt);
  end;
  AModel.Objects.Add(Result);
end;

function TRunningTotalTests.Run(AModel: TReportModel; ADataSet: TDataSet;
  ATwoPass: Boolean): string;
var
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  P: Integer;
  Got: TStringList;
begin
  AModel.ExpressionLanguageVersion := 1;
  Got := TStringList.Create;
  Doc := TReportExportDocument.Create;
  try
    Engine := TReportEngine.Create(AModel, ADataSet);
    try
      Engine.TwoPassRendering := ATwoPass;
      Engine.ExportDocument := Doc;
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    for P := 0 to Doc.Pages.Count - 1 do
      for Cmd in Doc.Pages[P].Commands do
        if Cmd is TReportExportTextCommand then
          Got.Add(TReportExportTextCommand(Cmd).Text);
    Result := string.Join(',', Got.ToStringArray);
  finally
    Doc.Free;
    Got.Free;
  end;
end;

function TRunningTotalTests.Grouped(const AMaster, AFooter,
  ASummary: string): string;
var
  DS: TClientDataSet;
  Model: TReportModel;
begin
  DS := Rows;
  Model := TReportModel.Create;
  try
    Band(Model, btGroupHeader, '').GroupField := 'G';
    Band(Model, btMasterData, AMaster);
    Band(Model, btGroupFooter, AFooter).GroupField := 'G';
    if ASummary <> '' then
      Band(Model, btReportSummary, ASummary);
    Result := Run(Model, DS);
  finally
    Model.Free;
    DS.Free;
  end;
end;

function TRunningTotalTests.EvalAt(ADataSet: TDataSet; const AExpr: string;
  ARow, AGroupStartRow: Integer): Variant;
var
  Ctx: TExpressionContext;
begin
  Ctx := Default(TExpressionContext);
  Ctx.DataSet := ADataSet;
  Ctx.RowNumber := ARow;
  Ctx.GroupStartRow := AGroupStartRow;
  Result := TReportExpression.Evaluate(AExpr, Ctx, emModern);
end;

procedure TRunningTotalTests.Test_Eval_SumsUpToTheRow;
var
  DS: TClientDataSet;
begin
  DS := Rows;
  try
    Assert.AreEqual(1.0, Double(EvalAt(DS, 'RUNNINGSUM([V])', 1, 0)), 1E-9);
    Assert.AreEqual(3.0, Double(EvalAt(DS, 'runningsum([V])', 3, 0)), 1E-9);
    Assert.AreEqual(37.0, Double(EvalAt(DS, 'RUNNINGSUM([V])', 99, 0)), 1E-9);
    Assert.AreEqual(14.0, Double(EvalAt(DS, 'RUNNINGSUM([V] * 2)', 4, 0)), 1E-9);
  finally
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_Eval_StartsAtTheGroupStartRow;
var
  DS: TClientDataSet;
begin
  DS := Rows;
  try
    Assert.AreEqual(30.0, Double(EvalAt(DS, 'RUNNINGSUM([V])', 6, 5)), 1E-9);
    Assert.AreEqual(37.0, Double(EvalAt(DS, 'REPORTRUNNINGSUM([V])', 6, 5)), 1E-9);
    Assert.AreEqual(2.0, Double(EvalAt(DS, 'RUNNINGCOUNT([V])', 6, 5)), 1E-9);
  finally
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_Eval_OutsideDataRows_IsNull;
var
  DS: TClientDataSet;
begin
  DS := Rows;
  try
    Assert.IsTrue(VarIsNull(EvalAt(DS, 'RUNNINGSUM([V])', 0, 0)), 'no row');
    Assert.IsTrue(VarIsNull(EvalAt(DS, 'RUNNINGSUM([V])', 2, -1)), 'detail row');
    Assert.IsTrue(VarIsNull(EvalAt(DS, 'REPORTRUNNINGSUM([V])', 2, -1)), 'detail row');
  finally
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_Eval_RestoresTheCursor;
var
  DS: TClientDataSet;
begin
  DS := Rows;
  try
    DS.RecNo := 5;
    EvalAt(DS, 'RUNNINGSUM([V])', 2, 0);
    Assert.AreEqual(5, DS.RecNo);
  finally
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_Rows_RunningSum_RestartsPerGroup;
begin
  Assert.AreEqual('1,3,3,7,x,10,30,x',
    Grouped('RUNNINGSUM([V])', '''x''', ''));
end;

procedure TRunningTotalTests.Test_Rows_RunningCount_SkipsNulls;
begin
  Assert.AreEqual('1,2,2,3,x,1,2,x',
    Grouped('RUNNINGCOUNT([V])', '''x''', ''));
end;

procedure TRunningTotalTests.Test_Rows_ReportRunningSum_NeverRestarts;
begin
  Assert.AreEqual('1,3,3,7,x,17,37,x',
    Grouped('REPORTRUNNINGSUM([V])', '''x''', ''));
end;

procedure TRunningTotalTests.Test_GroupFooter_StopsAtItsOwnGroup;
begin
  Assert.AreEqual('r,r,r,r,7,r,r,30',
    Grouped('''r''', 'RUNNINGSUM([V])', ''));
  Assert.AreEqual('r,r,r,r,7,r,r,37',
    Grouped('''r''', 'REPORTRUNNINGSUM([V])', ''));
end;

procedure TRunningTotalTests.Test_Summary_CoversTheWholeReport;
begin
  Assert.AreEqual('r,r,r,r,f,r,r,f,37',
    Grouped('''r''', '''f''', 'RUNNINGSUM([V])'));
  Assert.AreEqual('r,r,r,r,f,r,r,f,37',
    Grouped('''r''', '''f''', 'REPORTRUNNINGSUM([V])'));
end;

procedure TRunningTotalTests.Test_NestedGroups_EachLevelUsesItsOwnStart;
var
  DS: TClientDataSet;
  Model: TReportModel;
  B: TReportBand;
begin
  DS := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  try
    DS.FieldDefs.Add('R', ftString, 5);
    DS.FieldDefs.Add('C', ftString, 5);
    DS.FieldDefs.Add('V', ftFloat);
    DS.CreateDataSet;
    DS.AppendRecord(['N', 'a', 1.0]);
    DS.AppendRecord(['N', 'a', 2.0]);
    DS.AppendRecord(['N', 'b', 3.0]);
    DS.AppendRecord(['S', 'c', 4.0]);
    DS.First;

    B := Band(Model, btGroupHeader, '');
    B.GroupField := 'R';
    B.GroupLevel := 0;
    B := Band(Model, btGroupHeader, '');
    B.GroupField := 'C';
    B.GroupLevel := 1;
    Band(Model, btMasterData, 'RUNNINGSUM([V])');
    B := Band(Model, btGroupFooter, 'RUNNINGSUM([V])');
    B.GroupField := 'C';
    B.GroupLevel := 1;
    B := Band(Model, btGroupFooter, 'RUNNINGSUM([V])');
    B.GroupField := 'R';
    B.GroupLevel := 0;

    // rows a: 1,3 | footer a 3 | row b 3 | footer b 3 | footer N 6 | S ...
    Assert.AreEqual('1,3,3,3,3,6,4,4,4', Run(Model, DS));
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_NoGroups_AndConditionalInner;
var
  DS: TClientDataSet;
  Model: TReportModel;
begin
  DS := Rows;
  Model := TReportModel.Create;
  try
    Band(Model, btMasterData, 'RUNNINGSUM(IF([G] = ''B'', [V], NULL))');
    Assert.AreEqual(',,,,10,30', Run(Model, DS));
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_PageBreaks_SameValuesWithOneAndTwoPasses;
var
  DS: TClientDataSet;
  Model: TReportModel;
  I: Integer;
  Expected: TStringList;
  Want: string;
  TwoPass: Boolean;
begin
  DS := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  Expected := TStringList.Create;
  try
    DS.FieldDefs.Add('V', ftFloat);
    DS.CreateDataSet;
    for I := 1 to 60 do
    begin
      DS.AppendRecord([1.0]);
      Expected.Add(IntToStr(I));
    end;
    Want := string.Join(',', Expected.ToStringArray);
    Band(Model, btMasterData, 'RUNNINGSUM([V])', 100);
    for TwoPass in [False, True] do
    begin
      DS.First;
      Assert.AreEqual(Want, Run(Model, DS, TwoPass));
    end;
  finally
    Expected.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_LargeData_DoesNotRereadForEveryRow;
const
  Count = 600;
var
  DS: TMoveCountingDataSet;
  Model: TReportModel;
  I: Integer;
begin
  DS := TMoveCountingDataSet.Create(nil);
  Model := TReportModel.Create;
  try
    DS.FieldDefs.Add('V', ftFloat);
    DS.CreateDataSet;
    for I := 1 to Count do
      DS.AppendRecord([1.0]);
    DS.First;
    Band(Model, btMasterData, 'RUNNINGSUM([V])');
    DS.Moves := 0;
    Assert.IsTrue(Run(Model, DS).EndsWith(',600'));
    // Rereading from the top for every row would be about 180,000 per pass.
    Assert.IsTrue(DS.Moves < Count * 20, Format('%d cursor moves', [DS.Moves]));
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TRunningTotalTests.Test_BookmarklessDataSet_IsRejectedUpFront;
const
  Funcs: array[0..2] of string = ('RUNNINGSUM([V])', 'RUNNINGCOUNT([V])',
    'REPORTRUNNINGSUM([V])');
var
  DS: TNoBookmarkRunningDataSet;
  Model: TReportModel;
  F, Msg: string;
begin
  for F in Funcs do
  begin
    DS := TNoBookmarkRunningDataSet.Create(nil);
    Model := TReportModel.Create;
    try
      DS.FieldDefs.Add('V', ftFloat);
      DS.CreateDataSet;
      DS.AppendRecord([1.0]);
      DS.First;
      Band(Model, btMasterData, F);
      Msg := '';
      try
        Run(Model, DS);
      except
        on E: EReportException do
          Msg := E.Message;
      end;
      Assert.Contains(Msg, 'FetchOptions.Unidirectional := False', F);
    finally
      Model.Free;
      DS.Free;
    end;
  end;
end;

procedure TRunningTotalTests.Test_DesignerEditor_ListsThem;
var
  SL: TStringList;
  F: string;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) +
      'vittixdesigner' + PathDelim + 'Frm.TextExpressionEditor.pas', TEncoding.UTF8);
    for F in TArray<string>.Create('''RUNNINGSUM(', '''RUNNINGCOUNT(',
      '''REPORTRUNNINGSUM(') do
      Assert.IsTrue(Pos(F, SL.Text) > 0, 'editor function list needs ' + F);
  finally
    SL.Free;
  end;
end;

procedure TRunningTotalTests.Test_DetailBandRows_AreNull;
var
  Master, Detail: TClientDataSet;
  Model: TReportModel;
  DetailBand: TReportBand;
  Named: TDictionary<string, TDataSet>;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  Got: TStringList;
begin
  Master := TClientDataSet.Create(nil);
  Detail := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  Named := TDictionary<string, TDataSet>.Create;
  Got := TStringList.Create;
  Doc := TReportExportDocument.Create;
  try
    Master.FieldDefs.Add('ID', ftInteger);
    Master.CreateDataSet;
    Master.AppendRecord([1]);
    Master.First;
    Detail.FieldDefs.Add('MasterID', ftInteger);
    Detail.FieldDefs.Add('V', ftFloat);
    Detail.CreateDataSet;
    Detail.AppendRecord([1, 5.0]);
    Detail.AppendRecord([1, 6.0]);
    Detail.First;
    Model.ExpressionLanguageVersion := 1;
    Band(Model, btMasterData, '');
    DetailBand := Band(Model, btDetail, 'RUNNINGSUM([V])');
    DetailBand.DataSetName := 'Details';
    DetailBand.MasterField := 'ID';
    DetailBand.DetailField := 'MasterID';
    Named.Add('Details', Detail);

    Engine := TReportEngine.Create(Model, Master, Named, nil);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    for Cmd in Doc.Pages[0].Commands do
      if Cmd is TReportExportTextCommand then
        Got.Add(TReportExportTextCommand(Cmd).Text);
    Assert.AreEqual(',', string.Join(',', Got.ToStringArray));
  finally
    Doc.Free;
    Got.Free;
    Named.Free;
    Model.Free;
    Detail.Free;
    Master.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TRunningTotalTests);

end.
