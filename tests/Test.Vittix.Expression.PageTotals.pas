unit Test.Vittix.Expression.PageTotals;

{
  Page totals: PAGESUM / PAGECOUNT in page footers, and REPORTRUNNINGSUM as
  "carried forward" (page footer) and "brought forward" (page header). The
  tests read what each page actually printed, so a row counted on the wrong
  side of a page break shows up.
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
  TNoBookmarkPageDataSet = class(TClientDataSet)
  public
    function GetBookmark: TBookmark; override;
  end;

  // What one page printed, by column.
  TPagePrint = record
    Header, Sum, Count, Carry, Extra: string;
    Rows: TArray<Integer>;
  end;

  [TestFixture]
  TPageTotalTests = class
  private const
    COL_HEADER = 10;
    COL_ROW = 20;
    COL_SUM = 30;
    COL_COUNT = 40;
    COL_CARRY = 50;
    COL_EXTRA = 60;
  private
    function Data(ACount: Integer): TClientDataSet;
    function Band(AModel: TReportModel; AType: TReportBandType;
      AHeight: Integer = 30): TReportBand;
    function Text(ABand: TReportBand; ACol: Integer;
      const AExpr: string): TReportTextObject;
    function StandardModel(AMasterHeight: Integer = 100): TReportModel;
    function MasterOf(AModel: TReportModel): TReportBand;
    function Run(AModel: TReportModel; ADataSet: TDataSet;
      ATwoPass: Boolean = True): TArray<TPagePrint>;
    procedure CheckPages(const APages: TArray<TPagePrint>; ARowCount: Integer);
  public
    [Test] procedure Test_PageTotals_MatchTheRowsOnEachPage;
    [Test] procedure Test_GroupForcedBreaks;
    [Test] procedure Test_MasterBandStartsNewPage;
    [Test] procedure Test_HiddenRows_StillCount;
    [Test] procedure Test_LastPageWithoutRows;
    [Test] procedure Test_FirstPageFooterVariant;
    [Test] procedure Test_OutsidePageFooters_PageTotalsAreEmpty;
    [Test] procedure Test_GroupRunningSum_StaysEmptyInPageBands;
    [Test] procedure Test_DirectEvaluation_IsNull;
    [Test] procedure Test_BookmarklessDataSet_IsRejectedUpFront;
    [Test] procedure Test_DesignerEditor_ListsThem;
  end;

implementation

function TNoBookmarkPageDataSet.GetBookmark: TBookmark;
begin
  raise EDatabaseError.Create('Dataset is unidirectional (no bookmarks)');
end;

function TPageTotalTests.Data(ACount: Integer): TClientDataSet;
var
  I: Integer;
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('V', ftInteger);
  Result.FieldDefs.Add('G', ftInteger);
  Result.CreateDataSet;
  for I := 1 to ACount do
    Result.AppendRecord([I, (I - 1) div 7]);
  Result.First;
end;

function TPageTotalTests.Band(AModel: TReportModel; AType: TReportBandType;
  AHeight: Integer): TReportBand;
begin
  Result := TReportBand.Create;
  Result.BandType := AType;
  Result.Height := AHeight;
  AModel.Objects.Add(Result);
end;

function TPageTotalTests.Text(ABand: TReportBand; ACol: Integer;
  const AExpr: string): TReportTextObject;
begin
  Result := TReportTextObject.Create;
  Result.Expression := AExpr;
  Result.Bounds := Rect(ACol, 2, ACol + 100, 18);
  ABand.Children.Add(Result);
end;

function TPageTotalTests.StandardModel(AMasterHeight: Integer): TReportModel;
var
  B: TReportBand;
begin
  Result := TReportModel.Create;
  Result.ExpressionLanguageVersion := 1;
  Text(Band(Result, btPageHeader), COL_HEADER, 'REPORTRUNNINGSUM([V])');
  Text(Band(Result, btMasterData, AMasterHeight), COL_ROW, '[V]');
  B := Band(Result, btPageFooter);
  Text(B, COL_SUM, 'PAGESUM([V])');
  Text(B, COL_COUNT, 'PAGECOUNT([V])');
  Text(B, COL_CARRY, 'REPORTRUNNINGSUM([V])');
end;

function TPageTotalTests.MasterOf(AModel: TReportModel): TReportBand;
var
  Obj: TReportObject;
begin
  Result := nil;
  for Obj in AModel.Objects do
    if (Obj is TReportBand) and (TReportBand(Obj).BandType = btMasterData) then
      Exit(TReportBand(Obj));
end;

function TPageTotalTests.Run(AModel: TReportModel; ADataSet: TDataSet;
  ATwoPass: Boolean): TArray<TPagePrint>;
var
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  Txt: TReportExportTextCommand;
  P, Col: Integer;
begin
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
    SetLength(Result, Doc.Pages.Count);
    for P := 0 to Doc.Pages.Count - 1 do
    begin
      Result[P] := Default(TPagePrint);
      for Cmd in Doc.Pages[P].Commands do
        if Cmd is TReportExportTextCommand then
        begin
          Txt := TReportExportTextCommand(Cmd);
          // Columns are 10 px apart; the command may be inset by a few pixels.
          Col := ((Txt.Bounds.Left - AModel.PageSettings.Margins.Left) div 10) * 10;
          case Col of
            COL_HEADER: Result[P].Header := Txt.Text;
            COL_ROW: Result[P].Rows := Result[P].Rows + [StrToInt(Txt.Text)];
            COL_SUM: Result[P].Sum := Txt.Text;
            COL_COUNT: Result[P].Count := Txt.Text;
            COL_CARRY: Result[P].Carry := Txt.Text;
            COL_EXTRA: Result[P].Extra := Result[P].Extra + '<' + Txt.Text + '>';
          end;
        end;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TPageTotalTests.CheckPages(const APages: TArray<TPagePrint>;
  ARowCount: Integer);
var
  P, V, PageSum, Carried, Seen: Integer;
  Where: string;
begin
  Carried := 0;
  Seen := 0;
  for P := 0 to High(APages) do
  begin
    Where := 'page ' + IntToStr(P + 1);
    PageSum := 0;
    for V in APages[P].Rows do
      Inc(PageSum, V);
    Inc(Seen, Length(APages[P].Rows));
    if Carried = 0 then
      Assert.AreEqual('', APages[P].Header, Where + ' brought forward')
    else
      Assert.AreEqual(IntToStr(Carried), APages[P].Header, Where + ' brought forward');
    Inc(Carried, PageSum);
    if Length(APages[P].Rows) = 0 then
      Assert.AreEqual('', APages[P].Sum, Where + ' page sum without rows')
    else
      Assert.AreEqual(IntToStr(PageSum), APages[P].Sum, Where + ' page sum');
    Assert.AreEqual(IntToStr(Length(APages[P].Rows)), APages[P].Count, Where + ' count');
    if Carried = 0 then
      Assert.AreEqual('', APages[P].Carry, Where + ' nothing to carry yet')
    else
      Assert.AreEqual(IntToStr(Carried), APages[P].Carry, Where + ' carried forward');
  end;
  Assert.AreEqual(ARowCount, Seen, 'every row printed once');
end;

procedure TPageTotalTests.Test_PageTotals_MatchTheRowsOnEachPage;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Pages: TArray<TPagePrint>;
  TwoPass: Boolean;
begin
  DS := Data(40);
  Model := StandardModel;
  try
    for TwoPass in [False, True] do
    begin
      DS.First;
      Pages := Run(Model, DS, TwoPass);
      Assert.IsTrue(Length(Pages) >= 3, 'needs several pages');
      CheckPages(Pages, 40);
    end;
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_GroupForcedBreaks;
var
  DS: TClientDataSet;
  Model: TReportModel;
  B: TReportBand;
  Pages: TArray<TPagePrint>;
begin
  DS := Data(21);
  Model := StandardModel(40);
  try
    B := Band(Model, btGroupHeader);
    B.GroupField := 'G';
    B.StartNewPage := True;
    Pages := Run(Model, DS);
    // The page count is left open: a new-page group header under a page header
    // currently also leaves row-less pages. Totals must be right on all of them.
    Assert.IsTrue(Length(Pages) >= 3);
    CheckPages(Pages, 21);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_MasterBandStartsNewPage;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Pages: TArray<TPagePrint>;
begin
  DS := Data(4);
  Model := StandardModel(40);
  try
    MasterOf(Model).StartNewPage := True;
    Pages := Run(Model, DS);
    Assert.IsTrue(Length(Pages) >= 4);
    CheckPages(Pages, 4);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_HiddenRows_StillCount;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Pages: TArray<TPagePrint>;
  Page: TPagePrint;
  Total, Count: Integer;
begin
  DS := Data(30);
  Model := StandardModel;
  try
    MasterOf(Model).PrintWhen := '[V] > 3';
    Pages := Run(Model, DS);
    Total := 0;
    Count := 0;
    for Page in Pages do
    begin
      Inc(Total, StrToInt(Page.Sum));
      Inc(Count, StrToInt(Page.Count));
    end;
    Assert.AreEqual(465, Total, 'page sums add up to the report total');
    Assert.AreEqual(30, Count);
    Assert.AreEqual('465', Pages[High(Pages)].Carry);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_LastPageWithoutRows;
var
  DS: TClientDataSet;
  Model: TReportModel;
  B: TReportBand;
  Pages: TArray<TPagePrint>;
  Last: TPagePrint;
begin
  DS := Data(5);
  Model := StandardModel(40);
  try
    B := Band(Model, btReportSummary);
    B.StartNewPage := True;
    Text(B, COL_EXTRA, '''end''');
    Pages := Run(Model, DS);
    Assert.AreEqual(2, Integer(Length(Pages)));
    Last := Pages[1];
    Assert.AreEqual('15', Last.Header);
    Assert.AreEqual('', Last.Sum);
    Assert.AreEqual('0', Last.Count);
    Assert.AreEqual('15', Last.Carry);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_FirstPageFooterVariant;
var
  DS: TClientDataSet;
  Model: TReportModel;
  B: TReportBand;
  Pages: TArray<TPagePrint>;
begin
  DS := Data(20);
  Model := StandardModel;
  try
    B := Band(Model, btFirstPageFooter);
    Text(B, COL_SUM, 'PAGESUM([V])');
    Text(B, COL_COUNT, 'PAGECOUNT([V])');
    Text(B, COL_CARRY, 'REPORTRUNNINGSUM([V])');
    Pages := Run(Model, DS);
    Assert.IsTrue(Length(Pages) >= 2);
    CheckPages(Pages, 20);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_OutsidePageFooters_PageTotalsAreEmpty;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Pages: TArray<TPagePrint>;
begin
  DS := Data(2);
  Model := TReportModel.Create;
  try
    Model.ExpressionLanguageVersion := 1;
    Text(Band(Model, btPageHeader), COL_EXTRA, 'PAGESUM([V])');
    Text(Band(Model, btMasterData), COL_EXTRA, 'PAGESUM([V])');
    Text(Band(Model, btReportSummary), COL_EXTRA, 'PAGECOUNT([V])');
    Pages := Run(Model, DS);
    Assert.AreEqual('<><><><>', Pages[0].Extra);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_GroupRunningSum_StaysEmptyInPageBands;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Pages: TArray<TPagePrint>;
begin
  DS := Data(2);
  Model := TReportModel.Create;
  try
    Model.ExpressionLanguageVersion := 1;
    Text(Band(Model, btPageHeader), COL_EXTRA, 'RUNNINGSUM([V])');
    Band(Model, btMasterData);
    Text(Band(Model, btPageFooter), COL_EXTRA, 'RUNNINGCOUNT([V])');
    Pages := Run(Model, DS);
    Assert.AreEqual('<><>', Pages[0].Extra);
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_DirectEvaluation_IsNull;
var
  DS: TClientDataSet;
  Ctx: TExpressionContext;
begin
  DS := Data(3);
  try
    Ctx := Default(TExpressionContext);
    Ctx.DataSet := DS;
    Ctx.RowNumber := 2;
    Assert.IsTrue(VarIsNull(TReportExpression.Evaluate('PAGESUM([V])', Ctx, emModern)));
    Assert.IsTrue(VarIsNull(TReportExpression.Evaluate('PAGECOUNT([V])', Ctx, emModern)));
    Ctx.PageFirstRow := 2;
    Ctx.PageLastRow := 3;
    Assert.AreEqual(5.0, Double(TReportExpression.Evaluate('PAGESUM([V])', Ctx, emModern)), 1E-9);
    Assert.AreEqual(6.0, Double(TReportExpression.Evaluate('REPORTRUNNINGSUM([V])', Ctx, emModern)), 1E-9);
  finally
    DS.Free;
  end;
end;

procedure TPageTotalTests.Test_BookmarklessDataSet_IsRejectedUpFront;
var
  DS: TNoBookmarkPageDataSet;
  Model: TReportModel;
  F, Msg: string;
begin
  for F in TArray<string>.Create('PAGESUM([V])', 'PAGECOUNT([V])') do
  begin
    DS := TNoBookmarkPageDataSet.Create(nil);
    Model := TReportModel.Create;
    try
      DS.FieldDefs.Add('V', ftInteger);
      DS.CreateDataSet;
      DS.AppendRecord([1]);
      DS.First;
      Model.ExpressionLanguageVersion := 1;
      Band(Model, btMasterData);
      Text(Band(Model, btPageFooter), COL_SUM, F);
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

procedure TPageTotalTests.Test_DesignerEditor_ListsThem;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) +
      'vittixdesigner' + PathDelim + 'Frm.TextExpressionEditor.pas', TEncoding.UTF8);
    Assert.IsTrue(Pos('''PAGESUM(', SL.Text) > 0, 'PAGESUM');
    Assert.IsTrue(Pos('''PAGECOUNT(', SL.Text) > 0, 'PAGECOUNT');
  finally
    SL.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TPageTotalTests);

end.
