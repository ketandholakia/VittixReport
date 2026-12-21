unit Test.Vittix.Report.PdfHyperlinks;

{
  PDF hyperlinks (section 12 P1 item 3, slice C): text/memo objects carry an
  optional Hyperlink; the engine resolves it into the export text command and
  the vector PDF writer emits /Link annotations.

  Covered: the optional .vrt property, engine resolution (literal, [Field]
  template, empty), the PDF /Annots structure and Rect maths, URI escaping and
  percent-encoding, the scheme allowlist (http, https, mailto), that documents
  without links are unchanged, and the designer property hint.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.StrUtils,
  Data.DB,
  Datasnap.DBClient,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.VectorPDF,
  Test.Vittix.Report.PdfHelpers;

type
  [TestFixture]
  TPdfHyperlinkTests = class
  private
    function ExportPdf(ADoc: TReportExportDocument): string;
    function DocWithLink(const AUrl: string): TReportExportDocument;
    function PdfForLink(const AUrl: string): string;
    function CountOf(const ASub, AText: string): Integer;
    function ReadSource(const ARelPath: string): string;
    function EngineLinks(const ALink: string): string;
  public
    [Test] procedure Test_Object_DefaultHasNoHyperlink;
    [Test] procedure Test_Json_RoundTripKeepsHyperlink;
    [Test] procedure Test_Json_EmptyHyperlinkWritesNoKey;
    [Test] procedure Test_Engine_LiteralLinkReachesTextCommand;
    [Test] procedure Test_Engine_FieldTemplateIsResolvedPerRow;
    [Test] procedure Test_Engine_NoHyperlinkLeavesCommandEmpty;
    [Test] procedure Test_Pdf_LinkAnnotationStructure;
    [Test] procedure Test_Pdf_RectUsesPointsAndFlippedY;
    [Test] procedure Test_Pdf_NoLinksWritesNoAnnots;
    [Test] procedure Test_Pdf_MailtoAndHttpAreAccepted;
    [Test] procedure Test_Pdf_UnsafeSchemesAreDropped;
    [Test] procedure Test_Pdf_JunkValueIsDropped;
    [Test] procedure Test_Pdf_ParenthesesAndBackslashAreEscaped;
    [Test] procedure Test_Pdf_NonAsciiIsPercentEncoded;
    [Test] procedure Test_Pdf_XrefStaysValidWithLinks;
    [Test] procedure Test_Designer_PanelKnowsHyperlink;
  end;

implementation

function TPdfHyperlinkTests.ReadSource(const ARelPath: string): string;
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

function TPdfHyperlinkTests.CountOf(const ASub, AText: string): Integer;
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

function TPdfHyperlinkTests.ExportPdf(ADoc: TReportExportDocument): string;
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

{ One 612x792 page with one text command at (100,50)-(300,70). }
function TPdfHyperlinkTests.DocWithLink(const AUrl: string): TReportExportDocument;
var
  Page: TReportExportPage;
  Cmd: TReportExportTextCommand;
begin
  Result := TReportExportDocument.Create;
  Page := Result.AddPage(612, 792);
  Cmd := TReportExportTextCommand.Create;
  Cmd.Bounds := Rect(100, 50, 300, 70);
  Cmd.Text := 'click me';
  Cmd.FontName := 'Arial';
  Cmd.FontSize := 10;
  Cmd.Hyperlink := AUrl;
  Page.Commands.Add(Cmd);
end;

function TPdfHyperlinkTests.PdfForLink(const AUrl: string): string;
var
  D: TReportExportDocument;
begin
  D := DocWithLink(AUrl);
  try
    Result := ExportPdf(D);
  finally
    D.Free;
  end;
end;

{ Runs a one-band report with a text object carrying ALink and returns the
  hyperlinks of all text commands, '|'-joined (empty ones included). }
function TPdfHyperlinkTests.EngineLinks(const ALink: string): string;
var
  M: TReportModel;
  Band: TReportBand;
  T: TReportLabelObject;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  Cmd: TReportExportCommand;
  Pg: TReportExportPage;
  I: Integer;
begin
  Result := '';
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Id', ftString, 10);
  DS.CreateDataSet;
  for I := 1 to 3 do
    DS.AppendRecord(['r' + IntToStr(I)]);
  DS.First;
  M := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 100;
  T := TReportLabelObject.Create;
  T.Name := 'lnk1';
  T.Bounds := Rect(0, 0, 100, 18);
  T.Text := 'row';
  T.Hyperlink := ALink;
  Band.Children.Add(T);
  M.Objects.Add(Band);
  Doc := TReportExportDocument.Create;
  E := TReportEngine.Create(M, DS, nil, nil);
  try
    E.ExportDocument := Doc;
    E.Prepare;
    for Pg in Doc.Pages do
      for Cmd in Pg.Commands do
        if Cmd is TReportExportTextCommand then
        begin
          if Result <> '' then Result := Result + '|';
          Result := Result + TReportExportTextCommand(Cmd).Hyperlink;
        end;
  finally
    E.DetachDataSet;
    E.Free;
    Doc.Free;
    M.Free;
    DS.Free;
  end;
end;

procedure TPdfHyperlinkTests.Test_Object_DefaultHasNoHyperlink;
var
  T: TReportTextObject;
begin
  T := TReportTextObject.Create;
  try
    Assert.AreEqual('', T.Hyperlink);
  finally
    T.Free;
  end;
end;

procedure TPdfHyperlinkTests.Test_Json_RoundTripKeepsHyperlink;
var
  M: TReportModel;
  B: TReportBand;
  T: TReportTextObject;
  R: TReportLoadResult;
begin
  M := TReportModel.Create;
  B := TReportBand.Create;
  B.BandType := btPageHeader;
  T := TReportTextObject.Create;
  T.Hyperlink := 'https://example.com/[Id]';
  B.Children.Add(T);
  M.Objects.Add(B);
  try
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(R.Success);
    Assert.AreEqual('https://example.com/[Id]',
      TReportTextObject(TReportBand(R.Model.Objects[0]).Children[0]).Hyperlink);
  finally
    R.Free;
  end;
end;

procedure TPdfHyperlinkTests.Test_Json_EmptyHyperlinkWritesNoKey;
var
  M: TReportModel;
  B: TReportBand;
begin
  M := TReportModel.Create;
  B := TReportBand.Create;
  B.Children.Add(TReportTextObject.Create);
  M.Objects.Add(B);
  try
    Assert.AreEqual(0, Pos('Hyperlink', TReportSerializer.SaveToJSON(M)),
      'objects without a hyperlink must serialise exactly as before');
  finally
    M.Free;
  end;
end;

procedure TPdfHyperlinkTests.Test_Engine_LiteralLinkReachesTextCommand;
begin
  Assert.AreEqual(
    'https://example.com',
    EngineLinks('https://example.com'));
end;

procedure TPdfHyperlinkTests.Test_Engine_FieldTemplateIsResolvedPerRow;
begin
  Assert.AreEqual(
    'https://s/r1',
    EngineLinks('https://s/[Id]'));
end;

procedure TPdfHyperlinkTests.Test_Engine_NoHyperlinkLeavesCommandEmpty;
begin
  Assert.AreEqual('', EngineLinks(''));
end;

procedure TPdfHyperlinkTests.Test_Pdf_LinkAnnotationStructure;
var
  Pdf: string;
begin
  Pdf := PdfForLink('https://example.com/a');
  Assert.AreEqual(1, CountOf('/Subtype /Link', Pdf));
  Assert.IsTrue(Pos('/A << /S /URI /URI (https://example.com/a) >>', Pdf) > 0);
  Assert.IsTrue(Pos('/Annots [', Pdf) > 0, 'the page lists its annotations');
  Assert.IsTrue(Pos('/Border [0 0 0]', Pdf) > 0, 'no visible frame');
end;

procedure TPdfHyperlinkTests.Test_Pdf_RectUsesPointsAndFlippedY;
var
  Pdf: string;
begin
  // x: 100*0.75=75, 300*0.75=225; y: (792-70)*0.75=541.5, (792-50)*0.75=556.5
  Pdf := PdfForLink('https://example.com');
  Assert.IsTrue(Pos('/Rect [75 541.5 225 556.5]', Pdf) > 0, 'link rect');
end;

procedure TPdfHyperlinkTests.Test_Pdf_NoLinksWritesNoAnnots;
var
  Pdf: string;
begin
  Pdf := PdfForLink('');
  Assert.AreEqual(0, Pos('/Annots', Pdf));
  Assert.AreEqual(0, Pos('/Link', Pdf));
end;

procedure TPdfHyperlinkTests.Test_Pdf_MailtoAndHttpAreAccepted;
begin
  Assert.AreEqual(1, CountOf('/Subtype /Link', PdfForLink('mailto:a@b.com')));
  Assert.AreEqual(1, CountOf('/Subtype /Link', PdfForLink('http://x.org')));
  Assert.AreEqual(1, CountOf('/Subtype /Link', PdfForLink('HTTPS://X.ORG')));
end;

procedure TPdfHyperlinkTests.Test_Pdf_UnsafeSchemesAreDropped;
begin
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('file:///c:/x.exe')));
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('javascript:alert(1)')));
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('ftp://x')));
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('\\server\share')));
end;

