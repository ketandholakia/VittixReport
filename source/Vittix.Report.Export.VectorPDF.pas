unit Vittix.Report.Export.VectorPDF;

interface

uses
  Classes,
  System.IOUtils,
  Math,
  StrUtils,
  SysUtils,
  Types,
{$IFDEF FPC}
  ZStream,
{$ELSE}
  ZLib,
{$ENDIF}
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
  Graphics,
{$IFDEF FPC}
  Vittix.Compat.Graphics,
{$ELSE}
  jpeg,
  pngimage,
  GIFImg,
{$ENDIF}
  Vittix.Report.Export.VectorPDF.SVG,
  Vittix.Report.Export.VectorPDF.EMF,
  Vittix.Report.Export.VectorPDF.Subset,
  Vittix.Report.Export.Commands;

type
  TScriptCache = Pointer;

  TScriptAnalysis = packed record
    Flags: Word;
    State: Word;
  end;
  PScriptAnalysis = ^TScriptAnalysis;

  TScriptItem = packed record
    iCharPos: Integer;
    a: TScriptAnalysis;
  end;
  PScriptItem = ^TScriptItem;

  TScriptVisAttr = Word;

  TGOffset = packed record
    du: Integer;
    dv: Integer;
  end;
  PGOffset = ^TGOffset;

  TPdfShapedGlyph = record
    GlyphId: Word;
    AdvancePx: Integer;
    OffsetXPx: Integer;
    OffsetYPx: Integer;
  end;

  TPdfShapedGlyphArray = TArray<TPdfShapedGlyph>;

  TPdfUnicodeFontResource = record
    ResourceName: AnsiString;
    Key: string;
    BaseFontName: AnsiString;
    FontName: string;
    FontStyle: TFontStyles;
    Type0ObjectNo: Integer;
    CIDFontObjectNo: Integer;
    DescriptorObjectNo: Integer;
    FontFileObjectNo: Integer;
    CIDToGIDMapObjectNo: Integer;
    ToUnicodeObjectNo: Integer;
    EmSquare: Integer;
    Ascent: Integer;
    Descent: Integer;
    CapHeight: Integer;
    ItalicAngle: Integer;
    Flags: Integer;
    FontBBoxLeft: Integer;
    FontBBoxBottom: Integer;
    FontBBoxRight: Integer;
    FontBBoxTop: Integer;
    FontFileBytes: TBytes;
    UsedGlyphIds: TArray<Word>;
    Widths1000: TArray<Integer>;
    UnicodeHexValues: TArray<AnsiString>;
  end;

  TPdfUnicodeFontResourceArray = TArray<TPdfUnicodeFontResource>;

{$IFDEF VITTIX_REPORT_TESTS}
  TReportPdfWriteHook = procedure(AStream: TStream);
  TReportPdfCommitHook = procedure(const ATarget, ATemp: string;
    AReplaceExisting: Boolean);
  TReportPdfTempReadyHook = procedure(const ATemp: string);
{$ENDIF}

  TReportVectorPDFExporter = class
  private
    { Internal commit step for ExportDocumentAtomic. }
    class procedure CommitFileAtomic(
      const ATempFile, AFileName, ABackupFile: string;
      AReplaceExisting: Boolean); static;
  public
    class procedure ExportDocument(
      ADocument: TReportExportDocument;
      const AFileName: string); overload; static;
    class procedure ExportDocument(
      ADocument: TReportExportDocument;
      AStream: TStream); overload; static;
    { Saves to a temporary file in the destination directory, then replaces
      AFileName only after the export has completed successfully. The caller
      is responsible for any overwrite confirmation. }
    class procedure ExportDocumentAtomic(
      ADocument: TReportExportDocument;
      const AFileName: string); static;
  end;

{$IFDEF VITTIX_REPORT_TESTS}
procedure SetReportVectorPdfTestHooks(AWriteHook: TReportPdfWriteHook;
  ACommitHook: TReportPdfCommitHook; ATempReadyHook: TReportPdfTempReadyHook);
{$ENDIF}

implementation

uses
{$IFDEF FPC}
  Vittix.Compat,
{$ELSE}
  Winapi.AclAPI,
  Winapi.AccCtrl,
{$ENDIF}
  Vittix.Report.Utils;

{$IFDEF VITTIX_REPORT_TESTS}
var
  GPdfWriteHook: TReportPdfWriteHook;
  GPdfCommitHook: TReportPdfCommitHook;
  GPdfTempReadyHook: TReportPdfTempReadyHook;

procedure SetReportVectorPdfTestHooks(AWriteHook: TReportPdfWriteHook;
  ACommitHook: TReportPdfCommitHook; ATempReadyHook: TReportPdfTempReadyHook);
begin
  GPdfWriteHook := AWriteHook;
  GPdfCommitHook := ACommitHook;
  GPdfTempReadyHook := ATempReadyHook;
end;
{$ENDIF}

function ScriptItemize(pwcInChars: PWideChar; cInChars: Integer; cMaxItems: Integer;
  const psControl: Pointer; const psState: Pointer; pItems: PScriptItem;
  pcItems: PInteger): HRESULT; stdcall; external 'usp10.dll' name 'ScriptItemize';
function ScriptShape(hdc: HDC; var psc: TScriptCache; pwcChars: PWideChar;
  cChars: Integer; cMaxGlyphs: Integer; psa: PScriptAnalysis; pwOutGlyphs: PWord;
  pwLogClust: PWord; psva: Pointer; pcGlyphs: PInteger): HRESULT; stdcall;
  external 'usp10.dll' name 'ScriptShape';
function ScriptPlace(hdc: HDC; var psc: TScriptCache; pwGlyphs: PWord;
  cGlyphs: Integer; psva: Pointer; psa: PScriptAnalysis; piAdvance: PInteger;
  pGoffset: PGOffset; pABC: PABC): HRESULT; stdcall; external 'usp10.dll' name 'ScriptPlace';
function ScriptFreeCache(var psc: TScriptCache): HRESULT; stdcall;
  external 'usp10.dll' name 'ScriptFreeCache';

const
  PDF_POINTS_PER_PIXEL = 72 / 96;
  PDF_XREF_EOL = #13#10;
  SCRIPT_ANALYSIS_RTL = $0400;
  ERROR_UNABLE_TO_MOVE_REPLACEMENT = 1176;
  ERROR_UNABLE_TO_MOVE_REPLACEMENT_2 = 1177;
  PROTECTED_DACL_SECURITY_INFORMATION = $80000000;

type
  // One embedded raster image, written as a PDF Image XObject (not an
  // inline BI/ID/EI image - see docs/archive/VectorPDF_DevelopmentPlan.md "M5.5").
  // ObjectNo is filled in during the numbering pass, after all pages'
  // content and image lists are known.
  TPdfImageXObject = record
    Name: AnsiString;      // Resource name used inside the page content stream, e.g. 'Im1'.
    ObjectNo: Integer;
    Width: Integer;
    Height: Integer;
    ColorSpace: AnsiString;
    BitsPerComponent: Integer;
    Filter: AnsiString;    // '/DCTDecode' (JPEG) or '/FlateDecode' (PNG, raw RGB).
    { Optional /Decode array text (e.g. ' /Decode [1 0 1 0 1 0 1 0]' for
      Adobe-inverted CMYK JPEGs); empty = no /Decode entry. }
    Decode: AnsiString;
    Bytes: TBytes;
    SMaskName: AnsiString;
    SMaskObjectNo: Integer;
    SMaskBytes: TBytes;
  end;
  TPdfImageXObjectArray = TArray<TPdfImageXObject>;

class procedure TReportVectorPDFExporter.ExportDocument(
  ADocument: TReportExportDocument;
  const AFileName: string);
var
  Stream: TFileStream;
begin
  if not Assigned(ADocument) then
    raise EArgumentNilException.Create('ADocument');
  if AFileName = '' then
    raise EArgumentException.Create('AFileName is required');

  Stream := TFileStream.Create(AFileName, Classes.fmCreate);
  try
    ExportDocument(ADocument, Stream);
  finally
    Stream.Free;
  end;
end;

class procedure TReportVectorPDFExporter.CommitFileAtomic(
  const ATempFile, AFileName, ABackupFile: string;
  AReplaceExisting: Boolean);
var
  ErrorCode: DWORD;
begin
  if not TFile.Exists(ATempFile) then
    raise EFileNotFoundException.Create('Temporary PDF not found: ' + ATempFile);
  if Trim(AFileName) = '' then
    raise EArgumentException.Create('AFileName is required');

{$IFDEF VITTIX_REPORT_TESTS}
  if Assigned(GPdfCommitHook) then
    GPdfCommitHook(AFileName, ATempFile, AReplaceExisting);
{$ENDIF}
  if AReplaceExisting then
  begin
    { ReplaceFile preserves the existing destination security descriptor.
      Do not ignore ACL merge errors. Keep a sibling backup for documented
      partial replacement recovery. }
    if not ReplaceFile(PChar(AFileName), PChar(ATempFile),
      PChar(ABackupFile), 0, nil, nil) then
    begin
      ErrorCode := GetLastError;
      if (ErrorCode = ERROR_UNABLE_TO_MOVE_REPLACEMENT_2) and
         TFile.Exists(ABackupFile) and not TFile.Exists(AFileName) then
        if not MoveFileEx(PChar(ABackupFile), PChar(AFileName), 0) then
          raise EOSError.CreateFmt(
            'PDF replacement failed (%d); original remains at "%s" but restoration to "%s" failed.',
            [ErrorCode, ABackupFile, AFileName]);
      RaiseLastOSError(ErrorCode);
    end;
  end
  else if not MoveFileEx(PChar(ATempFile), PChar(AFileName), 0) then
    { No REPLACE_EXISTING: do not overwrite a concurrently created file. }
    RaiseLastOSError;
end;

class procedure TReportVectorPDFExporter.ExportDocumentAtomic(
  ADocument: TReportExportDocument;
  const AFileName: string);
var
  DestFile, DestDir, TempFile, BackupFile: string;
  Guid: TGUID;
  TempHandle: THandle;
  TempStream: THandleStream;
  DestDacl: PACL;
  SecurityDescriptor: PSECURITY_DESCRIPTOR;
  SecurityError: DWORD;
  ReplaceExisting, KeepRecoveryFiles: Boolean;
begin
  if not Assigned(ADocument) then
    raise EArgumentNilException.Create('ADocument');
  if ADocument.Pages.Count = 0 then
    raise EArgumentException.Create('ADocument has no pages');
  if Trim(AFileName) = '' then
    raise EArgumentException.Create('AFileName is required');

  DestFile := TPath.GetFullPath(AFileName);
  DestDir := TPath.GetDirectoryName(DestFile);
  if not TDirectory.Exists(DestDir) then
    raise EArgumentException.Create(
      'Destination directory does not exist: ' + DestDir);

  ReplaceExisting := TFile.Exists(DestFile);
  KeepRecoveryFiles := False;
  repeat
    CreateGUID(Guid);
    TempFile := TPath.Combine(DestDir,
      '.' + TPath.GetFileName(DestFile) + '.' + GUIDToString(Guid) + '.tmp');
    BackupFile := TempFile + '.bak';
    TempHandle := CreateFile(PChar(TempFile), GENERIC_WRITE or WRITE_DAC, 0,
      nil, CREATE_NEW, FILE_ATTRIBUTE_TEMPORARY, 0);
    if TempHandle = INVALID_HANDLE_VALUE then
    begin
      SecurityError := GetLastError;
      if SecurityError <> ERROR_FILE_EXISTS then
        RaiseLastOSError(SecurityError);
    end;
  until TempHandle <> INVALID_HANDLE_VALUE;

  DestDacl := nil;
  SecurityDescriptor := nil;
  try
    try
      if ReplaceExisting then
      begin
        SecurityError := GetNamedSecurityInfo(PChar(DestFile), SE_FILE_OBJECT,
          DACL_SECURITY_INFORMATION, nil, nil, @DestDacl, nil,
          @SecurityDescriptor);
        if SecurityError <> ERROR_SUCCESS then
          RaiseLastOSError(SecurityError);
        { Apply the protected destination DACL while the sibling temp is
          empty and exclusively held, before writing any report content. }
        SecurityError := SetSecurityInfo(TempHandle, SE_FILE_OBJECT,
          DACL_SECURITY_INFORMATION or PROTECTED_DACL_SECURITY_INFORMATION,
          nil, nil, DestDacl, nil);
        if SecurityError <> ERROR_SUCCESS then
          RaiseLastOSError(SecurityError);
      end;

{$IFDEF VITTIX_REPORT_TESTS}
      if Assigned(GPdfTempReadyHook) then GPdfTempReadyHook(TempFile);
{$ENDIF}
      TempStream := THandleStream.Create(TempHandle);
      try
{$IFDEF VITTIX_REPORT_TESTS}
        if Assigned(GPdfWriteHook) then
          GPdfWriteHook(TempStream)
        else
{$ENDIF}
          ExportDocument(ADocument, TempStream);
        if not FlushFileBuffers(TempHandle) then
          RaiseLastOSError;
      finally
        TempStream.Free;
        CloseHandle(TempHandle);
        TempHandle := INVALID_HANDLE_VALUE;
      end;

      CommitFileAtomic(TempFile, DestFile, BackupFile, ReplaceExisting);
      if TFile.Exists(BackupFile) then
        try
          TFile.Delete(BackupFile);
        except
          { Retained backup has the original destination DACL. }
        end;
    except
      on E: Exception do
      begin
        if TempHandle <> INVALID_HANDLE_VALUE then
        begin
          CloseHandle(TempHandle);
          TempHandle := INVALID_HANDLE_VALUE;
        end;
        KeepRecoveryFiles := (E is EOSError) and
          ((EOSError(E).ErrorCode = ERROR_UNABLE_TO_MOVE_REPLACEMENT) or
           (EOSError(E).ErrorCode = ERROR_UNABLE_TO_MOVE_REPLACEMENT_2));
        if not KeepRecoveryFiles then
        begin
          if TFile.Exists(TempFile) then
            try
              TFile.Delete(TempFile);
            except
              // Do not hide the export/replacement failure.
            end;
          if TFile.Exists(BackupFile) then
            try
              TFile.Delete(BackupFile);
            except
              // The backup retains the original destination security.
            end;
        end;
        raise;
      end;
    end;
  finally
    if SecurityDescriptor <> nil then
      LocalFree(HLOCAL(SecurityDescriptor));
  end;
