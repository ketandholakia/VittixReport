unit Vittix.Compat;

{
  Free Pascal only. Delphi builds never use this unit.

  Replaces RTL functions whose Free Pascal result differs from Delphi's, so a
  report prints the same values under both compilers. List it last in a uses
  clause, inside $IFDEF FPC, so these versions win over Math and StrUtils.
}

interface

{ Rounds half to even after scaling up by the power of ten, as Delphi does.
  FPC's Math.RoundTo divides by the small factor instead, which lands on the
  other side of some halves: RoundTo(-2.345, -2) gave -2.34, not -2.35. }
function RoundTo(const AValue: Double; const ADigit: Integer): Double;

{ Ignores case for every letter. FPC's StrUtils version folds ASCII only. }
function ContainsText(const AText, ASubText: string): Boolean;

implementation

uses
  SysUtils;

function PowerOfTen(AExponent: Integer): Double;
begin
  Result := 1;
  while AExponent > 0 do
  begin
    Result := Result * 10;
    Dec(AExponent);
  end;
end;

function RoundTo(const AValue: Double; const ADigit: Integer): Double;
const
  { From 2^52 up a Double has no fraction left to round. }
  CNoFraction = 4503599627370496.0;
var
  Up, Down, Scaled: Double;
begin
  Up := PowerOfTen(Abs(ADigit));
  Down := 1 / Up;
  if ADigit > 0 then
  begin
    Scaled := Up;
    Up := Down;
    Down := Scaled;
  end;

  Scaled := AValue * Up;
  if Abs(Scaled) < CNoFraction then
    Scaled := Round(Scaled);
  Result := Scaled * Down;
end;

function ContainsText(const AText, ASubText: string): Boolean;
begin
  Result := Pos(UnicodeUpperCase(ASubText), UnicodeUpperCase(AText)) > 0;
end;

initialization
  { TStringList holds byte strings here. UTF-8 keeps every character of the
    report parameters and variables; the LCL makes the same choice. }
  SetMultiByteConversionCodePage(CP_UTF8);

end.
