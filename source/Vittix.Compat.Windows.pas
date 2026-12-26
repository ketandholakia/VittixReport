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

function CreateFile(AName: PWideChar; AAccess, AShare: DWORD;
  ASecurity: Pointer; ACreation, AFlags: DWORD; ATemplate: THandle): THandle;
  stdcall; external 'kernel32' name 'CreateFileW';
function GetFileVersionInfoSize(AName: PWideChar;
  var AHandle: DWORD): DWORD; stdcall;
  external 'version' name 'GetFileVersionInfoSizeW';
function GetFileVersionInfo(AName: PWideChar; AHandle, ASize: DWORD;
  AData: Pointer): LongBool; stdcall;
  external 'version' name 'GetFileVersionInfoW';
function VerQueryValue(ABlock: Pointer; ASubBlock: PWideChar;
  var ABuffer: Pointer; var ASize: UINT): LongBool; stdcall;
  external 'version' name 'VerQueryValueW';
function MoveFileEx(AFrom, ATo: PWideChar; AFlags: DWORD): LongBool; stdcall;
  external 'kernel32' name 'MoveFileExW';
function AlphaBlend(ADest: HDC; AX, AY, AWidth, AHeight: Integer; ASource: HDC;
  ASourceX, ASourceY, ASourceWidth, ASourceHeight: Integer;
  ABlend: TBlendFunction): LongBool; stdcall;
  external 'msimg32' name 'AlphaBlend';
{ The Windows function; the LCL Graphics unit has another of this name, so use
  this one under its own name. }
function GetFontDataTable(ADC: HDC; ATable, AOffset: DWORD; ABuffer: Pointer;
  ASize: DWORD): DWORD; stdcall; external 'gdi32' name 'GetFontData';
{ AType: SE_FILE_OBJECT. }
function GetNamedSecurityInfo(AName: PWideChar; AType: Integer; AInfo: DWORD;
  AOwner, AGroup, ADacl, ASacl, ADescriptor: Pointer): DWORD; stdcall;
  external 'advapi32' name 'GetNamedSecurityInfoW';
function SetSecurityInfo(AHandle: THandle; AType: Integer; AInfo: DWORD;
  AOwner, AGroup: PSID; ADacl, ASacl: PACL): DWORD; stdcall;
  external 'advapi32' name 'SetSecurityInfo';

const
  SE_FILE_OBJECT = 1;

  { Metafile record types. }
  EMR_POLYGON = 3;
  EMR_POLYLINE = 4;
  EMR_MOVETOEX = 27;
  EMR_SELECTOBJECT = 37;
  EMR_CREATEPEN = 38;
  EMR_CREATEBRUSHINDIRECT = 39;
  EMR_DELETEOBJECT = 40;
  EMR_RECTANGLE = 43;
  EMR_LINETO = 54;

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
