unit Test.Vittix.Report.GroupPageBreaks;

{
  A group header or master data band with StartNewPage starts each group or
  row on a new page without leaving blank pages: a page holding only its page
  header and column header counts as new. A report title keeps its own page.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TGroupPageBreakTests = class
  private
    function Add(AModel: TReportModel; AType: TReportBandType;
      const AExpr: string): TReportBand;
    { One entry per page: the texts printed on it, joined. }
    function Run(ATitle, APageHeader, AColumnHeader: Boolean;
      AMasterBreaks: Boolean = False): string;
  public
    [Test] procedure Test_PageHeader_NoBlankPages;
    [Test] procedure Test_PageAndColumnHeader_NoBlankPages;
    [Test] procedure Test_NoHeaders_NoBlankFirstPage;
    [Test] procedure Test_Title_KeepsItsOwnPage;
    [Test] procedure Test_Master_PageHeader_NoEmptyFirstPage;
    [Test] procedure Test_Master_ColumnHeader_NoEmptyFirstPage;
    [Test] procedure Test_Master_Title_KeepsItsOwnPage;
  end;

implementation

function TGroupPageBreakTests.Add(AModel: TReportModel; AType: TReportBandType;
  const AExpr: string): TReportBand;
var
  Txt: TReportTextObject;
begin
  Result := TReportBand.Create;
  Result.BandType := AType;
  Result.Height := 30;
  Txt := TReportTextObject.Create;
  Txt.Expression := AExpr;
  Txt.Bounds := Rect(10, 2, 200, 18);
  Result.Children.Add(Txt);
  AModel.Objects.Add(Result);
end;

function TGroupPageBreakTests.Run(ATitle, APageHeader,
  AColumnHeader, AMasterBreaks: Boolean): string;
var
  DS: TClientDataSet;
  Model: TReportModel;
  B: TReportBand;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  P: Integer;
  S: string;
begin
  Result := '';
  DS := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  Doc := TReportExportDocument.Create;
  try
    DS.FieldDefs.Add('G', ftString, 5);
    DS.CreateDataSet;
    DS.AppendRecord(['a']);
    DS.AppendRecord(['a']);
    DS.AppendRecord(['b']);
    DS.AppendRecord(['c']);
    DS.First;
    Model.ExpressionLanguageVersion := 1;
    if ATitle then
      Add(Model, btReportTitle, '''T''');
    if APageHeader then
      Add(Model, btPageHeader, '''H''');
    if AColumnHeader then
      Add(Model, btColumnHeader, '''C''');
    if AMasterBreaks then
      Add(Model, btMasterData, '''r''').StartNewPage := True
    else
    begin
      B := Add(Model, btGroupHeader, '[G]');
      B.GroupField := 'G';
      B.StartNewPage := True;
      Add(Model, btMasterData, '''r''');
    end;

    Engine := TReportEngine.Create(Model, DS);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    for P := 0 to Doc.Pages.Count - 1 do
    begin
      S := '';
      for Cmd in Doc.Pages[P].Commands do
        if Cmd is TReportExportTextCommand then
          S := S + TReportExportTextCommand(Cmd).Text;
      Result := Result + '[' + S + ']';
    end;
  finally
    Doc.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TGroupPageBreakTests.Test_PageHeader_NoBlankPages;
begin
  Assert.AreEqual('[Harr][Hbr][Hcr]', Run(False, True, False));
end;

procedure TGroupPageBreakTests.Test_PageAndColumnHeader_NoBlankPages;
begin
  // Page 1 also has the column header above the group, as every grouped
  // report's first page does; that ordering is not changed here.
  Assert.AreEqual('[HCaCrr][HbCr][HcCr]', Run(False, True, True));
end;

procedure TGroupPageBreakTests.Test_NoHeaders_NoBlankFirstPage;
begin
  Assert.AreEqual('[arr][br][cr]', Run(False, False, False));
end;

procedure TGroupPageBreakTests.Test_Title_KeepsItsOwnPage;
begin
  Assert.AreEqual('[TH][Harr][Hbr][Hcr]', Run(True, True, False));
end;

procedure TGroupPageBreakTests.Test_Master_PageHeader_NoEmptyFirstPage;
begin
  Assert.AreEqual('[Hr][Hr][Hr][Hr]', Run(False, True, False, True));
end;

procedure TGroupPageBreakTests.Test_Master_ColumnHeader_NoEmptyFirstPage;
begin
  Assert.AreEqual('[HCr][HCr][HCr][HCr]', Run(False, True, True, True));
end;

procedure TGroupPageBreakTests.Test_Master_Title_KeepsItsOwnPage;
begin
  Assert.AreEqual('[TH][Hr][Hr][Hr][Hr]', Run(True, True, False, True));
end;

initialization
  TDUnitX.RegisterTestFixture(TGroupPageBreakTests);

end.
