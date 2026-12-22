unit Frm.Preview.CopyText;

{
  Plain text of rendered pages (the preview's "copy text"). Pure: no UI and no
  clipboard here.

  Text objects are put in reading order and objects on the same visual row are
  joined by a TAB, so columns paste into Excel or Word as columns. Rows are
  separated by line breaks. Images, charts, barcodes and shapes have no text and
  are skipped.
}

interface

uses
  Vittix.Report.Export.Commands;

const
  /// <summary>Upper bound on the characters "copy all" will build.</summary>
  COPY_TEXT_MAX_CHARS = 10 * 1000 * 1000;

function PageToPlainText(APage: TReportExportPage): string;

/// <summary>All pages, a blank line between non-empty pages. When the result
/// would exceed AMaxChars, ATooLarge is set and the result is empty.</summary>
function DocumentToPlainText(ADoc: TReportExportDocument; AMaxChars: Integer;
  out ATooLarge: Boolean): string;

/// <summary>Number of non-empty lines in AText.</summary>
function CountTextLines(const AText: string): Integer;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Frm.Preview.Find;

type
  TTextCell = record
    Bounds: TRect;
    Text: string;
  end;

function CellText(ACmd: TReportExportTextCommand): string;
begin
  Result := CommandPlainText(ACmd);
  // Tabs and line breaks inside one object would break the column layout.
  Result := StringReplace(Result, sLineBreak, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #9, ' ', [rfReplaceAll]);
  Result := Trim(Result);
end;

// Same visual row: the vertical centres are closer than half the shorter
// object's height, so a tall memo does not swallow the fields beside it.
function SameRow(const A, B: TTextCell): Boolean;
begin
  Result := Abs((A.Bounds.Top + A.Bounds.Bottom) -
    (B.Bounds.Top + B.Bounds.Bottom)) <=
    Min(A.Bounds.Height, B.Bounds.Height);
end;

function PageToPlainText(APage: TReportExportPage): string;
var
  Cells: TList<TTextCell>;
  Rows: TObjectList<TList<TTextCell>>;
  Row: TList<TTextCell>;
  Cell: TTextCell;
  Cmd: TReportExportCommand;
  SB: TStringBuilder;
  I, J: Integer;
begin
  Result := '';
  if APage = nil then
    Exit;
  Cells := TList<TTextCell>.Create;
  Rows := TObjectList<TList<TTextCell>>.Create(True);
  SB := TStringBuilder.Create;
  try
    for Cmd in APage.Commands do
      if Cmd is TReportExportTextCommand then
      begin
        Cell.Text := CellText(TReportExportTextCommand(Cmd));
        if Cell.Text = '' then
          Continue;
        Cell.Bounds := TReportExportTextCommand(Cmd).Bounds;
        Cells.Add(Cell);
      end;
    Cells.Sort(TComparer<TTextCell>.Construct(
      function(const A, B: TTextCell): Integer
      begin
        Result := A.Bounds.Top - B.Bounds.Top;
        if Result = 0 then
          Result := A.Bounds.Left - B.Bounds.Left;
      end));
    Row := nil;
    for I := 0 to Cells.Count - 1 do
    begin
      if (Row = nil) or not SameRow(Row[0], Cells[I]) then
      begin
        Row := TList<TTextCell>.Create;
        Rows.Add(Row);
      end;
      Row.Add(Cells[I]);
    end;
    for I := 0 to Rows.Count - 1 do
    begin
      Row := Rows[I];
      Row.Sort(TComparer<TTextCell>.Construct(
        function(const A, B: TTextCell): Integer
        begin
          Result := A.Bounds.Left - B.Bounds.Left;
        end));
      if I > 0 then
        SB.Append(sLineBreak);
      for J := 0 to Row.Count - 1 do
      begin
        if J > 0 then
          SB.Append(#9);
        SB.Append(Row[J].Text);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
    Rows.Free;
    Cells.Free;
  end;
end;

function DocumentToPlainText(ADoc: TReportExportDocument; AMaxChars: Integer;
  out ATooLarge: Boolean): string;
var
  SB: TStringBuilder;
  I: Integer;
  PageText: string;
begin
  Result := '';
  ATooLarge := False;
  if ADoc = nil then
    Exit;
  SB := TStringBuilder.Create;
  try
    for I := 0 to ADoc.Pages.Count - 1 do
    begin
      PageText := PageToPlainText(ADoc.Pages[I]);
      if PageText = '' then
        Continue;
      if SB.Length > 0 then
        SB.Append(sLineBreak).Append(sLineBreak);
      SB.Append(PageText);
      if SB.Length > AMaxChars then
      begin
        ATooLarge := True;
        Exit;
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function CountTextLines(const AText: string): Integer;
var
  Lines: TStringList;
  I: Integer;
begin
  Result := 0;
  if AText = '' then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := AText;
    for I := 0 to Lines.Count - 1 do
      if Trim(Lines[I]) <> '' then
        Inc(Result);
  finally
    Lines.Free;
  end;
end;

end.
