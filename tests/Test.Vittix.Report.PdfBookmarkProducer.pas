unit Test.Vittix.Report.PdfBookmarkProducer;

{
  PDF bookmarks, slice B (section 12 P1 item 3): group header bands can carry a
  BookmarkExpression; the engine adds one export-document bookmark per printed
  group header (nested by GroupLevel) on the final render pass; the vector PDF
  writer turns them into the outline.

  Covered: the optional .vrt property (round trip, omitted when empty, old
  files unchanged), the engine producer (titles, levels, page positions, no
  duplicates across two-pass rendering, only group headers), an end-to-end PDF
  outline, and the designer's property hint.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Engine,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.VectorPDF,
  Test.Vittix.Report.PdfHelpers;

type
  [TestFixture]
  TPdfBookmarkProducerTests = class
  private
    function Titles(ADoc: TReportExportDocument): string;
    function Levels(ADoc: TReportExportDocument): string;
    function MakeModel(ABookmark1, ABookmark2: string;
      ASecondLevel: Boolean): TReportModel;
    function MakeData(ASecondField: Boolean): TClientDataSet;
    procedure RunEngine(AModel: TReportModel; ADataSet: TDataSet;
      ADoc: TReportExportDocument; ATwoPass: Boolean);
    function ReadSource(const ARelPath: string): string;
  public
    [Test] procedure Test_Band_DefaultHasNoBookmarkExpression;
    [Test] procedure Test_Json_RoundTripKeepsBookmarkExpression;
    [Test] procedure Test_Json_EmptyExpressionWritesNoKey;
    [Test] procedure Test_Json_ExistingGroupedReportLoadsUnchanged;
    [Test] procedure Test_Engine_OneBookmarkPerGroupInOrder;
    [Test] procedure Test_Engine_PagesAndPositionsAreValid;
    [Test] procedure Test_Engine_TwoPassDoesNotDuplicate;
    [Test] procedure Test_Engine_NestedGroupsGetLevels;
    [Test] procedure Test_Engine_NoExpressionNoBookmarks;
    [Test] procedure Test_Engine_OnlyGroupHeadersProduceBookmarks;
    [Test] procedure Test_Engine_UnusableExpressionDoesNotBreakRendering;
    [Test] procedure Test_Pdf_EndToEndOutlineContainsGroupTitles;
    [Test] procedure Test_Designer_PanelKnowsBookmarkExpression;
  end;

implementation

function TPdfBookmarkProducerTests.ReadSource(const ARelPath: string): string;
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

function TPdfBookmarkProducerTests.Titles(ADoc: TReportExportDocument): string;
var
  B: TReportExportBookmark;
begin
  Result := '';
  for B in ADoc.Bookmarks do
  begin
    if Result <> '' then Result := Result + '|';
    Result := Result + B.Title;
  end;
end;

function TPdfBookmarkProducerTests.Levels(ADoc: TReportExportDocument): string;
var
  B: TReportExportBookmark;
begin
  Result := '';
  for B in ADoc.Bookmarks do
    Result := Result + IntToStr(B.Level);
end;

{ Group header(s) + a tall master band, so 15 rows span several pages. }
function TPdfBookmarkProducerTests.MakeModel(ABookmark1, ABookmark2: string;
  ASecondLevel: Boolean): TReportModel;
var
  G, G2, M: TReportBand;
begin
  Result := TReportModel.Create;
  G := TReportBand.Create;
  G.BandType := btGroupHeader;
  G.GroupField := 'Grp';
  G.GroupLevel := 0;
  G.Height := 20;
  G.BookmarkExpression := ABookmark1;
  Result.Objects.Add(G);
  if ASecondLevel then
  begin
    G2 := TReportBand.Create;
    G2.BandType := btGroupHeader;
    G2.GroupField := 'Sub';
    G2.GroupLevel := 1;
    G2.Height := 20;
    G2.BookmarkExpression := ABookmark2;
    Result.Objects.Add(G2);
  end;
  M := TReportBand.Create;
  M.BandType := btMasterData;
  M.Height := 200;
  Result.Objects.Add(M);
end;

function TPdfBookmarkProducerTests.MakeData(ASecondField: Boolean): TClientDataSet;
var
  I: Integer;
const
  Groups: array[0..2] of string = ('A', 'B', 'C');
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('Grp', ftString, 10);
  Result.FieldDefs.Add('Sub', ftString, 10);
  Result.CreateDataSet;
  for I := 0 to 14 do
    if ASecondField then
      Result.AppendRecord([Groups[I div 5], string(Chr(Ord('x') + (I mod 5) div 3))])
    else
      Result.AppendRecord([Groups[I div 5], 'x']);
  Result.First;
end;

procedure TPdfBookmarkProducerTests.RunEngine(AModel: TReportModel;
  ADataSet: TDataSet; ADoc: TReportExportDocument; ATwoPass: Boolean);
var
  E: TReportEngine;
begin
  E := TReportEngine.Create(AModel, ADataSet, nil);
  try
    E.TwoPassRendering := ATwoPass;
    E.ExportDocument := ADoc;
    E.Prepare;
  finally
    E.DetachDataSet;
    E.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Band_DefaultHasNoBookmarkExpression;
var
  B: TReportBand;
begin
  B := TReportBand.Create;
  try
    Assert.AreEqual('', B.BookmarkExpression);
  finally
    B.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Json_RoundTripKeepsBookmarkExpression;
var
  M: TReportModel;
  R: TReportLoadResult;
begin
  M := MakeModel('[Grp]', '', False);
  try
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(R.Success);
    Assert.AreEqual('[Grp]',
      TReportBand(R.Model.Objects[0]).BookmarkExpression);
  finally
    R.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Json_EmptyExpressionWritesNoKey;
var
  M: TReportModel;
begin
  M := MakeModel('', '', False);
  try
    Assert.AreEqual(0, Pos('BookmarkExpression', TReportSerializer.SaveToJSON(M)),
      'bands without a bookmark expression must serialise exactly as before');
  finally
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Json_ExistingGroupedReportLoadsUnchanged;
var
  R: TReportLoadResult;
  O: TObject;
begin
  R := TReportSerializer.LoadFromFileEx(
    IncludeTrailingPathDelimiter(GetCurrentDir) + 'reports' + PathDelim +
    '03_grouped_report.vrt');
  try
    Assert.IsTrue(R.Success);
    for O in R.Model.Objects do
      if O is TReportBand then
        Assert.AreEqual('', TReportBand(O).BookmarkExpression);
  finally
    R.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_OneBookmarkPerGroupInOrder;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
begin
  M := MakeModel('[Grp]', '', False);
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, False);
    Assert.AreEqual('A|B|C', Titles(D));
    Assert.AreEqual('111', Levels(D));
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_PagesAndPositionsAreValid;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
  B: TReportExportBookmark;
  Prev: Integer;
