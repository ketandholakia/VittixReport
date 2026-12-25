unit Vittix.Report.Export.CSV;

interface

uses
  Classes,
  SysUtils,
  Generics.Collections,
  Vittix.Report.Export.Commands;

type
  TReportCSVOptions = record
    Delimiter: Char;
    { False: column headers appear once; page headers, page footers and
      overlays are left out. }
    IncludeRepeatedBands: Boolean;
    { Prefixes ' to text a spreadsheet would run as a formula. }
    FormulaProtection: Boolean;
    { Comma, repeated bands left out, formula protection on. }
    class function Defaults: TReportCSVOptions; static;
  end;

  TReportCSVExporter = class
  public
    class procedure ExportToStream(APages: TObjectList<TReportExportPage>;
      AStream: TStream); overload;
    class procedure ExportToStream(APages: TObjectList<TReportExportPage>;
      AStream: TStream; const AOptions: TReportCSVOptions); overload;
    class procedure ExportToFile(APages: TObjectList<TReportExportPage>;
      const AFileName: string); overload;
    class procedure ExportToFile(APages: TObjectList<TReportExportPage>;
      const AFileName: string; const AOptions: TReportCSVOptions); overload;
  end;

implementation

uses
  Generics.Defaults,
  Vittix.Report.Export.Grid;

type
  TCSVCell = record
    Text: string;
    X, Y, Page: Integer;
    Column, Section: Integer; // column layout; see CompareColumnPosition
    Role: TReportExportBandRole;
    Order: Integer; // capture order, so equal positions sort the same every run
  end;

class function TReportCSVOptions.Defaults: TReportCSVOptions;
begin
  Result.Delimiter := ',';
  Result.IncludeRepeatedBands := False;
  Result.FormulaProtection := True;
end;

// The text as shown: rich-text runs without their markup.
function CellText(ACommand: TReportExportTextCommand): string;
var
  I: Integer;
begin
  if Length(ACommand.Runs) = 0 then
    Exit(ACommand.Text);
  Result := '';
  for I := 0 to High(ACommand.Runs) do
    if ACommand.Runs[I].IsBreak then
      Result := Result + sLineBreak
    else
      Result := Result + ACommand.Runs[I].Text;
end;

// A signed figure such as -5, -1,234.50 or +12%. A spreadsheet reads it as a
// number, so it needs no protection.
function IsSignedNumber(const AText: string): Boolean;
var
  I, Last: Integer;
begin
  Result := False;
  Last := Length(AText);
  if (Last > 0) and (AText[Last] = '%') then
    Dec(Last);
  if (Last < 2) or not CharInSet(AText[1], ['+', '-']) then
    Exit;
  for I := 2 to Last do
    if not CharInSet(AText[I], ['0'..'9', '.', ',', ' ']) and (AText[I] <> #$A0) then
      Exit;
  Result := True;
end;

function CSVField(const AText: string; const AOptions: TReportCSVOptions): string;
begin
  Result := AText;
  if AOptions.FormulaProtection and (Length(Result) > 1) and
     CharInSet(Result[1], ['=', '+', '-', '@', #9, #13]) and
     not IsSignedNumber(Result) then
    Result := '''' + Result
  else if AOptions.FormulaProtection and (Result = '=') then
    Result := '''=';
  if (Result <> '') and
     ((Pos(AOptions.Delimiter, Result) > 0) or (Pos('"', Result) > 0) or
      (Pos(#13, Result) > 0) or (Pos(#10, Result) > 0) or
      (Result[1] = ' ') or (Result[Length(Result)] = ' ')) then
    Result := '"' + StringReplace(Result, '"', '""', [rfReplaceAll]) + '"';
end;

type
  { The write step for WriteAtomic. }
  TCSVFileWrite = class
    Pages: TObjectList<TReportExportPage>;
    Options: TReportCSVOptions;
    procedure Save(AStream: TStream);
  end;

procedure TCSVFileWrite.Save(AStream: TStream);
begin
  TReportCSVExporter.ExportToStream(Pages, AStream, Options);
end;

function CompareCSVCells(const L, R: TCSVCell): Integer;
begin
  Result := L.Page - R.Page;
  if Result = 0 then
    Result := CompareColumnPosition(L.Section, L.Column, L.X, L.Y,
      R.Section, R.Column, R.X, R.Y);
  if Result = 0 then
    Result := L.Order - R.Order;
end;

function CollectCells(APages: TObjectList<TReportExportPage>;
  const AOptions: TReportCSVOptions): TList<TCSVCell>;
var
  Page: Integer;
  Cmd: TReportExportCommand;
  Txt: TReportExportTextCommand;
  Cell: TCSVCell;
  Tops: TDictionary<Integer, Integer>;
  Top: Integer;
  Item: TCSVCell;
  I: Integer;
begin
  Result := TList<TCSVCell>.Create;
  try
    for Page := 0 to APages.Count - 1 do
      for Cmd in APages[Page].Commands do
      begin
        if not (Cmd is TReportExportTextCommand) then
          Continue;
        if not AOptions.IncludeRepeatedBands and
           (Cmd.BandRole in [ebrPageHeader, ebrPageFooter, ebrOverlay]) then
          Continue;
        Txt := TReportExportTextCommand(Cmd);
        Cell.Text := CellText(Txt);
        if Trim(Cell.Text) = '' then
          Continue;
        // A column's fields line up under the first column's.
        Cell.X := Txt.Bounds.Left - Cmd.ColumnOffset;
        Cell.Column := Cmd.ColumnIndex;
        Cell.Y := Txt.Bounds.Top;
        Cell.Page := Page;
        Cell.Role := Cmd.BandRole;
        Cell.Order := Result.Count;
        Result.Add(Cell);
      end;
    // Where each page's columns start, to order what spans the page.
    Tops := TDictionary<Integer, Integer>.Create;
    try
      for Item in Result do
        if (Item.Column > 0) and
           (not Tops.TryGetValue(Item.Page, Top) or (Item.Y < Top)) then
          Tops.AddOrSetValue(Item.Page, Item.Y);
      for I := 0 to Result.Count - 1 do
      begin
        Cell := Result[I];
        if not Tops.TryGetValue(Cell.Page, Top) then
          Top := MaxInt;
        Cell.Section := ColumnSection(Cell.Column, Cell.Y, Top);
        Result[I] := Cell;
      end;
    finally
      Tops.Free;
    end;

    Result.Sort(TComparer<TCSVCell>.Construct(CompareCSVCells));
  except
    Result.Free;
    raise;
  end;
end;

function BuildCSV(APages: TObjectList<TReportExportPage>;
  const AOptions: TReportCSVOptions): string;
var
  Cells: TList<TCSVCell>;
  Columns: TList<Integer>;
  HeadersSeen: TDictionary<string, Boolean>;
  Output: TStringBuilder;
  Fields: TArray<string>;
  Line: string;
  I, First, Column: Integer;
  IsColumnHeader: Boolean;
begin
  if CharInSet(AOptions.Delimiter, ['"', #0, #10, #13]) then
    raise EArgumentException.Create(
      'The CSV delimiter cannot be a quote, a line break or #0.');

  Cells := nil;
  Columns := TList<Integer>.Create;
  HeadersSeen := TDictionary<string, Boolean>.Create;
  Output := TStringBuilder.Create;
  try
    Cells := CollectCells(APages, AOptions);
    for I := 0 to Cells.Count - 1 do
      AddGridColumn(Columns, Cells[I].X);
    Columns.Sort;

    First := 0;
    while First < Cells.Count do
    begin
      SetLength(Fields, 0);
      SetLength(Fields, Columns.Count);
      IsColumnHeader := True;
      I := First;
      // A row is every following cell level with its first one.
      while (I < Cells.Count) and (Cells[I].Page = Cells[First].Page) and
            (Cells[I].Column = Cells[First].Column) and
            SameGridLine(Cells[I].Y, Cells[First].Y) do
      begin
        Column := GridColumnOf(Columns, Cells[I].X) - 1;
        // Two texts in one cell are kept, separated by a space.
        if Fields[Column] = '' then
          Fields[Column] := Cells[I].Text
        else
          Fields[Column] := Fields[Column] + ' ' + Cells[I].Text;
        IsColumnHeader := IsColumnHeader and (Cells[I].Role = ebrColumnHeader);
        Inc(I);
      end;
      First := I;

      for I := 0 to High(Fields) do
        Fields[I] := CSVField(Fields[I], AOptions);
      Line := string.Join(AOptions.Delimiter, Fields);

      // A column header repeats on every page and group; keep the first.
      if IsColumnHeader and not AOptions.IncludeRepeatedBands then
      begin
        if HeadersSeen.ContainsKey(Line) then
          Continue;
        HeadersSeen.Add(Line, True);
      end;
      Output.Append(Line).Append(#13#10);
    end;
    Result := Output.ToString;
  finally
    Output.Free;
    HeadersSeen.Free;
    Columns.Free;
    Cells.Free;
  end;
end;

class procedure TReportCSVExporter.ExportToStream(
  APages: TObjectList<TReportExportPage>; AStream: TStream);
begin
  ExportToStream(APages, AStream, TReportCSVOptions.Defaults);
end;

class procedure TReportCSVExporter.ExportToStream(
  APages: TObjectList<TReportExportPage>; AStream: TStream;
  const AOptions: TReportCSVOptions);
var
  Bytes: TBytes;
begin
  // UTF-8 with a byte-order mark, so Excel reads non-ASCII text correctly.
  Bytes := TEncoding.UTF8.GetPreamble +
    TEncoding.UTF8.GetBytes(BuildCSV(APages, AOptions));
  AStream.WriteBuffer(Bytes[0], Length(Bytes));
end;

class procedure TReportCSVExporter.ExportToFile(
  APages: TObjectList<TReportExportPage>; const AFileName: string);
begin
  ExportToFile(APages, AFileName, TReportCSVOptions.Defaults);
end;

class procedure TReportCSVExporter.ExportToFile(
  APages: TObjectList<TReportExportPage>; const AFileName: string;
  const AOptions: TReportCSVOptions);
var
  Writer: TCSVFileWrite;
begin
  // Temp file and swap, so a failed export never leaves a partial target.
  Writer := TCSVFileWrite.Create;
  try
    Writer.Pages := APages;
    Writer.Options := AOptions;
    TReportExportFileWriter.WriteAtomic(AFileName, Writer.Save);
  finally
    Writer.Free;
  end;
end;

end.
