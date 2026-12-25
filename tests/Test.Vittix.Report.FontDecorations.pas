unit Test.Vittix.Report.FontDecorations;

{
  Underline and strikeout of a text object: they must survive a save and
  appear in the PDF, HTML and Excel exports, as they do on the canvas.
}

interface

uses
  DUnitX.TestFramework,
  Vcl.Graphics,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TFontDecorationTests = class
  private
    function Document(AStyle: TFontStyles; const AText: string;
      AWithRun: Boolean = False): TReportExportDocument;
    // The y of every stroked line in the PDF, in drawing order.
    function StrokeYs(AStyle: TFontStyles; const AText: string;
      AWithRun: Boolean = False): TArray<Double>;
    function Html(AStyle: TFontStyles; AWithRun: Boolean): string;
    function XlsxPart(AStyle: TFontStyles; const AName: string;
      ATwoCells: Boolean = False): string;
  public
    [Test] procedure Test_Saved_AndReadBack;
    [Test] procedure Test_Saved_NothingWhenOff;
    [Test] procedure Test_Pdf_Underline_OneLinePerTextLine;
    [Test] procedure Test_Pdf_StrikeOut_SitsAboveUnderline;
    [Test] procedure Test_Pdf_NoDecoration_NoLine;
    [Test] procedure Test_Pdf_RichRun_StrikeOut;
    [Test] procedure Test_Html_Decorations;
    [Test] procedure Test_Xlsx_CellFont;
    [Test] procedure Test_Xlsx_RichRun_StrikeOut;
    [Test] procedure Test_Xlsx_NoDecoration_FontsUnchanged;
    [Test] procedure Test_Xlsx_ItalicOnly_CellFont;
    [Test] procedure Test_Xlsx_ItalicOnly_CellsShareOneFont;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Zip,
  System.IOUtils,
  System.RegularExpressions,
  System.Generics.Collections,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Serializer,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.Export.HTML,
  Vittix.Report.Export.XLSX,
  Test.Vittix.Report.PdfHelpers;

function TFontDecorationTests.Document(AStyle: TFontStyles; const AText: string;
  AWithRun: Boolean): TReportExportDocument;
var
  Cmd: TReportExportTextCommand;
  Runs: TArray<TReportExportTextRun>;
begin
  Result := TReportExportDocument.Create;
  Cmd := TReportExportTextCommand.Create;
  Cmd.Bounds := Rect(20, 20, 400, 120);
  Cmd.Text := AText;
  Cmd.FontName := 'Arial';
  Cmd.FontSize := 12;
  Cmd.FontColor := clBlack;
  Cmd.FontStyle := AStyle;
  Cmd.WordWrap := True;
  if AWithRun then
  begin
    SetLength(Runs, 1);
    Runs[0] := Default(TReportExportTextRun);
    Runs[0].Text := AText;
    Runs[0].FontName := 'Arial';
    Runs[0].FontSize := 12;
    Runs[0].FontColor := clBlack;
    Runs[0].FontStyle := AStyle;
    Cmd.Runs := Runs;
  end;
  Result.AddPage(600, 800).Commands.Add(Cmd);
end;

function TFontDecorationTests.StrokeYs(AStyle: TFontStyles;
  const AText: string; AWithRun: Boolean): TArray<Double>;
var
  Doc: TReportExportDocument;
  Stream: TBytesStream;
  Bytes: TBytes;
  M: TMatch;
begin
  Result := [];
  Doc := Document(AStyle, AText, AWithRun);
  Stream := TBytesStream.Create;
  try
    TReportVectorPDFExporter.ExportDocument(Doc, Stream);
    Bytes := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
    Doc.Free;
  end;
  for M in TRegEx.Matches(PdfExpandedText(Bytes),
    '[\d.]+ ([\d.]+) m\n[\d.]+ [\d.]+ l\nS\n') do
    Result := Result + [StrToFloat(M.Groups[1].Value, TFormatSettings.Invariant)];
end;

function TFontDecorationTests.Html(AStyle: TFontStyles; AWithRun: Boolean): string;
var
  Doc: TReportExportDocument;
  Stream: TStringStream;
begin
  Doc := Document(AStyle, 'Total', AWithRun);
  Stream := TStringStream.Create('', TEncoding.UTF8);
  try
    TReportHTMLExporter.ExportDocument(Doc, Stream);
    Result := Stream.DataString;
  finally
    Stream.Free;
    Doc.Free;
  end;
end;

function TFontDecorationTests.XlsxPart(AStyle: TFontStyles;
  const AName: string; ATwoCells: Boolean): string;
var
  Doc: TReportExportDocument;
  FileName: string;
  Zip: TZipFile;
  Buffer: TBytes;
  Second: TReportExportTextCommand;
begin
  FileName := TPath.Combine(TPath.GetTempPath,
    'vittix_deco_' + TGUID.NewGuid.ToString + '.xlsx');
  Doc := Document(AStyle, 'Total', AName = 'xl/worksheets/sheet1.xml');
  if ATwoCells then
  begin
    Second := TReportExportTextCommand.Create;
    Second.Bounds := Rect(20, 200, 400, 300);
    Second.Text := 'Again';
    Second.FontName := 'Arial';
    Second.FontSize := 12;
    Second.FontColor := clBlack;
    Second.FontStyle := AStyle;
    Doc.Pages[0].Commands.Add(Second);
  end;
  Zip := TZipFile.Create;
  try
    TReportXLSXExporter.ExportToFile(Doc.Pages, FileName);
    Zip.Open(FileName, zmRead);
    Zip.Read(AName, Buffer);
    Result := TEncoding.UTF8.GetString(Buffer);
  finally
    Zip.Free;
    Doc.Free;
    if TFile.Exists(FileName) then
      TFile.Delete(FileName);
  end;
