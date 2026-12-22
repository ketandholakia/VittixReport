unit Test.Vittix.Designer.PreviewExport;

{
  Preview "Save As" formats.  The preview window used to offer PDF only; it now
  also saves the captured export document as HTML and Excel.  These tests pin
  the format choice (extension beats the selected filter) and that each format
  writes a recognisable file atomically.
}

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TPreviewExportTests = class
  private
    FTempDir: string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_Filter_ListsPdfHtmlExcelInOrder;
    [Test] procedure Test_Format_ExtensionBeatsFilterIndex;
    [Test] procedure Test_Format_NoRecognisedExtension_UsesFilterIndex;
    [Test] procedure Test_Format_UnknownEverything_IsPdf;
    [Test] procedure Test_Export_Pdf_WritesPdfSignature;
    [Test] procedure Test_Export_Html_WritesHtmlDocument;
    [Test] procedure Test_Export_Xlsx_WritesZipPackage;
    [Test] procedure Test_Export_MissingDirectory_RaisesForEveryFormat;
    [Test] procedure Test_Text_IsOfferedAfterCsv;
    [Test] procedure Test_Export_Text_RowsAndPages;
    [Test] procedure Test_Export_Text_EmptyDocument;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Types,
  Vcl.Graphics,
  Vittix.Report.Export.Commands,
  Frm.Preview.ExportHelpers;

function CreateDocument: TReportExportDocument;
var
  Page: TReportExportPage;
  Cmd: TReportExportTextCommand;
begin
  Result := TReportExportDocument.Create;
  Page := Result.AddPage(600, 800);
  Cmd := TReportExportTextCommand.Create;
  Cmd.Bounds := Rect(20, 20, 400, 60);
  Cmd.Text := 'Preview export test';
  Cmd.FontName := 'Arial';
  Cmd.FontSize := 12;
  Cmd.FontColor := clBlack;
  Page.Commands.Add(Cmd);
end;

