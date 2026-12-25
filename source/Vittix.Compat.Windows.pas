unit Vittix.Compat.Windows;

{
  Free Pascal only: names that FPC's Windows unit defines differently. It binds
  functions to their ANSI versions, and Rect and Point to record types, which
  hide the RTL functions. List this unit after Windows.
}

interface

uses
  Windows, Types;

function DrawText(ADC: HDC; AText: PWideChar; ACount: Integer;
  var ARect: TRect; AFormat: UINT): Integer; stdcall;
  external 'user32' name 'DrawTextW';
procedure OutputDebugString(AText: PWideChar); stdcall;
  external 'kernel32' name 'OutputDebugStringW';
function ReplaceFile(AReplaced, AReplacement, ABackup: PWideChar;
  AFlags: DWORD; AExclude, AReserved: Pointer): LongBool; stdcall;
  external 'kernel32' name 'ReplaceFileW';

function Rect(ALeft, ATop, ARight, ABottom: Integer): TRect;
function Point(AX, AY: Integer): TPoint;

implementation

function Rect(ALeft, ATop, ARight, ABottom: Integer): TRect;
begin
  Result := Types.Rect(ALeft, ATop, ARight, ABottom);
end;

function Point(AX, AY: Integer): TPoint;
begin
  Result := Types.Point(AX, AY);
end;

end.
