unit Vittix.Report.Export.XLSX;

interface

uses
  Classes,
  SysUtils,
  Generics.Collections,
  Generics.Defaults,
{$IFDEF FPC}
  Vittix.Compat.Zip,
{$ELSE}
  Zip,
{$ENDIF}
  Graphics,
  Vittix.Report.Export.Commands;

const
  { Excel's hard worksheet limits (R-11). Files exceeding them open with a
    "repair" prompt in Excel, so the exporter enforces them itself. }
  XLSX_MAX_CELL_CHARS = 32767;
  XLSX_MAX_ROWS       = 1048576;
  XLSX_MAX_COLUMNS    = 16384;

type
  { Raised when the report cannot be represented within Excel's row/column
    limits. (Over-long cell text is truncated instead of raising.) }
  EXlsxLimitExceeded = class(Exception);

  TReportXLSXExporter = class
  public
    class procedure ExportToStream(APages: TObjectList<TReportExportPage>; AStream: TStream);
    class procedure ExportToFile(APages: TObjectList<TReportExportPage>; const AFileName: string);
    { Raises EXlsxLimitExceeded when ARows/AColumns exceed Excel's limits. }
    class procedure ValidateGridLimits(ARows, AColumns: Integer); static;
  end;

implementation

uses
  Character,
  Math,
  StrUtils,
  Types,
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
{$IFDEF FPC}
  Vittix.Compat,
{$ENDIF}
  Vittix.Report.Export.Grid;

type
  // Helper to store grouped text objects for grid mapping
  TXLSXCell = record
    Text: string;
    Runs: TArray<TReportExportTextRun>;
    HasRuns: Boolean;
    X, Y: Integer;            // X = bounds left; Y = bounds top + page offset (row grouping key)
    Bounds: TRect;            // page-local command bounds (used by fill/border mapping)
    PageIndex: Integer;
    Column, Section: Integer; // column layout; see CompareColumnPosition
    Row, Col: Integer;        // assigned grid position (1-based)
    FontStyle: TFontStyles;
    FontSize: Integer;
    StyleId: Integer;         // resolved cellXf index
    FillColor: TColor;        // clNone = no fill
    BorderColor: TColor;      // clNone = no border
  end;

  // A rectangle/fill command captured for conservative geometry mapping.
  TXLSXShape = record
    Bounds: TRect;
    PageIndex: Integer;
    Color: TColor;
  end;

  { The write step for WriteAtomic. }
  TXLSXFileWrite = class
    Pages: TObjectList<TReportExportPage>;
    procedure Save(AStream: TStream);
  end;

procedure TXLSXFileWrite.Save(AStream: TStream);
begin
  TReportXLSXExporter.ExportToStream(Pages, AStream);
end;

function CompareXLSXCells(const Left, Right: TXLSXCell): Integer;
begin
  Result := Left.PageIndex - Right.PageIndex;
  if Result = 0 then
    Result := CompareColumnPosition(Left.Section, Left.Column, Left.X,
      Left.Y, Right.Section, Right.Column, Right.X, Right.Y);
end;

class procedure TReportXLSXExporter.ExportToFile(APages: TObjectList<TReportExportPage>;
  const AFileName: string);
var
  Writer: TXLSXFileWrite;
begin
  // R-14: temp file + swap, so a failed export never truncates/leaves a
  // partial target.
  Writer := TXLSXFileWrite.Create;
  try
    Writer.Pages := APages;
    TReportExportFileWriter.WriteAtomic(AFileName, Writer.Save);
  finally
    Writer.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Fill/border mapping heuristic (Phase 4I-7)
//
// The XLSX exporter previously consumed only TReportExportTextCommand; the
// fill and rectangle commands emitted for field backgrounds, field borders,
// shape fills and table grids were silently discarded.
//
// Mapping rule (conservative, deterministic):
//   A fill/rectangle command is applied ONLY to text cells whose full
//   generated bounds lie completely inside the command's geometry on the
//   same page. Commands that do not fully cover at least one text cell are
//   ignored - the exporter never guesses and never emits partial geometry.
//
//   This deliberately excludes barcode bars: each bar is a thin rectangle
//   that can never fully contain a text cell, so bars never become cell
//   styling. Pure white fills (the default page/cell background) are also
//   skipped so table/field backgrounds do not add redundant style entries.
//
// Supported command kinds:
//   TReportExportFillRectangleCommand - text/shape/table/barcode background
//     fills -> XLSX cell fill (when the coverage rule holds).
//   TReportExportRectangleCommand     - text/image/shape/table borders
//     -> XLSX cell border (when the coverage rule holds).
//
// TReportExportLineCommand and TReportExportImageCommand are NOT mapped.
// ---------------------------------------------------------------------------

function RectFullyCovers(const AOuter, AInner: TRect): Boolean;
begin
  Result := (AOuter.Left <= AInner.Left) and (AOuter.Top <= AInner.Top) and
    (AInner.Right <= AOuter.Right) and (AInner.Bottom <= AOuter.Bottom);
end;

function ColorToARGB(AColor: TColor): string;
begin
  // TColor is $00BBGGRR; OOXML wants FFRRGGBB.
  Result := Format('FF%.2X%.2X%.2X',
    [GetRValue(COLORREF(AColor)), GetGValue(COLORREF(AColor)),
     GetBValue(COLORREF(AColor))]);
end;

// XML 1.0 permits #x9 (tab), #xA (LF), #xD (CR) and #x20..#xD7FF plus
// #xE000..#xFFFD. Everything below #32 except tab/LF/CR is invalid, as are
// UTF-16 surrogate halves (invalid unless they form a valid pair - the pair
// case is handled by SanitizeXmlText) and #xFFFE/#xFFFF. Characters above
// #xFFFF cannot occur in a Char.
function IsInvalidXmlChar(const C: Char): Boolean;
begin
  Result := ((C < #32) and (C <> #9) and (C <> #10) and (C <> #13)) or
    ((C >= #$D800) and (C <= #$DFFF)) or
    (C >= #$FFFE);
end;

{ Strips characters that are invalid in XML 1.0 from text destined for a
  worksheet cell (or attribute). Data pasted from Word or sourced from binary
  fields routinely carries control characters such as #0, #1, #11 or #12;
  writing them raw produces sheet XML Excel refuses to open without a repair
  pass. Returns the input unchanged on the (overwhelmingly common) clean fast
  path. Tab, LF, CR and valid surrogate pairs are preserved. }
function SanitizeXmlText(const S: string): string;
var
  I: Integer;
  HasInvalid: Boolean;
  SB: TStringBuilder;
begin
  Result := S;
  HasInvalid := False;
  for I := 1 to Length(S) do
    if IsInvalidXmlChar(S[I]) then
    begin
      HasInvalid := True;
      Break;
    end;
  if not HasInvalid then
    Exit;

  SB := TStringBuilder.Create(Length(S));
  try
    I := 1;
    while I <= Length(S) do
    begin
      // A high surrogate followed by a low surrogate is a valid character
      // even though each half alone falls inside the invalid range.
      if (I < Length(S)) and
         (S[I] >= #$D800) and (S[I] <= #$DBFF) and
         (S[I + 1] >= #$DC00) and (S[I + 1] <= #$DFFF) then
      begin
        SB.Append(S, I - 1, 2); // this overload counts from 0
        Inc(I, 2);
        Continue;
      end;
      if not IsInvalidXmlChar(S[I]) then
        SB.Append(S[I]);
      Inc(I);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function EscapeXMLAttr(const S: string): string;
begin
  // Sanitize first so an invalid control character can never reach the
  // attribute value either (attribute text is subject to the same XML 1.0
  // character rules as element text).
  Result := SanitizeXmlText(S);
  Result := StringReplace(Result, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, #39, '&apos;', [rfReplaceAll]);
end;

function FormatRunFontSize(ASize: Integer): string;
var
  FS: TFormatSettings;
begin
  // Emit the run size without integer coercion so a fractional size supplied
  // by the run model is preserved (the run field is Integer today; widening
  // it is a separate phase). Invariant settings keep the decimal separator
  // '.' regardless of the host locale.
  FS := TFormatSettings.Invariant;
  Result := FormatFloat('0.###', ASize, FS);
end;

function TryGetInvariantNumericCellText(const S: string;
  out ANormalized: string): Boolean;
var
  Dummy: Double;
  UnsignedText, Mantissa, IntegerPart: string;
  ExponentPos, DecimalPos, I, DigitCount: Integer;
begin
  Result := False;
  ANormalized := '';
  if (S = '') or (Trim(S) <> S) then
    Exit;

  DigitCount := 0;
  for I := 1 to Length(S) do
    if CharInSet(S[I], ['0'..'9']) then
      Inc(DigitCount)
    else if not CharInSet(S[I], ['+', '-', '.', 'e', 'E']) then
      Exit;
  if (DigitCount = 0) or
     (not TryStrToFloat(S, Dummy, TFormatSettings.Invariant)) then
    Exit;

  UnsignedText := S;
  if CharInSet(UnsignedText[1], ['+', '-']) then
    Delete(UnsignedText, 1, 1);
  ExponentPos := Pos('e', LowerCase(UnsignedText));
  if ExponentPos > 0 then
    Mantissa := Copy(UnsignedText, 1, ExponentPos - 1)
  else
    Mantissa := UnsignedText;
  DecimalPos := Pos('.', Mantissa);
  if DecimalPos > 0 then
    IntegerPart := Copy(Mantissa, 1, DecimalPos - 1)
  else
    IntegerPart := Mantissa;

  // Preserve identifier-like values. Excel discards leading zeroes and stores
  // only 15 significant digits in numeric cells.
  if (Length(IntegerPart) > 1) and (IntegerPart[1] = '0') then
    Exit;
  if (DecimalPos = 0) and (ExponentPos = 0) and (DigitCount > 15) then
    Exit;

  ANormalized := S;
  Result := True;
end;

function NeedsPreserveWhitespace(const S: string): Boolean;
var
  I: Integer;
  InSpace: Boolean;
begin
  Result := False;
  if S = '' then
    Exit;
  // Literal line feeds (from merged line-break runs) must be preserved.
  if Pos(#10, S) > 0 then
    Exit(True);
  // Leading/trailing whitespace is collapsed by XML consumers unless the
  // attribute is present.
  if (S[1] <= ' ') or (S[Length(S)] <= ' ') then
    Exit(True);
  // Runs of consecutive whitespace collapse to a single space by default.
  InSpace := False;
  for I := 1 to Length(S) do
  begin
    if S[I] <= ' ' then
    begin
      if InSpace then
        Exit(True);
      InSpace := True;
    end
    else
      InSpace := False;
  end;
end;

procedure MergeLineBreaks(const ARuns: TArray<TReportExportTextRun>;
  out AMerged: TArray<TReportExportTextRun>);
var
  I: Integer;
  LeadingLF: Boolean;
begin
  // SpreadsheetML rich text has no <br/> element: a line break inside a cell
  // is a literal #10 character in a <t> run.  Break runs are therefore folded
  // into the adjacent text run so the emitted XML stays valid OOXML.
  AMerged := [];
  LeadingLF := False;
  for I := 0 to High(ARuns) do
  begin
    if ARuns[I].IsBreak then
    begin
      if Length(AMerged) = 0 then
        LeadingLF := True
      else
        AMerged[High(AMerged)].Text := AMerged[High(AMerged)].Text + #10;
      Continue;
    end;
    SetLength(AMerged, Length(AMerged) + 1);
    AMerged[High(AMerged)] := ARuns[I];
    if LeadingLF then
    begin
      AMerged[High(AMerged)].Text := #10 + AMerged[High(AMerged)].Text;
      LeadingLF := False;
    end;
  end;
  if LeadingLF then
  begin
    // Only breaks were present; keep a newline-only run so the break survives.
    SetLength(AMerged, Length(AMerged) + 1);
    AMerged[High(AMerged)] := Default(TReportExportTextRun);
    AMerged[High(AMerged)].Text := #10;
    AMerged[High(AMerged)].FontName := 'Calibri';
    AMerged[High(AMerged)].FontSize := 11;
    AMerged[High(AMerged)].FontColor := clBlack;
  end;
end;
class procedure TReportXLSXExporter.ValidateGridLimits(ARows, AColumns: Integer);
begin
  if ARows > XLSX_MAX_ROWS then
    raise EXlsxLimitExceeded.CreateFmt(
      'XLSX export needs %d rows; Excel supports at most %d per sheet.',
      [ARows, XLSX_MAX_ROWS]);
  if AColumns > XLSX_MAX_COLUMNS then
    raise EXlsxLimitExceeded.CreateFmt(
      'XLSX export needs %d columns; Excel supports at most %d per sheet.',
      [AColumns, XLSX_MAX_COLUMNS]);
end;

// Truncates text to Excel's per-cell limit without splitting a surrogate pair.
function ClampCellText(const S: string): string;
var
  Cut: Integer;
begin
  if Length(S) <= XLSX_MAX_CELL_CHARS then
    Exit(S);
  Cut := XLSX_MAX_CELL_CHARS;
  if S[Cut].IsHighSurrogate then
    Dec(Cut);
  Result := Copy(S, 1, Cut);
end;

// The cell limit applies to the whole rich-text cell: clamp cumulatively.
// A line-break run later becomes one literal LF, so it counts as one char.
function ClampRuns(const ARuns: TArray<TReportExportTextRun>):
  TArray<TReportExportTextRun>;
var
  Remaining, RunLen, Cut, I: Integer;
  Run: TReportExportTextRun;
begin
  Result := nil;
  Remaining := XLSX_MAX_CELL_CHARS;
  for I := 0 to High(ARuns) do
  begin
    Run := ARuns[I];
    if Run.IsBreak then
      RunLen := 1
    else
      RunLen := Length(Run.Text);
    if RunLen > Remaining then
    begin
      if (not Run.IsBreak) and (Remaining > 0) then
      begin
        Cut := Remaining;
        if Run.Text[Cut].IsHighSurrogate then
          Dec(Cut);
        Run.Text := Copy(Run.Text, 1, Cut);
        Result := Result + [Run];
      end;
      Break;
    end;
    Dec(Remaining, RunLen);
    Result := Result + [Run];
  end;
end;

class procedure TReportXLSXExporter.ExportToStream(APages: TObjectList<TReportExportPage>;
  AStream: TStream);
var
  Zip: TZipFile;
  ContentTypes, Rels, Workbook, WorkbookRels, Sheet1, Styles: TStringStream;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  TextCmd: TReportExportTextCommand;
  FillCmd: TReportExportFillRectangleCommand;
  RectCmd: TReportExportRectangleCommand;
  AllCells: TList<TXLSXCell>;
  Cell: TXLSXCell;
  Shape: TXLSXShape;
  I: Integer;
  PageIdx: Integer;
  LastY: Integer;
  LastColumn: Integer;
  EscapedText: string;
  ColWidths: TDictionary<Integer, Integer>; // col index -> max text length
  ColIdxWidth: Integer;
  ColsElement: string;
  IsNumeric: Boolean;
  NumericText: string;
  MergedRuns: TArray<TReportExportTextRun>;
  StyleId: Integer;
  ColLetter: string;
  // Fill/border capture and style-table bookkeeping
  Fills: TList<TXLSXShape>;
  Borders: TList<TXLSXShape>;
  FillIds: TDictionary<Integer, Integer>;   // TColor -> fill id (>= 2)
  BorderIds: TDictionary<Integer, Integer>; // TColor -> border id (>= 1)
  XfIds: TDictionary<string, Integer>;      // 'font:fill:border' -> cellXf id
  NextFillId, NextBorderId, NextXfId: Integer;
  FontId, FillId, BorderId, Key: Integer;
  XfKey: string;
  BorderColorText: string;
  FillsXml, BordersXml, CellXfsXml: string;
  SheetXml: string;
  CurrentRow: Integer;
  RowCounter: Integer;
  ColumnPositions: TList<Integer>;
  FillOrder, BorderOrder: TList<Integer>;  // deterministic creation order
  XfOrder: TList<string>;
  DecoratedFonts: TArray<string>; // underlined / struck-out fonts, ids 3..
  DecoratedFont, DecoratedXml: string;
  Tops: TDictionary<Integer, Integer>;
  Top: Integer;
  Item: TXLSXCell;
  ColPair: TPair<Integer, Integer>;
  CN: Integer;
  Parts: TArray<string>;
  Run: TReportExportTextRun;
  RunFontName: string;
  RunFontSize: Integer;
  RunColor: TColor;
  RunText: string;
begin
  AllCells := TList<TXLSXCell>.Create;
  ColWidths := TDictionary<Integer, Integer>.Create;
  Fills := TList<TXLSXShape>.Create;
  Borders := TList<TXLSXShape>.Create;
  FillIds := TDictionary<Integer, Integer>.Create;
  BorderIds := TDictionary<Integer, Integer>.Create;
  XfIds := TDictionary<string, Integer>.Create;
  FillOrder := TList<Integer>.Create;
  BorderOrder := TList<Integer>.Create;
  XfOrder := TList<string>.Create;
  ColumnPositions := TList<Integer>.Create;
  try
    // Collect all text from all pages
    for PageIdx := 0 to APages.Count - 1 do
    begin
      Page := APages[PageIdx];
      for Cmd in Page.Commands do
      begin
        if Cmd is TReportExportTextCommand then
        begin
          TextCmd := TReportExportTextCommand(Cmd);
          if Trim(TextCmd.Text) <> '' then
          begin
            // R-11: Excel rejects cells over 32,767 characters.
            Cell.Text := ClampCellText(TextCmd.Text);
            Cell.Runs := ClampRuns(TextCmd.Runs);
            Cell.HasRuns := Length(TextCmd.Runs) > 0;
            // A column's cells line up under the first column's.
            Cell.X := TextCmd.Bounds.Left - TextCmd.ColumnOffset;
            Cell.Column := TextCmd.ColumnIndex;
            Cell.Y := TextCmd.Bounds.Top + (PageIdx * 2000); // offset pages vertically
            Cell.Bounds := TextCmd.Bounds;
            Cell.PageIndex := PageIdx;
            Cell.Row := 0;
            Cell.Col := 0;
            Cell.FontStyle := TextCmd.FontStyle;
            Cell.FontSize := TextCmd.FontSize;
            Cell.FillColor := clNone;
            Cell.BorderColor := clNone;
            AllCells.Add(Cell);
          end;
        end
        else if Cmd is TReportExportFillRectangleCommand then
        begin
          // Pure-white fills are the default background; skip them so
          // table/field backgrounds do not create redundant style entries.
          FillCmd := TReportExportFillRectangleCommand(Cmd);
          if FillCmd.FillColor <> clWhite then
          begin
            Shape.Bounds := FillCmd.Bounds;
            Shape.PageIndex := PageIdx;
            Shape.Color := FillCmd.FillColor;
            Fills.Add(Shape);
          end;
        end
        else if Cmd is TReportExportRectangleCommand then
        begin
          RectCmd := TReportExportRectangleCommand(Cmd);
          Shape.Bounds := RectCmd.Bounds;
          Shape.PageIndex := PageIdx;
          Shape.Color := RectCmd.BorderColor;
          Borders.Add(Shape);
        end;
      end;
    end;

    // Where each page's columns start, to order what spans the page.
    Tops := TDictionary<Integer, Integer>.Create;
    try
      for Item in AllCells do
        if (Item.Column > 0) and
           (not Tops.TryGetValue(Item.PageIndex, Top) or (Item.Y < Top)) then
          Tops.AddOrSetValue(Item.PageIndex, Item.Y);
      for I := 0 to AllCells.Count - 1 do
      begin
        Cell := AllCells[I];
        if not Tops.TryGetValue(Cell.PageIndex, Top) then
          Top := MaxInt;
        Cell.Section := ColumnSection(Cell.Column, Cell.Y, Top);
        AllCells[I] := Cell;
      end;
    finally
      Tops.Free;
    end;

    // Sort by page, then by Y and X, a column at a time
    AllCells.Sort(TComparer<TXLSXCell>.Construct(CompareXLSXCells));

    // R-04: establish one geometry-derived column map for the whole
    // workbook. Per-row ordinal numbering shifted later cells left whenever
    // an earlier object was absent. X positions within five pixels share a
    // column, matching the tolerance already used for row grouping.
    for I := 0 to AllCells.Count - 1 do
    begin
      if GridColumnOf(ColumnPositions, AllCells[I].X) = 0 then
      begin
        AddGridColumn(ColumnPositions, AllCells[I].X);
        // R-11: fail early, before the O(cells x columns) mapping and the
        // sheet assembly below do any more work on an unrepresentable grid.
        TReportXLSXExporter.ValidateGridLimits(0, ColumnPositions.Count);
      end;
    end;
    ColumnPositions.Sort;

    // Assign grid row/column per cell and estimate column widths from content.
    // The row grouping logic (roughly 5 pixels) must stay identical to the
    // row emission pass below.
    LastY := -9999;
    LastColumn := 0;
    RowCounter := 0;
    for I := 0 to AllCells.Count - 1 do
    begin
      Cell := AllCells[I];
      if not SameGridLine(Cell.Y, LastY) or (Cell.Column <> LastColumn) then
      begin
        Inc(RowCounter);
        LastY := Cell.Y;
        LastColumn := Cell.Column;
      end;
      TReportXLSXExporter.ValidateGridLimits(RowCounter, ColumnPositions.Count);
      Cell.Row := RowCounter;
      Cell.Col := GridColumnOf(ColumnPositions, Cell.X);
      if Cell.Col = 0 then
        raise Exception.CreateFmt(
          'Internal XLSX column mapping failed for X=%d.', [Cell.X]);

      // Estimate width: each char ~1.1 units, minimum 8
      ColIdxWidth := Max(8, Ceil(Length(Cell.Text) * 1.1));
      if ColWidths.ContainsKey(Cell.Col) then
        ColWidths[Cell.Col] := Max(ColWidths[Cell.Col], ColIdxWidth)
      else
        ColWidths.Add(Cell.Col, ColIdxWidth);
      AllCells[I] := Cell;
    end;

    // Conservative fill/border mapping: a shape applies to a cell only when
    // the cell's full bounds are covered by the shape geometry on the same
    // page (see the heuristic notes at the top of this unit).
    for I := 0 to AllCells.Count - 1 do
    begin
      Cell := AllCells[I];
      for Key := 0 to Fills.Count - 1 do
      begin
        Shape := Fills[Key];
        if (Shape.PageIndex = Cell.PageIndex) and
           RectFullyCovers(Shape.Bounds, Cell.Bounds) then
        begin
          // First matching fill wins; keeps the result deterministic.
          Cell.FillColor := Shape.Color;
          Break;
        end;
      end;
      for Key := 0 to Borders.Count - 1 do
      begin
        Shape := Borders[Key];
        if (Shape.PageIndex = Cell.PageIndex) and
           RectFullyCovers(Shape.Bounds, Cell.Bounds) then
        begin
          Cell.BorderColor := Shape.Color;
          Break;
        end;
      end;
      AllCells[I] := Cell;
    end;

    // Build <cols> element for column widths
    ColsElement := '<cols>';
    for ColPair in ColWidths do
    begin
      ColLetter := '';
      CN := ColPair.Key;
      while CN > 0 do
      begin
        ColLetter := Char(64 + ((CN - 1) mod 26) + 1) + ColLetter;
        CN := (CN - 1) div 26;
      end;
      ColsElement := ColsElement + Format('<col min="%d" max="%d" width="%d" customWidth="1"/>',
        [ColPair.Key, ColPair.Key, ColPair.Value]);
    end;
    ColsElement := ColsElement + '</cols>';

    // Resolve a cellXf id for every cell. The first three xfs keep their
    // pre-existing font-only meaning (0=normal, 1=bold, 2=bold+italic);
    // fill/border variants are appended deterministically on first use.
    NextFillId := 2;   // fills 0 (none) and 1 (gray125) are the static entries
    NextBorderId := 1; // border 0 is the static empty border
    NextXfId := 3;     // xfs 0..2 are the static font-only entries
    XfIds.Add('0:0:0', 0);
    XfIds.Add('1:0:0', 1);
    XfIds.Add('2:0:0', 2);
    for I := 0 to AllCells.Count - 1 do
    begin
      Cell := AllCells[I];

      // Font id: identical to the pre-existing static mapping.
      if fsBold in Cell.FontStyle then
      begin
        if fsItalic in Cell.FontStyle then
          FontId := 2
        else
          FontId := 1;
      end
      else
        FontId := 0;

      // Underlined, struck-out and italic-only cells need a font of their own:
      // the three built-in ones cover plain, bold and bold italic.
      if (Cell.FontStyle * [fsUnderline, fsStrikeOut] <> []) or
         (Cell.FontStyle * [fsBold, fsItalic] = [fsItalic]) then
      begin
        DecoratedFont := '<font>';
        if fsBold in Cell.FontStyle then
          DecoratedFont := DecoratedFont + '<b/>';
        if fsItalic in Cell.FontStyle then
          DecoratedFont := DecoratedFont + '<i/>';
        if fsStrikeOut in Cell.FontStyle then
          DecoratedFont := DecoratedFont + '<strike/>';
        if fsUnderline in Cell.FontStyle then
          DecoratedFont := DecoratedFont + '<u/>';
        DecoratedFont := DecoratedFont +
          '<sz val="11"/><name val="Calibri"/></font>';
        FontId := 0;
        while (FontId < Length(DecoratedFonts)) and
              (DecoratedFonts[FontId] <> DecoratedFont) do
          Inc(FontId);
        if FontId = Length(DecoratedFonts) then
          DecoratedFonts := DecoratedFonts + [DecoratedFont];
        Inc(FontId, 3);
      end;

      if Cell.FillColor = clNone then
        FillId := 0
      else if not FillIds.TryGetValue(Cell.FillColor, FillId) then
      begin
        FillId := NextFillId;
        Inc(NextFillId);
        FillIds.Add(Cell.FillColor, FillId);
        FillOrder.Add(Cell.FillColor);
      end;

      if Cell.BorderColor = clNone then
        BorderId := 0
      else if not BorderIds.TryGetValue(Cell.BorderColor, BorderId) then
      begin
        BorderId := NextBorderId;
        Inc(NextBorderId);
        BorderIds.Add(Cell.BorderColor, BorderId);
        BorderOrder.Add(Cell.BorderColor);
      end;

      XfKey := Format('%d:%d:%d', [FontId, FillId, BorderId]);
      if not XfIds.TryGetValue(XfKey, Cell.StyleId) then
      begin
        Cell.StyleId := NextXfId;
        Inc(NextXfId);
        XfIds.Add(XfKey, Cell.StyleId);
        XfOrder.Add(XfKey);
      end;

      AllCells[I] := Cell;
    end;

    // Build styles.xml: the three static fonts are preserved unchanged;
    // fills, borders and cellXfs are extended dynamically with correct
    // OOXML count attributes.
    FillsXml := '';
    for Key := 0 to FillOrder.Count - 1 do
      FillsXml := FillsXml + Format('<fill><patternFill patternType="solid">' +
        '<fgColor rgb="%s"/><bgColor indexed="64"/></patternFill></fill>',
        [ColorToARGB(FillOrder[Key])]);

    BordersXml := '';
    for Key := 0 to BorderOrder.Count - 1 do
    begin
      BorderColorText := ColorToARGB(BorderOrder[Key]);
      BordersXml := BordersXml +
        '<border>' +
        '<left style="thin"><color rgb="' + BorderColorText + '"/></left>' +
        '<right style="thin"><color rgb="' + BorderColorText + '"/></right>' +
        '<top style="thin"><color rgb="' + BorderColorText + '"/></top>' +
        '<bottom style="thin"><color rgb="' + BorderColorText + '"/></bottom>' +
        '<diagonal/></border>';
    end;

    CellXfsXml :=
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' +           // xf 0: default
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0"/>' +           // xf 1: bold
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0"/>';            // xf 2: bold+italic
    for Key := 0 to XfOrder.Count - 1 do
    begin
      Parts := XfOrder[Key].Split([':']);
      CellXfsXml := CellXfsXml + Format(
        '<xf numFmtId="0" fontId="%s" fillId="%s" borderId="%s" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>',
        [Parts[0], Parts[1], Parts[2]]);
    end;

    DecoratedXml := '';
    for DecoratedFont in DecoratedFonts do
      DecoratedXml := DecoratedXml + DecoratedFont;

    Styles := TStringStream.Create('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' +
      '<fonts count="' + IntToStr(3 + Length(DecoratedFonts)) + '">' +
      '<font><sz val="11"/><name val="Calibri"/></font>' +                          // style 0: default
      '<font><b/><sz val="11"/><name val="Calibri"/></font>' +                      // style 1: bold
      '<font><b/><i/><sz val="11"/><name val="Calibri"/></font>' +                  // style 2: bold+italic
      DecoratedXml +
      '</fonts>' +
      '<fills count="' + IntToStr(2 + FillOrder.Count) + '">' +
      '<fill><patternFill patternType="none"/></fill>' +
      '<fill><patternFill patternType="gray125"/></fill>' +
      FillsXml +
      '</fills>' +
      '<borders count="' + IntToStr(1 + BorderOrder.Count) + '"><border/>' +
      BordersXml +
      '</borders>' +
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' +
      '<cellXfs count="' + IntToStr(3 + XfOrder.Count) + '">' +
      CellXfsXml +
      '</cellXfs>' +
      '</styleSheet>', TEncoding.UTF8);

    // Generate XML streams
    ContentTypes := TStringStream.Create('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
      '<Default Extension="xml" ContentType="application/xml"/>' +
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>' +
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>' +
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' +
      '</Types>', TEncoding.UTF8);

    Rels := TStringStream.Create('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>' +
      '</Relationships>', TEncoding.UTF8);

    Workbook := TStringStream.Create('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">' +
      '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets>' +
      '</workbook>', TEncoding.UTF8);

    WorkbookRels := TStringStream.Create('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>' +
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>' +
      '</Relationships>', TEncoding.UTF8);

    // The worksheet XML is assembled as a plain string and wrapped in a
    // TStringStream afterwards. (Appending to an already-constructed UTF-8
    // TStringStream produced corrupted entry data in TZipFile.Add.)
    SheetXml := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' +
      ColsElement +
      '<sheetData>';

    try
      // Build rows using the grid positions assigned in the pre-pass above
      // (identical row grouping: rows change when Y moves more than 5 px).
      CurrentRow := 0;

      for I := 0 to AllCells.Count - 1 do
      begin
        Cell := AllCells[I];

        if Cell.Row <> CurrentRow then
        begin
          if CurrentRow > 0 then
            SheetXml := SheetXml + '</row>';
          CurrentRow := Cell.Row;
          SheetXml := SheetXml + '<row r="' + IntToStr(CurrentRow) + '">';
        end;

        // Escape XML chars (EscapeXMLAttr also strips XML-invalid control
        // characters so the sheet stays parseable; R-10)
        EscapedText := EscapeXMLAttr(Cell.Text);

        // Resolved cellXf: font-only ids 0..2 match the historical mapping;
        // fill/border variants were appended in the style resolution pass.
        StyleId := Cell.StyleId;

        // The command model carries rendered text rather than the source
        // field type, so infer numbers conservatively. Rich text and values
        // Excel would alter (identifiers and >15-digit integers) stay text.
        IsNumeric := (not Cell.HasRuns) and
          TryGetInvariantNumericCellText(Cell.Text, NumericText);

        // Build cell reference (supports A-ZZ columns)
        ColLetter := '';
        CN := Cell.Col;
        while CN > 0 do
        begin
          ColLetter := Char(64 + ((CN - 1) mod 26) + 1) + ColLetter;
          CN := (CN - 1) div 26;
        end;

        if IsNumeric then
          SheetXml := SheetXml + Format('<c r="%s%d" s="%d"><v>%s</v></c>',
            [ColLetter, Cell.Row, StyleId, NumericText])
        else if Cell.HasRuns then
        begin
          // Line-break runs are folded into adjacent text runs as a literal
          // LF (SpreadsheetML has no <br/> element inside <is>).
          MergedRuns := [];
          MergeLineBreaks(Cell.Runs, MergedRuns);
          SheetXml := SheetXml + Format('<c r="%s%d" s="%d" t="inlineStr"><is>', [ColLetter, Cell.Row, StyleId]);
          for Run in MergedRuns do
          begin
            RunFontName := Run.FontName;
            if RunFontName = '' then RunFontName := 'Calibri';
            RunFontSize := Run.FontSize;
            if RunFontSize <= 0 then RunFontSize := 11;

            RunColor := Run.FontColor;
            if RunColor = clNone then RunColor := clBlack;

            SheetXml := SheetXml + '<r><rPr>';
            SheetXml := SheetXml + Format('<rFont val="%s"/>', [EscapeXMLAttr(RunFontName)]);
            SheetXml := SheetXml + Format('<sz val="%s"/>', [FormatRunFontSize(RunFontSize)]);
            SheetXml := SheetXml + Format('<color rgb="%s"/>', [ColorToARGB(RunColor)]);

            if fsBold in Run.FontStyle then
              SheetXml := SheetXml + '<b/>';
            if fsItalic in Run.FontStyle then
              SheetXml := SheetXml + '<i/>';
            if fsStrikeOut in Run.FontStyle then
              SheetXml := SheetXml + '<strike/>';
            if fsUnderline in Run.FontStyle then
              SheetXml := SheetXml + '<u/>';

            SheetXml := SheetXml + '</rPr>';

            // Shared escape (also strips XML-invalid control characters).
            // NeedsPreserveWhitespace below must test the *unsanitized* run
            // text so run-level whitespace intent is unchanged.
            RunText := EscapeXMLAttr(Run.Text);

            if NeedsPreserveWhitespace(Run.Text) then
              SheetXml := SheetXml + Format('<t xml:space="preserve">%s</t></r>', [RunText])
            else
              SheetXml := SheetXml + '<t>' + RunText + '</t></r>';
          end;
          SheetXml := SheetXml + '</is></c>';
        end
        else
        begin
          if NeedsPreserveWhitespace(Cell.Text) then
            SheetXml := SheetXml + Format('<c r="%s%d" s="%d" t="inlineStr"><is><t xml:space="preserve">%s</t></is></c>',
              [ColLetter, Cell.Row, StyleId, EscapedText])
          else
            SheetXml := SheetXml + Format('<c r="%s%d" s="%d" t="inlineStr"><is><t>%s</t></is></c>',
              [ColLetter, Cell.Row, StyleId, EscapedText]);
        end;
      end;
      if CurrentRow > 0 then
        SheetXml := SheetXml + '</row>';

      SheetXml := SheetXml + '</sheetData></worksheet>';
      Sheet1 := TStringStream.Create(SheetXml, TEncoding.UTF8);
      Sheet1.Position := 0;
      Styles.Position := 0;
      ContentTypes.Position := 0;
      Rels.Position := 0;
      Workbook.Position := 0;
      WorkbookRels.Position := 0;

      Zip := TZipFile.Create;
      try
        Zip.Open(AStream, zmWrite);
        Zip.Add(ContentTypes, '[Content_Types].xml');
        Zip.Add(Rels, '_rels/.rels');
        Zip.Add(Workbook, 'xl/workbook.xml');
        Zip.Add(WorkbookRels, 'xl/_rels/workbook.xml.rels');
        Zip.Add(Sheet1, 'xl/worksheets/sheet1.xml');
        Zip.Add(Styles, 'xl/styles.xml');
        Zip.Close;
      finally
        Zip.Free;
      end;
    finally
      Styles.Free;
      ContentTypes.Free;
      Rels.Free;
      Workbook.Free;
      WorkbookRels.Free;
      Sheet1.Free;
    end;
  finally
    ColumnPositions.Free;
    XfOrder.Free;
    BorderOrder.Free;
    FillOrder.Free;
    XfIds.Free;
    BorderIds.Free;
    FillIds.Free;
    Borders.Free;
    Fills.Free;
    ColWidths.Free;
    AllCells.Free;
  end;
end;

end.