begin
  M := MakeModel('[Grp]', '', False);
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, False);
    Assert.IsTrue(D.Pages.Count > 1, 'test setup: report spans several pages');
    Prev := 0;
    for B in D.Bookmarks do
    begin
      Assert.IsTrue((B.PageIndex >= 0) and (B.PageIndex < D.Pages.Count),
        'page index in range for ' + B.Title);
      Assert.IsTrue(B.PageIndex >= Prev, 'bookmarks follow page order');
      Assert.IsTrue((B.Y >= 0) and (B.Y < D.Pages[B.PageIndex].Height),
        'Y inside the page for ' + B.Title);
      Prev := B.PageIndex;
    end;
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_TwoPassDoesNotDuplicate;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
begin
  M := MakeModel('[Grp]', '', False);
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, True);
    Assert.AreEqual('A|B|C', Titles(D),
      'the page-counting pass must not add bookmarks');
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_NestedGroupsGetLevels;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
begin
  M := MakeModel('[Grp]', '[Sub]', True);
  DS := MakeData(True);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, False);
    Assert.IsTrue(Pos('1', Levels(D)) > 0);
    Assert.IsTrue(Pos('2', Levels(D)) > 0, 'second group level nests under the first');
    Assert.AreEqual('A', Copy(Titles(D), 1, 1));
    Assert.AreEqual('1', Copy(Levels(D), 1, 1));
    Assert.AreEqual('2', Copy(Levels(D), 2, 1));
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_NoExpressionNoBookmarks;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
begin
  M := MakeModel('', '', False);
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, False);
    Assert.AreEqual(0, D.Bookmarks.Count);
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_OnlyGroupHeadersProduceBookmarks;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
begin
  M := MakeModel('', '', False);
  TReportBand(M.Objects[1]).BookmarkExpression := '[Grp]'; // master data band
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, False);
    Assert.AreEqual(0, D.Bookmarks.Count,
      'only group header bands honour BookmarkExpression');
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Engine_UnusableExpressionDoesNotBreakRendering;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
begin
  M := MakeModel('[NoSuchField] + (', '', False);
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  try
    RunEngine(M, DS, D, False);
    Assert.IsTrue(D.Pages.Count > 0, 'the report still renders');
    // The title is whatever the expression evaluator yields (the legacy
    // evaluator gives 0 for garbage, exactly as a text object would show);
    // only "no crash, report intact" is guaranteed here.
  finally
    D.Free;
    DS.Free;
    M.Free;
  end;
end;

procedure TPdfBookmarkProducerTests.Test_Pdf_EndToEndOutlineContainsGroupTitles;
var
  M: TReportModel;
  DS: TClientDataSet;
  D: TReportExportDocument;
  Ms: TMemoryStream;
  B: TBytes;
  Pdf: string;
begin
  M := MakeModel('[Grp]', '', False);
  DS := MakeData(False);
  D := TReportExportDocument.Create;
  Ms := TMemoryStream.Create;
  try
    RunEngine(M, DS, D, True);
    TReportVectorPDFExporter.ExportDocument(D, Ms);
    SetLength(B, Ms.Size);
    Ms.Position := 0;
    Ms.ReadBuffer(B[0], Ms.Size);
    Pdf := PdfBytesToLatin1(B);
  finally
    Ms.Free;
    D.Free;
    DS.Free;
    M.Free;
  end;
  Assert.IsTrue(Pos('/Outlines', Pdf) > 0);
  Assert.IsTrue(Pos('/Title <FEFF0041>', Pdf) > 0, 'group A in the outline');
  Assert.IsTrue(Pos('/Title <FEFF0043>', Pdf) > 0, 'group C in the outline');
end;

procedure TPdfBookmarkProducerTests.Test_Designer_PanelKnowsBookmarkExpression;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim +
    'Frm.Main.PropertyPanelHelpers.pas');
  Assert.IsTrue(Pos('BookmarkExpression', Src) > 0,
    'the property panel needs a hint and a place for BookmarkExpression');
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfBookmarkProducerTests);

end.
