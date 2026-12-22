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