end;

{ ---- Document outline (bookmarks) planning ---------------------------------
  Pure: turns TReportExportDocument.Bookmarks into a validated tree so the
  writer only has to number and print it. Bookmarks whose page is out of range
  are dropped; levels are clamped so the tree is always valid (first item is
  level 1, and no item is deeper than one below its predecessor). }
type
  TPdfOutlineItem = record
    Title: string;
    PageIndex: Integer;
    Y: Integer;
    Parent, Prev, Next, First, Last: Integer;  // item indexes, -1 = none
    Count: Integer;                            // descendants, all open
  end;

{ Validates a hyperlink target and returns it as the body of a PDF literal
  string (without the parentheses). Only http, https and mailto links are
  accepted: report data can drive the value, so file:, javascript: and the
  like never become link actions. Non-ASCII and space are percent-encoded
  (UTF-8); parentheses and backslash are escaped. }
function PdfLinkUriLiteral(const AUri: string; out ALiteral: AnsiString): Boolean;
var
  S: string;
  Bytes: TBytes;
  B: Byte;
  I: Integer;
begin
  ALiteral := '';
  S := Trim(AUri);
  Result := False;
  if S = '' then Exit;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then Exit;
  if not (StartsText('http://', S) or StartsText('https://', S) or
          StartsText('mailto:', S)) then Exit;
  Bytes := TEncoding.UTF8.GetBytes(S);
  for B in Bytes do
    if (B <= $20) or (B >= $7F) then
      ALiteral := ALiteral + AnsiString(Format('%%%.2X', [B]))
    else if AnsiChar(B) in ['(', ')', '\'] then
      ALiteral := ALiteral + '\' + AnsiChar(B)
    else
      ALiteral := ALiteral + AnsiChar(B);
  Result := True;
end;

type
  TPdfLinkAnnot = record
    Bounds: TRect;
    Literal: AnsiString;
    ObjectNo: Integer;
  end;

function BuildPdfOutline(ADocument: TReportExportDocument): TArray<TPdfOutlineItem>;
var
  I, N, L, LastLevel, LastTop, P: Integer;
  B: TReportExportBookmark;
  Stack: TArray<Integer>;      // Stack[level-1] = item currently open at level
  LastChild: TArray<Integer>;  // per item: its last child so far
begin
  Result := nil;
  N := 0;
  LastLevel := 0;
  LastTop := -1;
  for I := 0 to ADocument.Bookmarks.Count - 1 do
  begin
    B := ADocument.Bookmarks[I];
    if (B.PageIndex < 0) or (B.PageIndex >= ADocument.Pages.Count) then
      Continue;
    L := B.Level;
    if L < 1 then L := 1;
    if L > LastLevel + 1 then L := LastLevel + 1;
    LastLevel := L;

    SetLength(Result, N + 1);
    SetLength(LastChild, N + 1);
    SetLength(Stack, L);
    Result[N].Title := B.Title;
    Result[N].PageIndex := B.PageIndex;
    Result[N].Y := B.Y;
    Result[N].Next := -1;
    Result[N].First := -1;
    Result[N].Last := -1;
    Result[N].Count := 0;
    LastChild[N] := -1;
    if L = 1 then
      Result[N].Parent := -1
    else
      Result[N].Parent := Stack[L - 2];
    Stack[L - 1] := N;

    // Sibling links: under the parent, or among the top-level items.
    P := Result[N].Parent;
    if P >= 0 then
    begin
      Result[N].Prev := LastChild[P];
      if LastChild[P] >= 0 then Result[LastChild[P]].Next := N
      else Result[P].First := N;
      LastChild[P] := N;
      Result[P].Last := N;
    end
    else
    begin
      Result[N].Prev := LastTop;
      if LastTop >= 0 then Result[LastTop].Next := N;
      LastTop := N;
    end;

    // Every ancestor counts this item as a descendant.
    while P >= 0 do
    begin
      Inc(Result[P].Count);
      P := Result[P].Parent;
    end;
    Inc(N);
  end;
end;

{ PDF text string: UTF-16BE with a byte-order mark, as a hex string. }
function PdfTextStringHex(const AText: string): AnsiString;
var
  I: Integer;
begin
  Result := '<FEFF';
  for I := 1 to Length(AText) do
    Result := Result + AnsiString(IntToHex(Ord(AText[I]), 4));
  Result := Result + '>';
end;

class procedure TReportVectorPDFExporter.ExportDocument(
  ADocument: TReportExportDocument;
  AStream: TStream);
var
  Offsets: TArray<Int64>;
  ObjectCount: Integer;
  I: Integer;
  PageIndex: Integer;
  NextObjNo: Integer;
  XRefOffset: Int64;
  Content: AnsiString;
  MeasureBmp: TBitmap;
  PageContents: TArray<AnsiString>;
  PageImages: TArray<TPdfImageXObjectArray>;
  PageObjNos: TArray<Integer>;
  PageContentObjNos: TArray<Integer>;
  Img: TPdfImageXObject;
  UnicodeFonts: TPdfUnicodeFontResourceArray;
  SubsetFontBytes: TBytes;
  Outline: TArray<TPdfOutlineItem>;
  OutlineRootObjNo: Integer;
  OutlineItemObjNo: Integer;   // object number of outline item 0
  PageLinks: TArray<TArray<TPdfLinkAnnot>>;
  LinkCmd: TReportExportCommand;
  LinkLiteral: AnsiString;
  LinkAnnot: TPdfLinkAnnot;

  procedure WriteAnsi(const S: AnsiString);
  begin
    if S <> '' then
      AStream.WriteBuffer(PAnsiChar(S)^, Length(S));
  end;

  procedure BeginObject(AObjectNo: Integer);
  begin
    Offsets[AObjectNo] := AStream.Position;
    WriteAnsi(AnsiString(IntToStr(AObjectNo) + ' 0 obj' + #10));
  end;

  procedure EndObject;
  begin
    WriteAnsi('endobj' + #10);
  end;

  function PdfNumber(AValue: Double): AnsiString;
  begin
    Result := AnsiString(StringReplace(
      FormatFloat('0.###', AValue * PDF_POINTS_PER_PIXEL),
      FormatSettings.DecimalSeparator,
      '.',
      []));
  end;

  function PdfPoints(AValue: Double): AnsiString;
  begin
    // AValue is already in typographical points (e.g. font size).
    // It must NOT receive the pixel-to-point (72/96) scaling.
    Result := AnsiString(StringReplace(
      FormatFloat('0.###', AValue),
      FormatSettings.DecimalSeparator,
      '.',
      []));
  end;

  function PdfColorNumber(AValue: Double): AnsiString;
  begin
    // Color operands are already normalized to the PDF range 0..1.  They are
    // not report coordinates and must not receive the pixel-to-point scale.
    Result := AnsiString(StringReplace(
      FormatFloat('0.###', AValue),
      FormatSettings.DecimalSeparator,
      '.',
      []));
  end;

  function PdfColor(AColor: TColor): AnsiString;
  var
    RGBColor: LongInt;
  begin
    RGBColor := ColorToRGB(AColor);
    Result :=
      PdfColorNumber(GetRValue(RGBColor) / 255) + ' ' +
      PdfColorNumber(GetGValue(RGBColor) / 255) + ' ' +
      PdfColorNumber(GetBValue(RGBColor) / 255);
  end;

  function PdfY(APage: TReportExportPage; AY: Integer): Double;
  begin
    Result := APage.Height - AY;
  end;

  { Maps one character accepted by SupportsPdfAnsiText to its WinAnsi
    (cp1252) byte.  The conversion is explicit so the emitted bytes never
    depend on the machine's system ANSI code page: the previous
    AnsiString(S) conversion went through the process default code page,
    degrading eacute/ldquo/rdquo on non-cp1252 systems and turning the
    accepted C1 forms $80..$9F into '?'. }
  function WinAnsiByteForChar(C: WideChar): AnsiChar;
  begin
    if Ord(C) <= $FF then
      Result := AnsiChar(Ord(C)) // ASCII + C1 passthrough + Latin-1
    else
      case Ord(C) of
        $20AC: Result := AnsiChar($80);
        $201A: Result := AnsiChar($82);
        $0192: Result := AnsiChar($83);
        $201E: Result := AnsiChar($84);
        $2026: Result := AnsiChar($85);
        $2020: Result := AnsiChar($86);
        $2021: Result := AnsiChar($87);
        $02C6: Result := AnsiChar($88);
        $2030: Result := AnsiChar($89);
        $0160: Result := AnsiChar($8A);
        $2039: Result := AnsiChar($8B);
        $0152: Result := AnsiChar($8C);
        $017D: Result := AnsiChar($8E);
        $2018: Result := AnsiChar($91);
        $2019: Result := AnsiChar($92);
        $201C: Result := AnsiChar($93);
        $201D: Result := AnsiChar($94);
        $2022: Result := AnsiChar($95);
        $2013: Result := AnsiChar($96);
        $2014: Result := AnsiChar($97);
        $02DC: Result := AnsiChar($98);
        $2122: Result := AnsiChar($99);
        $203A: Result := AnsiChar($9B);
        $0153: Result := AnsiChar($9C);
        $017E: Result := AnsiChar($9E);
        $0178: Result := AnsiChar($9F);
      else
        // Unreachable for callers gated by SupportsPdfAnsiText; keep a
        // visible replacement rather than silently dropping data.
        Result := '?';
      end;
  end;

  { DP-30 / M-14: maps the byte-stuffed C1 forms ($80..$9F positions that
    WinAnsi defines) to their canonical Unicode characters before shaping.
    Text produced from raw cp1252 bytes carries e.g. U+0093 for the ldquo
    byte; without this the character has no glyph (.notdef), shaping fails
    and the whole line falls back to Helvetica.  The mapping is 1:1 (each
    C1 codepoint maps to one BMP character), so character indices and
    clusters stay valid.  Undefined C1 positions are left untouched. }
  function NormalizeWinAnsiC1(const S: string): string;
  var
    I: Integer;
    C: WideChar;
  begin
    Result := S;
    for I := 1 to Length(Result) do
    begin
      C := Result[I];
      case Ord(C) of
        $80: Result[I] := WideChar($20AC);
        $82: Result[I] := WideChar($201A);
        $83: Result[I] := WideChar($0192);
        $84: Result[I] := WideChar($201E);
        $85: Result[I] := WideChar($2026);
        $86: Result[I] := WideChar($2020);
        $87: Result[I] := WideChar($2021);
        $88: Result[I] := WideChar($02C6);
        $89: Result[I] := WideChar($2030);
        $8A: Result[I] := WideChar($0160);
        $8B: Result[I] := WideChar($2039);
        $8C: Result[I] := WideChar($0152);
        $8E: Result[I] := WideChar($017D);
        $91: Result[I] := WideChar($2018);
        $92: Result[I] := WideChar($2019);
        $93: Result[I] := WideChar($201C);
        $94: Result[I] := WideChar($201D);
        $95: Result[I] := WideChar($2022);
        $96: Result[I] := WideChar($2013);
        $97: Result[I] := WideChar($2014);
        $98: Result[I] := WideChar($02DC);
        $99: Result[I] := WideChar($2122);
        $9B: Result[I] := WideChar($203A);
        $9C: Result[I] := WideChar($0153);
        $9E: Result[I] := WideChar($017E);
        $9F: Result[I] := WideChar($0178);
      end;
    end;
  end;

  function PdfText(const S: string): AnsiString;
  var
    I: Integer;
    Ch: AnsiChar;
  begin
    Result := '';
    for I := 1 to Length(S) do
    begin
      Ch := WinAnsiByteForChar(S[I]);
      case Ch of
        '(', ')', '\': Result := Result + '\' + Ch;
        #13, #10: Result := Result + ' ';
      else
        Result := Result + Ch;
      end;
    end;
  end;

  function SupportsPdfAnsiText(const S: string): Boolean;
  var
    I: Integer;
    C: WideChar;
  begin
    Result := True;
    if S = '' then
      Exit;

    for I := 1 to Length(S) do
    begin
      C := S[I];
      case Ord(C) of
        0..$7F, $A0..$FF:
          ;
        $80..$9F:
          case Ord(C) of
            $81, $8D, $8F, $90, $9D:
            begin
              Result := False;
              Exit;
            end;
          end;
        $20AC, $0192, $201A, $201E, $2026, $2020, $2021, $02C6,
        $2030, $2039, $0152, $017D, $2018, $2019, $201C, $201D,
        $2022, $2013, $2014, $02DC, $2122, $0160, $203A, $0153,
        $017E, $0178:
          ;
      else
        Result := False;
        Exit;
      end;
    end;
  end;

  procedure LogSkippedTextCommand(AText: TReportExportTextCommand; const AReason: string);
  var
    PreviewText: string;
  begin
    PreviewText := AText.Text.Replace(#13#10, ' ').Replace(#13, ' ').Replace(#10, ' ');
    if Length(PreviewText) > 80 then
      PreviewText := Copy(PreviewText, 1, 80) + '...';

    OutputDebugString(PChar(Format(
      'VectorPDF warning: skipped text command (%s) at [%d,%d,%d,%d]: "%s"',
      [AReason,
       AText.Bounds.Left,
       AText.Bounds.Top,
       AText.Bounds.Right,
       AText.Bounds.Bottom,
       PreviewText])));
  end;

  procedure LogRasterizedTextCommand(AText: TReportExportTextCommand; const AReason: string);
  var
    PreviewText: string;
  begin
    PreviewText := AText.Text.Replace(#13#10, ' ').Replace(#13, ' ').Replace(#10, ' ');
    if Length(PreviewText) > 80 then
      PreviewText := Copy(PreviewText, 1, 80) + '...';

    OutputDebugString(PChar(Format(
      'VectorPDF info: rasterized text command (%s) at [%d,%d,%d,%d]: "%s"',
      [AReason,
       AText.Bounds.Left,
       AText.Bounds.Top,
       AText.Bounds.Right,
       AText.Bounds.Bottom,
       PreviewText])));
  end;

  procedure SetMeasureFont(AText: TReportExportTextCommand);
  begin
    // Measurement uses the report's requested FontName so wrap points and
    // alignment match the GDI-rendered preview as closely as possible.
    // Since DP-30 the PDF draws through the embedded-font pipeline with the
    // same font; the built-in Helvetica variants (/F1../F4, PdfFontName)
    // remain only as the ANSI fallback when shaping/embedding fails.
    MeasureBmp.Canvas.Font.Name := AText.FontName;
    MeasureBmp.Canvas.Font.Size := AText.FontSize;
    MeasureBmp.Canvas.Font.Style := AText.FontStyle;
  end;

  function SanitizePdfFontName(const S: string): AnsiString;
  var
    Ch: Char;
  begin
    Result := '';
    for Ch in S do
      if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']) then
        Result := Result + AnsiChar(Ch)
      else
        Result := Result + '_';
    if Result = '' then
      Result := 'EmbeddedFont';
  end;

  function FindUnicodeFontIndex(const AFonts: TPdfUnicodeFontResourceArray;
    const AKey: string): Integer;
  begin
    for Result := 0 to High(AFonts) do
      if SameText(AFonts[Result].Key, AKey) then
        Exit;
    Result := -1;
  end;

  function UnicodeTextHex(const S: string): AnsiString;
  var
    I: Integer;
    CodeUnit: Word;
  begin
    Result := '';
    for I := 1 to Length(S) do
    begin
      CodeUnit := Ord(S[I]);
      Result := Result + AnsiString(IntToHex(CodeUnit, 4));
    end;
  end;

  procedure RegisterUnicodeGlyphInfo(var AFont: TPdfUnicodeFontResource;
    AGlyphId: Word; AWidth1000: Integer; const AUnicodeHex: AnsiString);
  var
    I: Integer;
  begin
    for I := 0 to High(AFont.UsedGlyphIds) do
      if AFont.UsedGlyphIds[I] = AGlyphId then
      begin
        AFont.Widths1000[I] := AWidth1000;
        if (AUnicodeHex <> '') and (AFont.UnicodeHexValues[I] = '') then
          AFont.UnicodeHexValues[I] := AUnicodeHex;
        Exit;
      end;

    SetLength(AFont.UsedGlyphIds, Length(AFont.UsedGlyphIds) + 1);
    SetLength(AFont.Widths1000, Length(AFont.Widths1000) + 1);
    SetLength(AFont.UnicodeHexValues, Length(AFont.UnicodeHexValues) + 1);
    AFont.UsedGlyphIds[High(AFont.UsedGlyphIds)] := AGlyphId;
    AFont.Widths1000[High(AFont.Widths1000)] := AWidth1000;
    AFont.UnicodeHexValues[High(AFont.UnicodeHexValues)] := AUnicodeHex;
  end;

  function TryGetSelectedTrueTypeFont(out AFontBytes: TBytes;
    out AOutlineMetrics: TOutlineTextmetricW): Boolean;
  var
    MetricsSize: UINT;
    MetricsBuffer: TBytes;
    Metrics: POutlineTextmetricW;
    FontDataSize: DWORD;
  begin
    Result := False;
    SetLength(AFontBytes, 0);
    FillChar(AOutlineMetrics, SizeOf(AOutlineMetrics), 0);

    SelectObject(MeasureBmp.Canvas.Handle, MeasureBmp.Canvas.Font.Handle);
    MetricsSize := GetOutlineTextMetricsW(MeasureBmp.Canvas.Handle, 0, nil);
    if MetricsSize = 0 then
      Exit;

    SetLength(MetricsBuffer, MetricsSize);
    Metrics := POutlineTextmetricW(@MetricsBuffer[0]);
    if GetOutlineTextMetricsW(MeasureBmp.Canvas.Handle, MetricsSize, Metrics) = 0 then
      Exit;
    if (Metrics.otmTextMetrics.tmPitchAndFamily and TMPF_TRUETYPE) = 0 then
      Exit;
    if (Metrics.otmfsType and $0002) <> 0 then
      Exit;

    FontDataSize := {$IFDEF FPC}GetFontDataTable{$ELSE}GetFontData{$ENDIF}(MeasureBmp.Canvas.Handle, 0, 0, nil, 0);
    if FontDataSize = GDI_ERROR then
      Exit;

    SetLength(AFontBytes, FontDataSize);
    if (FontDataSize > 0) and
       ({$IFDEF FPC}GetFontDataTable{$ELSE}GetFontData{$ENDIF}(MeasureBmp.Canvas.Handle, 0, 0, @AFontBytes[0], FontDataSize) = GDI_ERROR) then
      Exit;

    AOutlineMetrics := Metrics^;
    Result := Length(AFontBytes) > 0;
  end;

  function EnsureUnicodeFontResource(AText: TReportExportTextCommand;
    var AFonts: TPdfUnicodeFontResourceArray; out AFontIndex: Integer): Boolean;
  var
    Key: string;
    FontRes: TPdfUnicodeFontResource;
    Metrics: TOutlineTextmetricW;
    FontBytes: TBytes;
    Flags: Integer;
    FixedPitch: Boolean;
  begin
    Key := LowerCase(AText.FontName) + '|' +
      IntToStr(Ord(fsBold in AText.FontStyle)) + '|' +
      IntToStr(Ord(fsItalic in AText.FontStyle));
    AFontIndex := FindUnicodeFontIndex(AFonts, Key);
    if AFontIndex >= 0 then
      Exit(True);

    SetMeasureFont(AText);
    if not TryGetSelectedTrueTypeFont(FontBytes, Metrics) then
      Exit(False);

    FillChar(FontRes, SizeOf(FontRes), 0);
    FontRes.ResourceName := AnsiString('UF' + IntToStr(Length(AFonts) + 1));
    FontRes.Key := Key;
    FontRes.FontName := AText.FontName;
    FontRes.FontStyle := AText.FontStyle;
    FontRes.BaseFontName := SanitizePdfFontName(AText.FontName);
    if fsBold in AText.FontStyle then
      FontRes.BaseFontName := FontRes.BaseFontName + '-Bold';
    if fsItalic in AText.FontStyle then
      FontRes.BaseFontName := FontRes.BaseFontName + '-Italic';
    FontRes.EmSquare := Max(Integer(Metrics.otmEMSquare), 1);
    FontRes.Ascent := MulDiv(Integer(Metrics.otmAscent), 1000, FontRes.EmSquare);
    FontRes.Descent := -MulDiv(Integer(Metrics.otmDescent), 1000, FontRes.EmSquare);
    FontRes.CapHeight := MulDiv(Integer(Metrics.otmsCapEmHeight), 1000, FontRes.EmSquare);
    if FontRes.CapHeight = 0 then
      FontRes.CapHeight := FontRes.Ascent;
    FontRes.FontBBoxLeft := MulDiv(Metrics.otmrcFontBox.Left, 1000, FontRes.EmSquare);
    FontRes.FontBBoxBottom := MulDiv(Metrics.otmrcFontBox.Top, -1000, FontRes.EmSquare);
    FontRes.FontBBoxRight := MulDiv(Metrics.otmrcFontBox.Right, 1000, FontRes.EmSquare);
    FontRes.FontBBoxTop := MulDiv(Metrics.otmrcFontBox.Bottom, -1000, FontRes.EmSquare);
    FontRes.ItalicAngle := 0;
    if fsItalic in AText.FontStyle then
      FontRes.ItalicAngle := -12;
    FixedPitch := (Metrics.otmTextMetrics.tmPitchAndFamily and TMPF_FIXED_PITCH) = 0;
    Flags := 32;
    if FixedPitch then
      Flags := Flags or 1;
    if fsItalic in AText.FontStyle then
      Flags := Flags or 64;
    FontRes.Flags := Flags;
    FontRes.FontFileBytes := FontBytes;

    SetLength(AFonts, Length(AFonts) + 1);
    AFonts[High(AFonts)] := FontRes;
    AFontIndex := High(AFonts);
    Result := True;
  end;

  function TryShapeUnicodeTextLine(AText: TReportExportTextCommand;
    const ALineText: string; var AFonts: TPdfUnicodeFontResourceArray;
    out AFontResourceName: AnsiString; out AGlyphs: TPdfShapedGlyphArray;
    out ALineWidthPx: Integer): Boolean;
  const
    E_OUTOFMEMORY_HRESULT = HRESULT($8007000E);
  var
    FontIndex: Integer;
    ItemCount: Integer;
    Items: TArray<TScriptItem>;
    ItemIndex: Integer;
    RunStart: Integer;
    RunLength: Integer;
    ScriptCache: TScriptCache;
    GlyphCapacity: Integer;
    GlyphCount: Integer;
    GlyphIds: TArray<Word>;
    LogClusters: TArray<Word>;
    VisAttrs: TArray<TScriptVisAttr>;
    Advances: TArray<Integer>;
    Offsets: TArray<TGOffset>;
    RunGlyphsStart: Integer;
    GlyphIndex: Integer;
    CharIndex: Integer;
    ClusterStartGlyph: Integer;
    ClusterEndGlyph: Integer;
    ClusterCharCount: Integer;
    ABC: TABC;
    HR: HRESULT;
    Width1000: Integer;
    NormText: string;
  begin
    Result := False;
    AFontResourceName := '';
    SetLength(AGlyphs, 0);
    ALineWidthPx := 0;
    if ALineText = '' then
      Exit;

    // DP-30 / M-14: normalise byte-stuffed cp1252 C1 forms so they find real
    // glyphs; see NormalizeWinAnsiC1.
    NormText := NormalizeWinAnsiC1(ALineText);

    if not EnsureUnicodeFontResource(AText, AFonts, FontIndex) then
      Exit;

    SetMeasureFont(AText);
    SelectObject(MeasureBmp.Canvas.Handle, MeasureBmp.Canvas.Font.Handle);

    SetLength(Items, Length(NormText) + 1);
    ItemCount := 0;
    HR := ScriptItemize(PWideChar(NormText), Length(NormText), Length(Items),
      nil, nil, @Items[0], @ItemCount);
    if HR <> S_OK then
      Exit;

    ScriptCache := nil;
    try
      for ItemIndex := 0 to ItemCount - 1 do
      begin
        if (Items[ItemIndex].a.Flags and SCRIPT_ANALYSIS_RTL) <> 0 then
          Exit(False);

        RunStart := Items[ItemIndex].iCharPos;
        RunLength := Items[ItemIndex + 1].iCharPos - RunStart;
        if RunLength <= 0 then
          Continue;

        GlyphCapacity := Max(16, RunLength * 3 + 16);
        repeat
          SetLength(GlyphIds, GlyphCapacity);
          SetLength(LogClusters, RunLength);
          SetLength(VisAttrs, GlyphCapacity);
          GlyphCount := 0;
          HR := ScriptShape(
            MeasureBmp.Canvas.Handle,
            ScriptCache,
            PWideChar(NormText) + RunStart,
            RunLength,
            GlyphCapacity,
            @Items[ItemIndex].a,
            @GlyphIds[0],
            @LogClusters[0],
            @VisAttrs[0],
            @GlyphCount);
          if HR = E_OUTOFMEMORY_HRESULT then
            GlyphCapacity := GlyphCapacity * 2;
        until HR <> E_OUTOFMEMORY_HRESULT;

        if (HR <> S_OK) or (GlyphCount <= 0) then
          Exit;

        SetLength(Advances, GlyphCount);
        SetLength(Offsets, GlyphCount);
        HR := ScriptPlace(
          MeasureBmp.Canvas.Handle,
          ScriptCache,
          @GlyphIds[0],
          GlyphCount,
          @VisAttrs[0],
          @Items[ItemIndex].a,
          @Advances[0],
          @Offsets[0],
          @ABC);
        if HR <> S_OK then
          Exit;

        RunGlyphsStart := Length(AGlyphs);
        SetLength(AGlyphs, RunGlyphsStart + GlyphCount);
        for GlyphIndex := 0 to GlyphCount - 1 do
        begin
          if GlyphIds[GlyphIndex] = 0 then
            Exit(False);

          Width1000 := MulDiv(Advances[GlyphIndex], 750, Max(AText.FontSize, 1));
          RegisterUnicodeGlyphInfo(AFonts[FontIndex], GlyphIds[GlyphIndex], Width1000, '');

          AGlyphs[RunGlyphsStart + GlyphIndex].GlyphId := GlyphIds[GlyphIndex];
          AGlyphs[RunGlyphsStart + GlyphIndex].AdvancePx := Advances[GlyphIndex];
          AGlyphs[RunGlyphsStart + GlyphIndex].OffsetXPx := Offsets[GlyphIndex].du;
          AGlyphs[RunGlyphsStart + GlyphIndex].OffsetYPx := Offsets[GlyphIndex].dv;
          Inc(ALineWidthPx, Advances[GlyphIndex]);
        end;

        CharIndex := 0;
        while CharIndex < RunLength do
        begin
          ClusterStartGlyph := LogClusters[CharIndex];
          ClusterCharCount := 1;
          while (CharIndex + ClusterCharCount < RunLength) and
                (LogClusters[CharIndex + ClusterCharCount] = ClusterStartGlyph) do
            Inc(ClusterCharCount);

          ClusterEndGlyph := GlyphCount;
          for GlyphIndex := CharIndex + ClusterCharCount to RunLength - 1 do
            if LogClusters[GlyphIndex] <> ClusterStartGlyph then
            begin
              ClusterEndGlyph := LogClusters[GlyphIndex];
              Break;
            end;

          if (ClusterCharCount = 1) and ((ClusterEndGlyph - ClusterStartGlyph) = 1) then
            RegisterUnicodeGlyphInfo(
              AFonts[FontIndex],
              GlyphIds[ClusterStartGlyph],
              MulDiv(Advances[ClusterStartGlyph], 750, Max(AText.FontSize, 1)),
              UnicodeTextHex(Copy(NormText, RunStart + CharIndex + 1, 1)));

          Inc(CharIndex, ClusterCharCount);
        end;
      end;
    finally
      ScriptFreeCache(ScriptCache);
    end;

    AFontResourceName := AFonts[FontIndex].ResourceName;
    Result := Length(AGlyphs) > 0;
  end;

  // Greedy word-wrap using real font metrics. Hard line breaks in the
  // source text are preserved; a single word wider than AText.Bounds.Width
  // is not mid-word split (documented limitation, same as most simple
  // word-wrap implementations).
  function WrapTextLines(AText: TReportExportTextCommand): TArray<string>;
  var
    Paragraphs: TArray<string>;
    Para: string;
    Words: TArray<string>;
    Line, TestLine, W: string;
    MaxWidth: Integer;
    Lines: TStringList;
    LineIdx: Integer;
  begin
    if (not AText.WordWrap) or (AText.Bounds.Width <= 0) then
    begin
      SetLength(Result, 1);
      Result[0] := AText.Text;
      Exit;
    end;

    SetMeasureFont(AText);
    MaxWidth := AText.Bounds.Width;

    Lines := TStringList.Create;
    try
      Paragraphs := AText.Text.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
      for Para in Paragraphs do
      begin
        Words := Para.Split([' ']);
        Line := '';
        for W in Words do
        begin
          if Line = '' then
            TestLine := W
          else
            TestLine := Line + ' ' + W;

          if (MeasureBmp.Canvas.TextWidth(TestLine) > MaxWidth) and (Line <> '') then
          begin
            Lines.Add(Line);
            Line := W;
          end
          else
            Line := TestLine;
        end;
        Lines.Add(Line);
      end;

      SetLength(Result, Lines.Count);
      for LineIdx := 0 to Lines.Count - 1 do
        Result[LineIdx] := Lines[LineIdx];
    finally
      Lines.Free;
    end;
  end;

  function PdfTextX(AText: TReportExportTextCommand; const ALineText: string): Double;
  var
    LineWidth: Integer;
  begin
    Result := AText.Bounds.Left;
    if AText.HAlign = taLeftJustify then
      Exit;

    SetMeasureFont(AText);
    LineWidth := MeasureBmp.Canvas.TextWidth(ALineText);

    case AText.HAlign of
      taRightJustify:
        Result := AText.Bounds.Right - LineWidth;
      taCenter:
        Result := AText.Bounds.Left + ((AText.Bounds.Width - LineWidth) / 2);
    end;

    if Result < AText.Bounds.Left then
      Result := AText.Bounds.Left;
  end;

  // The underline and strikeout strokes of one drawn line of text.
  function PdfDecorations(APage: TReportExportPage; AX, ABaselineY,
    AWidth: Double; ASize: Integer; AStyle: TFontStyles; AColor: TColor): AnsiString;

    function Stroke(AOffset: Double): AnsiString;
    var
      Y: Double;
    begin
      Y := PdfY(APage, Integer(Round(ABaselineY + AOffset)));
      Result :=
        'q' + #10 +
        PdfColor(AColor) + ' RG' + #10 +
        '1 w' + #10 +
        PdfNumber(AX) + ' ' + PdfNumber(Y) + ' m' + #10 +
        PdfNumber(AX + AWidth) + ' ' + PdfNumber(Y) + ' l' + #10 +
        'S' + #10 +
        'Q' + #10;
    end;

  begin
    Result := '';
    if fsUnderline in AStyle then
      Result := Stroke(ASize * 0.1);
    if fsStrikeOut in AStyle then
      Result := Result + Stroke(-ASize * 0.3);
  end;

  function PdfFontName(AText: TReportExportTextCommand): AnsiString;
  begin
    if (fsBold in AText.FontStyle) and (fsItalic in AText.FontStyle) then
      Result := '/F4'
    else if fsItalic in AText.FontStyle then
      Result := '/F3'
    else if fsBold in AText.FontStyle then
      Result := '/F2'
    else
      Result := '/F1';
  end;

  function BytesToAnsiString(const ABytes: TBytes): AnsiString;
  begin
    SetLength(Result, Length(ABytes));
    if Length(ABytes) > 0 then
      Move(ABytes[0], PAnsiChar(Result)^, Length(ABytes));
  end;

  function IsJPEGFile(const AFileName: string): Boolean;
  var
    Ext: string;
  begin
    Ext := LowerCase(ExtractFileExt(AFileName));
    Result := (Ext = '.jpg') or (Ext = '.jpeg');
  end;

  function IsPNGFile(const AFileName: string): Boolean;
  begin
    Result := SameText(ExtractFileExt(AFileName), '.png');
  end;

  function CompressBytes(const ABytes: TBytes): TBytes;
  var
    Input: TMemoryStream;
    Output: TMemoryStream;
    Compressor: TCompressionStream;
  begin
    Input := TMemoryStream.Create;
    try
      if Length(ABytes) > 0 then
        Input.WriteBuffer(ABytes[0], Length(ABytes));
      Input.Position := 0;
      Output := TMemoryStream.Create;
      try
        Compressor := TCompressionStream.Create({$IFDEF FPC}ZStream{$ELSE}ZLib{$ENDIF}.clDefault, Output);
        try
          Compressor.CopyFrom(Input, 0);
        finally
          Compressor.Free;
        end;
        SetLength(Result, Output.Size);
        if Output.Size > 0 then
        begin
          Output.Position := 0;
          Output.ReadBuffer(Result[0], Output.Size);
        end;
      finally
        Output.Free;
      end;
    finally
      Input.Free;
    end;
  end;

  { Writes a stream object body: "<< /Length n [/Filter /FlateDecode] extra >>
    stream ... endstream".  M-16: the data is Flate-compressed only when that
    makes it smaller (empty and tiny streams stay as they are), and any
    compression failure falls back to the raw bytes.  /Length is the stored
    byte count; AExtraDict entries such as /Length1 describe the
    uncompressed data and are passed through unchanged. }
  procedure WriteStreamObject(const AExtraDict, AData: AnsiString);
  var
    Raw, Deflated: TBytes;
    UseFlate: Boolean;
  begin
    UseFlate := False;
    if AData <> '' then
    try
      Raw := BytesOf(AData);
      Deflated := CompressBytes(Raw);
      UseFlate := (Length(Deflated) > 0) and (Length(Deflated) < Length(Raw));
    except
      UseFlate := False;
    end;
    if UseFlate then
    begin
      WriteAnsi('<< /Length ' + AnsiString(IntToStr(Length(Deflated))) +
        ' /Filter /FlateDecode' + AExtraDict + ' >>' + #10);
      WriteAnsi('stream' + #10);
      WriteAnsi(BytesToAnsiString(Deflated));
    end
    else
    begin
      WriteAnsi('<< /Length ' + AnsiString(IntToStr(Length(AData))) +
        AExtraDict + ' >>' + #10);
      WriteAnsi('stream' + #10);
      WriteAnsi(AData);
    end;
    WriteAnsi(#10 + 'endstream' + #10);
  end;

  // Format hint for a command's Bytes: the explicit SourceFormat when set,
  // otherwise sniffed from the magic bytes (lower-case, no dot; '' when the
  // bytes are absent or unrecognized).
  function BytesFormatOf(AImage: TReportExportImageCommand): string;
  begin
    Result := '';
    if Length(AImage.Bytes) < 8 then
      Exit;
    if AImage.SourceFormat <> '' then
    begin
      Result := LowerCase(AImage.SourceFormat);
      if Result = 'jpg' then
        Result := 'jpeg';
    end
    else if (AImage.Bytes[0] = $89) and (AImage.Bytes[1] = $50) and
            (AImage.Bytes[2] = $4E) and (AImage.Bytes[3] = $47) then
      Result := 'png'
    else if (AImage.Bytes[0] = $FF) and (AImage.Bytes[1] = $D8) and
            (AImage.Bytes[2] = $FF) then
      Result := 'jpeg'
    else if (AImage.Bytes[0] = Ord('G')) and (AImage.Bytes[1] = Ord('I')) and
            (AImage.Bytes[2] = Ord('F')) and (AImage.Bytes[3] = Ord('8')) then
      Result := 'gif'
    else if (AImage.Bytes[0] = Ord('B')) and (AImage.Bytes[1] = Ord('M')) then
      Result := 'bmp';
  end;

  function BuildFlateRGBXObject(const AGraphic: TGraphic;
    const AName: AnsiString; out AXObject: TPdfImageXObject): Boolean; forward;

  { Parses JPEG segment markers far enough to embed the DCT stream
    correctly: dimensions and component count come from the SOFn marker,
    AProgressive reports an SOF2 (progressive) file, AAdobeInverted
    reports an Adobe APP14 marker (Adobe 4-component JPEGs store inverted
    CMYK/YCCK values, which PDF compensates with
    /Decode [1 0 1 0 1 0 1 0]).  Returns False when no usable SOF is
    found (malformed file). }
  function ParseJPEGMarkers(const ABytes: TBytes;
    out AWidth, AHeight, AComponents: Integer;
    out AProgressive, AAdobeInverted: Boolean): Boolean;
  var
    P, Marker, SegLen: Integer;
  begin
    Result := False;
    AWidth := 0;
    AHeight := 0;
    AComponents := 0;
    AProgressive := False;
    AAdobeInverted := False;
    if (Length(ABytes) < 4) or (ABytes[0] <> $FF) or (ABytes[1] <> $D8) then
      Exit;

    P := 2;
    while P + 1 < Length(ABytes) do
    begin
      if ABytes[P] <> $FF then
        Exit; // lost marker sync - treat as malformed
      while (P < Length(ABytes)) and (ABytes[P] = $FF) do
        Inc(P);
      if P >= Length(ABytes) then
        Exit;
      Marker := ABytes[P];
      Inc(P);
      // Standalone markers without a length field.
      if (Marker = $D8) or (Marker = $01) or
         ((Marker >= $D0) and (Marker <= $D7)) then
        Continue;

      if P + 1 >= Length(ABytes) then
        Exit;
      SegLen := (ABytes[P] shl 8) or ABytes[P + 1];
      if SegLen < 2 then
        Exit;

      if (Marker >= $C0) and (Marker <= $CF) and
         (Marker <> $C4) and (Marker <> $C8) and (Marker <> $CC) then
      begin
        // SOFn: P sits on the length-high byte, then length-low, then
        // precision(1) height(2) width(2) components(1).
        if P + 7 > Length(ABytes) then
          Exit;
        AHeight     := (ABytes[P + 3] shl 8) or ABytes[P + 4];
        AWidth      := (ABytes[P + 5] shl 8) or ABytes[P + 6];
        AComponents := ABytes[P + 7];
        AProgressive := (Marker = $C2); // SOF2
        Result := (AWidth > 0) and (AHeight > 0) and
                  (AComponents in [1, 3, 4]);
        Exit;
      end
      else if Marker = $EE then
      begin
        // APP14: check the payload for the 'Adobe' signature.
        if (P + 7 <= Length(ABytes)) and
           (ABytes[P + 2] = Ord('A')) and (ABytes[P + 3] = Ord('d')) and
           (ABytes[P + 4] = Ord('o')) and (ABytes[P + 5] = Ord('b')) and
           (ABytes[P + 6] = Ord('e')) then
          AAdobeInverted := True;
      end;
      Inc(P, SegLen);
    end;
  end;

  // Loads a JPEG as a to-be-embedded Image XObject.  The SOF marker decides
  // the color space (1 component = /DeviceGray, 3 = /DeviceRGB, 4 =
  // /DeviceCMYK with /Decode [1 0 1 0 1 0 1 0] for Adobe-inverted CMYK/YCCK)
  // so CMYK scans keep their separations; progressive (SOF2) files are
  // decoded through the VCL codec and flattened onto white via the shared
  // BuildFlateRGBXObject path.  Baseline RGB files keep the unchanged
  // as-is /DCTDecode embedding.
  function TryLoadJPEGXObject(AImage: TReportExportImageCommand;
    const AName: AnsiString; out AXObject: TPdfImageXObject): Boolean;
  var
    RawBytes: TBytes;
    Src: TMemoryStream;
    JPEG: TJPEGImage;
    W, H, Components: Integer;
    Progressive, AdobeInverted: Boolean;
  begin
    Result := False;

    // Gather the raw encoded bytes (in-memory or file source).
    if Length(AImage.Bytes) > 0 then
    begin
      if BytesFormatOf(AImage) <> 'jpeg' then
        Exit;
      RawBytes := AImage.Bytes;
    end
    else
    begin
      if (AImage.Source = '') or not FileExists(AImage.Source) or
         not IsJPEGFile(AImage.Source) then
        Exit;
      RawBytes := TFile.ReadAllBytes(AImage.Source);
    end;

    if not ParseJPEGMarkers(RawBytes, W, H, Components, Progressive, AdobeInverted) then
      Exit;

    if Progressive then
    begin
      // Progressive DCT streams are not universally rendered by PDF
      // viewers - decode and embed the flattened pixels instead.
      JPEG := TJPEGImage.Create;
      try
        Src := TMemoryStream.Create;
        try
          Src.WriteBuffer(RawBytes[0], Length(RawBytes));
          Src.Position := 0;
          try
            JPEG.LoadFromStream(Src);
          except
            Exit; // malformed/unsupported: graceful skip
          end;
          Result := BuildFlateRGBXObject(JPEG, AName, AXObject);
        finally
          Src.Free;
        end;
      finally
        JPEG.Free;
      end;
      Exit;
    end;

    AXObject.Name := AName;
    AXObject.Width := W;
    AXObject.Height := H;
    AXObject.BitsPerComponent := 8;
    AXObject.Filter := '/DCTDecode';
    AXObject.Decode := '';
    AXObject.Bytes := RawBytes;
    AXObject.SMaskName := '';
    AXObject.SMaskObjectNo := 0;
    SetLength(AXObject.SMaskBytes, 0);
    case Components of
      1: AXObject.ColorSpace := '/DeviceGray';
      3: AXObject.ColorSpace := '/DeviceRGB';
      4:
      begin
        AXObject.ColorSpace := '/DeviceCMYK';
        // Adobe CMYK/YCCK scans carry inverted component values.
        if AdobeInverted then
          AXObject.Decode := ' /Decode [1 0 1 0 1 0 1 0]';
      end;
    end;
    Result := Length(AXObject.Bytes) > 0;
  end;

  // Builds a white-flattened raw-RGB FlateDecode Image XObject from any
  // VCL graphic, using the shared pf24bit ScanLine pixel extraction also
  // used by the PNG loader (no alpha/SMask support, consistent with it).
  function BuildFlateRGBXObject(const AGraphic: TGraphic;
    const AName: AnsiString; out AXObject: TPdfImageXObject): Boolean;
  var
    Bitmap: TBitmap;
    RawBytes: TBytes;
    Row: PByteArray;
    X, Y, Offset, W, H: Integer;
  begin
    Result := False;
    if not Assigned(AGraphic) or (AGraphic.Width <= 0) or
       (AGraphic.Height <= 0) then
      Exit;

    Bitmap := TBitmap.Create;
    try
      Bitmap.PixelFormat := pf24bit;
      Bitmap.SetSize(AGraphic.Width, AGraphic.Height);
      W := Bitmap.Width;
      H := Bitmap.Height;
      Bitmap.Canvas.Brush.Color := clWhite;
      Bitmap.Canvas.FillRect(Rect(0, 0, W, H));
      Bitmap.Canvas.Draw(0, 0, AGraphic);

      SetLength(RawBytes, W * H * 3);
      Offset := 0;
      for Y := 0 to H - 1 do
      begin
        Row := PByteArray(Bitmap.ScanLine[Y]);
        for X := 0 to W - 1 do
        begin
          // pf24bit ScanLine rows are packed BGR; PDF /DeviceRGB wants RGB.
          RawBytes[Offset]     := Row[X * 3 + 2]; // R
          RawBytes[Offset + 1] := Row[X * 3 + 1]; // G
          RawBytes[Offset + 2] := Row[X * 3];     // B
          Inc(Offset, 3);
        end;
      end;
    finally
      Bitmap.Free;
    end;

    AXObject.Name := AName;
    AXObject.Width := W;
    AXObject.Height := H;
    AXObject.ColorSpace := '/DeviceRGB';
    AXObject.BitsPerComponent := 8;
    AXObject.Filter := '/FlateDecode';
    AXObject.Decode := '';
    AXObject.Bytes := CompressBytes(RawBytes);
    AXObject.SMaskName := '';
    AXObject.SMaskObjectNo := 0;
    SetLength(AXObject.SMaskBytes, 0);
    Result := Length(AXObject.Bytes) > 0;
  end;

  // Loads a PNG file, flattens it onto white (no alpha channel support
  // yet, unchanged from the previous implementation), and stores it as a
  // FlateDecode raw-RGB Image XObject. Uses ScanLine instead of
  // Canvas.Pixels for the per-pixel copy - the old per-pixel GDI round
  // trip was a real performance problem on large images.
  function TryLoadPNGXObject(AImage: TReportExportImageCommand;
    const AName: AnsiString; out AXObject: TPdfImageXObject): Boolean;
  var
    PNG: TPngImage;
    Src: TMemoryStream;
  begin
    Result := False;

    // Bytes path (embedded/BLOB images): no temp file involved.
    if Length(AImage.Bytes) > 0 then
    begin
      if BytesFormatOf(AImage) <> 'png' then
        Exit;
      PNG := TPngImage.Create;
      try
        Src := TMemoryStream.Create;
        try
          Src.WriteBuffer(AImage.Bytes[0], Length(AImage.Bytes));
          Src.Position := 0;
          PNG.LoadFromStream(Src);
          Result := BuildFlateRGBXObject(PNG, AName, AXObject);
        finally
          Src.Free;
        end;
      finally
        PNG.Free;
      end;
      Exit;
    end;

    if (AImage.Source = '') or not FileExists(AImage.Source) or
       not IsPNGFile(AImage.Source) then
      Exit;

    PNG := TPngImage.Create;
    try
      PNG.LoadFromFile(AImage.Source);
      Result := BuildFlateRGBXObject(PNG, AName, AXObject);
    finally
      PNG.Free;
    end;
  end;

  // Loads a BMP or GIF file and stores it as the same white-flattened
  // FlateDecode raw-RGB Image XObject used for PNG (first GIF frame for
  // animated files).  These formats render in preview/print/HTML but had
  // no VectorPDF representation and were silently skipped; this keeps the
  // fix VectorPDF-local and leaves the command model format-neutral.
  // Any decode failure returns False so the caller's graceful-skip
  // behavior is preserved.
  function TryLoadRasterFileXObject(AImage: TReportExportImageCommand;
    const AName: AnsiString; out AXObject: TPdfImageXObject): Boolean;
  var
    Ext: string;
    G: TGraphic;
    Src: TMemoryStream;
  begin
    Result := False;

    // Bytes path (embedded/BLOB images): no temp file involved.
    if Length(AImage.Bytes) > 0 then
    begin
      Ext := BytesFormatOf(AImage);
      if (Ext <> 'bmp') and (Ext <> 'gif') then
        Exit;
      if Ext = 'bmp' then
        G := TBitmap.Create
      else
        G := TGIFImage.Create;
      try
        Src := TMemoryStream.Create;
        try
          Src.WriteBuffer(AImage.Bytes[0], Length(AImage.Bytes));
          Src.Position := 0;
          try
            G.LoadFromStream(Src);
          except
            Exit; // malformed/unreadable image: graceful skip
          end;
          Result := BuildFlateRGBXObject(G, AName, AXObject);
        finally
          Src.Free;
        end;
      finally
        G.Free;
      end;
      Exit;
    end;

    if (AImage.Source = '') or not FileExists(AImage.Source) then
      Exit;
    Ext := LowerCase(ExtractFileExt(AImage.Source));
    if (Ext <> '.bmp') and (Ext <> '.gif') then
      Exit;

    if Ext = '.bmp' then
      G := TBitmap.Create
    else
      G := TGIFImage.Create;
    try
      try
        G.LoadFromFile(AImage.Source);
      except
        Exit; // malformed/unreadable image: graceful skip
      end;
      Result := BuildFlateRGBXObject(G, AName, AXObject);
    finally
      G.Free;
    end;
  end;

  function TryBuildRasterTextXObject(
    AText: TReportExportTextCommand;
    const ALineText: string;
    const AName: AnsiString;
    out AXObject: TPdfImageXObject;
    out AWidthPx: Integer;
    out AHeightPx: Integer): Boolean;
  var
    Bitmap: TBitmap;
    ColorBytes: TBytes;
    AlphaBytes: TBytes;
    Row: PByteArray;
    X, Y, ColorOffset, AlphaOffset: Integer;
    TextHeightPx: Integer;
    FontRGB: LongInt;
    AlphaValue: Byte;
  begin
    Result := False;
    AWidthPx := 0;
    AHeightPx := 0;
    if ALineText = '' then
      Exit;

    SetMeasureFont(AText);
    AWidthPx := MeasureBmp.Canvas.TextWidth(ALineText);
    TextHeightPx := MeasureBmp.Canvas.TextHeight('Ag');
    if AWidthPx <= 0 then
      Exit;
    if TextHeightPx <= 0 then
      TextHeightPx := Math.Max(AText.FontSize + 2, 1);
    AHeightPx := TextHeightPx;

    Bitmap := TBitmap.Create;
    try
      Bitmap.PixelFormat := pf24bit;
      Bitmap.SetSize(AWidthPx, AHeightPx);
      Bitmap.Canvas.Brush.Color := clBlack;
      Bitmap.Canvas.FillRect(Rect(0, 0, AWidthPx, AHeightPx));
      Bitmap.Canvas.Font.Assign(MeasureBmp.Canvas.Font);
      NormalizeFontToReferenceDPI(Bitmap.Canvas.Font);
      Bitmap.Canvas.Font.Color := clWhite;
      Bitmap.Canvas.TextOut(0, 0, ALineText);

      FontRGB := ColorToRGB(AText.FontColor);
      SetLength(ColorBytes, AWidthPx * AHeightPx * 3);
      SetLength(AlphaBytes, AWidthPx * AHeightPx);
      ColorOffset := 0;
      AlphaOffset := 0;
      for Y := 0 to AHeightPx - 1 do
      begin
        Row := PByteArray(Bitmap.ScanLine[Y]);
        for X := 0 to AWidthPx - 1 do
        begin
          AlphaValue := Max(Row[X * 3], Max(Row[X * 3 + 1], Row[X * 3 + 2]));
          ColorBytes[ColorOffset] := GetRValue(FontRGB);
          ColorBytes[ColorOffset + 1] := GetGValue(FontRGB);
          ColorBytes[ColorOffset + 2] := GetBValue(FontRGB);
          AlphaBytes[AlphaOffset] := AlphaValue;
          Inc(ColorOffset, 3);
          Inc(AlphaOffset);
        end;
      end;
    finally
      Bitmap.Free;
    end;

    AXObject.Name := AName;
    AXObject.Width := AWidthPx;
    AXObject.Height := AHeightPx;
    AXObject.ColorSpace := '/DeviceRGB';
    AXObject.BitsPerComponent := 8;
    AXObject.Filter := '/FlateDecode';
    AXObject.Bytes := CompressBytes(ColorBytes);
    AXObject.SMaskName := AName + 'Mask';
    AXObject.SMaskObjectNo := 0;
    AXObject.SMaskBytes := CompressBytes(AlphaBytes);
    Result := (Length(AXObject.Bytes) > 0) and (Length(AXObject.SMaskBytes) > 0);
  end;

  function PdfFontNameForStyle(AStyle: TFontStyles): AnsiString;
  begin
    if (fsBold in AStyle) and (fsItalic in AStyle) then
      Result := '/F4'
    else if fsItalic in AStyle then
      Result := '/F3'
    else if fsBold in AStyle then
      Result := '/F2'
    else
      Result := '/F1';
  end;

  type
    TRichSegmentArray = array of TReportExportTextRun;
    TRichLinesArray = array of TRichSegmentArray;

  // Builds the page content stream text and, as a side effect, appends any
  // successfully-loaded images to AImages (object numbers are assigned
  // later, once every page's image list is known).
  function BuildPageContent(APage: TReportExportPage;
    var AImages: TPdfImageXObjectArray;
    var AUnicodeFonts: TPdfUnicodeFontResourceArray): AnsiString;
  var
    Command: TReportExportCommand;
    TextCmd: TReportExportTextCommand;
    ImageCmd: TReportExportImageCommand;
    LineCmd: TReportExportLineCommand;
    RectCmd: TReportExportRectangleCommand;
    FillCmd: TReportExportFillRectangleCommand;
    EllipseCmd: TReportExportEllipseCommand;
    R: TRect;
    Lines: TArray<string>;
    LineIndex: Integer;
    LineHeightPx: Integer;
    LineY: Integer;
    LineX: Double;
    ImageName: AnsiString;
    XObject: TPdfImageXObject;
    RasterWidthPx: Integer;
    RasterHeightPx: Integer;
    ShapedGlyphs: TPdfShapedGlyphArray;
    UnicodeFontName: AnsiString;
    ShapedLineWidthPx: Integer;
    Glyph: TPdfShapedGlyph;
    CursorXPx: Integer;
    GlyphX: Double;
    GlyphY: Integer;
    GlyphHex: AnsiString;
    VOffsetY: Integer;
    SingleLineH: Integer;
    RichSegments: TRichSegmentArray;
    RichWrappedLines: TRichLinesArray;
    RichCurrentLine: TRichSegmentArray;
    RichCurrentWidth: Integer;
    RichLineIndex: Integer;
    RichSegIndex: Integer;
    RichCursorX: Double;
    RichSegmentWidth: Integer;
    RichLineWidth: Integer;
    RichIsAnsi: Boolean;
    RichFontIndex: Integer;
    RichFontResourceName: AnsiString;
    RichShapedGlyphs: TPdfShapedGlyphArray;
    RichShapedLineWidthPx: Integer;
    RichGlyph: TPdfShapedGlyph;
    RichGlyphX: Double;
    RichGlyphHex: AnsiString;
    RichTempCmd: TReportExportTextCommand;
    Kappa: Double;
    ECx: Extended;
    ECy: Double;
    ERx: Extended;
    ERy: Extended;
    Kx: Extended;
    Ky: Extended;
    EE: AnsiString;
    EN: AnsiString;
    EW: AnsiString;
    ES: AnsiString;
    SVGPdfCommands: AnsiString;
    EMFPdfCommands: AnsiString;
  begin
    Result := '';
    for Command in APage.Commands do
    begin
      case Command.Kind of
        eckText:
        begin
          TextCmd := TReportExportTextCommand(Command);
          if TextCmd.Text <> '' then
          begin
            if Length(TextCmd.Runs) > 0 then
            begin
              Lines := WrapTextLines(TextCmd);
              LineHeightPx := Round(TextCmd.FontSize * 1.2);

              VOffsetY := 0;
              if (not TextCmd.WordWrap) and (TextCmd.VAlign <> taAlignTop) and
                 (TextCmd.Bounds.Height > 0) and (Length(Lines) = 1) then
              begin
                SetMeasureFont(TextCmd);
                SingleLineH := MeasureBmp.Canvas.TextHeight(Lines[0]);
                if SingleLineH < TextCmd.Bounds.Height then
                begin
                  case TextCmd.VAlign of
                    taVerticalCenter:
                      VOffsetY := (TextCmd.Bounds.Height - SingleLineH) div 2;
                    taAlignBottom:
                      VOffsetY := TextCmd.Bounds.Height - SingleLineH;
                  end;
                end;
              end;

              SetLength(RichSegments, Length(TextCmd.Runs));
              for RichSegIndex := 0 to High(TextCmd.Runs) do
              begin
                RichSegments[RichSegIndex].Text := TextCmd.Runs[RichSegIndex].Text;
                RichSegments[RichSegIndex].FontName := TextCmd.Runs[RichSegIndex].FontName;
                RichSegments[RichSegIndex].FontSize := TextCmd.Runs[RichSegIndex].FontSize;
                RichSegments[RichSegIndex].FontStyle := TextCmd.Runs[RichSegIndex].FontStyle;
                RichSegments[RichSegIndex].FontColor := TextCmd.Runs[RichSegIndex].FontColor;
                RichSegments[RichSegIndex].IsBreak := TextCmd.Runs[RichSegIndex].IsBreak;
              end;

              if TextCmd.WordWrap and (TextCmd.Bounds.Width > 0) then
              begin
                SetLength(RichWrappedLines, 0);
                SetLength(RichCurrentLine, 0);
                RichCurrentWidth := 0;
                for RichSegIndex := 0 to High(RichSegments) do
                begin
                  if RichSegments[RichSegIndex].IsBreak then
                  begin
                    SetLength(RichWrappedLines, Length(RichWrappedLines) + 1);
                    RichWrappedLines[High(RichWrappedLines)] := RichCurrentLine;
                    SetLength(RichCurrentLine, 0);
                    RichCurrentWidth := 0;
                    Continue;
                  end;

                  MeasureBmp.Canvas.Font.Name := RichSegments[RichSegIndex].FontName;
                  MeasureBmp.Canvas.Font.Size := RichSegments[RichSegIndex].FontSize;
                  MeasureBmp.Canvas.Font.Style := RichSegments[RichSegIndex].FontStyle;
                  RichSegmentWidth := MeasureBmp.Canvas.TextWidth(RichSegments[RichSegIndex].Text);

                  if (RichCurrentWidth + RichSegmentWidth > TextCmd.Bounds.Width) and (Length(RichCurrentLine) > 0) then
                  begin
                    SetLength(RichWrappedLines, Length(RichWrappedLines) + 1);
                    RichWrappedLines[High(RichWrappedLines)] := RichCurrentLine;
                    SetLength(RichCurrentLine, 0);
                    RichCurrentWidth := 0;
                  end;

                  SetLength(RichCurrentLine, Length(RichCurrentLine) + 1);
                  RichCurrentLine[High(RichCurrentLine)] := RichSegments[RichSegIndex];
                  Inc(RichCurrentWidth, RichSegmentWidth);
                end;

                if Length(RichCurrentLine) > 0 then
                begin
                  SetLength(RichWrappedLines, Length(RichWrappedLines) + 1);
                  RichWrappedLines[High(RichWrappedLines)] := RichCurrentLine;
                end;
              end
              else
              begin
                SetLength(RichWrappedLines, 1);
                SetLength(RichWrappedLines[0], Length(RichSegments));
                for RichSegIndex := 0 to High(RichSegments) do
                  RichWrappedLines[0][RichSegIndex] := RichSegments[RichSegIndex];
              end;

              for RichLineIndex := 0 to High(RichWrappedLines) do
              begin
                RichLineWidth := 0;
                for RichSegIndex := 0 to High(RichWrappedLines[RichLineIndex]) do
                begin
                  if not RichWrappedLines[RichLineIndex][RichSegIndex].IsBreak then
                  begin
                    MeasureBmp.Canvas.Font.Name := RichWrappedLines[RichLineIndex][RichSegIndex].FontName;
                    MeasureBmp.Canvas.Font.Size := RichWrappedLines[RichLineIndex][RichSegIndex].FontSize;
                    MeasureBmp.Canvas.Font.Style := RichWrappedLines[RichLineIndex][RichSegIndex].FontStyle;
                    Inc(RichLineWidth, MeasureBmp.Canvas.TextWidth(RichWrappedLines[RichLineIndex][RichSegIndex].Text));
                  end;
                end;

                LineY := TextCmd.Bounds.Top + TextCmd.FontSize + VOffsetY + (RichLineIndex * LineHeightPx);
                LineX := TextCmd.Bounds.Left;
                if TextCmd.HAlign <> taLeftJustify then
                begin
                  case TextCmd.HAlign of
                    taRightJustify:
                      LineX := TextCmd.Bounds.Right - RichLineWidth;
                    taCenter:
                      LineX := TextCmd.Bounds.Left + ((TextCmd.Bounds.Width - RichLineWidth) div 2);
                  end;
                  if LineX < TextCmd.Bounds.Left then
                    LineX := TextCmd.Bounds.Left;
                end;

                RichCursorX := LineX;
                for RichSegIndex := 0 to High(RichWrappedLines[RichLineIndex]) do
                begin
                  if RichWrappedLines[RichLineIndex][RichSegIndex].IsBreak then
                  begin
                    RichCursorX := LineX;
                    Continue;
                  end;

                  MeasureBmp.Canvas.Font.Name := RichWrappedLines[RichLineIndex][RichSegIndex].FontName;
                  MeasureBmp.Canvas.Font.Size := RichWrappedLines[RichLineIndex][RichSegIndex].FontSize;
                  MeasureBmp.Canvas.Font.Style := RichWrappedLines[RichLineIndex][RichSegIndex].FontStyle;
                  RichSegmentWidth := MeasureBmp.Canvas.TextWidth(RichWrappedLines[RichLineIndex][RichSegIndex].Text);
                  RichIsAnsi := SupportsPdfAnsiText(RichWrappedLines[RichLineIndex][RichSegIndex].Text);

                  // DP-30 / M-14: try the embedded-font pipeline first - ANSI
                  // segments included - so rich text renders with the report
                  // font; Helvetica stays the ANSI fallback below.
                  RichTempCmd := TReportExportTextCommand.Create;
                  try
                    RichTempCmd.FontName := RichWrappedLines[RichLineIndex][RichSegIndex].FontName;
                    RichTempCmd.FontSize := RichWrappedLines[RichLineIndex][RichSegIndex].FontSize;
                    RichTempCmd.FontStyle := RichWrappedLines[RichLineIndex][RichSegIndex].FontStyle;
                    RichTempCmd.FontColor := RichWrappedLines[RichLineIndex][RichSegIndex].FontColor;

                    if TryShapeUnicodeTextLine(
                         RichTempCmd,
                         RichWrappedLines[RichLineIndex][RichSegIndex].Text,
                         AUnicodeFonts,
                         RichFontResourceName,
                         RichShapedGlyphs,
                         RichShapedLineWidthPx) then
                    begin
                      Result := Result + 'q' + #10 + PdfColor(RichTempCmd.FontColor) + ' rg' + #10;
                      for RichGlyph in RichShapedGlyphs do
                      begin
                        RichGlyphX := RichCursorX + RichGlyph.OffsetXPx;
                        RichGlyphHex := AnsiString(IntToHex(RichGlyph.GlyphId, 4));
                        Result := Result +
                          'BT' + #10 +
                          '/' + RichFontResourceName + ' ' + PdfPoints(RichTempCmd.FontSize) + ' Tf' + #10 +
                          '1 0 0 1 ' + PdfNumber(RichGlyphX) + ' ' +
                          PdfNumber(PdfY(APage, Integer(Round(LineY + RichGlyph.OffsetYPx)))) + ' Tm' + #10 +
                          '<' + RichGlyphHex + '> Tj' + #10 +
                          'ET' + #10;
                        RichCursorX := RichCursorX + RichGlyph.AdvancePx;
                      end;
                      // Keep the underline extent consistent with the shaped
                      // advances the cursor was moved by.
                      RichSegmentWidth := RichShapedLineWidthPx;
                      Result := Result + 'Q' + #10;
                    end
                    else if RichIsAnsi then
                    begin
                      Result := Result +
                        'BT' + #10 +
                        PdfNumber(RichCursorX) + ' ' + PdfNumber(PdfY(APage, Integer(Round(LineY)))) + ' Td' + #10 +
                        PdfColor(RichWrappedLines[RichLineIndex][RichSegIndex].FontColor) + ' rg' + #10 +
                        PdfFontNameForStyle(RichWrappedLines[RichLineIndex][RichSegIndex].FontStyle) + ' ' +
                        PdfPoints(RichWrappedLines[RichLineIndex][RichSegIndex].FontSize) + ' Tf' + #10 +
                        '(' + PdfText(RichWrappedLines[RichLineIndex][RichSegIndex].Text) + ') Tj' + #10 +
                        'ET' + #10;
                      RichCursorX := RichCursorX + RichSegmentWidth;
                    end
                    else
                    begin
                      ImageName := AnsiString('Im' + IntToStr(Length(AImages) + 1));
                      if TryBuildRasterTextXObject(
                           RichTempCmd,
                           RichWrappedLines[RichLineIndex][RichSegIndex].Text,
                           ImageName,
                           XObject,
                           RasterWidthPx,
                           RasterHeightPx) then
                      begin
                        SetLength(AImages, Length(AImages) + 1);
                        AImages[High(AImages)] := XObject;

                        LineX := RichCursorX;
                        LineY := TextCmd.Bounds.Top + TextCmd.FontSize + VOffsetY + (RichLineIndex * LineHeightPx);
                        Result := Result +
                          'q' + #10 +
                          PdfNumber(RasterWidthPx) + ' 0 0 ' +
                          PdfNumber(RasterHeightPx) + ' ' +
                          PdfNumber(LineX) + ' ' +
                          PdfNumber(PdfY(APage, LineY + RasterHeightPx)) + ' cm' + #10 +
                          '/' + ImageName + ' Do' + #10 +
                          'Q' + #10;
                        RichCursorX := RichCursorX + RasterWidthPx;
                      end
                      else
                      begin
                        LogSkippedTextCommand(RichTempCmd, 'failed to rasterize non-Latin-1 text');
                      end;
                    end;
                  finally
                    RichTempCmd.Free;
                  end;

                  Result := Result + PdfDecorations(APage,
                    RichCursorX - RichSegmentWidth, LineY, RichSegmentWidth,
                    RichWrappedLines[RichLineIndex][RichSegIndex].FontSize,
                    RichWrappedLines[RichLineIndex][RichSegIndex].FontStyle,
                    RichWrappedLines[RichLineIndex][RichSegIndex].FontColor);
                end;
              end;
            end
            else
            begin
              Lines := WrapTextLines(TextCmd);
            LineHeightPx := Round(TextCmd.FontSize * 1.2);

            // Single-line (non-wrapped) text honors the object's vertical
            // alignment, mirroring preview: shift the top-aligned baseline
            // downward to center/bottom.  Wrapped text is unchanged (preview
            // treats wrap as top-aligned too).  This is an integer pixel
            // offset added to the baseline positions below.
             VOffsetY := 0;
             if (not TextCmd.WordWrap) and (TextCmd.VAlign <> taAlignTop) and
                (TextCmd.Bounds.Height > 0) and (Length(Lines) = 1) then
             begin
               SetMeasureFont(TextCmd);
               SingleLineH := MeasureBmp.Canvas.TextHeight(Lines[0]);
               if SingleLineH < TextCmd.Bounds.Height then
               begin
                 case TextCmd.VAlign of
                   taVerticalCenter:
                     VOffsetY := (TextCmd.Bounds.Height - SingleLineH) div 2;
                   taAlignBottom:
                     VOffsetY := TextCmd.Bounds.Height - SingleLineH;
                 end;
               end;
             end;

            for LineIndex := 0 to High(Lines) do
            begin
              if Lines[LineIndex] = '' then
                Continue;

              // DP-30 / M-14: draw through the embedded-font pipeline first -
              // Latin included - so the PDF renders with the same font the
              // layout measured and wrapped with.  The built-in Helvetica
              // variants remain the ANSI fallback when shaping/embedding
              // fails; rasterization stays the last resort for non-ANSI.
              if TryShapeUnicodeTextLine(
                   TextCmd,
                   Lines[LineIndex],
                   AUnicodeFonts,
                   UnicodeFontName,
                   ShapedGlyphs,
                   ShapedLineWidthPx) then
              begin
                Result := Result +
                  'q' + #10 +
                  PdfColor(TextCmd.FontColor) + ' rg' + #10;

                LineX := TextCmd.Bounds.Left;
                if TextCmd.HAlign <> taLeftJustify then
                begin
                  case TextCmd.HAlign of
                    taRightJustify:
                      LineX := TextCmd.Bounds.Right - ShapedLineWidthPx;
                    taCenter:
                      LineX := TextCmd.Bounds.Left +
                        ((TextCmd.Bounds.Width - ShapedLineWidthPx) / 2);
                  end;
                  if LineX < TextCmd.Bounds.Left then
                    LineX := TextCmd.Bounds.Left;
                end;

                LineY := TextCmd.Bounds.Top + TextCmd.FontSize + VOffsetY + (LineIndex * LineHeightPx);
                CursorXPx := 0;
                for Glyph in ShapedGlyphs do
                begin
                  GlyphX := LineX + CursorXPx + Glyph.OffsetXPx;
                  GlyphY := LineY + Glyph.OffsetYPx;
                  GlyphHex := AnsiString(IntToHex(Glyph.GlyphId, 4));
                  Result := Result +
                    'BT' + #10 +
                    '/' + UnicodeFontName + ' ' + PdfPoints(TextCmd.FontSize) + ' Tf' + #10 +
                    '1 0 0 1 ' + PdfNumber(GlyphX) + ' ' +
                    PdfNumber(PdfY(APage, GlyphY)) + ' Tm' + #10 +
                    '<' + GlyphHex + '> Tj' + #10 +
                    'ET' + #10;
                  Inc(CursorXPx, Glyph.AdvancePx);
                end;
                Result := Result + 'Q' + #10 +
                  PdfDecorations(APage, LineX, LineY, ShapedLineWidthPx,
                    TextCmd.FontSize, TextCmd.FontStyle, TextCmd.FontColor);
              end
              else if SupportsPdfAnsiText(Lines[LineIndex]) then
              begin
                // ANSI fallback: the built-in Helvetica variant (this was the
                // path for every Latin line before DP-30).
                LineY := TextCmd.Bounds.Top + TextCmd.FontSize + VOffsetY + (LineIndex * LineHeightPx);
                Result := Result +
                  'q' + #10 +
                  PdfColor(TextCmd.FontColor) + ' rg' + #10 +
                  PdfFontName(TextCmd) + ' ' + PdfPoints(TextCmd.FontSize) + ' Tf' + #10 +
                  'BT' + #10 +
                  PdfNumber(PdfTextX(TextCmd, Lines[LineIndex])) + ' ' +
                  PdfNumber(PdfY(APage, LineY)) + ' Td' + #10 +
                  '(' + PdfText(Lines[LineIndex]) + ') Tj' + #10 +
                  'ET' + #10 +
                  'Q' + #10;
                // The rasterized fallback below needs none: GDI draws them.
                SetMeasureFont(TextCmd);
                Result := Result + PdfDecorations(APage,
                  PdfTextX(TextCmd, Lines[LineIndex]), LineY,
                  MeasureBmp.Canvas.TextWidth(Lines[LineIndex]),
                  TextCmd.FontSize, TextCmd.FontStyle, TextCmd.FontColor);
              end
              else
              begin
                // Fallback path for fonts/scripts that cannot be shaped or
                // embedded safely on the current machine.
                LogRasterizedTextCommand(TextCmd, 'non-Latin-1 fallback');
                ImageName := AnsiString('Im' + IntToStr(Length(AImages) + 1));
                if TryBuildRasterTextXObject(
                     TextCmd,
                     Lines[LineIndex],
                     ImageName,
                     XObject,
                     RasterWidthPx,
                     RasterHeightPx) then
                begin
                  SetLength(AImages, Length(AImages) + 1);
                  AImages[High(AImages)] := XObject;

                  LineX := PdfTextX(TextCmd, Lines[LineIndex]);
                  LineY := TextCmd.Bounds.Top + VOffsetY + (LineIndex * LineHeightPx);
                  Result := Result +
                    'q' + #10 +
                    PdfNumber(RasterWidthPx) + ' 0 0 ' +
                    PdfNumber(RasterHeightPx) + ' ' +
                    PdfNumber(LineX) + ' ' +
                    PdfNumber(PdfY(APage, LineY + RasterHeightPx)) + ' cm' + #10 +
                    '/' + ImageName + ' Do' + #10 +
                    'Q' + #10;
                end
                else
                begin
                  LogSkippedTextCommand(TextCmd, 'failed to rasterize non-Latin-1 text');
                end;
              end;
            end;
          end;
        end;
        end;

        eckLine:
        begin
          LineCmd := TReportExportLineCommand(Command);
          Result := Result +
            'q' + #10 +
            PdfColor(LineCmd.Color) + ' RG' + #10 +
            PdfNumber(LineCmd.Width) + ' w' + #10 +
            PdfNumber(LineCmd.X1) + ' ' + PdfNumber(PdfY(APage, LineCmd.Y1)) + ' m' + #10 +
            PdfNumber(LineCmd.X2) + ' ' + PdfNumber(PdfY(APage, LineCmd.Y2)) + ' l' + #10 +
            'S' + #10 +
            'Q' + #10;
        end;

        eckRectangle:
        begin
          RectCmd := TReportExportRectangleCommand(Command);
          R := RectCmd.Bounds;
          Result := Result +
            'q' + #10 +
            PdfColor(RectCmd.BorderColor) + ' RG' + #10 +
            PdfNumber(RectCmd.BorderWidth) + ' w' + #10 +
            PdfNumber(R.Left) + ' ' + PdfNumber(PdfY(APage, R.Bottom)) + ' ' +
            PdfNumber(R.Width) + ' ' + PdfNumber(R.Height) + ' re' + #10 +
            'S' + #10 +
            'Q' + #10;
        end;

        eckFillRectangle:
        begin
          FillCmd := TReportExportFillRectangleCommand(Command);
          R := FillCmd.Bounds;
          Result := Result +
            'q' + #10 +
            PdfColor(FillCmd.FillColor) + ' rg' + #10 +
            PdfNumber(R.Left) + ' ' + PdfNumber(PdfY(APage, R.Bottom)) + ' ' +
            PdfNumber(R.Width) + ' ' + PdfNumber(R.Height) + ' re' + #10 +
            'f' + #10 +
            'Q' + #10;
        end;

        eckEllipse:
        begin
          EllipseCmd := TReportExportEllipseCommand(Command);
          R := EllipseCmd.Bounds;
          // Approximate the ellipse with four cubic Bezier arcs (kappa =
          // 0.55228475) so the output stays vector content.
          Kappa := 0.5522847498;
          ECx := R.Left + R.Width / 2;
          ECy := PdfY(APage, R.Top + R.Height div 2);
          ERx := R.Width / 2;
          ERy := R.Height / 2;
          Kx := ERx * Kappa;
          Ky := ERy * Kappa;
          // Ellipse anchor points in PDF coordinates (Y grows upward).
          EE := PdfNumber(ECx + ERx) + ' ' + PdfNumber(ECy);          // right
          EN := PdfNumber(ECx) + ' ' + PdfNumber(ECy + ERy);          // top
          EW := PdfNumber(ECx - ERx) + ' ' + PdfNumber(ECy);          // left
          ES := PdfNumber(ECx) + ' ' + PdfNumber(ECy - ERy);          // bottom
          Result := Result + 'q' + #10;
          if EllipseCmd.HasBorder then
            Result := Result +
              PdfColor(EllipseCmd.BorderColor) + ' RG' + #10 +
              PdfNumber(EllipseCmd.BorderWidth) + ' w' + #10;
          if EllipseCmd.HasFill then
            Result := Result + PdfColor(EllipseCmd.FillColor) + ' rg' + #10;
          Result := Result +
            'm ' + EE + #10 +
            'c ' + EE + ' ' + PdfNumber(ECx + ERx) + ' ' + PdfNumber(ECy + Ky) + ' ' + EN + #10 +
            'c ' + PdfNumber(ECx + Kx) + ' ' + PdfNumber(ECy + ERy) + ' ' + EW + ' ' + EN + #10 +
            'c ' + EW + ' ' + PdfNumber(ECx - Kx) + ' ' + PdfNumber(ECy - Ky) + ' ' + ES + #10 +
            'c ' + PdfNumber(ECx - Kx) + ' ' + PdfNumber(ECy - ERy) + ' ' + EE + ' ' + ES + #10 +
            'h' + #10;
          if EllipseCmd.HasFill and EllipseCmd.HasBorder then
            Result := Result + 'B' + #10
          else if EllipseCmd.HasFill then
            Result := Result + 'f' + #10
          else
            Result := Result + 'S' + #10;
          Result := Result + 'Q' + #10;
        end;

        eckImage:
        begin
          ImageCmd := TReportExportImageCommand(Command);
          ImageName := AnsiString('Im' + IntToStr(Length(AImages) + 1));

          if TryLoadJPEGXObject(ImageCmd, ImageName, XObject) or
             TryLoadPNGXObject(ImageCmd, ImageName, XObject) or
             TryLoadRasterFileXObject(ImageCmd, ImageName, XObject) then
          begin
            SetLength(AImages, Length(AImages) + 1);
            AImages[High(AImages)] := XObject;

            Result := Result +
              'q' + #10 +
              PdfNumber(ImageCmd.Bounds.Width) + ' 0 0 ' +
              PdfNumber(ImageCmd.Bounds.Height) + ' ' +
              PdfNumber(ImageCmd.Bounds.Left) + ' ' +
              PdfNumber(PdfY(APage, ImageCmd.Bounds.Bottom)) + ' cm' + #10 +
              '/' + ImageName + ' Do' + #10 +
              'Q' + #10;
          end
          else if LowerCase(ExtractFileExt(ImageCmd.Source)) = '.svg' then
          begin
            if TryDrawSVGToPDFCommands(ImageCmd, APage.Height, SVGPdfCommands) then
              Result := Result + SVGPdfCommands;
          end
          else if (LowerCase(ExtractFileExt(ImageCmd.Source)) = '.emf') or (LowerCase(ExtractFileExt(ImageCmd.Source)) = '.wmf') then
          begin
            if TryDrawEMFToPDFCommands(ImageCmd, APage.Height, EMFPdfCommands) then
              Result := Result + EMFPdfCommands;
          end;
          // Unsupported/missing image sources are skipped: text, line,
          // shape, and other image output must not be affected (per
          // docs/archive/VectorPDF_DevelopmentPlan.md M5 "fail gracefully" rule).
        end;
      end;
    end;
  end;

  function BuildUnicodeFontWidths(const AFont: TPdfUnicodeFontResource): AnsiString;
  var
    GlyphIds: TArray<Word>;
    Widths: TArray<Integer>;
    I: Integer;
    J: Integer;
    TempGlyph: Word;
    TempWidth: Integer;
  begin
    Result := '[';
    GlyphIds := Copy(AFont.UsedGlyphIds);
    Widths := Copy(AFont.Widths1000);
    for I := 0 to High(GlyphIds) - 1 do
      for J := I + 1 to High(GlyphIds) do
        if GlyphIds[J] < GlyphIds[I] then
        begin
          TempGlyph := GlyphIds[I];
          GlyphIds[I] := GlyphIds[J];
          GlyphIds[J] := TempGlyph;
          TempWidth := Widths[I];
          Widths[I] := Widths[J];
          Widths[J] := TempWidth;
        end;

    for I := 0 to High(GlyphIds) do
      Result := Result +
        AnsiString(IntToStr(GlyphIds[I]) + ' [' + IntToStr(Widths[I]) + '] ');
    Result := Result + ']';
  end;

  function BuildIdentityCIDToGIDMap(const AFont: TPdfUnicodeFontResource): TBytes;
  var
    MaxGlyphId: Integer;
    I: Integer;
  begin
    MaxGlyphId := 0;
    for I := 0 to High(AFont.UsedGlyphIds) do
      if AFont.UsedGlyphIds[I] > MaxGlyphId then
        MaxGlyphId := AFont.UsedGlyphIds[I];

    SetLength(Result, (MaxGlyphId + 1) * 2);
    for I := 0 to MaxGlyphId do
    begin
      Result[I * 2] := Byte((I shr 8) and $FF);
      Result[I * 2 + 1] := Byte(I and $FF);
    end;
  end;

  function BuildToUnicodeCMap(const AFont: TPdfUnicodeFontResource): AnsiString;
  var
    I: Integer;
    EntryCount: Integer;
  begin
    EntryCount := 0;
    for I := 0 to High(AFont.UsedGlyphIds) do
      if AFont.UnicodeHexValues[I] <> '' then
        Inc(EntryCount);

    Result :=
      '/CIDInit /ProcSet findresource begin' + #10 +
      '12 dict begin' + #10 +
      'begincmap' + #10 +
      '/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def' + #10 +
      '/CMapName /' + AFont.BaseFontName + '-ToUnicode def' + #10 +
      '/CMapType 2 def' + #10 +
      '1 begincodespacerange' + #10 +
      '<0000> <FFFF>' + #10 +
      'endcodespacerange' + #10 +
      AnsiString(IntToStr(EntryCount)) + ' beginbfchar' + #10;

    for I := 0 to High(AFont.UsedGlyphIds) do
      if AFont.UnicodeHexValues[I] <> '' then
        Result := Result + '<' + AnsiString(IntToHex(AFont.UsedGlyphIds[I], 4)) +
          '> <' + AFont.UnicodeHexValues[I] + '>' + #10;

    Result := Result +
      'endbfchar' + #10 +
      'endcmap' + #10 +
      'CMapName currentdict /CMap defineresource pop' + #10 +
      'end' + #10 +
      'end';
  end;

begin
  if not Assigned(ADocument) then
    raise EArgumentNilException.Create('ADocument');
  if not Assigned(AStream) then
    raise EArgumentNilException.Create('AStream');

  MeasureBmp := TBitmap.Create;
  // DP-14 / H-4: measurement runs at the 96-dpi geometry reference so wrap
  // points do not follow the display scale.
  NormalizeFontToReferenceDPI(MeasureBmp.Canvas.Font);
  try
    SetLength(PageContents, ADocument.Pages.Count);
    SetLength(PageImages, ADocument.Pages.Count);
    SetLength(PageObjNos, ADocument.Pages.Count);
    SetLength(PageContentObjNos, ADocument.Pages.Count);

    // Pass 1: build each page's content stream and image list. Image
    // object numbers are not yet known here.
    for PageIndex := 0 to ADocument.Pages.Count - 1 do
      PageContents[PageIndex] :=
        BuildPageContent(ADocument.Pages[PageIndex], PageImages[PageIndex], UnicodeFonts);

    // Pass 2: assign object numbers now that every page's image count is
    // known. Object 1 = Catalog, Object 2 = Pages; page/content/image
    // objects follow sequentially, page by page.
    NextObjNo := 3;
    for PageIndex := 0 to ADocument.Pages.Count - 1 do
    begin
      PageObjNos[PageIndex] := NextObjNo;
      Inc(NextObjNo);
      PageContentObjNos[PageIndex] := NextObjNo;
      Inc(NextObjNo);

      for I := 0 to High(PageImages[PageIndex]) do
      begin
        PageImages[PageIndex][I].ObjectNo := NextObjNo;
        Inc(NextObjNo);
        if Length(PageImages[PageIndex][I].SMaskBytes) > 0 then
        begin
          PageImages[PageIndex][I].SMaskObjectNo := NextObjNo;
          Inc(NextObjNo);
        end;
      end;
    end;

    for I := 0 to High(UnicodeFonts) do
    begin
      UnicodeFonts[I].Type0ObjectNo := NextObjNo;
      Inc(NextObjNo);
      UnicodeFonts[I].CIDFontObjectNo := NextObjNo;
      Inc(NextObjNo);
      UnicodeFonts[I].DescriptorObjectNo := NextObjNo;
      Inc(NextObjNo);
      UnicodeFonts[I].FontFileObjectNo := NextObjNo;
      Inc(NextObjNo);
      UnicodeFonts[I].CIDToGIDMapObjectNo := NextObjNo;
      Inc(NextObjNo);
      UnicodeFonts[I].ToUnicodeObjectNo := NextObjNo;
      Inc(NextObjNo);
    end;

    // Outline objects follow the fonts so everything numbered above keeps its
    // number: a document without bookmarks is written exactly as before.
    Outline := BuildPdfOutline(ADocument);
    OutlineRootObjNo := 0;
    OutlineItemObjNo := 0;
    if Length(Outline) > 0 then
    begin
      OutlineRootObjNo := NextObjNo;
      Inc(NextObjNo);
      OutlineItemObjNo := NextObjNo;
      Inc(NextObjNo, Length(Outline));
    end;

    // Link annotations come last of all, so a document without hyperlinks keeps
    // every object number it had before.
    SetLength(PageLinks, ADocument.Pages.Count);
    for PageIndex := 0 to ADocument.Pages.Count - 1 do
      for LinkCmd in ADocument.Pages[PageIndex].Commands do
        if (LinkCmd.Kind = eckText) and
           PdfLinkUriLiteral(TReportExportTextCommand(LinkCmd).Hyperlink,
             LinkLiteral) then
        begin
          LinkAnnot.Bounds := TReportExportTextCommand(LinkCmd).Bounds;
          LinkAnnot.Literal := LinkLiteral;
          LinkAnnot.ObjectNo := NextObjNo;
          Inc(NextObjNo);
          SetLength(PageLinks[PageIndex], Length(PageLinks[PageIndex]) + 1);
          PageLinks[PageIndex][High(PageLinks[PageIndex])] := LinkAnnot;
        end;

    ObjectCount := NextObjNo - 1;
    SetLength(Offsets, ObjectCount + 1);

    // Pass 3: write the file.
    WriteAnsi('%PDF-1.4' + #10);

    BeginObject(1);
    if OutlineRootObjNo > 0 then
      WriteAnsi(AnsiString('<< /Type /Catalog /Pages 2 0 R /Outlines ' +
        IntToStr(OutlineRootObjNo) + ' 0 R /PageMode /UseOutlines >>') + #10)
    else
      WriteAnsi('<< /Type /Catalog /Pages 2 0 R >>' + #10);
    EndObject;

    BeginObject(2);
    WriteAnsi('<< /Type /Pages /Count ' +
      AnsiString(IntToStr(ADocument.Pages.Count)) + ' /Kids [');
    for PageIndex := 0 to ADocument.Pages.Count - 1 do
      WriteAnsi(AnsiString(IntToStr(PageObjNos[PageIndex]) + ' 0 R '));
    WriteAnsi('] >>' + #10);
    EndObject;

    for PageIndex := 0 to ADocument.Pages.Count - 1 do
    begin
      BeginObject(PageObjNos[PageIndex]);
      WriteAnsi('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ' +
        PdfNumber(ADocument.Pages[PageIndex].Width) + ' ' +
        PdfNumber(ADocument.Pages[PageIndex].Height) +
        '] /Resources << /Font << ' +
        '/F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> ' +
        '/F2 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >> ' +
        '/F3 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Oblique >> ' +
        '/F4 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica-BoldOblique >> ');
      for I := 0 to High(UnicodeFonts) do
        WriteAnsi(' /' + UnicodeFonts[I].ResourceName + ' ' +
          AnsiString(IntToStr(UnicodeFonts[I].Type0ObjectNo)) + ' 0 R');
      WriteAnsi(' >>');   // close /Resources /Font

      if Length(PageImages[PageIndex]) > 0 then
      begin
        WriteAnsi(' /XObject <<');
        for I := 0 to High(PageImages[PageIndex]) do
          WriteAnsi(' /' + PageImages[PageIndex][I].Name + ' ' +
            AnsiString(IntToStr(PageImages[PageIndex][I].ObjectNo)) + ' 0 R');
        WriteAnsi(' >>');
      end;

      WriteAnsi(' >> /Contents ' +
        AnsiString(IntToStr(PageContentObjNos[PageIndex])) + ' 0 R');
      if Length(PageLinks[PageIndex]) > 0 then
      begin
        WriteAnsi(' /Annots [');
        for I := 0 to High(PageLinks[PageIndex]) do
          WriteAnsi(AnsiString(IntToStr(PageLinks[PageIndex][I].ObjectNo) + ' 0 R '));
        WriteAnsi(']');
      end;
      WriteAnsi(' >>' + #10);
      EndObject;

      BeginObject(PageContentObjNos[PageIndex]);
      Content := PageContents[PageIndex];
      WriteStreamObject('', Content);
      EndObject;

      for I := 0 to High(PageImages[PageIndex]) do
      begin
        Img := PageImages[PageIndex][I];
        BeginObject(Img.ObjectNo);
        WriteAnsi(AnsiString(
          '<< /Type /XObject /Subtype /Image /Width ' + IntToStr(Img.Width) +
          ' /Height ' + IntToStr(Img.Height) +
          ' /ColorSpace ' + string(Img.ColorSpace) +
          ' /BitsPerComponent ' + IntToStr(Img.BitsPerComponent) +
          Img.Decode +
          ' /Filter ') +
          Img.Filter +
          AnsiString(' /Length ' + IntToStr(Length(Img.Bytes))));
        if Img.SMaskObjectNo > 0 then
          WriteAnsi(AnsiString(' /SMask ' + IntToStr(Img.SMaskObjectNo) + ' 0 R'));
        WriteAnsi(' >>' + #10);
        WriteAnsi('stream' + #10);
        WriteAnsi(BytesToAnsiString(Img.Bytes));
        WriteAnsi(#10 + 'endstream' + #10);
        EndObject;

        if Img.SMaskObjectNo > 0 then
        begin
          BeginObject(Img.SMaskObjectNo);
          WriteAnsi(AnsiString(
            '<< /Type /XObject /Subtype /Image /Width ' + IntToStr(Img.Width) +
            ' /Height ' + IntToStr(Img.Height) +
            ' /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter ') +
            Img.Filter +
            AnsiString(' /Length ' + IntToStr(Length(Img.SMaskBytes)) + ' >>' + #10));
          WriteAnsi('stream' + #10);
          WriteAnsi(BytesToAnsiString(Img.SMaskBytes));
          WriteAnsi(#10 + 'endstream' + #10);
          EndObject;
        end;
      end;
    end;

    for I := 0 to High(UnicodeFonts) do
    begin
      BeginObject(UnicodeFonts[I].Type0ObjectNo);
      WriteAnsi('<< /Type /Font /Subtype /Type0 /BaseFont /' +
        UnicodeFonts[I].BaseFontName +
        ' /Encoding /Identity-H /DescendantFonts [' +
        AnsiString(IntToStr(UnicodeFonts[I].CIDFontObjectNo)) + ' 0 R]' +
        ' /ToUnicode ' + AnsiString(IntToStr(UnicodeFonts[I].ToUnicodeObjectNo)) +
        ' 0 R >>' + #10);
      EndObject;

      BeginObject(UnicodeFonts[I].CIDFontObjectNo);
      WriteAnsi('<< /Type /Font /Subtype /CIDFontType2 /BaseFont /' +
        UnicodeFonts[I].BaseFontName +
        ' /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> ' +
        '/FontDescriptor ' + AnsiString(IntToStr(UnicodeFonts[I].DescriptorObjectNo)) + ' 0 R ' +
        '/DW 1000 /W ' + BuildUnicodeFontWidths(UnicodeFonts[I]) + ' ' +
        '/CIDToGIDMap ' + AnsiString(IntToStr(UnicodeFonts[I].CIDToGIDMapObjectNo)) + ' 0 R >>' + #10);
      EndObject;

      BeginObject(UnicodeFonts[I].DescriptorObjectNo);
      WriteAnsi('<< /Type /FontDescriptor /FontName /' + UnicodeFonts[I].BaseFontName +
        ' /Flags ' + AnsiString(IntToStr(UnicodeFonts[I].Flags)) +
        ' /FontBBox [' +
        AnsiString(IntToStr(UnicodeFonts[I].FontBBoxLeft)) + ' ' +
        AnsiString(IntToStr(UnicodeFonts[I].FontBBoxBottom)) + ' ' +
        AnsiString(IntToStr(UnicodeFonts[I].FontBBoxRight)) + ' ' +
        AnsiString(IntToStr(UnicodeFonts[I].FontBBoxTop)) + '] ' +
        '/ItalicAngle ' + AnsiString(IntToStr(UnicodeFonts[I].ItalicAngle)) +
        ' /Ascent ' + AnsiString(IntToStr(UnicodeFonts[I].Ascent)) +
        ' /Descent ' + AnsiString(IntToStr(UnicodeFonts[I].Descent)) +
        ' /CapHeight ' + AnsiString(IntToStr(UnicodeFonts[I].CapHeight)) +
        ' /StemV 80 /FontFile2 ' +
        AnsiString(IntToStr(UnicodeFonts[I].FontFileObjectNo)) + ' 0 R >>' + #10);
      EndObject;

      BeginObject(UnicodeFonts[I].FontFileObjectNo);
      // Embed only the glyphs actually used.  TTC-aware: GDI GetFontData can
      // return TrueType Collection bytes (whole 'ttcf' container, or the file
      // with its TTC header stripped, leaving collection-absolute offsets);
      // the font's family name and style select the matching face for
      // subsetting.  The whole-font fallback is retained when no face matches
      // or parsing fails.
      SubsetFontBytes := SubsetTrueTypeFontForFamily(UnicodeFonts[I].FontFileBytes,
        UnicodeFonts[I].UsedGlyphIds,
        UnicodeFonts[I].FontName,
        fsBold in UnicodeFonts[I].FontStyle,
        fsItalic in UnicodeFonts[I].FontStyle);
      WriteStreamObject(
        ' /Length1 ' + AnsiString(IntToStr(Length(SubsetFontBytes))),
        BytesToAnsiString(SubsetFontBytes));
      EndObject;

      Content := BytesToAnsiString(BuildIdentityCIDToGIDMap(UnicodeFonts[I]));
      BeginObject(UnicodeFonts[I].CIDToGIDMapObjectNo);
      WriteStreamObject('', Content);
      EndObject;

      Content := BuildToUnicodeCMap(UnicodeFonts[I]);
      BeginObject(UnicodeFonts[I].ToUnicodeObjectNo);
      WriteStreamObject('', Content);
      EndObject;
    end;

    if Length(Outline) > 0 then
    begin
      BeginObject(OutlineRootObjNo);
      // Top-level items: the first has no parent, the last has no next.
      Content := '';
      for I := 0 to High(Outline) do
        if Outline[I].Parent = -1 then
        begin
          if Content = '' then
            Content := AnsiString(' /First ' + IntToStr(OutlineItemObjNo + I) + ' 0 R');
        end;
      for I := High(Outline) downto 0 do
        if Outline[I].Parent = -1 then
        begin
          Content := Content +
            AnsiString(' /Last ' + IntToStr(OutlineItemObjNo + I) + ' 0 R');
          Break;
        end;
      WriteAnsi('<< /Type /Outlines' + Content + ' /Count ' +
        AnsiString(IntToStr(Length(Outline))) + ' >>' + #10);
      EndObject;

      for I := 0 to High(Outline) do
      begin
        BeginObject(OutlineItemObjNo + I);
        Content := '<< /Title ' + PdfTextStringHex(Outline[I].Title);
        if Outline[I].Parent >= 0 then
          Content := Content + AnsiString(' /Parent ' +
            IntToStr(OutlineItemObjNo + Outline[I].Parent) + ' 0 R')
        else
          Content := Content + AnsiString(' /Parent ' +
            IntToStr(OutlineRootObjNo) + ' 0 R');
        if Outline[I].Prev >= 0 then
          Content := Content + AnsiString(' /Prev ' +
            IntToStr(OutlineItemObjNo + Outline[I].Prev) + ' 0 R');
        if Outline[I].Next >= 0 then
          Content := Content + AnsiString(' /Next ' +
            IntToStr(OutlineItemObjNo + Outline[I].Next) + ' 0 R');
        if Outline[I].First >= 0 then
          Content := Content + AnsiString(' /First ' +
            IntToStr(OutlineItemObjNo + Outline[I].First) + ' 0 R /Last ' +
            IntToStr(OutlineItemObjNo + Outline[I].Last) + ' 0 R /Count ' +
            IntToStr(Outline[I].Count));
        Content := Content + AnsiString(' /Dest [' +
          IntToStr(PageObjNos[Outline[I].PageIndex]) + ' 0 R /XYZ 0 ') +
          PdfNumber(ADocument.Pages[Outline[I].PageIndex].Height -
            Outline[I].Y) + ' null] >>' + #10;
        WriteAnsi(Content);
        EndObject;
      end;
    end;

    for PageIndex := 0 to High(PageLinks) do
      for I := 0 to High(PageLinks[PageIndex]) do
      begin
        LinkAnnot := PageLinks[PageIndex][I];
        BeginObject(LinkAnnot.ObjectNo);
        WriteAnsi('<< /Type /Annot /Subtype /Link /Rect [' +
          PdfNumber(LinkAnnot.Bounds.Left) + ' ' +
          PdfNumber(ADocument.Pages[PageIndex].Height - LinkAnnot.Bounds.Bottom) + ' ' +
          PdfNumber(LinkAnnot.Bounds.Right) + ' ' +
          PdfNumber(ADocument.Pages[PageIndex].Height - LinkAnnot.Bounds.Top) +
          '] /Border [0 0 0] /A << /S /URI /URI (' + LinkAnnot.Literal +
          ') >> >>' + #10);
        EndObject;
      end;

    XRefOffset := AStream.Position;
    WriteAnsi('xref' + #10);
    WriteAnsi(AnsiString('0 ' + IntToStr(ObjectCount + 1) + #10));
    WriteAnsi('0000000000 65535 f' + PDF_XREF_EOL);
    for I := 1 to ObjectCount do
      WriteAnsi(AnsiString(Format('%.10d 00000 n', [Offsets[I]]) + PDF_XREF_EOL));
    WriteAnsi('trailer' + #10);
    WriteAnsi(AnsiString('<< /Size ' + IntToStr(ObjectCount + 1) +
      ' /Root 1 0 R >>' + #10));
    WriteAnsi('startxref' + #10);
    WriteAnsi(AnsiString(IntToStr(XRefOffset) + #10));
    WriteAnsi('%%EOF' + #10);
  finally
    MeasureBmp.Free;
  end;
end;

end.
