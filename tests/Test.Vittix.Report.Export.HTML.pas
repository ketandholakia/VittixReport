unit Test.Vittix.Report.Export.HTML;

{
  Phase 4I-2: HTML export hardening tests.

  Covers the two confirmed defects (font-name HTML attribute escaping and
  file:/// URI percent-encoding) plus pinned image-failure behavior and
  normal-output sanity.  Documents are built in memory and exported to a
  stream — no regression baselines, no runner, no machine-specific paths.
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.HTML;

type
  [TestFixture]
  TExportHTMLTests = class
  private
    function TextDoc(const AFontName, AText: string): string;
    function ImageDoc(const ASource: string): string;
  public
    [Test] procedure Test_FontName_Hostile_IsEscaped;
    [Test] procedure Test_FontName_Apostrophe_CssEscaped_R13;
    [Test] procedure Test_FontName_Normal_Unchanged;
    [Test] procedure Test_FileURI_SpecialCharacters_Encoded;
    [Test] procedure Test_UnicodeFileName_PercentEncoded;
    [Test] procedure Test_MissingImage_FallsBackToFileURI;
    [Test] procedure Test_InvalidPNG_DataURIPinned;
    [Test] procedure Test_NormalOutput_StructurallyValid;
    [Test] procedure Test_EllipseCommand_VectorRepresentation;
    [Test] procedure Test_TextVAlign_Center_HTML;
    [Test] procedure Test_TextVAlign_Bottom_HTML;
    [Test] procedure Test_TextVAlign_Top_NoFlex;
    [Test] procedure Test_TextVAlign_WordWrap_NoFlex;
    [Test] procedure Test_FailedFileExport_KeepsExistingTarget_R14;
    [Test] procedure Test_FailedFileExport_NoTargetCreated_R14;
    [Test] procedure Test_SuccessfulFileExport_ReplacesTarget_R14;
  end;

implementation

uses
  System.StrUtils,
  System.NetEncoding,
  System.IOUtils;

function TExportHTMLTests.TextDoc(const AFontName, AText: string): string;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportTextCommand;
  Ms: TStringStream;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Cmd := TReportExportTextCommand.Create;
    Cmd.Bounds := Rect(10, 10, 300, 40);
    Cmd.FontName := AFontName;
    Cmd.Text := AText;
    Page.Commands.Add(Cmd);

    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      Result := Ms.DataString;
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
  end;
end;

function TExportHTMLTests.ImageDoc(const ASource: string): string;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportImageCommand;
  Ms: TStringStream;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Cmd := TReportExportImageCommand.Create;
    Cmd.Bounds := Rect(10, 10, 200, 100);
    Cmd.Source := ASource;
    Page.Commands.Add(Cmd);

    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      Result := Ms.DataString;
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TExportHTMLTests.Test_FontName_Hostile_IsEscaped;
var
  HTML, FontName: string;
begin
  FontName := 'Arial "x" & <B>'';q';
  HTML := TextDoc(FontName, 'Hello');

  // The raw font name must not appear anywhere (a raw " would have
  // terminated the style attribute).
  Assert.IsFalse(ContainsText(HTML, FontName),
    'raw hostile font name leaked into the HTML');

  // HTML attribute escaping must be present for every dangerous character.
  Assert.Contains(HTML, '\22 ');
  Assert.Contains(HTML, '&amp;');
  Assert.Contains(HTML, '&lt;');
  Assert.Contains(HTML, '&gt;');
  // R-13: the apostrophe is CSS-escaped (\27) inside the font-family string.
  Assert.Contains(HTML, '\27 ');

  // The CSS font-family declaration stays syntactically contained inside
  // the style attribute.

  // Document structure around the attribute remains intact.
  Assert.Contains(HTML, '</div>');
  Assert.Contains(HTML, '</html>');
end;

procedure TExportHTMLTests.Test_FontName_Apostrophe_CssEscaped_R13;
var
  HTML: string;
begin
  // R-13: the browser decodes &#39; back to ' before parsing the CSS, so an
  // attribute-only escape lets the apostrophe terminate the font-family string.
  // The apostrophe must be CSS-escaped (\27) so it cannot close the string.
  HTML := TextDoc('O''Brien Sans', 'Hello');
  Assert.Contains(HTML, 'font-family:''O\27 Brien Sans'',sans-serif');
  Assert.IsFalse(ContainsText(HTML, 'O&#39;Brien'),
    'apostrophe reached the CSS string as an HTML entity (decoded to a raw quote)');
end;

procedure TExportHTMLTests.Test_FontName_Normal_Unchanged;
var
  HTML: string;
begin
  HTML := TextDoc('Segoe UI', 'Hello');
  // Normal font names (incl. a space) must be functionally unchanged.
  Assert.Contains(HTML, 'font-family:''Segoe UI'',sans-serif');
  Assert.Contains(HTML, 'Hello');
  Assert.Contains(HTML, '<!DOCTYPE html>');
end;

procedure TExportHTMLTests.Test_FileURI_SpecialCharacters_Encoded;
var
  HTML: string;
begin
  // Missing files exercise the file:/// fallback deterministically.
  HTML := ImageDoc('C:\report\My Image.png');
  Assert.Contains(HTML, 'My%20Image.png');
  Assert.Contains(HTML, 'file:///C:/report/');

  HTML := ImageDoc('C:\report\A#B.png');
  Assert.Contains(HTML, 'A%23B.png');
  Assert.IsFalse(ContainsText(HTML, 'A#B.png'), 'raw # truncates the URI');

  HTML := ImageDoc('C:\report\100%.png');
  Assert.Contains(HTML, '100%25.png');

  HTML := ImageDoc('C:\report\A?B.png');
  Assert.Contains(HTML, 'A%3FB.png');
end;

procedure TExportHTMLTests.Test_UnicodeFileName_PercentEncoded;
var
  HTML: string;
begin
  // UTF-8 bytes of the CJK characters must be percent-encoded.
  HTML := ImageDoc('C:\data\' + #$4E2D#$6587 + '.png');
  Assert.Contains(HTML, '%E4%B8%AD%E6%96%87.png');
end;

procedure TExportHTMLTests.Test_MissingImage_FallsBackToFileURI;
var
  HTML: string;
begin
  // Pin current best-effort behavior: a missing image must not raise and
  // must still produce the file:/// fallback reference.
  HTML := ImageDoc('C:\report\does_not_exist.png');
  Assert.Contains(HTML, 'file:///C:/report/does_not_exist.png');
  Assert.Contains(HTML, '<img class="vrt-img"');
end;

procedure TExportHTMLTests.Test_InvalidPNG_DataURIPinned;
var
  TmpDir: string;
  HTML: string;
  Fs: TFileStream;
begin
  // An existing .png file is base64-embedded regardless of pixel validity;
  // pin that behavior (TryGetBase64Image reads bytes, no decoding).
  TmpDir := TPath.Combine(TPath.GetTempPath, 'vittix_4i2_htmltest');
  TDirectory.CreateDirectory(TmpDir);
  try
    Fs := TFileStream.Create(TPath.Combine(TmpDir, 'corrupt.png'), fmCreate);
    try
      Fs.Size := 8; // 8 zero bytes: not a valid PNG, but readable
    finally
      Fs.Free;
    end;

    HTML := ImageDoc(TPath.Combine(TmpDir, 'corrupt.png'));
    Assert.Contains(HTML, 'data:image/png;base64,');
    Assert.IsFalse(ContainsText(HTML, 'file:///'),
      'existing .png must take the base64 path, not the file:/// fallback');
  finally
    TDirectory.Delete(TmpDir, True);
  end;
end;

procedure TExportHTMLTests.Test_NormalOutput_StructurallyValid;
var
  HTML: string;
begin
  HTML := TextDoc('Arial', 'Report output');
  Assert.Contains(HTML, '<!DOCTYPE html>');
  Assert.Contains(HTML, '<html>');
  Assert.Contains(HTML, '</html>');
  Assert.Contains(HTML, '<body>');
  Assert.Contains(HTML, '</body>');
  Assert.Contains(HTML, 'Report output');
  Assert.Contains(HTML, 'width: 793px; height: 1122px;');
end;

procedure TExportHTMLTests.Test_EllipseCommand_VectorRepresentation;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportEllipseCommand;
  Ms: TStringStream;
  HTML: string;
begin
  // In-memory document with a single ellipse command (fill + border).
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Cmd := TReportExportEllipseCommand.Create;
    Cmd.Bounds := Rect(20, 30, 220, 130);
    Cmd.HasFill := True;
    Cmd.FillColor := $000000FF;  // clRed -> #ff0000
    Cmd.HasBorder := True;
    Cmd.BorderColor := $00FF0000; // clBlue -> #0000ff
    Cmd.BorderWidth := 2;
    Page.Commands.Add(Cmd);

    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      HTML := Ms.DataString;

      // A real SVG ellipse element must be present (not just a div).
      Assert.Contains(HTML, '<ellipse cx="');
      Assert.Contains(HTML, 'cy="');
      // Geometry: bounds 200x100 -> rx=100, ry=50, offset by border padding.
      Assert.Contains(HTML, 'rx="100"');
      Assert.Contains(HTML, 'ry="50"');
      // Fill/border information is represented.
      Assert.Contains(HTML, 'fill="#ff0000"');
      Assert.Contains(HTML, 'stroke="#0000ff"');
      Assert.Contains(HTML, 'stroke-width="2"');
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
  end;
end;


{ Renders a single text command with the given alignment settings. }
function TextDocFull(AVAlign: TVerticalAlignment; AHAlign: TAlignment;
  AWordWrap: Boolean; const AText: string): string;
var
  Doc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportTextCommand;
  Ms: TStringStream;
begin
  Doc := TReportExportDocument.Create;
  try
    Page := Doc.AddPage(793, 1122);
    Cmd := TReportExportTextCommand.Create;
    Cmd.Bounds := Rect(10, 10, 300, 80);
    Cmd.Text := AText;
    Cmd.VAlign := AVAlign;
    Cmd.HAlign := AHAlign;
    Cmd.WordWrap := AWordWrap;
    Page.Commands.Add(Cmd);

    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      Result := Ms.DataString;
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TExportHTMLTests.Test_TextVAlign_Center_HTML;
var
  HTML: string;
begin
  HTML := TextDocFull(taVerticalCenter, taLeftJustify, False, 'Hello');
  Assert.Contains(HTML, 'display:flex');
  Assert.Contains(HTML, 'align-items:center');
  Assert.Contains(HTML, 'justify-content:flex-start');

  // Horizontal alignment is preserved alongside the flex vertical behavior.
  HTML := TextDocFull(taVerticalCenter, taCenter, False, 'Hello');
  Assert.Contains(HTML, 'justify-content:center');
  Assert.Contains(HTML, 'text-align:center');
  HTML := TextDocFull(taVerticalCenter, taRightJustify, False, 'Hello');
  Assert.Contains(HTML, 'justify-content:flex-end');
end;

procedure TExportHTMLTests.Test_TextVAlign_Bottom_HTML;
begin
  Assert.Contains(TextDocFull(taAlignBottom, taLeftJustify, False, 'Hi'),
    'align-items:flex-end');
end;

procedure TExportHTMLTests.Test_TextVAlign_Top_NoFlex;
var
  HTML: string;
begin
  HTML := TextDocFull(taAlignTop, taLeftJustify, False, 'Hi');
  Assert.IsFalse(ContainsText(HTML, 'display:flex'),
    'top-aligned single-line text must not become a flex container');
end;

procedure TExportHTMLTests.Test_TextVAlign_WordWrap_NoFlex;
var
  HTML: string;
begin
  // Word-wrap path must not receive the new vertical-alignment behavior,
  // mirroring preview semantics.
  HTML := TextDocFull(taVerticalCenter, taLeftJustify, True, 'some long wrapped text here');
  Assert.Contains(HTML, ' wrap');
  Assert.IsFalse(ContainsText(HTML, 'display:flex'),
    'wrapped text must not receive vertical-alignment flex behavior');
end;

procedure TExportHTMLTests.Test_FailedFileExport_KeepsExistingTarget_R14;
var
  Doc: TReportExportDocument;
  Dir, Target: string;
  Raised: Boolean;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'vittix_r14_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(Dir);
  try
    Target := TPath.Combine(Dir, 'out.html');
    TFile.WriteAllText(Target, 'ORIGINAL', TEncoding.UTF8);

    Doc := TReportExportDocument.Create;
    try
      Doc.AddPage(793, 1122);
      Doc.Pages.Add(nil); // forces a failure after the first page is written
      Raised := False;
      try
        TReportHTMLExporter.ExportDocument(Doc, Target);
      except
        Raised := True;
      end;
    finally
      Doc.Free;
    end;

    Assert.IsTrue(Raised, 'export of a corrupt document must raise');
    Assert.AreEqual('ORIGINAL', TFile.ReadAllText(Target, TEncoding.UTF8),
      'a failed export must leave the existing target untouched');
    Assert.AreEqual(1, Length(TDirectory.GetFiles(Dir)),
      'a failed export must not leave temp files behind');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TExportHTMLTests.Test_FailedFileExport_NoTargetCreated_R14;
var
  Doc: TReportExportDocument;
  Dir, Target: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'vittix_r14_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(Dir);
  try
    Target := TPath.Combine(Dir, 'new.html');
    Doc := TReportExportDocument.Create;
    try
      Doc.AddPage(793, 1122);
      Doc.Pages.Add(nil);
      try
        TReportHTMLExporter.ExportDocument(Doc, Target);
      except
        // expected
      end;
    finally
      Doc.Free;
    end;
    Assert.AreEqual(0, Length(TDirectory.GetFiles(Dir)),
      'a failed first-time export must leave no partial file');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TExportHTMLTests.Test_SuccessfulFileExport_ReplacesTarget_R14;
var
  Doc: TReportExportDocument;
  Dir, Target: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'vittix_r14_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(Dir);
  try
    Target := TPath.Combine(Dir, 'out.html');
    TFile.WriteAllText(Target, 'ORIGINAL', TEncoding.UTF8);
    Doc := TReportExportDocument.Create;
    try
      Doc.AddPage(793, 1122);
      TReportHTMLExporter.ExportDocument(Doc, Target);
    finally
      Doc.Free;
    end;
    Assert.Contains(TFile.ReadAllText(Target, TEncoding.UTF8), '<html',
      'successful export must replace the old content');
    Assert.AreEqual(1, Length(TDirectory.GetFiles(Dir)),
      'no temp file may remain after a successful export');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TExportHTMLTests);

end.
