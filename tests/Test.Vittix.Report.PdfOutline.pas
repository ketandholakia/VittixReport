unit Test.Vittix.Report.PdfOutline;

{
  PDF bookmarks, slice A (section 12 P1 item 3): the vector PDF writer emits a
  document outline (/Outlines tree) from TReportExportDocument.Bookmarks.

  Slice A has no engine producer yet, so the tests build export documents by
  hand. What is checked: the catalog and outline objects, nesting, page
  destinations, UTF-16 titles, a valid cross-reference table, tolerance of bad
  input, that no bookmarks means no outline objects at all, and that the HTML
  exporter ignores bookmarks.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  DUnitX.TestFramework,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.Export.HTML,
  Test.Vittix.Report.PdfHelpers;

type
  [TestFixture]
  TPdfOutlineTests = class
  private
    function NewDoc(APages: Integer): TReportExportDocument;
    function ExportPdf(ADoc: TReportExportDocument): string;
    function CountOf(const ASub, AText: string): Integer;
    function ObjectBody(const APdf: string; AObjNo: Integer): string;
    function IntAfter(const AText, AKey: string): Integer;
    procedure AssertXrefValid(const APdf: string);
  public
    [Test] procedure Test_NoBookmarks_WritesNoOutlineObjects;
    [Test] procedure Test_Bookmarks_CatalogReferencesOutlinesAndOpensPanel;
    [Test] procedure Test_Bookmarks_OneTitleObjectPerBookmark;
    [Test] procedure Test_Title_IsUtf16BigEndianWithBom;
    [Test] procedure Test_Nesting_CountsAndFirstLast;
    [Test] procedure Test_Destination_PointsAtPageObjectWithFlippedY;
    [Test] procedure Test_Xref_StaysValidWithOutline;
    [Test] procedure Test_BadInput_PageOutOfRangeIsSkipped;
    [Test] procedure Test_BadInput_LevelJumpIsClampedToValidTree;
    [Test] procedure Test_Html_IgnoresBookmarks;
  end;

implementation

function TPdfOutlineTests.NewDoc(APages: Integer): TReportExportDocument;
var
  I: Integer;
begin
  Result := TReportExportDocument.Create;
  for I := 1 to APages do
    Result.AddPage(612, 792);
end;

function TPdfOutlineTests.ExportPdf(ADoc: TReportExportDocument): string;
var
  Ms: TMemoryStream;
  B: TBytes;
begin
  Ms := TMemoryStream.Create;
  try
    TReportVectorPDFExporter.ExportDocument(ADoc, Ms);
    SetLength(B, Ms.Size);
    Ms.Position := 0;
    if Ms.Size > 0 then
      Ms.ReadBuffer(B[0], Ms.Size);
  finally
    Ms.Free;
  end;
  Result := PdfBytesToLatin1(B);
end;

function TPdfOutlineTests.CountOf(const ASub, AText: string): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := Pos(ASub, AText);
  while P > 0 do
  begin
    Inc(Result);
    P := PosEx(ASub, AText, P + Length(ASub));
  end;
end;

function TPdfOutlineTests.ObjectBody(const APdf: string; AObjNo: Integer): string;
var
  P, E: Integer;
begin
  P := Pos(#10 + IntToStr(AObjNo) + ' 0 obj', APdf);
  if P = 0 then Exit('');
  E := PosEx('endobj', APdf, P);
  Result := Copy(APdf, P, E - P);
end;

function TPdfOutlineTests.IntAfter(const AText, AKey: string): Integer;
var
  P, Q: Integer;
begin
  P := Pos(AKey, AText);
  if P = 0 then Exit(-1);
  Inc(P, Length(AKey));
  while (P <= Length(AText)) and CharInSet(AText[P], [' ', #10, #13]) do Inc(P);
  Q := P;
  while (Q <= Length(AText)) and CharInSet(AText[Q], ['0'..'9']) do Inc(Q);
  Result := StrToIntDef(Copy(AText, P, Q - P), -1);
end;

procedure TPdfOutlineTests.AssertXrefValid(const APdf: string);
var
  SX, XPos, CountLinePos, E0, EntryPos, Count, I, Off: Integer;
  Tag: string;
begin
  SX := PosEx('startxref', APdf, Length(APdf) - 80);
  Assert.IsTrue(SX > 0, 'startxref present');
  XPos := IntAfter(Copy(APdf, SX, 40), 'startxref');
  Assert.AreEqual('xref', Copy(APdf, XPos + 1, 4), 'xref table at startxref');
  CountLinePos := XPos + 1 + 5;                    // first char of "0 N"
  E0 := PosEx(#10, APdf, CountLinePos) + 1;         // first entry (the free one)
  Count := StrToInt(Copy(APdf, CountLinePos + 2, E0 - CountLinePos - 3));
  Assert.IsTrue(Count > 1, 'xref lists objects');
  // Every in-use offset must land on "<n> 0 obj". Entries are read line by line:
  // the existing writer pads each entry to 21 bytes (spec says 20), which strict
  // readers repair; that is a separate, pre-existing matter.
  EntryPos := PosEx(#10, APdf, E0) + 1;          // skip the free entry
  for I := 1 to Count - 1 do
  begin
    Off := StrToInt(Copy(APdf, EntryPos, 10));
    EntryPos := PosEx(#10, APdf, EntryPos) + 1;
    Tag := IntToStr(I) + ' 0 obj';
    Assert.AreEqual(Tag, Copy(APdf, Off + 1, Length(Tag)),
      'offset of object ' + IntToStr(I));
  end;
end;

procedure TPdfOutlineTests.Test_NoBookmarks_WritesNoOutlineObjects;
var
  D: TReportExportDocument;
  Pdf: string;
begin
  D := NewDoc(2);
  try
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  Assert.AreEqual(0, CountOf('/Outlines', Pdf));
  Assert.AreEqual(0, CountOf('/PageMode', Pdf));
  Assert.AreEqual(0, CountOf('/Title', Pdf));
end;

procedure TPdfOutlineTests.Test_Bookmarks_CatalogReferencesOutlinesAndOpensPanel;
var
  D: TReportExportDocument;
  Pdf, Cat: string;
begin
  D := NewDoc(2);
  try
    D.AddBookmark('Intro', 1, 0, 100);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  Cat := ObjectBody(Pdf, 1);
  Assert.IsTrue(Pos('/Type /Catalog', Cat) > 0);
  Assert.IsTrue(Pos('/Outlines ', Cat) > 0, 'catalog must reference /Outlines');
  Assert.IsTrue(Pos('/PageMode /UseOutlines', Cat) > 0,
    'viewers should open the bookmarks panel');
end;

procedure TPdfOutlineTests.Test_Bookmarks_OneTitleObjectPerBookmark;
var
  D: TReportExportDocument;
  Pdf: string;
begin
  D := NewDoc(3);
  try
    D.AddBookmark('A', 1, 0, 10);
    D.AddBookmark('B', 1, 1, 10);
    D.AddBookmark('C', 1, 2, 10);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  Assert.AreEqual(3, CountOf('/Title', Pdf));
  Assert.AreEqual(1, CountOf('/Type /Outlines', Pdf));
end;

procedure TPdfOutlineTests.Test_Title_IsUtf16BigEndianWithBom;
var
  D: TReportExportDocument;
  Pdf: string;
begin
  D := NewDoc(1);
  try
    D.AddBookmark('R' + Char($E9) + 'sum' + Char($E9) + ' ' + Char($0A97), 1, 0, 0);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  // R, e-acute, s, u, m, e-acute, space, GUJARATI LETTER GA
  Assert.IsTrue(Pos('/Title <FEFF005200E90073007500', Pdf) > 0, 'UTF-16BE hex title');
  Assert.IsTrue(Pos('00E900200A97>', Pdf) > 0, 'non-Latin character preserved');
end;

procedure TPdfOutlineTests.Test_Nesting_CountsAndFirstLast;
var
  D: TReportExportDocument;
  Pdf, Root: string;
begin
  D := NewDoc(3);
  try
    D.AddBookmark('Ch1', 1, 0, 10);
    D.AddBookmark('Ch1.1', 2, 0, 50);
    D.AddBookmark('Ch1.2', 2, 1, 10);
    D.AddBookmark('Ch2', 1, 1, 90);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  Assert.AreEqual(4, CountOf('/Title', Pdf));
  Root := Copy(Pdf, Pos('/Type /Outlines', Pdf) - 4, 200);
  Assert.AreEqual(4, IntAfter(Root, '/Count'), 'root counts every descendant');
  Assert.AreEqual(1, CountOf('/Count 2', Pdf), 'Ch1 has two children');
  Assert.AreEqual(2, CountOf('/First ', Pdf),
    'only the root and Ch1 have children');
end;

procedure TPdfOutlineTests.Test_Destination_PointsAtPageObjectWithFlippedY;
var
  D: TReportExportDocument;
  Pdf, Kids: string;
  Parts: TArray<string>;
  P, Q, PageObj: Integer;
begin
  D := NewDoc(3);
  try
    D.AddBookmark('Page 2', 1, 1, 92);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  P := Pos('/Kids [', Pdf);
  Q := PosEx(']', Pdf, P);
  Kids := Trim(Copy(Pdf, P + 7, Q - P - 7));     // "a 0 R b 0 R c 0 R"
  Parts := SplitString(Kids, ' ');
  PageObj := StrToInt(Parts[3]);                   // the second page object
  Assert.IsTrue(Pos(Format('/Dest [%d 0 R /XYZ 0 525 null]', [PageObj]), Pdf) > 0,
    'destination = page 2 object, y = (792 - 92) px * 0.75 pt/px = 525');
end;

procedure TPdfOutlineTests.Test_Xref_StaysValidWithOutline;
var
  D: TReportExportDocument;
  Pdf: string;
begin
  D := NewDoc(2);
  try
    D.AddBookmark('One', 1, 0, 10);
    D.AddBookmark('Two', 2, 1, 20);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  AssertXrefValid(Pdf);
end;

procedure TPdfOutlineTests.Test_BadInput_PageOutOfRangeIsSkipped;
var
  D: TReportExportDocument;
  Pdf: string;
begin
  D := NewDoc(1);
  try
    D.AddBookmark('Good', 1, 0, 10);
    D.AddBookmark('Past the end', 1, 5, 10);
    D.AddBookmark('Negative', 1, -1, 10);
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  Assert.AreEqual(1, CountOf('/Title', Pdf), 'only the valid bookmark is written');
  AssertXrefValid(Pdf);
end;

procedure TPdfOutlineTests.Test_BadInput_LevelJumpIsClampedToValidTree;
var
  D: TReportExportDocument;
  Pdf: string;
begin
  D := NewDoc(2);
  try
    D.AddBookmark('Top', 1, 0, 10);
    D.AddBookmark('Deep', 4, 0, 20);   // jumps 1 -> 4: must nest under Top
    D.AddBookmark('Zero', 0, 0, 30);   // level < 1 is treated as 1
    Pdf := ExportPdf(D);
  finally
    D.Free;
  end;
  Assert.AreEqual(3, CountOf('/Title', Pdf));
  Assert.AreEqual(1, CountOf('/Count 1', Pdf), 'Top has exactly one child');
  AssertXrefValid(Pdf);
end;

procedure TPdfOutlineTests.Test_Html_IgnoresBookmarks;
var
  D1, D2: TReportExportDocument;
  M1, M2: TMemoryStream;
  S1, S2: TBytes;
begin
  D1 := NewDoc(2);
  D2 := NewDoc(2);
  M1 := TMemoryStream.Create;
  M2 := TMemoryStream.Create;
  try
    D2.AddBookmark('Ignored', 1, 0, 10);
    TReportHTMLExporter.ExportDocument(D1, M1);
    TReportHTMLExporter.ExportDocument(D2, M2);
    SetLength(S1, M1.Size);
    SetLength(S2, M2.Size);
    if M1.Size > 0 then begin M1.Position := 0; M1.ReadBuffer(S1[0], M1.Size); end;
    if M2.Size > 0 then begin M2.Position := 0; M2.ReadBuffer(S2[0], M2.Size); end;
    Assert.AreEqual(PdfBytesToLatin1(S1), PdfBytesToLatin1(S2));
  finally
    M2.Free;
    M1.Free;
    D2.Free;
    D1.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfOutlineTests);

end.
