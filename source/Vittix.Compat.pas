unit Vittix.Compat;

{
  Free Pascal only. Delphi builds never use this unit.

  Replaces RTL functions whose Free Pascal result differs from Delphi's, so a
  report prints the same values under both compilers. List it last in a uses
  clause, inside $IFDEF FPC, so these versions win over Math and StrUtils.
}

interface

uses
  SysUtils, System.IOUtils, System.NetEncoding;

type
  { A method here; Delphi's also takes anonymous methods, which FPC lacks. }
  TProc<T> = procedure(AArg: T) of object;

  { FPC's own class cannot choose an Append overload for UTF-16 text. }
  TStringBuilder = class
  private
    FText: string;
    FLength: Integer;
    procedure Reserve(ACount: Integer);
  public
    constructor Create(ACapacity: Integer = 256);
    function Append(AChar: Char): TStringBuilder; overload;
    function Append(const AText: string): TStringBuilder; overload;
    function ToString: string; reintroduce;
    property Length: Integer read FLength;
  end;

  { FPC 3.2.4's WriteAllText writes the wrong memory, and neither text method
    handles the byte-order mark that Delphi writes and skips. }
  TFileHelper = class helper for TFile
    class function ReadAllText(const APath: string;
      const AEncoding: TEncoding): string; static;
    class procedure WriteAllBytes(const APath: string;
      const ABytes: TBytes); static;
    { Without an encoding: UTF-8 and no byte-order mark. }
    class procedure WriteAllText(const APath, AText: string); overload; static;
    class procedure WriteAllText(const APath, AText: string;
      const AEncoding: TEncoding); overload; static;
  end;

  { FPC 3.2.4 decodes through a text code page, which damages bytes over 127.
    These two do Base64 with Delphi's 76-character lines, whichever encoding
    they are called on; the library only uses TNetEncoding.Base64. }
  TNetEncodingHelper = class helper for TNetEncoding
    function DecodeStringToBytes(const AText: string): TBytes;
    function EncodeBytesToString(const ABytes: TBytes): string;
  end;

{ Rounds half to even after scaling up by the power of ten, as Delphi does.
  FPC's Math.RoundTo divides by the small factor instead, which lands on the
  other side of some halves: RoundTo(-2.345, -2) gave -2.34, not -2.35. }
function RoundTo(const AValue: Double; const ADigit: Integer): Double;

{ Ignores case for every letter. FPC's StrUtils version folds ASCII only. }
function ContainsText(const AText, ASubText: string): Boolean;

implementation

uses
  Classes;

constructor TStringBuilder.Create(ACapacity: Integer);
begin
  inherited Create;
  Reserve(ACapacity);
end;

procedure TStringBuilder.Reserve(ACount: Integer);
begin
  if FLength + ACount > System.Length(FText) then
    SetLength(FText, (FLength + ACount) * 2);
end;

function TStringBuilder.Append(AChar: Char): TStringBuilder;
begin
  Reserve(1);
  Inc(FLength);
  FText[FLength] := AChar;
  Result := Self;
end;

function TStringBuilder.Append(const AText: string): TStringBuilder;
begin
  if AText <> '' then
  begin
    Reserve(System.Length(AText));
    Move(AText[1], FText[FLength + 1], System.Length(AText) * SizeOf(Char));
    Inc(FLength, System.Length(AText));
  end;
  Result := Self;
end;

function TStringBuilder.ToString: string;
begin
  Result := Copy(FText, 1, FLength);
end;

class function TFileHelper.ReadAllText(const APath: string;
  const AEncoding: TEncoding): string;
var
  Bytes, Mark: TBytes;
  Skip: Integer;
begin
  Bytes := TFile.ReadAllBytes(APath);
  Mark := AEncoding.GetPreamble;
  Skip := Length(Mark);
  if (Skip > Length(Bytes)) or
     ((Skip > 0) and not CompareMem(@Bytes[0], @Mark[0], Skip)) then
    Skip := 0;
  Result := '';
  if Length(Bytes) > Skip then
  begin
    Result := AEncoding.GetString(Bytes, Skip, Length(Bytes) - Skip);
    // Delphi rejects bytes that are not valid text; FPC replaces them.
    Mark := AEncoding.GetBytes(Result);
    if (Length(Mark) <> Length(Bytes) - Skip) or
       not CompareMem(@Mark[0], @Bytes[Skip], Length(Mark)) then
      raise EEncodingError.Create('No mapping for the Unicode character ' +
        'exists in the target multi-byte code page');
  end;
end;

class procedure TFileHelper.WriteAllBytes(const APath: string;
  const ABytes: TBytes);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(APath, Classes.fmCreate);
  try
    if Length(ABytes) > 0 then
      Stream.WriteBuffer(ABytes[0], Length(ABytes));
  finally
    Stream.Free;
  end;
end;

class procedure TFileHelper.WriteAllText(const APath, AText: string);
begin
  WriteAllBytes(APath, TEncoding.UTF8.GetBytes(AText));
end;

class procedure TFileHelper.WriteAllText(const APath, AText: string;
  const AEncoding: TEncoding);
begin
  WriteAllBytes(APath, Concat(AEncoding.GetPreamble, AEncoding.GetBytes(AText)));
end;

const
  Base64Chars: array[0..63] of Char =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function TNetEncodingHelper.DecodeStringToBytes(const AText: string): TBytes;
var
  C: Char;
  Value, Bits, BitCount, Count: Integer;
begin
  SetLength(Result, Length(AText) div 4 * 3 + 3);
  Bits := 0;
  BitCount := 0;
  Count := 0;
  for C in AText do
  begin
    case C of
      'A'..'Z': Value := Ord(C) - Ord('A');
      'a'..'z': Value := Ord(C) - Ord('a') + 26;
      '0'..'9': Value := Ord(C) - Ord('0') + 52;
      '+': Value := 62;
      '/': Value := 63;
      '=': Break;
    else
      Continue; // line breaks
    end;
    Bits := ((Bits shl 6) or Value) and $FFFF;
    Inc(BitCount, 6);
    if BitCount >= 8 then
    begin
      Dec(BitCount, 8);
      Result[Count] := (Bits shr BitCount) and $FF;
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

function TNetEncodingHelper.EncodeBytesToString(const ABytes: TBytes): string;
var
  Text: TStringBuilder;
  I, N, Bits: Integer;
begin
  Text := TStringBuilder.Create(Length(ABytes) * 3 div 2 + 4);
  try
    I := 0;
    while I < Length(ABytes) do
    begin
      if (I > 0) and (I mod 57 = 0) then
        Text.Append(#13#10);
      N := Length(ABytes) - I;
      Bits := ABytes[I] shl 16;
      if N > 1 then
        Bits := Bits or (ABytes[I + 1] shl 8);
      if N > 2 then
        Bits := Bits or ABytes[I + 2];
      Text.Append(Base64Chars[Bits shr 18]);
      Text.Append(Base64Chars[(Bits shr 12) and 63]);
      if N > 1 then
        Text.Append(Base64Chars[(Bits shr 6) and 63])
      else
        Text.Append('=');
      if N > 2 then
        Text.Append(Base64Chars[Bits and 63])
      else
        Text.Append('=');
      Inc(I, 3);
    end;
    Result := Text.ToString;
  finally
    Text.Free;
  end;
end;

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