procedure TPdfHyperlinkTests.Test_Pdf_JunkValueIsDropped;
begin
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('   ')));
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('0')));
  Assert.AreEqual(0, CountOf('/Subtype /Link', PdfForLink('https://x' + #13#10 + 'y')),
    'control characters make the value unusable');
end;

procedure TPdfHyperlinkTests.Test_Pdf_ParenthesesAndBackslashAreEscaped;
var
  Pdf: string;
begin
  Pdf := PdfForLink('https://x.org/a(b)\c');
  Assert.IsTrue(Pos('/URI (https://x.org/a\(b\)\\c)', Pdf) > 0);
end;

procedure TPdfHyperlinkTests.Test_Pdf_NonAsciiIsPercentEncoded;
var
  Pdf: string;
begin
  // U+00E9 -> UTF-8 C3 A9
  Pdf := PdfForLink('https://x.org/caf' + #$00E9);
  Assert.IsTrue(Pos('/URI (https://x.org/caf%C3%A9)', Pdf) > 0);
end;

procedure TPdfHyperlinkTests.Test_Pdf_XrefStaysValidWithLinks;
var
  Pdf: string;
  P, Off: Integer;
begin
  Pdf := PdfForLink('https://example.com');
  Assert.IsTrue(Pos('startxref', Pdf) > 0);
  P := Pos('startxref', Pdf) + Length('startxref');
  while CharInSet(Pdf[P], [#10, #13, ' ']) do Inc(P);
  Off := 0;
  while CharInSet(Pdf[P], ['0'..'9']) do
  begin
    Off := Off * 10 + Ord(Pdf[P]) - Ord('0');
    Inc(P);
  end;
  Assert.AreEqual('xref', Copy(Pdf, Off + 1, 4), 'startxref points at the table');
end;

procedure TPdfHyperlinkTests.Test_Designer_PanelKnowsHyperlink;
begin
  Assert.IsTrue(Pos('Hyperlink',
    ReadSource('vittixdesigner' + PathDelim +
      'Frm.Main.PropertyPanelHelpers.pas')) > 0,
    'the property panel needs a hint and a place for Hyperlink');
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfHyperlinkTests);

end.
