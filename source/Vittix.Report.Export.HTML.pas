unit Vittix.Report.Export.HTML;

interface

uses
  Classes,
  SysUtils,
  Generics.Collections,
  Graphics,
  Vittix.Report.Export.Commands;

type
  TReportHTMLExporter = class
  public
    class procedure ExportDocument(ADocument: TReportExportDocument; const AFileName: string); overload;
    class procedure ExportDocument(ADocument: TReportExportDocument; AStream: TStream); overload;
  end;

implementation

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
  System.NetEncoding,
  System.IOUtils,
  StrUtils,
  Math,
{$IFDEF FPC}
  Vittix.Compat,
  Vittix.Compat.Graphics;
{$ELSE}
  jpeg,
  pngimage;
{$ENDIF}

function ColorToHTML(AColor: TColor): string;
var
  RGBColor: Longint;
begin
  RGBColor := ColorToRGB(AColor);
  Result := Format('#%.2x%.2x%.2x', [GetRValue(RGBColor), GetGValue(RGBColor), GetBValue(RGBColor)]);
end;

function TryGetBase64Image(const ASource: string; out ABase64Data: string): Boolean;
var
  Ext: string;
  Fs: TFileStream;
  Ss: TStringStream;
  MimeType: string;
begin
  Result := False;
  if not TFile.Exists(ASource) then Exit;
  Ext := LowerCase(ExtractFileExt(ASource));
  if (Ext = '.jpg') or (Ext = '.jpeg') then MimeType := 'image/jpeg'
  else if Ext = '.png' then MimeType := 'image/png'
  else if Ext = '.gif' then MimeType := 'image/gif'
  else if Ext = '.bmp' then MimeType := 'image/bmp'
  else Exit; // Not supported directly or needs conversion

  try
    Fs := TFileStream.Create(ASource, fmOpenRead or fmShareDenyNone);
    try
      Ss := TStringStream.Create('', TEncoding.ASCII);
      try
        TNetEncoding.Base64.Encode(Fs, Ss);
        ABase64Data := 'data:' + MimeType + ';base64,' + Ss.DataString;
        Result := True;
      finally
        Ss.Free;
      end;
    finally
      Fs.Free;
    end;
  except
    // ignore
  end;
end;

{ Builds the data-URI for a command's in-memory image bytes (embedded /
  BLOB-sourced images carry Bytes and no temp file).  The MIME type comes
  from the command's SourceFormat hint, falling back to a magic-byte sniff.
  Unsupported formats return False so the Source/file-URI fallback runs. }
function TryGetBase64ImageBytes(const AFormat: string; const ABytes: TBytes;
  out ABase64Data: string): Boolean;
var
  Fmt: string;
  MimeType: string;
begin
  Result := False;
  if Length(ABytes) = 0 then
    Exit;

  Fmt := LowerCase(AFormat);
  if Fmt = '' then
  begin
    if (Length(ABytes) >= 4) and (ABytes[0] = $89) and (ABytes[1] = $50) and
       (ABytes[2] = $4E) and (ABytes[3] = $47) then
      Fmt := 'png'
    else if (Length(ABytes) >= 3) and (ABytes[0] = $FF) and (ABytes[1] = $D8) and
            (ABytes[2] = $FF) then
      Fmt := 'jpeg'
    else if (Length(ABytes) >= 4) and (ABytes[0] = Ord('G')) and
            (ABytes[1] = Ord('I')) and (ABytes[2] = Ord('F')) and
            (ABytes[3] = Ord('8')) then
      Fmt := 'gif'
    else if (Length(ABytes) >= 2) and (ABytes[0] = Ord('B')) and
            (ABytes[1] = Ord('M')) then
      Fmt := 'bmp';
  end;

  if (Fmt = 'jpg') or (Fmt = 'jpeg') then MimeType := 'image/jpeg'
  else if Fmt = 'png' then MimeType := 'image/png'
  else if Fmt = 'gif' then MimeType := 'image/gif'
  else if Fmt = 'bmp' then MimeType := 'image/bmp'
  else Exit;

  try
    ABase64Data := 'data:' + MimeType + ';base64,' +
      TNetEncoding.Base64.EncodeBytesToString(ABytes);
    Result := True;
  except
    // ignore
  end;
end;