procedure TPreviewExportTests.Setup;
begin
  FTempDir := TPath.Combine(TPath.GetTempPath,
    'VittixPreviewExport-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FTempDir);
end;

procedure TPreviewExportTests.TearDown;
begin
  if TDirectory.Exists(FTempDir) then
    TDirectory.Delete(FTempDir, True);
end;

procedure TPreviewExportTests.Test_Filter_ListsPdfHtmlExcelInOrder;
var
  F: string;
  PPdf, PHtml, PXlsx, PCsv: Integer;
begin
  F := PreviewExportFileFilter;
  PPdf := Pos('*.pdf', F);
  PHtml := Pos('*.html', F);
  PXlsx := Pos('*.xlsx', F);
  Assert.IsTrue(PPdf > 0, 'filter offers PDF');
  Assert.IsTrue(PHtml > PPdf, 'filter offers HTML after PDF');
  Assert.IsTrue(PXlsx > PHtml, 'filter offers Excel after HTML');
  PCsv := Pos('*.csv', F);
  Assert.IsTrue(PCsv > PXlsx, 'filter offers CSV after Excel');
  Assert.AreEqual(Ord(pefCsv), Ord(PreviewExportFormatFor('a', 4)));
  Assert.AreEqual(Ord(pefCsv), Ord(PreviewExportFormatFor('a.CSV', 1)));
  Assert.AreEqual('csv', PreviewExportDefaultExt(pefCsv));
end;

procedure TPreviewExportTests.Test_Format_ExtensionBeatsFilterIndex;
begin
  Assert.AreEqual(Ord(pefHtml), Ord(PreviewExportFormatFor('a.html', 1)));
  Assert.AreEqual(Ord(pefHtml), Ord(PreviewExportFormatFor('A.HTM', 1)));
  Assert.AreEqual(Ord(pefXlsx), Ord(PreviewExportFormatFor('a.xlsx', 2)));
  Assert.AreEqual(Ord(pefPdf), Ord(PreviewExportFormatFor('a.pdf', 3)));
end;

procedure TPreviewExportTests.Test_Format_NoRecognisedExtension_UsesFilterIndex;
begin
  Assert.AreEqual(Ord(pefPdf), Ord(PreviewExportFormatFor('a', 1)));
  Assert.AreEqual(Ord(pefHtml), Ord(PreviewExportFormatFor('a', 2)));
  Assert.AreEqual(Ord(pefXlsx), Ord(PreviewExportFormatFor('a', 3)));
  Assert.AreEqual(Ord(pefHtml), Ord(PreviewExportFormatFor('a.dat', 2)));
end;

procedure TPreviewExportTests.Test_Format_UnknownEverything_IsPdf;
begin
  Assert.AreEqual(Ord(pefPdf), Ord(PreviewExportFormatFor('a.dat', 6)));
  Assert.AreEqual(Ord(pefPdf), Ord(PreviewExportFormatFor('a', 0)));
  Assert.AreEqual(Ord(pefPdf), Ord(PreviewExportFormatFor('', 99)));
end;

procedure TPreviewExportTests.Test_Export_Pdf_WritesPdfSignature;
var
  Doc: TReportExportDocument;
  Dest: string;
  Bytes: TBytes;
begin
  Dest := TPath.Combine(FTempDir, 'out.pdf');
  Doc := CreateDocument;
  try
    ExportPreviewDocument(Doc, Dest, pefPdf);
  finally
    Doc.Free;
  end;
  Bytes := TFile.ReadAllBytes(Dest);
  Assert.IsTrue(Length(Bytes) > 5);
  Assert.AreEqual('%PDF-', TEncoding.ASCII.GetString(Bytes, 0, 5));
end;

procedure TPreviewExportTests.Test_Export_Html_WritesHtmlDocument;
var
  Doc: TReportExportDocument;
  Dest, Text: string;
begin
  Dest := TPath.Combine(FTempDir, 'out.html');
  Doc := CreateDocument;
  try
    ExportPreviewDocument(Doc, Dest, pefHtml);
  finally
    Doc.Free;
  end;
  Text := TFile.ReadAllText(Dest, TEncoding.UTF8);
  Assert.IsTrue(Pos('<html', LowerCase(Text)) > 0, 'HTML document tag');
  Assert.IsTrue(Pos('Preview export test', Text) > 0, 'page text is present');
end;

procedure TPreviewExportTests.Test_Export_Xlsx_WritesZipPackage;
var
  Doc: TReportExportDocument;
  Dest: string;
  Bytes: TBytes;
begin
  Dest := TPath.Combine(FTempDir, 'out.xlsx');
  Doc := CreateDocument;
  try
    ExportPreviewDocument(Doc, Dest, pefXlsx);
  finally
    Doc.Free;
  end;
  Bytes := TFile.ReadAllBytes(Dest);
  Assert.IsTrue(Length(Bytes) > 4);
  Assert.AreEqual('PK', TEncoding.ASCII.GetString(Bytes, 0, 2),
    'an .xlsx file is a zip package');
end;

procedure TPreviewExportTests.Test_Export_MissingDirectory_RaisesForEveryFormat;
var
  Doc: TReportExportDocument;
  Fmt: TPreviewExportFormat;
  Dest: string;
begin
  Doc := CreateDocument;
  try
    for Fmt := Low(TPreviewExportFormat) to High(TPreviewExportFormat) do
    begin
      Dest := TPath.Combine(TPath.Combine(FTempDir, 'no-such-dir'), 'out.bin');
      Assert.WillRaiseAny(
        procedure
        begin
          ExportPreviewDocument(Doc, Dest, Fmt);
        end,
        'export into a missing directory must raise, not silently succeed');
      Assert.IsFalse(TFile.Exists(Dest), 'no file may be created');
    end;
  finally
    Doc.Free;
  end;
end;

procedure TPreviewExportTests.Test_Text_IsOfferedAfterCsv;
var
  F: string;
begin
  F := PreviewExportFileFilter;
  Assert.IsTrue(Pos('*.txt', F) > Pos('*.csv', F), 'filter offers Text after CSV');
  Assert.IsTrue(Pos('*.*', F) > Pos('*.txt', F), 'All Files stays last');
  Assert.AreEqual(Ord(pefText), Ord(PreviewExportFormatFor('a', 5)));
  Assert.AreEqual(Ord(pefText), Ord(PreviewExportFormatFor('a.TXT', 1)));
  Assert.AreEqual('txt', PreviewExportDefaultExt(pefText));
end;

procedure TPreviewExportTests.Test_Export_Text_RowsAndPages;
var
  Doc: TReportExportDocument;
  Dest: string;
  Bytes: TBytes;

  procedure Add(APage: TReportExportPage; ALeft, ATop: Integer;
    const AText: string);
  var
    Cmd: TReportExportTextCommand;
  begin
    Cmd := TReportExportTextCommand.Create;
    Cmd.Bounds := Rect(ALeft, ATop, ALeft + 100, ATop + 20);
    Cmd.Text := AText;
    APage.Commands.Add(Cmd);
  end;

var
  Page: TReportExportPage;
begin
  Dest := TPath.Combine(FTempDir, 'out.txt');
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(600, 800);
    Add(Page, 200, 10, 'Qty');
    Add(Page, 10, 10, 'Name');
    Add(Page, 10, 40, #$0A95#$0AC7#$0AB3#$0AC1); // Gujarati
    Page := Doc.AddPage(600, 800);
    Add(Page, 10, 10, 'Page two');
    ExportPreviewDocument(Doc, Dest, pefText);
  finally
    Doc.Free;
  end;
  Bytes := TFile.ReadAllBytes(Dest);
  Assert.IsTrue((Length(Bytes) > 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB)
    and (Bytes[2] = $BF), 'UTF-8 with a byte order mark');
  Assert.AreEqual('Name'#9'Qty'#13#10 + #$0A95#$0AC7#$0AB3#$0AC1 +
    #13#10#13#10'Page two'#13#10, TFile.ReadAllText(Dest, TEncoding.UTF8));
end;

procedure TPreviewExportTests.Test_Export_Text_EmptyDocument;
var
  Doc: TReportExportDocument;
  Dest: string;
begin
  Dest := TPath.Combine(FTempDir, 'empty.txt');
  Doc := TReportExportDocument.Create;
  try
    ExportPreviewDocument(Doc, Dest, pefText);
  finally
    Doc.Free;
  end;
  Assert.IsTrue(TFile.Exists(Dest));
  Assert.AreEqual('', TFile.ReadAllText(Dest, TEncoding.UTF8));
end;

initialization
  TDUnitX.RegisterTestFixture(TPreviewExportTests);

end.