end;

procedure TFontDecorationTests.Test_Saved_AndReadBack;
var
  Model, Loaded: TReportModel;
  Band: TReportBand;
  Obj: TReportTextObject;
begin
  Model := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Model.Objects.Add(Band);
    Obj := TReportTextObject.Create;
    Obj.Font.Style := [fsUnderline, fsStrikeOut];
    Band.Children.Add(Obj);
    Loaded := TReportSerializer.CloneReport(Model);
    try
      Obj := TReportBand(Loaded.Objects[0]).Children[0] as TReportTextObject;
      Assert.IsTrue(fsUnderline in Obj.Font.Style, 'underline');
      Assert.IsTrue(fsStrikeOut in Obj.Font.Style, 'strikeout');
    finally
      Loaded.Free;
    end;
  finally
    Model.Free;
  end;
end;

procedure TFontDecorationTests.Test_Saved_NothingWhenOff;
var
  Model: TReportModel;
  Band: TReportBand;
  JSON: string;
begin
  Model := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Model.Objects.Add(Band);
    Band.Children.Add(TReportTextObject.Create);
    JSON := TReportSerializer.SaveToJSON(Model);
    Assert.IsFalse(JSON.Contains('FontUnderline'));
    Assert.IsFalse(JSON.Contains('FontStrikeOut'));
  finally
    Model.Free;
  end;
end;

procedure TFontDecorationTests.Test_Pdf_Underline_OneLinePerTextLine;
begin
  Assert.AreEqual(1, Integer(Length(StrokeYs([fsUnderline], 'Total'))));
  Assert.AreEqual(2, Integer(Length(StrokeYs([fsUnderline], 'One'#13#10'Two'))));
end;

procedure TFontDecorationTests.Test_Pdf_StrikeOut_SitsAboveUnderline;
var
  Ys: TArray<Double>;
begin
  Ys := StrokeYs([fsUnderline, fsStrikeOut], 'Total');
  Assert.AreEqual(2, Integer(Length(Ys)));
  // PDF y grows upwards.
  Assert.IsTrue(Ys[1] > Ys[0], 'underline first, strikeout above it');
  Assert.AreEqual(1, Integer(Length(StrokeYs([fsStrikeOut], 'Total'))));
end;

procedure TFontDecorationTests.Test_Pdf_NoDecoration_NoLine;
begin
  Assert.AreEqual(0, Integer(Length(StrokeYs([fsBold], 'Total'))));
end;

procedure TFontDecorationTests.Test_Pdf_RichRun_StrikeOut;
begin
  Assert.AreEqual(1, Integer(Length(StrokeYs([fsStrikeOut], 'Total', True))));
end;

procedure TFontDecorationTests.Test_Html_Decorations;
begin
  Assert.IsTrue(Html([fsStrikeOut], False).Contains('text-decoration:line-through;'));
  Assert.IsTrue(Html([fsUnderline, fsStrikeOut], False)
    .Contains('text-decoration:underline line-through;'));
  Assert.IsTrue(Html([fsStrikeOut], True)
    .Contains('text-decoration:line-through; '), 'rich run');
  Assert.IsTrue(Html([], False).Contains('text-decoration:none;'));
end;

procedure TFontDecorationTests.Test_Xlsx_CellFont;
var
  Styles: string;
begin
  // A cell without rich runs takes its font from styles.xml.
  Styles := XlsxPart([fsUnderline, fsStrikeOut], 'xl/styles.xml');
  Assert.IsTrue(Styles.Contains('<strike/><u/>'), Styles);
  Assert.IsTrue(Styles.Contains('<fonts count="4">'), Styles);
  Assert.IsTrue(Styles.Contains('fontId="3"'), Styles);
end;

procedure TFontDecorationTests.Test_Xlsx_RichRun_StrikeOut;
begin
  Assert.IsTrue(XlsxPart([fsStrikeOut], 'xl/worksheets/sheet1.xml')
    .Contains('<strike/>'));
end;

procedure TFontDecorationTests.Test_Xlsx_NoDecoration_FontsUnchanged;
begin
  Assert.IsTrue(XlsxPart([fsBold], 'xl/styles.xml').Contains('<fonts count="3">'));
end;

procedure TFontDecorationTests.Test_Xlsx_ItalicOnly_CellFont;
var
  Styles: string;
begin
  Styles := XlsxPart([fsItalic], 'xl/styles.xml');
  Assert.IsTrue(Styles.Contains('<font><i/><sz'), Styles);
  Assert.IsTrue(Styles.Contains('fontId="3"'), Styles);
  Assert.IsTrue(XlsxPart([fsBold, fsItalic], 'xl/styles.xml')
    .Contains('<fonts count="3">'), 'bold italic keeps the built-in font');
end;

procedure TFontDecorationTests.Test_Xlsx_ItalicOnly_CellsShareOneFont;
var
  Styles: string;
begin
  Styles := XlsxPart([fsItalic], 'xl/styles.xml', True);
  Assert.IsTrue(Styles.Contains('<fonts count="4">'), Styles);
end;

initialization
  TDUnitX.RegisterTestFixture(TFontDecorationTests);

end.
