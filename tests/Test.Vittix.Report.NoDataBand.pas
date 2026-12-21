unit Test.Vittix.Report.NoDataBand;

{
  No-data band (section 12 item 6, slice 1): a band type that prints once, only
  when the primary data source produced no rows, after the page header and
  before the summary.

  The safety property is that nothing changes for reports without the band and
  for reports with data: those must render exactly as before.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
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
  TNoDataBandTests = class
  private
    function AddBand(AModel: TReportModel; AType: TReportBandType;
      const AName, AText: string; AVisible: Boolean = True): TReportBand;
    function BuildModel(AWithNoData, AWithSummary, AWithMaster: Boolean;
      ANoDataVisible: Boolean = True): TReportModel;
    function RunTexts(AModel: TReportModel; ARows: Integer;
      out APages: Integer): string;
    function ReadSource(const ARelPath: string): string;
  public
    [Test] procedure Test_BandType_IsAppendedAtOrdinalTen;
    [Test] procedure Test_Empty_PrintsNoDataBand;
    [Test] procedure Test_WithRows_NeverPrintsIt;
    [Test] procedure Test_Order_HeaderThenNoDataThenSummary;
    [Test] procedure Test_Empty_SummaryStillPrints;
    [Test] procedure Test_Empty_WithoutTheBand_IsUnchanged;
    [Test] procedure Test_WithRows_SameOutputWithOrWithoutTheBand;
    [Test] procedure Test_InvisibleNoDataBand_DoesNotPrint;
    [Test] procedure Test_NoMasterBand_DoesNotPrintIt;
    [Test] procedure Test_Empty_ProducesOnePage;
    [Test] procedure Test_Json_RoundTripKeepsTheBandType;
    [Test] procedure Test_Designer_KnowsTheBandType;
    [Test] procedure Test_Regression_ReportAndBaselineExist;
  end;

implementation

function TNoDataBandTests.ReadSource(const ARelPath: string): string;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) + ARelPath,
      TEncoding.UTF8);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

function TNoDataBandTests.AddBand(AModel: TReportModel; AType: TReportBandType;
  const AName, AText: string; AVisible: Boolean): TReportBand;
var
  L: TReportLabelObject;
begin
  Result := TReportBand.Create;
  Result.BandType := AType;
  Result.Name := AName + 'Band';
  Result.Height := 30;
  Result.Visible := AVisible;
  L := TReportLabelObject.Create;
  L.Name := AName;
  L.Bounds := Rect(0, 0, 200, 20);
  L.Text := AText;
  Result.Children.Add(L);
  AModel.Objects.Add(Result);
end;

function TNoDataBandTests.BuildModel(AWithNoData, AWithSummary,
  AWithMaster: Boolean; ANoDataVisible: Boolean): TReportModel;
begin
  Result := TReportModel.Create;
  AddBand(Result, btPageHeader, 'hdr', 'HDR');
  if AWithMaster then
    AddBand(Result, btMasterData, 'row', 'ROW');
  if AWithNoData then
    AddBand(Result, btNoData, 'nod', 'NODATA', ANoDataVisible);
  if AWithSummary then
    AddBand(Result, btReportSummary, 'sum', 'SUM');
end;

{ Runs the model over ARows records; returns the text of every text command in
  print order, '|'-joined. The model is NOT freed. }
function TNoDataBandTests.RunTexts(AModel: TReportModel; ARows: Integer;
  out APages: Integer): string;
var
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  Pg: TReportExportPage;
  Cmd: TReportExportCommand;
  I: Integer;
begin
  Result := '';
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Id', ftInteger);
  DS.CreateDataSet;
  for I := 1 to ARows do
    DS.AppendRecord([I]);
  DS.First;
  Doc := TReportExportDocument.Create;
  E := TReportEngine.Create(AModel, DS, nil, nil);
  try
    E.ExportDocument := Doc;
    E.Prepare;
    APages := Doc.Pages.Count;
    for Pg in Doc.Pages do
      for Cmd in Pg.Commands do
        if Cmd is TReportExportTextCommand then
        begin
          if Result <> '' then Result := Result + '|';
          Result := Result + TReportExportTextCommand(Cmd).Text;
        end;
  finally
    E.DetachDataSet;
    E.Free;
    Doc.Free;
    DS.Free;
  end;
end;

procedure TNoDataBandTests.Test_BandType_IsAppendedAtOrdinalTen;
begin
  Assert.AreEqual(10, Ord(btNoData),
    'appended after btOverlay (9) so existing files keep their meaning');
