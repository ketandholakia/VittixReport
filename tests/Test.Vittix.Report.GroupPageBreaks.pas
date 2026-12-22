unit Test.Vittix.Report.GroupPageBreaks;

{
  A group header with StartNewPage starts each group on a new page without
  leaving blank pages: a page holding only its page header and column header
  counts as new. A report title still keeps its own page.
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
    function Run(ATitle, APageHeader, AColumnHeader: Boolean): string;
  public
    [Test] procedure Test_PageHeader_NoBlankPages;
    [Test] procedure Test_PageAndColumnHeader_NoBlankPages;
    [Test] procedure Test_NoHeaders_NoBlankFirstPage;
    [Test] procedure Test_Title_KeepsItsOwnPage;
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
  AColumnHeader: Boolean): string;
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
    B := Add(Model, btGroupHeader, '[G]');
    B.GroupField := 'G';
    B.StartNewPage := True;
    Add(Model, btMasterData, '''r''');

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
var
  Pages: string;
begin
  Pages := Run(False, True, True);
  // Three pages, one group each; the column header order is left as it is.
  Assert.AreEqual(3, Integer(Length(Pages.Split([']'], TStringSplitOptions.ExcludeEmpty))), Pages);
  Assert.IsTrue(Pages.Contains('arr') and Pages.Contains('br') and Pages.Contains('cr'), Pages);
end;

procedure TGroupPageBreakTests.Test_NoHeaders_NoBlankFirstPage;
begin
  Assert.AreEqual('[arr][br][cr]', Run(False, False, False));
end;

procedure TGroupPageBreakTests.Test_Title_KeepsItsOwnPage;
begin
  Assert.AreEqual('[TH][Harr][Hbr][Hcr]', Run(True, True, False));
end;

initialization
  TDUnitX.RegisterTestFixture(TGroupPageBreakTests);

end.
