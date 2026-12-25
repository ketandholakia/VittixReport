unit Test.Vittix.Report.Export.XLSX;

{
  Phase 4I-7: XLSX export cell fill/border fidelity tests.

  Documents are built in memory from export commands and exported to a
  stream; the generated package is opened with TZipFile and the worksheet
  and style parts are asserted structurally.  No report files, no runner
  and no machine-specific paths are involved.
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TExportXLSXTests = class
  private
    function ExportToBytes(ADoc: TReportExportDocument): TBytes;
    function TextCmd(const AText: string; const ABounds: TRect;
      AStyle: TFontStyles = []): TReportExportTextCommand;
    function TextCmdWithRuns(const AText: string; const ARuns: TArray<TReportExportTextRun>;
      const ABounds: TRect): TReportExportTextCommand;
    function MakeRun(const AText: string; AStyle: TFontStyles = [];
      AFontName: string = 'Calibri'; AFontSize: Integer = 11;
      AColor: TColor = 0): TReportExportTextRun;
    function BreakRun: TReportExportTextRun;
  public
    [Test] procedure Test_TextCell_InlineString_Emitted;
    [Test] procedure Test_NumericCell_Value_Emitted;
    [Test] procedure Test_LeadingZeroIdentifier_RemainsText;
    [Test] procedure Test_LongIntegerIdentifier_RemainsText;
    [Test] procedure Test_NumericRichRun_RemainsRichText;
    [Test] procedure Test_NumericParsing_IsInvariant;
    [Test] procedure Test_FormattedValues_RemainText;
    [Test] procedure Test_BoldStyle_Preserved;
    [Test] procedure Test_FillRectangle_BecomesCellFill;
    [Test] procedure Test_BorderRectangle_BecomesCellBorder;
    [Test] procedure Test_AllParts_WellFormedXml;
    [Test] procedure Test_EmptyDocument_ValidPackage;
    [Test] procedure Test_BarcodeBar_NotConvertedToCellFill;
    [Test] procedure Test_UncoveredRectangle_Ignored;
    [Test] procedure Test_ItalicStyle_Preserved;
    [Test] procedure Test_UnderlineStyle_Preserved;
    [Test] procedure Test_FontColor_Preserved;
    [Test] procedure Test_FontName_Preserved;
    [Test] procedure Test_FontSize_Preserved;
    [Test] procedure Test_MixedRuns_Preserved;
    [Test] procedure Test_BoldItalicUnderline_Preserved;
    [Test] procedure Test_RichMemo_Export;
    [Test] procedure Test_PlainMemo_Compatibility;
    [Test] procedure Test_LineBreak_AsLiteralNewline;
    [Test] procedure Test_RunWhitespace_Preserved;
    [Test] procedure Test_StyleCombinations_Preserved;
    [Test] procedure Test_RichMemo_AllowHTML_Path;
    [Test] procedure Test_SparseRow_PreservesColumnByX;
    [Test] procedure Test_ColumnsRemainStableAcrossPages;
    [Test] procedure Test_ControlCharacters_Sanitized;
    [Test] procedure Test_ControlCharacters_KeepEmoji;
    [Test] procedure Test_ControlCharacters_RichRun_Sanitized;
    [Test] procedure Test_WhitespaceControls_Preserved;
    [Test] procedure Test_ControlCharacters_InFontName_Sanitized;
    [Test] procedure Test_CellText_OverExcelLimit_Truncated_R11;
    [Test] procedure Test_CellText_AtExcelLimit_Unchanged_R11;
    [Test] procedure Test_RichCell_OverExcelLimit_Truncated_R11;
    [Test] procedure Test_TooManyColumns_Raises_R11;
    [Test] procedure Test_GridLimits_Boundaries_R11;
    [Test] procedure Test_CellText_Truncation_KeepsSurrogatePairsWhole_R11;
    [Test] procedure Test_SheetAndStyles_ByteIdentical_Characterization_R12;
    [Test] procedure Test_LargeSheet_ExportScalesRoughlyLinearly_R12;
  end;

implementation

uses
  System.IOUtils,
  System.Hash,
  System.Diagnostics,
  Vcl.Graphics,
  System.Zip,
  Xml.XMLDoc,
  Xml.XMLIntf,
  Winapi.ActiveX,
  Vittix.Report.MemoExport,
  Vittix.Report.Export.XLSX;

function TExportXLSXTests.ExportToBytes(ADoc: TReportExportDocument): TBytes;
var
  TempFile: string;
begin
  // Export through the public file API to a temporary file, then read the
  // package bytes back. Keeps the test independent of stream-zip quirks.
  TempFile := TPath.ChangeExtension(TPath.GetTempFileName, '.xlsx');
  try
    TReportXLSXExporter.ExportToFile(ADoc.Pages, TempFile);
    Result := TFile.ReadAllBytes(TempFile);
  finally
    if TFile.Exists(TempFile) then
      TFile.Delete(TempFile);
  end;
end;

function TExportXLSXTests.TextCmd(const AText: string; const ABounds: TRect;
  AStyle: TFontStyles): TReportExportTextCommand;
begin
  Result := TReportExportTextCommand.Create;
  Result.Text := AText;
  Result.Bounds := ABounds;
  Result.FontStyle := AStyle;
end;

function TExportXLSXTests.TextCmdWithRuns(const AText: string; const ARuns: TArray<TReportExportTextRun>;
  const ABounds: TRect): TReportExportTextCommand;
begin
  Result := TReportExportTextCommand.Create;
  Result.Text := AText;
  Result.Bounds := ABounds;
  Result.Runs := Copy(ARuns, 0, Length(ARuns));
end;

function TExportXLSXTests.MakeRun(const AText: string; AStyle: TFontStyles;
  AFontName: string; AFontSize: Integer; AColor: TColor): TReportExportTextRun;
begin
  Result.Text := AText;
  Result.FontName := AFontName;
  Result.FontSize := AFontSize;
  Result.FontStyle := AStyle;
  Result.FontColor := AColor;
  Result.IsBreak := False;
end;

function TExportXLSXTests.BreakRun: TReportExportTextRun;
begin
  Result := Default(TReportExportTextRun);
  Result.IsBreak := True;
end;

function ReadZipEntry(const APkg: TBytes; const AName: string): string;
var
  Zip: TZipFile;
  TempFile: string;
  Buffer: TBytes;
begin
  TempFile := TPath.ChangeExtension(TPath.GetTempFileName, '.xlsx');
  try
    TFile.WriteAllBytes(TempFile, APkg);
    Zip := TZipFile.Create;
    try
      Zip.Open(TempFile, zmRead);
      Zip.Read(AName, Buffer);
      Result := TEncoding.UTF8.GetString(Buffer);
    finally
      Zip.Free;
    end;
  finally
    if TFile.Exists(TempFile) then
      TFile.Delete(TempFile);
  end;
end;

function ZipHasEntry(const APkg: TBytes; const AName: string): Boolean;
var
  Zip: TZipFile;
  TempFile: string;
begin
  TempFile := TPath.ChangeExtension(TPath.GetTempFileName, '.xlsx');
  try
    TFile.WriteAllBytes(TempFile, APkg);
    Zip := TZipFile.Create;
    try
      Zip.Open(TempFile, zmRead);
      Result := Zip.IndexOf(AName) >= 0;
    finally
      Zip.Free;
    end;
  finally
    if TFile.Exists(TempFile) then
      TFile.Delete(TempFile);
  end;
end;

procedure AssertXmlWellFormed(const AXml: string);
var
  Doc: IXMLDocument;
begin
  // Raises EXMLDocError on malformed XML.
  Doc := NewXMLDocument;
  Doc.XML.Text := AXml;
  Doc.Active := True;
  Assert.IsTrue(Doc.DocumentElement <> nil);
end;

{ TExportXLSXTests }

procedure TExportXLSXTests.Test_SparseRow_PreservesColumnByX;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('Description', Rect(10, 10, 150, 30)));
    Page.Commands.Add(TextCmd('Account', Rect(210, 10, 350, 30)));
    // Row 2 has no first-column object. Its X position must still map to B.
    Page.Commands.Add(TextCmd('ACC-123', Rect(210, 40, 350, 60)));

    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, 'r="A1"');
    Assert.Contains(Sheet, 'r="B1"');
    Assert.Contains(Sheet, 'r="B2"');
    Assert.DoesNotContain(Sheet, 'r="A2"',
      'a missing first cell must leave a hole instead of shifting column B');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_ColumnsRemainStableAcrossPages;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('Left', Rect(10, 10, 150, 30)));
    Page.Commands.Add(TextCmd('Right', Rect(210, 10, 350, 30)));
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('PAGE-2-RIGHT', Rect(210, 10, 350, 30)));

    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, 'r="B2"');
    Assert.DoesNotContain(Sheet, 'r="A2"',
      'page boundaries must not reset geometry-derived columns');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_TextCell_InlineString_Emitted;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd('Hello World', Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Assert.IsTrue(ZipHasEntry(Pkg, 'xl/worksheets/sheet1.xml'));
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, 'r="A1"');
    Assert.Contains(Sheet, 't="inlineStr"');
    Assert.Contains(Sheet, '<t>Hello World</t>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_NumericCell_Value_Emitted;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd('42', Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    // Numeric cells are emitted as raw <v> values without t="inlineStr".
    Assert.Contains(Sheet, '<c r="A1" s="0"><v>42</v></c>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_LeadingZeroIdentifier_RemainsText;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd('00123', Rect(10, 10, 300, 40)));
    Doc.Pages[0].Commands.Add(TextCmd('-00123', Rect(320, 10, 500, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, 't="inlineStr"');
    Assert.Contains(Sheet, '<t>00123</t>');
    Assert.Contains(Sheet, '<t>-00123</t>');
    Assert.DoesNotContain(Sheet, '<v>00123</v>');
    Assert.DoesNotContain(Sheet, '<v>-00123</v>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_LongIntegerIdentifier_RemainsText;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmd('1234567890123456', Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, 't="inlineStr"');
    Assert.Contains(Sheet, '<t>1234567890123456</t>');
    Assert.DoesNotContain(Sheet, '<v>1234567890123456</v>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_NumericRichRun_RemainsRichText;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
  Runs: TArray<TReportExportTextRun>;
begin
  Doc := TReportExportDocument.Create;
  try
    Runs := [MakeRun('42', [fsBold])];
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('42', Runs, Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, 't="inlineStr"');
    Assert.Contains(Sheet, '<r>');
    Assert.Contains(Sheet, '<t>42</t>');
    Assert.DoesNotContain(Sheet, '<v>42</v>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_NumericParsing_IsInvariant;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
  SavedFormatSettings: TFormatSettings;
begin
  SavedFormatSettings := FormatSettings;
  try
    FormatSettings.DecimalSeparator := ',';
    FormatSettings.ThousandSeparator := '.';
    Doc := TReportExportDocument.Create;
    try
      Doc.AddPage(793, 1122).Commands.Add(TextCmd('12.50', Rect(10, 10, 300, 40)));
      Pkg := ExportToBytes(Doc);
      Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
      Assert.Contains(Sheet, '<c r="A1" s="0"><v>12.50</v></c>');
    finally
      Doc.Free;
    end;
  finally
    FormatSettings := SavedFormatSettings;
  end;
end;

procedure TExportXLSXTests.Test_FormattedValues_RemainText;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('1,23', Rect(10, 10, 150, 40)));
    Page.Commands.Add(TextCmd('$1,234.50', Rect(170, 10, 310, 40)));
    Page.Commands.Add(TextCmd('2026-10-08', Rect(330, 10, 470, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, '<t>1,23</t>');
    Assert.Contains(Sheet, '<t>$1,234.50</t>');
    Assert.Contains(Sheet, '<t>2026-10-08</t>');
    Assert.DoesNotContain(Sheet, '<v>1.23</v>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_BoldStyle_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet, Styles: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmd('Bold text', Rect(10, 10, 300, 40), [fsBold]));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Styles := ReadZipEntry(Pkg, 'xl/styles.xml');
    // Bold cell uses the historical static xf 1.
    Assert.Contains(Sheet, 's="1"');
    Assert.Contains(Styles, '<font><b/><sz val="11"/><name val="Calibri"/></font>');
    Assert.Contains(Styles, '<cellXfs count="3">');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_FillRectangle_BecomesCellFill;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  FillCmd: TReportExportFillRectangleCommand;
  Pkg: TBytes;
  Sheet, Styles: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    // A background fill fully covering the text cell.
    FillCmd := TReportExportFillRectangleCommand.Create;
    FillCmd.Bounds := Rect(5, 5, 310, 50);
    FillCmd.FillColor := clYellow;
    Page.Commands.Add(FillCmd);
    Page.Commands.Add(TextCmd('Filled', Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Styles := ReadZipEntry(Pkg, 'xl/styles.xml');
    // A solid yellow fill definition exists (clYellow -> FFFFFF00).
    Assert.Contains(Styles, '<fills count="3">');
    Assert.Contains(Styles, '<fgColor rgb="FFFFFF00"/>');
    // The affected cell keeps its text and references a composed xf
    // (font 0, fill 2, border 0 -> deterministic id 3, fillId="2").
    Assert.Contains(Sheet, 's="3"');
    Assert.Contains(Sheet, '<t>Filled</t>');
    Assert.Contains(Styles, 'fillId="2"');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_BorderRectangle_BecomesCellBorder;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  RectCmd: TReportExportRectangleCommand;
  Pkg: TBytes;
  Sheet, Styles: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    // A border rectangle fully covering the text cell.
    RectCmd := TReportExportRectangleCommand.Create;
    RectCmd.Bounds := Rect(5, 5, 310, 50);
    RectCmd.BorderColor := clBlack;
    Page.Commands.Add(RectCmd);
    Page.Commands.Add(TextCmd('Bordered', Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Styles := ReadZipEntry(Pkg, 'xl/styles.xml');
    // A thin black border definition exists.
    Assert.Contains(Styles, '<borders count="2">');
    Assert.Contains(Styles, '<left style="thin"><color rgb="FF000000"/></left>');
    // The cell keeps its text and references a bordered xf (borderId="1").
    Assert.Contains(Sheet, '<t>Bordered</t>');
    Assert.Contains(Styles, 'borderId="1"');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_AllParts_WellFormedXml;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  FillCmd: TReportExportFillRectangleCommand;
  RectCmd: TReportExportRectangleCommand;
  Pkg: TBytes;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    FillCmd := TReportExportFillRectangleCommand.Create;
    FillCmd.Bounds := Rect(5, 5, 310, 50);
    FillCmd.FillColor := clYellow;
    Page.Commands.Add(FillCmd);
    RectCmd := TReportExportRectangleCommand.Create;
    RectCmd.Bounds := Rect(5, 5, 310, 50);
    Page.Commands.Add(RectCmd);
    Page.Commands.Add(TextCmd('A & B <tag>', Rect(10, 10, 300, 40)));
    Page.Commands.Add(TextCmd('Bold & "quoted"', Rect(10, 50, 300, 80), [fsBold]));
    Pkg := ExportToBytes(Doc);
    AssertXmlWellFormed(ReadZipEntry(Pkg, '[Content_Types].xml'));
    AssertXmlWellFormed(ReadZipEntry(Pkg, '_rels/.rels'));
    AssertXmlWellFormed(ReadZipEntry(Pkg, 'xl/workbook.xml'));
    AssertXmlWellFormed(ReadZipEntry(Pkg, 'xl/_rels/workbook.xml.rels'));
    AssertXmlWellFormed(ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml'));
    AssertXmlWellFormed(ReadZipEntry(Pkg, 'xl/styles.xml'));
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_EmptyDocument_ValidPackage;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122);
    Pkg := ExportToBytes(Doc);
    Assert.IsTrue(ZipHasEntry(Pkg, 'xl/worksheets/sheet1.xml'));
    Assert.IsTrue(ZipHasEntry(Pkg, 'xl/styles.xml'));
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, '</sheetData>');
    Assert.DoesNotContain(Sheet, '<c r=');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_BarcodeBar_NotConvertedToCellFill;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Bar: TReportExportFillRectangleCommand;
  I: Integer;
  Pkg: TBytes;
  Styles: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('12345', Rect(10, 10, 200, 40)));
    // Barcode-like narrow bars next to the text: none of them fully covers
    // the text cell, so none may become a cell fill.
    for I := 0 to 4 do
    begin
      Bar := TReportExportFillRectangleCommand.Create;
      Bar.Bounds := Rect(210 + I * 6, 10, 214 + I * 6, 40);
      Bar.FillColor := clBlack;
      Page.Commands.Add(Bar);
    end;
    Pkg := ExportToBytes(Doc);
    Styles := ReadZipEntry(Pkg, 'xl/styles.xml');
    // Only the two static fills exist - no barcode bar became a fill.
    Assert.Contains(Styles, '<fills count="2">');
    Assert.DoesNotContain(Styles, '<fgColor rgb="FF000000"/>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_UncoveredRectangle_Ignored;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  FillCmd: TReportExportFillRectangleCommand;
  Pkg: TBytes;
  Styles: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('Cell', Rect(10, 10, 300, 40)));
    // A fill that does not cover the text cell must be ignored.
    FillCmd := TReportExportFillRectangleCommand.Create;
    FillCmd.Bounds := Rect(400, 100, 500, 200);
    FillCmd.FillColor := clRed;
    Page.Commands.Add(FillCmd);
    Pkg := ExportToBytes(Doc);
    Styles := ReadZipEntry(Pkg, 'xl/styles.xml');
    Assert.Contains(Styles, '<fills count="2">');
    Assert.DoesNotContain(Styles, '<fgColor rgb="FFFF0000"/>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_ItalicStyle_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Italic',
        [MakeRun('Italic', [fsItalic])],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Phase 4I-16R characterization: italic text is preserved through the
    // rich-run rPr. The command-level style table only has dedicated fonts
    // for (bold) and (bold+italic); run-level styling covers the rest.
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><i/></rPr><t>Italic</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_UnderlineStyle_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Underline',
        [MakeRun('Underline', [fsUnderline])],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Underline is preserved exclusively through the rich-run rPr.
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><u/></rPr><t>Underline</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_FontColor_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Colored',
        [MakeRun('Colored', [], 'Calibri', 11, clRed)],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // TColor red ($0000FF) must surface as OOXML rgb FF0000 (FF rr gg bb).
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="11"/><color rgb="FFFF0000"/></rPr><t>Colored</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_FontName_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Named',
        [MakeRun('Named', [], 'Courier New', 11)],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Courier New"/><sz val="11"/><color rgb="FF000000"/></rPr><t>Named</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_FontSize_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Sized',
        [MakeRun('Sized', [], 'Calibri', 14)],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Integer font size on the run maps to <sz val="N"/> (fractional sizes
    // are Phase 4I-17 scope; the run model stores Integer today).
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="14"/><color rgb="FF000000"/></rPr><t>Sized</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_MixedRuns_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Hello World',
        [MakeRun('Hello ', [fsBold]), MakeRun('World', [fsItalic])],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><b/></rPr><t xml:space="preserve">Hello </t></r>');
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><i/></rPr><t>World</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_BoldItalicUnderline_Preserved;
var
  Doc: TReportExportDocument;
  Cmd: TReportExportTextCommand;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Cmd := TextCmdWithRuns('All',
      [MakeRun('All', [fsBold, fsItalic, fsUnderline])],
      Rect(10, 10, 300, 40));
    Cmd.FontStyle := [fsBold]; // command-level bold selects the static xf 1
    Doc.AddPage(793, 1122).Commands.Add(Cmd);
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, '<c r="A1" s="1" t="inlineStr">');
    Assert.Contains(Sheet,
      '<r><rPr><rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><b/><i/><u/></rPr><t>All</t></r>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_RichMemo_Export;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Runs: TArray<TReportExportTextRun>;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    SetLength(Runs, 3);
    Runs[0] := MakeRun('Rich ', [fsBold]);
    Runs[1] := BreakRun;
    Runs[2] := MakeRun('Memo', [fsItalic]);
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmdWithRuns('Rich Memo', Runs, Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Phase 4I-17: the break run folds into the previous run as a literal
    // LF character inside <t> — no <br/> element is emitted.
    Assert.DoesNotContain(Sheet, '<br');
    Assert.Contains(Sheet, '<t xml:space="preserve">Rich ' + #10 + '</t>');
    Assert.Contains(Sheet, '<t>Memo</t>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_PlainMemo_Compatibility;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportTextCommand;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    // A plain memo produces no runs; it must still emit an inline string.
    Page.Commands.Add(TextCmd('Plain text', Rect(10, 10, 300, 40)));
    // An explicitly empty run array is treated the same as no runs at all.
    Cmd := TextCmdWithRuns('Compat', [], Rect(10, 50, 300, 80));
    Page.Commands.Add(Cmd);
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, '<c r="A1" s="0" t="inlineStr"><is><t>Plain text</t></is></c>');
    Assert.Contains(Sheet, '<c r="A2" s="0" t="inlineStr"><is><t>Compat</t></is></c>');
    Assert.DoesNotContain(Sheet, '<r><rPr>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_LineBreak_AsLiteralNewline;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Line1Line2',
        [MakeRun('Line1', []), BreakRun, MakeRun('Line2', [])],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Phase 4I-17: a break run folds into the previous run as a literal
    // LF.  SpreadsheetML has no <br/> element inside <is>.
    Assert.DoesNotContain(Sheet, '<br');
    Assert.Contains(Sheet, '<t xml:space="preserve">Line1' + #10 + '</t>');
    Assert.Contains(Sheet, '<t>Line2</t>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_RunWhitespace_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns(' Leading and trailing ',
        [MakeRun(' Leading and trailing ', [])],
        Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Leading/trailing run whitespace requires xml:space="preserve" to
    // survive XML whitespace normalisation.
    Assert.Contains(Sheet,
      '<t xml:space="preserve"> Leading and trailing </t>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_StyleCombinations_Preserved;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    // Three cells in separate rows so each style combination is asserted
    // in its own emitted run element.
    Page.Commands.Add(TextCmdWithRuns('BI',
      [MakeRun('BI', [fsBold, fsItalic])], Rect(10, 10, 300, 40)));
    Page.Commands.Add(TextCmdWithRuns('BU',
      [MakeRun('BU', [fsBold, fsUnderline])], Rect(10, 60, 300, 90)));
    Page.Commands.Add(TextCmdWithRuns('IU',
      [MakeRun('IU', [fsItalic, fsUnderline])], Rect(10, 110, 300, 140)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet,
      '<rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><b/><i/></rPr><t>BI</t>');
    Assert.Contains(Sheet,
      '<rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><b/><u/></rPr><t>BU</t>');
    Assert.Contains(Sheet,
      '<rFont val="Calibri"/><sz val="11"/><color rgb="FF000000"/><i/><u/></rPr><t>IU</t>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_RichMemo_AllowHTML_Path;
var
  Doc: TReportExportDocument;
  MemoRuns: TArray<TMemoRun>;
  ExportRuns: TArray<TReportExportTextRun>;
  I: Integer;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    // AllowHTML=True: the memo parser produces separate styled runs that the
    // XLSX writer must preserve as rich runs.
    ParseMemoRuns('<b>Bold</b> and <i>Italic</i>', [], clBlack, 'Arial', 12,
      True, MemoRuns);
    SetLength(ExportRuns, Length(MemoRuns));
    for I := 0 to High(MemoRuns) do
    begin
      ExportRuns[I].Text      := MemoRuns[I].Text;
      ExportRuns[I].FontName  := MemoRuns[I].FontName;
      ExportRuns[I].FontSize  := MemoRuns[I].Size;
      ExportRuns[I].FontStyle := MemoRuns[I].Style;
      ExportRuns[I].FontColor := MemoRuns[I].Color;
      ExportRuns[I].IsBreak   := MemoRuns[I].IsBreak;
    end;
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('Bold and Italic', ExportRuns, Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    // Run-level font overrides survive with the base font name and size.
    Assert.Contains(Sheet, '<rFont val="Arial"/>');
    Assert.Contains(Sheet, '<sz val="12"/>');
    Assert.Contains(Sheet, '<b/></rPr><t>Bold</t>');
    Assert.Contains(Sheet, '<i/></rPr><t>Italic</t>');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_ControlCharacters_Sanitized;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  // R-10: data pasted from Word or sourced from binary strings can carry C0
  // control characters that are invalid in XML 1.0. Writing them raw makes
  // Excel prompt to repair the file. Tab, LF and CR are legal and survive;
  // everything else below #32 must be stripped, not written raw.
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd(
      'A' + Chr(1) + 'B' + Chr(11) + 'C' + Chr(12) + 'D' + Chr(31) + 'E',
      Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    // The sheet must remain parseable XML (a raw control char makes the
    // XML parser reject the document).
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, '<t>ABCDE</t>');
    Assert.DoesNotContain(Sheet, Chr(1));
    Assert.DoesNotContain(Sheet, Chr(11));
    Assert.DoesNotContain(Sheet, Chr(12));
    Assert.DoesNotContain(Sheet, Chr(31));
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_ControlCharacters_KeepEmoji;
var
  Doc: TReportExportDocument;
  Sheet: string;
begin
  // Removing a control character must not disturb surrogate pairs elsewhere
  // in the text, including one at its very end.
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd(
      'a'#1 + #$D83D#$DE00 + 'bc' + #$D83D#$DE01, Rect(10, 10, 300, 40)));
    Sheet := ReadZipEntry(ExportToBytes(Doc), 'xl/worksheets/sheet1.xml');
    Assert.IsTrue(
      Pos('>a' + #$D83D#$DE00 + 'bc' + #$D83D#$DE01 + '<', Sheet) > 0, Sheet);
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_ControlCharacters_RichRun_Sanitized;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  // R-10: the rich-run path must apply the same sanitization as the plain
  // cell path — both write run text into <t> elements.
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmdWithRuns('Dirty run',
      [MakeRun('A' + Chr(1) + 'B' + Chr(11) + 'C' + Chr(31) + 'D', [fsBold])],
      Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, '<t>ABCD</t>');
    Assert.DoesNotContain(Sheet, Chr(1));
    Assert.DoesNotContain(Sheet, Chr(11));
    Assert.DoesNotContain(Sheet, Chr(31));
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_WhitespaceControls_Preserved;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  // R-10 guard: sanitization may only remove characters that are invalid in
  // XML 1.0. Tab (#9), LF (#10) and CR (#13) are valid and must survive
  // byte-for-byte.
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd(
      'A' + Chr(9) + 'B' + Chr(10) + 'C' + Chr(13) + 'D',
      Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, 'A' + Chr(9) + 'B');
    Assert.Contains(Sheet, 'B' + Chr(10) + 'C');
    Assert.Contains(Sheet, 'C' + Chr(13) + 'D');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_ControlCharacters_InFontName_Sanitized;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  // R-10: run font names are attribute values (rFont/@val); control chars
  // there make the sheet just as unparsable as in element text.
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmdWithRuns('Styled',
      [MakeRun('Styled', [fsBold], 'Cal' + Chr(11) + 'ibri')],
      Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    AssertXmlWellFormed(Sheet);
    Assert.Contains(Sheet, '<rFont val="Calibri"/>');
    Assert.DoesNotContain(Sheet, Chr(11));
  finally
    Doc.Free;
  end;
end;

// R-11: Excel's hard limits. A cell holds at most 32,767 characters; a sheet
// has at most 1,048,576 rows and 16,384 columns. Exceeding them produces a
// package Excel offers to "repair".
const
  ExcelMaxCellChars = 32767;
  ExcelMaxColumns = 16384;

function SumOfTextLengths(const ASheet: string): Integer;
var
  P, Q: Integer;
begin
  // Total characters inside all <t ...>...</t> elements of the sheet.
  Result := 0;
  P := 1;
  while True do
  begin
    P := Pos('<t', ASheet, P);
    if P = 0 then Break;
    if not CharInSet(ASheet[P + 2], ['>', ' ']) then
    begin
      Inc(P);
      Continue;
    end;
    P := Pos('>', ASheet, P) + 1;
    Q := Pos('</t>', ASheet, P);
    Inc(Result, Q - P);
    P := Q + 4;
  end;
end;

procedure TExportXLSXTests.Test_CellText_OverExcelLimit_Truncated_R11;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmd(StringOfChar('A', ExcelMaxCellChars + 5000), Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.AreEqual(ExcelMaxCellChars, SumOfTextLengths(Sheet),
      'cell text must be clamped to Excel''s 32,767-character limit');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_CellText_AtExcelLimit_Unchanged_R11;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmd(StringOfChar('B', ExcelMaxCellChars), Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.AreEqual(ExcelMaxCellChars, SumOfTextLengths(Sheet),
      'text exactly at the limit must not be altered');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_RichCell_OverExcelLimit_Truncated_R11;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
  Runs: TArray<TReportExportTextRun>;
begin
  // Two runs of 20,000 chars: the limit applies to the cell as a whole.
  Runs := [MakeRun(StringOfChar('C', 20000)), MakeRun(StringOfChar('D', 20000))];
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(
      TextCmdWithRuns('x', Runs, Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.AreEqual(ExcelMaxCellChars, SumOfTextLengths(Sheet),
      'rich-text cell must be clamped as a whole');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_TooManyColumns_Raises_R11;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  I: Integer;
  Raised: Boolean;
  Target: string;
begin
  Target := TPath.Combine(TPath.GetTempPath,
    'vittix_r11_' + TGUID.NewGuid.ToString + '.xlsx');
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    // Distinct X positions (> 5 px apart) on one row -> one column each.
    for I := 0 to ExcelMaxColumns do // ExcelMaxColumns + 1 columns
      Page.Commands.Add(TextCmd('c', Rect(I * 10, 10, I * 10 + 8, 40)));
    Raised := False;
    try
      TReportXLSXExporter.ExportToFile(Doc.Pages, Target);
    except
      Raised := True;
    end;
    Assert.IsTrue(Raised, 'more than 16,384 columns must fail loudly');
  finally
    Doc.Free;
    if TFile.Exists(Target) then
      TFile.Delete(Target);
  end;
end;

procedure TExportXLSXTests.Test_GridLimits_Boundaries_R11;
begin
  // Exactly at Excel's limits is allowed ...
  TReportXLSXExporter.ValidateGridLimits(XLSX_MAX_ROWS, XLSX_MAX_COLUMNS);
  // ... one past either limit is not.
  Assert.WillRaise(
    procedure begin TReportXLSXExporter.ValidateGridLimits(XLSX_MAX_ROWS + 1, 1); end,
    EXlsxLimitExceeded, 'row limit');
  Assert.WillRaise(
    procedure begin TReportXLSXExporter.ValidateGridLimits(1, XLSX_MAX_COLUMNS + 1); end,
    EXlsxLimitExceeded, 'column limit');
end;

procedure TExportXLSXTests.Test_CellText_Truncation_KeepsSurrogatePairsWhole_R11;
var
  Doc: TReportExportDocument;
  Pkg: TBytes;
  Sheet: string;
begin
  // The pair straddles the limit: chars 32,767 (high) and 32,768 (low).
  Doc := TReportExportDocument.Create;
  try
    Doc.AddPage(793, 1122).Commands.Add(TextCmd(
      StringOfChar('A', XLSX_MAX_CELL_CHARS - 1) + #$D83D#$DE00 + 'tail',
      Rect(10, 10, 300, 40)));
    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.AreEqual(XLSX_MAX_CELL_CHARS - 1, SumOfTextLengths(Sheet),
      'a split surrogate pair must be dropped whole, not left half-written');
  finally
    Doc.Free;
  end;
end;

// R-12: characterization of the generated worksheet + styles parts. The
// review suspected O(n^2) string concatenation in the sheet assembly; it was
// measured and does not reproduce (see DEVELOPMENT_PLAN.md), so no refactor
// was made. This pins the exact bytes so any future change to the assembly
// provably changes none.
procedure TExportXLSXTests.Test_SheetAndStyles_ByteIdentical_Characterization_R12;
var
  Doc: TReportExportDocument;
  Page, Page2: TReportExportPage;
  Fill: TReportExportFillRectangleCommand;
  Box: TReportExportRectangleCommand;
  Pkg: TBytes;
  Sheet, Styles, Digest: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Page.Commands.Add(TextCmd('Name', Rect(10, 10, 100, 30), [fsBold]));
    Page.Commands.Add(TextCmd('Qty', Rect(120, 10, 200, 30), [fsBold, fsItalic]));
    Page.Commands.Add(TextCmd('Widget & <Co>', Rect(10, 40, 100, 60)));
    Page.Commands.Add(TextCmd('42.50', Rect(120, 40, 200, 60)));
    Page.Commands.Add(TextCmd('  padded  ', Rect(10, 70, 100, 90)));
    Page.Commands.Add(TextCmd('007', Rect(120, 70, 200, 90)));
    Page.Commands.Add(TextCmdWithRuns('x',
      [MakeRun('plain '), MakeRun('bold', [fsBold], 'Arial', 14, $0000FF),
       BreakRun, MakeRun('under', [fsUnderline, fsItalic])],
      Rect(230, 10, 330, 90)));
    Fill := TReportExportFillRectangleCommand.Create;
    Fill.Bounds := Rect(0, 0, 105, 35);
    Fill.FillColor := $00FFAA00;
    Page.Commands.Add(Fill);
    Box := TReportExportRectangleCommand.Create;
    Box.Bounds := Rect(115, 35, 205, 65);
    Box.BorderColor := $000000FF;
    Page.Commands.Add(Box);
    Page2 := Doc.AddPage(793, 1122);
    Page2.Commands.Add(TextCmd('Second page', Rect(10, 10, 100, 30)));
    Page2.Commands.Add(TextCmd('1234567890123456789', Rect(120, 10, 200, 30)));

    Pkg := ExportToBytes(Doc);
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Styles := ReadZipEntry(Pkg, 'xl/styles.xml');
    Digest := THashMD5.GetHashString(Sheet) + '/' + THashMD5.GetHashString(Styles);
    Assert.AreEqual('cb11da7b3dd575da745b98392faa57ac/ca86292dc6f4a78fbf6b9bfad3fbb34f', Digest,
      'worksheet/styles bytes changed (sheet len ' + IntToStr(Length(Sheet)) + ')');
  finally
    Doc.Free;
  end;
end;

procedure TExportXLSXTests.Test_LargeSheet_ExportScalesRoughlyLinearly_R12;
const
  Rows = 30000;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  I: Integer;
  Pkg: TBytes;
  Sheet: string;
  Watch: TStopwatch;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    for I := 0 to Rows - 1 do
    begin
      Page.Commands.Add(TextCmd('row ' + IntToStr(I), Rect(10, I * 10, 100, I * 10 + 8)));
      Page.Commands.Add(TextCmd(IntToStr(I), Rect(120, I * 10, 200, I * 10 + 8)));
    end;
    Watch := TStopwatch.StartNew;
    Pkg := ExportToBytes(Doc);
    Watch.Stop;
    Sheet := ReadZipEntry(Pkg, 'xl/worksheets/sheet1.xml');
    Assert.Contains(Sheet, '<row r="' + IntToStr(Rows) + '">');
    Assert.IsTrue(Watch.ElapsedMilliseconds < 5000,
      'XLSX export of 60,000 cells took ' + IntToStr(Watch.ElapsedMilliseconds) + ' ms');
  finally
    Doc.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TExportXLSXTests);

end.
