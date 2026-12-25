unit Vittix.Compat;

{
  Free Pascal only. Delphi builds never use this unit.

  Replaces RTL functions whose Free Pascal result differs from Delphi's, so a
  report prints the same values under both compilers. List it last in a uses
  clause, inside $IFDEF FPC, so these versions win over Math and StrUtils.
}

{$MODESWITCH TYPEHELPERS}

interface

uses
  Classes, SysUtils, Generics.Defaults, System.IOUtils, System.NetEncoding;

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
    { AStart counts from 0, as in Delphi. }
    function Append(const AText: string; AStart, ACount: Integer): TStringBuilder; overload;
    function ToString: string; reintroduce;
    property Length: Integer read FLength;
  end;

  { For dictionaries with string keys that ignore case. FPC's compares ANSI. }
  TIStringComparer = class(TInterfacedObject, IEqualityComparer<string>)
  public
    class function Ordinal: IEqualityComparer<string>; static;
    function Equals(const ALeft, ARight: string): Boolean; reintroduce;
    function GetHashCode(const AValue: string): UInt32; reintroduce;
  end;

  { Writes the encoding's byte-order mark first when the stream is at its
    start, as Delphi does. }
  TStreamWriter = class
  private
    FStream: TStream;
    FEncoding: TEncoding;
    FBuffer: TStringBuilder;
  public
    constructor Create(AStream: TStream; AEncoding: TEncoding);
    destructor Destroy; override;
    procedure Flush;
    procedure Write(const AText: string);
    procedure WriteLine(const AText: string);
  end;

  TCharHelper = type helper for Char
    function IsHighSurrogate: Boolean;
  end;

  { FPC 3.2.4's WriteAllText writes the wrong memory, and neither text method
    handles the byte-order mark that Delphi writes and skips. }
  TFileHelper = class helper for TFile
    class function ReadAllText(const APath: string): string; overload; static;
    class function ReadAllText(const APath: string;
      const AEncoding: TEncoding): string; overload; static;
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
    { FPC 3.2.4 writes the wrong bytes. }
    function Encode(AInput, AOutput: TStream): Integer; overload;
  end;

{ Rounds half to even after scaling up by the power of ten, as Delphi does.
  FPC's Math.RoundTo divides by the small factor instead, which lands on the
  other side of some halves: RoundTo(-2.345, -2) gave -2.34, not -2.35. }
function RoundTo(const AValue: Double; const ADigit: Integer): Double;

{ Ignores case for every letter. FPC's StrUtils version folds ASCII only. }
{ Free Pascal keeps the sign of a value that rounds to zero ("-0.00") and
  ignores the number format when the wanted section is empty ("0.0;;"). }
function FormatFloat(const AFormat: string; AValue: Double): string; overload;
function FormatFloat(const AFormat: string; AValue: Double;
  const ASettings: TFormatSettings): string; overload;

function ContainsText(const AText, ASubText: string): Boolean;

procedure RaiseLastOSError(ACode: Integer; const AExtra: string); overload;

implementation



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

function TStringBuilder.Append(const AText: string;
  AStart, ACount: Integer): TStringBuilder;
begin
  if (AStart < 0) or (ACount < 0) or (AStart + ACount > System.Length(AText)) then
    raise EArgumentOutOfRangeException.Create('TStringBuilder range');
  Result := Append(Copy(AText, AStart + 1, ACount));
end;

function TStringBuilder.ToString: string;
begin
  Result := Copy(FText, 1, FLength);
end;

class function TFileHelper.ReadAllText(const APath: string): string;
begin
  Result := ReadAllText(APath, TEncoding.UTF8);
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

function TNetEncodingHelper.Encode(AInput, AOutput: TStream): Integer;
var
  Bytes: TBytes;
begin
  SetLength(Bytes, AInput.Size - AInput.Position);
  AInput.ReadBuffer(Pointer(Bytes)^, Length(Bytes));
  Bytes := TEncoding.UTF8.GetBytes(EncodeBytesToString(Bytes));
  Result := Length(Bytes);
  AOutput.WriteBuffer(Pointer(Bytes)^, Result);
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

{ Splits a number format at its semicolons. APlaceholders gets the placeholders of
  the first section only, without literal text. }
function SplitFormat(const AFormat: string; out APlaceholders: string): TArray<string>;
var
  I, Start: Integer;
  Quote: Char;
begin
  Result := nil;
  APlaceholders := '';
  Quote := #0;
  Start := 1;
  for I := 1 to Length(AFormat) do
    if Quote <> #0 then
    begin
      if AFormat[I] = Quote then
        Quote := #0;
    end
    else
      case AFormat[I] of
        '"', '''': Quote := AFormat[I];
        ';':
          begin
            Result := Result + [Copy(AFormat, Start, I - Start)];
            Start := I + 1;
          end;
        '0', '#', '.', 'E', 'e':
          if Result = nil then
            APlaceholders := APlaceholders + AFormat[I];
      end;
  Result := Result + [Copy(AFormat, Start, MaxInt)];
end;

function RoundsToZero(const APlaceholders: string; AValue: Double): Boolean;
var
  Digit: Char;
begin
  // No placeholder means general format; E means scientific.
  Result := (APlaceholders <> '') and (Pos('E', UpperCase(APlaceholders)) = 0);
  if Result then
    for Digit in SysUtils.FormatFloat(APlaceholders, Abs(AValue)) do
      if (Digit >= '1') and (Digit <= '9') then
        Exit(False);
end;

function FormatFloat(const AFormat: string; AValue: Double;
  const ASettings: TFormatSettings): string;
var
  Sections: TArray<string>;
  Placeholders, Used: string;
  Decimals: Integer;
begin
  Used := AFormat;
  Sections := SplitFormat(AFormat, Placeholders);
  if (AValue < 0) and (Length(Sections) > 1) and (Sections[1] = '') then
    Used := Sections[0]
  else if (AValue = 0) and (Length(Sections) > 2) and (Sections[2] = '') then
    Used := Sections[0];

  if ((Length(Sections) = 1) or (Used <> AFormat)) and
     RoundsToZero(Placeholders, AValue) then
  begin
    AValue := Abs(AValue);
    // Delphi drops optional decimals ("0.###") only below this limit.
    Decimals := 0;
    if Pos('.', Placeholders) > 0 then
      Decimals := Length(Placeholders) - Pos('.', Placeholders);
    if AValue < 1 / PowerOfTen(Decimals + 1) then
      AValue := 0;
  end;
  Result := SysUtils.FormatFloat(Used, AValue, ASettings);
end;

function FormatFloat(const AFormat: string; AValue: Double): string;
begin
  Result := FormatFloat(AFormat, AValue, FormatSettings);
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

{ TIStringComparer }

class function TIStringComparer.Ordinal: IEqualityComparer<string>;
begin
  Result := TIStringComparer.Create;
end;

function TIStringComparer.Equals(const ALeft, ARight: string): Boolean;
begin
  Result := UnicodeLowerCase(ALeft) = UnicodeLowerCase(ARight);
end;

function TIStringComparer.GetHashCode(const AValue: string): UInt32;
var
  C: Char;
begin
  // FNV-1a over the lower-case text; overflow is intended.
  {$PUSH}{$Q-}{$R-}
  Result := 2166136261;
  for C in UnicodeLowerCase(AValue) do
    Result := (Result xor Ord(C)) * 16777619;
  {$POP}
end;

{ TStreamWriter }

constructor TStreamWriter.Create(AStream: TStream; AEncoding: TEncoding);
var
  Mark: TBytes;
begin
  inherited Create;
  FStream := AStream;
  FEncoding := AEncoding;
  FBuffer := TStringBuilder.Create;
  if FStream.Position = 0 then
  begin
    Mark := FEncoding.GetPreamble;
    if Length(Mark) > 0 then
      FStream.WriteBuffer(Mark[0], Length(Mark));
  end;
end;

destructor TStreamWriter.Destroy;
begin
  Flush;
  FBuffer.Free;
  inherited;
end;

procedure TStreamWriter.Flush;
var
  Bytes: TBytes;
begin
  Bytes := FEncoding.GetBytes(FBuffer.ToString);
  FreeAndNil(FBuffer);
  FBuffer := TStringBuilder.Create;
  if Length(Bytes) > 0 then
    FStream.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure TStreamWriter.Write(const AText: string);
begin
  FBuffer.Append(AText);
end;

procedure TStreamWriter.WriteLine(const AText: string);
begin
  FBuffer.Append(AText).Append(#13#10);
  if FBuffer.Length > 1 shl 20 then
    Flush;
end;

{ TCharHelper }

function TCharHelper.IsHighSurrogate: Boolean;
begin
  Result := (Self >= #$D800) and (Self <= #$DBFF);
end;

procedure RaiseLastOSError(ACode: Integer; const AExtra: string);
var
  E: EOSError;
begin
  E := EOSError.CreateFmt('System Error.  Code: %d.'#13#10'%s%s',
    [ACode, SysErrorMessage(ACode), AExtra]);
  E.ErrorCode := ACode;
  raise E;
end;

initialization
  { TStringList holds byte strings here. UTF-8 keeps every character of the
    report parameters and variables; the LCL makes the same choice. }
  SetMultiByteConversionCodePage(CP_UTF8);

end.