end;

procedure TNoDataBandTests.Test_Empty_PrintsNoDataBand;
var
  M: TReportModel;
  Pages: Integer;
begin
  M := BuildModel(True, True, True);
  try
    Assert.IsTrue(Pos('NODATA', RunTexts(M, 0, Pages)) > 0);
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_WithRows_NeverPrintsIt;
var
  M: TReportModel;
  Pages: Integer;
  T: string;
begin
  M := BuildModel(True, True, True);
  try
    T := RunTexts(M, 2, Pages);
    Assert.IsTrue(Pos('ROW', T) > 0, 'precondition: master rows print: ' + T);
    Assert.AreEqual(0, Pos('NODATA', T), T);
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_Order_HeaderThenNoDataThenSummary;
var
  M: TReportModel;
  Pages: Integer;
begin
  M := BuildModel(True, True, True);
  try
    Assert.AreEqual('HDR|NODATA|SUM', RunTexts(M, 0, Pages));
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_Empty_SummaryStillPrints;
var
  M: TReportModel;
  Pages: Integer;
begin
  M := BuildModel(True, True, True);
  try
    Assert.IsTrue(Pos('SUM', RunTexts(M, 0, Pages)) > 0,
      'an empty report keeps printing its summary, as before');
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_Empty_WithoutTheBand_IsUnchanged;
var
  M: TReportModel;
  Pages: Integer;
begin
  M := BuildModel(False, True, True);
  try
    Assert.AreEqual('HDR|SUM', RunTexts(M, 0, Pages));
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_WithRows_SameOutputWithOrWithoutTheBand;
var
  With_, Without: TReportModel;
  P1, P2: Integer;
begin
  With_ := BuildModel(True, True, True);
  Without := BuildModel(False, True, True);
  try
    Assert.AreEqual(RunTexts(Without, 3, P1), RunTexts(With_, 3, P2));
    Assert.AreEqual(P1, P2);
  finally
    With_.Free;
    Without.Free;
  end;
end;

procedure TNoDataBandTests.Test_InvisibleNoDataBand_DoesNotPrint;
var
  M: TReportModel;
  Pages: Integer;
begin
  M := BuildModel(True, True, True, False);
  try
    Assert.AreEqual(0, Pos('NODATA', RunTexts(M, 0, Pages)));
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_NoMasterBand_DoesNotPrintIt;
var
  M: TReportModel;
  Pages: Integer;
begin
  // The band is about "the data source has no rows"; without a master band
  // the report has no data source role, so it stays out of the way.
  M := BuildModel(True, True, False);
  try
    Assert.AreEqual(0, Pos('NODATA', RunTexts(M, 0, Pages)));
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_Empty_ProducesOnePage;
var
  M: TReportModel;
  Pages: Integer;
begin
  M := BuildModel(True, True, True);
  try
    RunTexts(M, 0, Pages);
    Assert.AreEqual(1, Pages);
  finally
    M.Free;
  end;
end;

procedure TNoDataBandTests.Test_Json_RoundTripKeepsTheBandType;
var
  M: TReportModel;
  R: TReportLoadResult;
  B: TReportObject;
  Found: Boolean;
begin
  M := BuildModel(True, False, True);
  try
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(R.Success);
    Found := False;
    for B in R.Model.Objects do
      if (B is TReportBand) and (TReportBand(B).BandType = btNoData) then
        Found := True;
    Assert.IsTrue(Found, 'the no-data band must survive save and load');
  finally
    R.Free;
  end;
end;

procedure TNoDataBandTests.Test_Designer_KnowsTheBandType;
var
  F: string;
begin
  for F in TArray<string>.Create('Frm.BandManager.pas', 'Frm.Main.Helpers.pas',
    'Frm.Main.PropertyPanelHelpers.pas', 'Frm.Main.Structure.pas') do
    Assert.IsTrue(Pos('btNoData',
      ReadSource('vittixdesigner' + PathDelim + F)) > 0,
      F + ' must name the no-data band');
end;

procedure TNoDataBandTests.Test_Regression_ReportAndBaselineExist;
begin
  Assert.IsTrue(FileExists(IncludeTrailingPathDelimiter(GetCurrentDir) +
    'reports' + PathDelim + '46_no_data_band.vrt'));
  Assert.IsTrue(Pos('46_no_data_band.vrt',
    ReadSource('reports' + PathDelim + 'regression_baselines.json')) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TNoDataBandTests);

end.
