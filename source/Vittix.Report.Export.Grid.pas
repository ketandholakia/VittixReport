unit Vittix.Report.Export.Grid;

{
  Maps positioned text onto rows and columns. Shared by the XLSX and CSV
  exporters so both arrange a report the same way: positions within
  EXPORT_GRID_TOLERANCE pixels share a row or a column.
}

interface

uses
  System.Generics.Collections;

const
  EXPORT_GRID_TOLERANCE = 5;

function SameGridLine(A, B: Integer): Boolean;

{ Reading order: top to bottom, then left to right within a row. }
function CompareGridPosition(AX1, AY1, AX2, AY2: Integer): Integer;

{ Where a text stands on a page that has columns: 0 above them, 1 inside one,
  2 below. AColumnsTop is the top of the page's highest column text. }
function ColumnSection(AColumn, AY, AColumnsTop: Integer): Integer;

{ Reading order across columns: what spans the page above, then column by
  column, then what follows. With no columns it is CompareGridPosition. AX is
  the position within the column. }
function CompareColumnPosition(ASection1, AColumn1, AX1, AY1,
  ASection2, AColumn2, AX2, AY2: Integer): Integer;

{ Adds X as a new column unless one within tolerance exists. Call Sort on the
  list once every position has been added. }
procedure AddGridColumn(AColumns: TList<Integer>; X: Integer);

{ 1-based column of X; 0 when there is none. }
function GridColumnOf(AColumns: TList<Integer>; X: Integer): Integer;

implementation

function SameGridLine(A, B: Integer): Boolean;
begin
  Result := Abs(A - B) <= EXPORT_GRID_TOLERANCE;
end;

function CompareGridPosition(AX1, AY1, AX2, AY2: Integer): Integer;
begin
  if not SameGridLine(AY1, AY2) then
    Result := AY1 - AY2
  else
    Result := AX1 - AX2;
end;

function ColumnSection(AColumn, AY, AColumnsTop: Integer): Integer;
begin
  if AColumn > 0 then
    Result := 1
  else if AY < AColumnsTop then
    Result := 0
  else
    Result := 2;
end;

function CompareColumnPosition(ASection1, AColumn1, AX1, AY1,
  ASection2, AColumn2, AX2, AY2: Integer): Integer;
begin
  Result := ASection1 - ASection2;
  if Result = 0 then
    Result := AColumn1 - AColumn2;
  if Result = 0 then
    Result := CompareGridPosition(AX1, AY1, AX2, AY2);
end;

procedure AddGridColumn(AColumns: TList<Integer>; X: Integer);
begin
  if GridColumnOf(AColumns, X) = 0 then
    AColumns.Add(X);
end;

function GridColumnOf(AColumns: TList<Integer>; X: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to AColumns.Count - 1 do
    if SameGridLine(X, AColumns[I]) then
      Exit(I + 1);
  Result := 0;
end;

end.