function PathToFileURI(const APath: string): string;
{
  Converts a filesystem path to a properly percent-encoded file:/// URI.
  RFC 3986 unreserved characters (A-Z a-z 0-9 - . _ ~) plus the path
  separators '/' and the drive-letter ':' are kept literal; every other
  byte of the UTF-8 representation is percent-encoded, so spaces, '#',
  '%', '?' and non-ASCII filenames produce correct URIs.  The result is
  NOT yet HTML-escaped — callers must escape it again when placing it
  inside a quoted HTML attribute.
}
const
  SafeBytes = [Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('0')..Ord('9'),
    Ord('-'), Ord('.'), Ord('_'), Ord('~'), Ord('/'), Ord(':')];
var
  PathBytes: TBytes;
  B: Byte;
begin
  Result := 'file:///';
  PathBytes := TEncoding.UTF8.GetBytes(StringReplace(APath, '\', '/', [rfReplaceAll]));
  for B in PathBytes do
  begin
    if Byte(B) in SafeBytes then
      Result := Result + Chr(B)
    else
      Result := Result + '%' + IntToHex(B, 2);
  end;
end;

function EscapeHTMLAttr(const S: string): string;
{
  Escapes S for safe inclusion inside a double-quoted HTML attribute.
  TNetEncoding.HTML.Encode covers & < > but leaves quote characters
  untouched, which is insufficient for attribute context — quotes would
  terminate the attribute (and, inside style values, the CSS string).
}
begin
  Result := TNetEncoding.HTML.Encode(S);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

function CssStringEscape(const S: string): string;
{
  Escapes S for use inside a single-quoted CSS string (R-13). The HTML
  attribute escape alone is not enough: the browser decodes &#39; back to a
  raw quote before the CSS parser runs, which would close the string. Quote,
  backslash and control characters are emitted as CSS hex escapes instead.
}
var
  C: Char;
begin
  Result := '';
  for C in S do
    if (C = '''') or (C = '"') or (C = '\') or (Ord(C) < $20) then
      Result := Result + '\' + IntToHex(Ord(C), 2) + ' '
    else
      Result := Result + C;
end;

function CssTextDecoration(AStyle: TFontStyles): string;
begin
  Result := '';
  if fsUnderline in AStyle then
    Result := 'underline';
  if fsStrikeOut in AStyle then
    Result := Trim(Result + ' line-through');
  if Result = '' then
    Result := 'none';
end;

function EscapeHTMLText(const S: string): string;
begin
  Result := TNetEncoding.HTML.Encode(S);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

type
  { The write step for WriteAtomic. }
  THTMLFileWrite = class
    Document: TReportExportDocument;
    procedure Save(AStream: TStream);
  end;

procedure THTMLFileWrite.Save(AStream: TStream);
begin
  TReportHTMLExporter.ExportDocument(Document, AStream);
end;

class procedure TReportHTMLExporter.ExportDocument(ADocument: TReportExportDocument; const AFileName: string);
var
  Writer: THTMLFileWrite;
begin
  // R-14: temp file + swap, so a failed export never truncates/leaves a
  // partial target.
  Writer := THTMLFileWrite.Create;
  try
    Writer.Document := ADocument;
    TReportExportFileWriter.WriteAtomic(AFileName, Writer.Save);
  finally
    Writer.Free;
  end;
end;

class procedure TReportHTMLExporter.ExportDocument(ADocument: TReportExportDocument; AStream: TStream);
var
  Writer: TStreamWriter;
  PageIdx: Integer;
  Page: TReportExportPage;
  CmdIdx: Integer;
  Command: TReportExportCommand;
  TextCmd: TReportExportTextCommand;
  LineCmd: TReportExportLineCommand;
  RectCmd: TReportExportRectangleCommand;
  FillCmd: TReportExportFillRectangleCommand;
  EllipseCmd: TReportExportEllipseCommand;
  ImageCmd: TReportExportImageCommand;

  AlignStr: string;
  FlexRowStr: string;
  FontStyleStr: string;
  FontWeightStr: string;
  FontDecorationStr: string;
  Base64Img: string;
  PageCountStr: string;
  Run: TReportExportTextRun;
  RunFontName: string;
  RunFontSize: Integer;
  RunFontStyle: TFontStyles;
  RunFontColor: TColor;
  SpanStyle: string;
  FSI: string;
  FSW: string;
  EncodedText: string;
  MinX: Integer;
  MinY: Integer;
  W: Integer;
  H: Integer;
  Pad: Integer;
  Ex: Integer;
  Ey: Integer;
  Ew: Integer;
  Eh: Integer;
  EPad: Integer;
  EStroke: string;
  EFill: string;
  ImgSrc: string;
begin
  PageCountStr := '';
  if Assigned(ADocument) then
    PageCountStr := Format(' (%d page%s)', [ADocument.Pages.Count,
      IfThen(ADocument.Pages.Count = 1, '', 's')]);

  Writer := TStreamWriter.Create(AStream, TEncoding.UTF8);
  try
    Writer.WriteLine('<!DOCTYPE html>');
    Writer.WriteLine('<html>');
    Writer.WriteLine('<head>');
    Writer.WriteLine('<meta charset="utf-8">');
    Writer.WriteLine('<title>VittixReport Export' + PageCountStr + '</title>');
    Writer.WriteLine('<style>');
    Writer.WriteLine('  body { background: #e0e0e0; margin: 0; padding: 20px 0; display: flex; flex-direction: column; align-items: center; }');
    Writer.WriteLine('  .vrt-page { position: relative; background: white; margin-bottom: 20px; box-shadow: 0 0 10px rgba(0,0,0,0.2); overflow: hidden; page-break-after: always; }');
    Writer.WriteLine('  .vrt-text { position: absolute; box-sizing: border-box; overflow: hidden; white-space: nowrap; }');
    Writer.WriteLine('  .vrt-text.wrap { white-space: normal; word-wrap: break-word; }');
    Writer.WriteLine('  .vrt-rect { position: absolute; box-sizing: border-box; }');
    Writer.WriteLine('  .vrt-fill { position: absolute; box-sizing: border-box; }');
    Writer.WriteLine('  .vrt-line { position: absolute; pointer-events: none; }');
    Writer.WriteLine('  .vrt-ellipse { position: absolute; pointer-events: none; }');
    Writer.WriteLine('  .vrt-img { position: absolute; }');
    Writer.WriteLine('  @media print {');
    Writer.WriteLine('    body { background: white; margin: 0; padding: 0; display: block; }');
    Writer.WriteLine('    .vrt-page { box-shadow: none; margin: 0; }');
    Writer.WriteLine('  }');
    Writer.WriteLine('</style>');
    Writer.WriteLine('</head>');
    Writer.WriteLine('<body>');

    if Assigned(ADocument) then
    begin
      for PageIdx := 0 to ADocument.Pages.Count - 1 do
      begin
        Page := ADocument.Pages[PageIdx];
        Writer.WriteLine(Format('<div class="vrt-page" style="width: %dpx; height: %dpx;">', [Page.Width, Page.Height]));
        
        for CmdIdx := 0 to Page.Commands.Count - 1 do
        begin
          Command := Page.Commands[CmdIdx];
          case Command.Kind of
            eckText:
              begin
                TextCmd := TReportExportTextCommand(Command);
                AlignStr := 'left';
                if TextCmd.HAlign = taRightJustify then AlignStr := 'right'
                else if TextCmd.HAlign = taCenter then AlignStr := 'center';

                // Single-line (non-wrapped) text honors the object's vertical
                // alignment via a flex container (mirrors preview).  Wrapped
                // text is left untouched: preview treats wrap as top-aligned.
                FlexRowStr := '';
                if not TextCmd.WordWrap then
                begin
                  case TextCmd.VAlign of
                    taVerticalCenter: FlexRowStr := ' display:flex; align-items:center;';
                    taAlignBottom:    FlexRowStr := ' display:flex; align-items:flex-end;';
                  end;
                  if FlexRowStr <> '' then
                  begin
                    if TextCmd.HAlign = taRightJustify then
                      FlexRowStr := FlexRowStr + ' justify-content:flex-end;'
                    else if TextCmd.HAlign = taCenter then
                      FlexRowStr := FlexRowStr + ' justify-content:center;'
                    else
                      FlexRowStr := FlexRowStr + ' justify-content:flex-start;';
                  end;
                end;

                FontStyleStr := 'normal';
                if fsItalic in TextCmd.FontStyle then FontStyleStr := 'italic';

                FontWeightStr := 'normal';
                if fsBold in TextCmd.FontStyle then FontWeightStr := 'bold';

                FontDecorationStr := CssTextDecoration(TextCmd.FontStyle);

                Writer.Write(Format('<div class="vrt-text%s" style="left:%dpx; top:%dpx; width:%dpx; height:%dpx;%s ',
                  [IfThen(TextCmd.WordWrap, ' wrap', ''), TextCmd.Bounds.Left, TextCmd.Bounds.Top, TextCmd.Bounds.Width, TextCmd.Bounds.Height, FlexRowStr]));
                Writer.Write(Format('font-family:''%s'',sans-serif; font-size:%dpt; color:%s; text-align:%s; font-style:%s; font-weight:%s; text-decoration:%s;">',
                  [EscapeHTMLAttr(CssStringEscape(TextCmd.FontName)), TextCmd.FontSize, ColorToHTML(TextCmd.FontColor), AlignStr, FontStyleStr, FontWeightStr, FontDecorationStr]));

                if Length(TextCmd.Runs) > 0 then
                begin
                  for Run in TextCmd.Runs do
                  begin
                    if Run.IsBreak then
                    begin
                      Writer.Write('<br>');
                      Continue;
                    end;

                    RunFontName := Run.FontName;
                    if RunFontName = '' then RunFontName := TextCmd.FontName;
                    RunFontSize := Run.FontSize;
                    if RunFontSize <= 0 then RunFontSize := TextCmd.FontSize;
                    RunFontStyle := Run.FontStyle;
                    RunFontColor := Run.FontColor;
                    if RunFontColor = clNone then RunFontColor := TextCmd.FontColor;

                    SpanStyle := 'font-family:''' + EscapeHTMLAttr(CssStringEscape(RunFontName)) + ''',sans-serif; ';
                    SpanStyle := SpanStyle + 'font-size:' + IntToStr(RunFontSize) + 'pt; ';
                    SpanStyle := SpanStyle + 'color:' + ColorToHTML(RunFontColor) + '; ';

                    FSI := 'normal';
                    if fsItalic in RunFontStyle then FSI := 'italic';
                    SpanStyle := SpanStyle + 'font-style:' + FSI + '; ';

                    FSW := 'normal';
                    if fsBold in RunFontStyle then FSW := 'bold';
                    SpanStyle := SpanStyle + 'font-weight:' + FSW + '; ';

                    SpanStyle := SpanStyle + 'text-decoration:' +
                      CssTextDecoration(RunFontStyle) + '; ';

                    Writer.Write('<span style="' + SpanStyle + '">');
                    Writer.Write(EscapeHTMLText(Run.Text));
                    Writer.Write('</span>');
                  end;
                end
                else
                begin
                  EncodedText := EscapeHTMLText(TextCmd.Text);

                  if TextCmd.WordWrap or (Pos(#13, EncodedText) > 0) or (Pos(#10, EncodedText) > 0) then
                  begin
                    EncodedText := StringReplace(EncodedText, #13#10, '<br>', [rfReplaceAll]);
                    EncodedText := StringReplace(EncodedText, #13, '<br>', [rfReplaceAll]);
                    EncodedText := StringReplace(EncodedText, #10, '<br>', [rfReplaceAll]);
                  end;

                  Writer.Write(EncodedText);
                end;

                Writer.WriteLine('</div>');
              end;
              
            eckRectangle:
              begin
                RectCmd := TReportExportRectangleCommand(Command);
                Writer.WriteLine(Format('<div class="vrt-rect" style="left:%dpx; top:%dpx; width:%dpx; height:%dpx; border:%dpx solid %s;"></div>',
                  [RectCmd.Bounds.Left, RectCmd.Bounds.Top, RectCmd.Bounds.Width, RectCmd.Bounds.Height,
                   RectCmd.BorderWidth, ColorToHTML(RectCmd.BorderColor)]));
              end;
              
            eckFillRectangle:
              begin
                FillCmd := TReportExportFillRectangleCommand(Command);
                Writer.WriteLine(Format('<div class="vrt-fill" style="left:%dpx; top:%dpx; width:%dpx; height:%dpx; background-color:%s;"></div>',
                  [FillCmd.Bounds.Left, FillCmd.Bounds.Top, FillCmd.Bounds.Width, FillCmd.Bounds.Height,
                   ColorToHTML(FillCmd.FillColor)]));
              end;
              
            eckLine:
              begin
                LineCmd := TReportExportLineCommand(Command);
                MinX := Min(LineCmd.X1, LineCmd.X2);
                MinY := Min(LineCmd.Y1, LineCmd.Y2);
                W := Abs(LineCmd.X2 - LineCmd.X1);
                H := Abs(LineCmd.Y2 - LineCmd.Y1);
                // padding for stroke width
                Pad := LineCmd.Width;
                Writer.WriteLine(Format('<svg class="vrt-line" style="left:%dpx; top:%dpx;" width="%d" height="%d">',
                  [MinX - Pad, MinY - Pad, W + Pad*2, H + Pad*2]));
                Writer.WriteLine(Format('  <line x1="%d" y1="%d" x2="%d" y2="%d" stroke="%s" stroke-width="%d" />',
                  [LineCmd.X1 - MinX + Pad, LineCmd.Y1 - MinY + Pad, 
                   LineCmd.X2 - MinX + Pad, LineCmd.Y2 - MinY + Pad, 
                   ColorToHTML(LineCmd.Color), LineCmd.Width]));
                Writer.WriteLine('</svg>');
              end;
              
            eckEllipse:
              begin
                EllipseCmd := TReportExportEllipseCommand(Command);
                Ex := EllipseCmd.Bounds.Left;
                Ey := EllipseCmd.Bounds.Top;
                Ew := EllipseCmd.Bounds.Width;
                Eh := EllipseCmd.Bounds.Height;
                // padding so the stroke is not clipped by the svg viewport
                EPad := EllipseCmd.BorderWidth;
                EStroke := 'none';
                if EllipseCmd.HasBorder then
                  EStroke := ColorToHTML(EllipseCmd.BorderColor);
                EFill := 'none';
                if EllipseCmd.HasFill then
                  EFill := ColorToHTML(EllipseCmd.FillColor);
                Writer.WriteLine(Format('<svg class="vrt-ellipse" style="left:%dpx; top:%dpx;" width="%d" height="%d">',
                  [Ex - EPad, Ey - EPad, Ew + EPad*2, Eh + EPad*2]));
                Writer.WriteLine(Format('  <ellipse cx="%d" cy="%d" rx="%d" ry="%d" fill="%s" stroke="%s" stroke-width="%d" />',
                  [Ew div 2 + EPad, Eh div 2 + EPad, Ew div 2, Eh div 2,
                   EFill, EStroke, EllipseCmd.BorderWidth]));
                Writer.WriteLine('</svg>');
              end;

            eckImage:
              begin
                ImageCmd := TReportExportImageCommand(Command);
                // In-memory bytes (embedded/BLOB images) first: no temp file
                // exists for them.
                if TryGetBase64ImageBytes(ImageCmd.SourceFormat, ImageCmd.Bytes, Base64Img) then
                  Writer.WriteLine(Format('<img class="vrt-img" style="left:%dpx; top:%dpx; width:%dpx; height:%dpx; object-fit:%s;" src="%s" />',
                    [ImageCmd.Bounds.Left, ImageCmd.Bounds.Top, ImageCmd.Bounds.Width, ImageCmd.Bounds.Height,
                     IfThen(ImageCmd.Stretch, 'fill', IfThen(ImageCmd.Proportional, 'contain', 'none')),
                     Base64Img]))
                // Try Base64 embedding from the file source
                else if TryGetBase64Image(ImageCmd.Source, Base64Img) then
                begin
                  Writer.WriteLine(Format('<img class="vrt-img" style="left:%dpx; top:%dpx; width:%dpx; height:%dpx; object-fit:%s;" src="%s" />',
                    [ImageCmd.Bounds.Left, ImageCmd.Bounds.Top, ImageCmd.Bounds.Width, ImageCmd.Bounds.Height,
                     IfThen(ImageCmd.Stretch, 'fill', IfThen(ImageCmd.Proportional, 'contain', 'none')),
                     Base64Img]));
                end
                else
                begin
                  // Fallback to absolute local file path if base64 fails
                  ImgSrc := EscapeHTMLAttr(PathToFileURI(ImageCmd.Source));
                  Writer.WriteLine(Format('<img class="vrt-img" style="left:%dpx; top:%dpx; width:%dpx; height:%dpx; object-fit:%s;" src="%s" />',
                    [ImageCmd.Bounds.Left, ImageCmd.Bounds.Top, ImageCmd.Bounds.Width, ImageCmd.Bounds.Height,
                     IfThen(ImageCmd.Stretch, 'fill', IfThen(ImageCmd.Proportional, 'contain', 'none')),
                     ImgSrc]));
                end;
              end;
          end;
        end;
        Writer.WriteLine('</div>');
      end;
    end;
    
    Writer.WriteLine('</body>');
    Writer.WriteLine('</html>');
  finally
    Writer.Free; // Flushes and frees
  end;
end;

end.
