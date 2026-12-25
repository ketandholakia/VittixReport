unit Vittix.Compat.JSON;

{
  Free Pascal only: the part of Delphi's System.JSON that VittixReport uses.

  .vrt files must read and write the same under both compilers, so this follows
  Delphi's observable behaviour rather than wrapping fpjson, whose number and
  escape formatting differ:
    - number text is kept exactly as it was read;
    - Format leaves non-ASCII characters alone, ToJSON escapes them as \uXXXX;
    - names are case sensitive and duplicates are kept;
    - ParseJSONValue returns nil for malformed text.
  Class names match Delphi's because load diagnostics quote them.
}

interface

uses
  SysUtils, Classes, Generics.Collections, Vittix.Compat;

type
  EJSONException = class(Exception);

  TJSONValue = class
  protected
    { AIndent < 0 writes compact text. }
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); virtual; abstract;
    function AsNumber: Double; virtual;
    function AsText: string; virtual;
    function AsBool: Boolean; virtual;
    procedure CannotConvert(const ATypeName: string);
  public
    function Value: string; virtual;
    function Clone: TJSONValue; virtual; abstract;
    function ToJSON: string;
    function Format(AIndentation: Integer = 4): string;
    class function ParseJSONValue(const AText: string): TJSONValue; static;
  end;

  TJSONString = class(TJSONValue)
  private
    FValue: string;
  protected
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); override;
    function AsNumber: Double; override;
    function AsText: string; override;
    function AsBool: Boolean; override;
  public
    constructor Create(const AValue: string);
    function Value: string; override;
    function Clone: TJSONValue; override;
  end;

  { Descends from TJSONString as in Delphi; callers rely on "is TJSONString". }
  TJSONNumber = class(TJSONString)
  protected
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); override;
  public
    constructor Create(AValue: Int64); overload;
    constructor Create(AValue: Double); overload;
    constructor CreateText(const AText: string);
    function Clone: TJSONValue; override;
  end;

  TJSONBool = class(TJSONValue)
  private
    FValue: Boolean;
  protected
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); override;
    function AsNumber: Double; override;
    function AsText: string; override;
    function AsBool: Boolean; override;
  public
    constructor Create(AValue: Boolean);
    function Value: string; override;
    function Clone: TJSONValue; override;
    property AsBoolean: Boolean read FValue;
  end;

  { The parser creates these two, as Delphi does by default. }
  TJSONTrue = class(TJSONBool)
  public
    constructor Create;
    function Clone: TJSONValue; override;
  end;

  TJSONFalse = class(TJSONBool)
  public
    constructor Create;
    function Clone: TJSONValue; override;
  end;

  TJSONNull = class(TJSONValue)
  protected
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); override;
    function AsText: string; override;
  public
    function Value: string; override;
    function Clone: TJSONValue; override;
  end;

  TJSONPair = class
  private
    FJsonString: TJSONString;
    FJsonValue: TJSONValue;
  public
    constructor Create(const AName: string; AValue: TJSONValue);
    destructor Destroy; override;
    property JsonString: TJSONString read FJsonString;
    property JsonValue: TJSONValue read FJsonValue;
  end;

  TJSONArray = class(TJSONValue)
  private
    FItems: TObjectList<TJSONValue>;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TJSONValue;
  protected
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddElement(AValue: TJSONValue);
    procedure Add(const AValue: string);
    function Clone: TJSONValue; override;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TJSONValue read GetItem;
  end;

  TJSONObject = class(TJSONValue)
  private
    FPairs: TObjectList<TJSONPair>;
    function GetCount: Integer;
    function GetPair(AIndex: Integer): TJSONPair;
    { The value of AName; raises when it is missing. }
    function Need(const AName: string): TJSONValue;
  protected
    procedure Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
      AEscape: Boolean); override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddPair(const AName: string; AValue: TJSONValue); overload;
    procedure AddPair(const AName, AValue: string); overload;
    { The caller owns the returned pair; nil when there is none. }
    function RemovePair(const AName: string): TJSONPair;
    function GetValue(const AName: string): TJSONValue; overload;
    { T is Double, Boolean, string or a TJSONValue class. }
    function GetValue<T>(const AName: string): T; overload;
    function GetValue<T>(const AName: string; ADefault: T): T; overload;
    function Clone: TJSONValue; override;
    function GetEnumerator: TEnumerator<TJSONPair>;
    property Count: Integer read GetCount;
    property Pairs[AIndex: Integer]: TJSONPair read GetPair;
  end;

{ Used by the generic methods above; not for other callers. }
procedure ConvertJSONValue(AValue: TJSONValue; ATypeInfo, AResult: Pointer);

implementation

uses
  TypInfo;

const
  MaxNesting = 512;

var
  JSONFormat: TFormatSettings;

type
  EJSONSyntax = class(Exception);

  TJSONParser = record
  private
    FText: string;
    FPos, FLevel: Integer;
    procedure Fail;
    procedure Enter;
    function Peek: Char;
    procedure SkipSpace;
    procedure Expect(const AWord: string);
    function ReadString: string;
    function ReadNumber: string;
    function ReadObject: TJSONValue;
    function ReadArray: TJSONValue;
    function ReadValue: TJSONValue;
  public
    function Parse(const AText: string): TJSONValue;
  end;

procedure WriteText(ABuilder: TStringBuilder; const AText: string;
  AEscape: Boolean);
var
  C: Char;
begin
  ABuilder.Append('"');
  for C in AText do
    case C of
      '"': ABuilder.Append('\"');
      '\': ABuilder.Append('\\');
      #8: ABuilder.Append('\b');
      #9: ABuilder.Append('\t');
      #10: ABuilder.Append('\n');
      #12: ABuilder.Append('\f');
      #13: ABuilder.Append('\r');
    else
      if AEscape and ((Ord(C) < 32) or (Ord(C) > 127)) then
        ABuilder.Append('\u' + string(IntToHex(Ord(C), 4)))
      else
        ABuilder.Append(C);
    end;
  ABuilder.Append('"');
end;

procedure NewLine(ABuilder: TStringBuilder; AIndent, ALevel: Integer);
begin
  if AIndent < 0 then
    Exit;
  ABuilder.Append(string(sLineBreak));
  ABuilder.Append(StringOfChar(Char(' '), AIndent * ALevel));
end;

procedure ConvertJSONValue(AValue: TJSONValue; ATypeInfo, AResult: Pointer);
var
  Info: PTypeInfo;
begin
  Info := ATypeInfo;
  case Info^.Kind of
    tkFloat:
      if GetTypeData(Info)^.FloatType = ftDouble then
        PDouble(AResult)^ := AValue.AsNumber
      else
        AValue.CannotConvert(string(Info^.Name));
    tkBool:
      PBoolean(AResult)^ := AValue.AsBool;
    tkUString:
      PUnicodeString(AResult)^ := AValue.AsText;
    tkClass:
      if AValue is GetTypeData(Info)^.ClassType then
        PPointer(AResult)^ := AValue
      else
        AValue.CannotConvert(string(Info^.Name));
  else
    AValue.CannotConvert(string(Info^.Name));
  end;
end;

{ TJSONValue }

procedure TJSONValue.CannotConvert(const ATypeName: string);
begin
  raise EJSONException.CreateFmt(
    'Conversion from %s to %s is not supported', [ClassName, ATypeName]);
end;

function TJSONValue.AsNumber: Double;
begin
  Result := 0;
  CannotConvert('Double');
end;

function TJSONValue.AsText: string;
begin
  Result := '';
  CannotConvert('string');
end;

function TJSONValue.AsBool: Boolean;
begin
  Result := False;
  CannotConvert('Boolean');
end;

function TJSONValue.Value: string;
begin
  Result := '';
end;

function TJSONValue.ToJSON: string;
var
  B: TStringBuilder;
begin
  B := TStringBuilder.Create;
  try
    Write(B, -1, 0, True);
    Result := B.ToString;
  finally
    B.Free;
  end;
end;

function TJSONValue.Format(AIndentation: Integer): string;
var
  B: TStringBuilder;
begin
  B := TStringBuilder.Create;
  try
    Write(B, AIndentation, 0, False);
    Result := B.ToString;
  finally
    B.Free;
  end;
end;

class function TJSONValue.ParseJSONValue(const AText: string): TJSONValue;
var
  Parser: TJSONParser;
begin
  Result := Parser.Parse(AText);
end;

{ TJSONString }

constructor TJSONString.Create(const AValue: string);
begin
  inherited Create;
  FValue := AValue;
end;

procedure TJSONString.Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
  AEscape: Boolean);
begin
  WriteText(ABuilder, FValue, AEscape);
end;

function TJSONString.AsNumber: Double;
begin
  Result := StrToFloat(FValue, JSONFormat);
end;

function TJSONString.AsText: string;
begin
  Result := FValue;
end;

function TJSONString.AsBool: Boolean;
begin
  Result := StrToBool(FValue);
end;

function TJSONString.Value: string;
begin
  Result := FValue;
end;

function TJSONString.Clone: TJSONValue;
begin
  Result := TJSONString.Create(FValue);
end;

{ TJSONNumber }

constructor TJSONNumber.Create(AValue: Int64);
begin
  inherited Create(string(IntToStr(AValue)));
end;

constructor TJSONNumber.Create(AValue: Double);
begin
  inherited Create(string(FloatToStr(AValue, JSONFormat)));
end;

constructor TJSONNumber.CreateText(const AText: string);
begin
  inherited Create(AText);
end;

procedure TJSONNumber.Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
  AEscape: Boolean);
begin
  ABuilder.Append(FValue);
end;

function TJSONNumber.Clone: TJSONValue;
begin
  Result := TJSONNumber.CreateText(FValue);
end;

{ TJSONBool }

constructor TJSONBool.Create(AValue: Boolean);
begin
  inherited Create;
  FValue := AValue;
end;

procedure TJSONBool.Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
  AEscape: Boolean);
begin
  ABuilder.Append(Value);
end;

function TJSONBool.AsNumber: Double;
begin
  Result := Ord(FValue);
end;

function TJSONBool.AsText: string;
begin
  Result := Value;
end;

function TJSONBool.AsBool: Boolean;
begin
  Result := FValue;
end;

function TJSONBool.Value: string;
begin
  if FValue then
    Result := 'true'
  else
    Result := 'false';
end;

function TJSONBool.Clone: TJSONValue;
begin
  Result := TJSONBool.Create(FValue);
end;

constructor TJSONTrue.Create;
begin
  inherited Create(True);
end;

function TJSONTrue.Clone: TJSONValue;
begin
  Result := TJSONTrue.Create;
end;

constructor TJSONFalse.Create;
begin
  inherited Create(False);
end;

function TJSONFalse.Clone: TJSONValue;
begin
  Result := TJSONFalse.Create;
end;

{ TJSONNull }

procedure TJSONNull.Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
  AEscape: Boolean);
begin
  ABuilder.Append(Value);
end;

function TJSONNull.AsText: string;
begin
  Result := '';
end;

function TJSONNull.Value: string;
begin
  Result := 'null';
end;

function TJSONNull.Clone: TJSONValue;
begin
  Result := TJSONNull.Create;
end;

{ TJSONPair }

constructor TJSONPair.Create(const AName: string; AValue: TJSONValue);
begin
  inherited Create;
  FJsonString := TJSONString.Create(AName);
  FJsonValue := AValue;
end;

destructor TJSONPair.Destroy;
begin
  FJsonString.Free;
  FJsonValue.Free;
  inherited;
end;

{ TJSONArray }

constructor TJSONArray.Create;
begin
  inherited Create;
  FItems := TObjectList<TJSONValue>.Create(True);
end;

destructor TJSONArray.Destroy;
begin
  FItems.Free;
  inherited;
end;

function TJSONArray.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TJSONArray.GetItem(AIndex: Integer): TJSONValue;
begin
  Result := FItems[AIndex];
end;

procedure TJSONArray.AddElement(AValue: TJSONValue);
begin
  FItems.Add(AValue);
end;

procedure TJSONArray.Add(const AValue: string);
begin
  FItems.Add(TJSONString.Create(AValue));
end;

procedure TJSONArray.Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
  AEscape: Boolean);
var
  I: Integer;
begin
  ABuilder.Append('[');
  for I := 0 to Count - 1 do
  begin
    if I > 0 then
      ABuilder.Append(',');
    NewLine(ABuilder, AIndent, ALevel + 1);
    Items[I].Write(ABuilder, AIndent, ALevel + 1, AEscape);
  end;
  NewLine(ABuilder, AIndent, ALevel);
  ABuilder.Append(']');
end;

function TJSONArray.Clone: TJSONValue;
var
  I: Integer;
begin
  Result := TJSONArray.Create;
  for I := 0 to Count - 1 do
    TJSONArray(Result).AddElement(Items[I].Clone);
end;

{ TJSONObject }

constructor TJSONObject.Create;
begin
  inherited Create;
  FPairs := TObjectList<TJSONPair>.Create(True);
end;

destructor TJSONObject.Destroy;
begin
  FPairs.Free;
  inherited;
end;

function TJSONObject.GetCount: Integer;
begin
  Result := FPairs.Count;
end;

function TJSONObject.GetPair(AIndex: Integer): TJSONPair;
begin
  Result := FPairs[AIndex];
end;

function TJSONObject.GetEnumerator: TEnumerator<TJSONPair>;
begin
  Result := FPairs.GetEnumerator;
end;

procedure TJSONObject.AddPair(const AName: string; AValue: TJSONValue);
begin
  FPairs.Add(TJSONPair.Create(AName, AValue));
end;

procedure TJSONObject.AddPair(const AName, AValue: string);
begin
  AddPair(AName, TJSONString.Create(AValue));
end;

function TJSONObject.RemovePair(const AName: string): TJSONPair;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if Pairs[I].JsonString.Value = AName then
      Exit(FPairs.Extract(Pairs[I]));
  Result := nil;
end;

function TJSONObject.GetValue(const AName: string): TJSONValue;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if Pairs[I].JsonString.Value = AName then
      Exit(Pairs[I].JsonValue);
  Result := nil;
end;

function TJSONObject.Need(const AName: string): TJSONValue;
begin
  Result := GetValue(AName);
  if Result = nil then
    raise EJSONException.CreateFmt('Value ''%s'' not found', [AName]);
end;

function TJSONObject.GetValue<T>(const AName: string): T;
begin
  Result := Default(T);
  ConvertJSONValue(Need(AName), TypeInfo(T), @Result);
end;

function TJSONObject.GetValue<T>(const AName: string; ADefault: T): T;
var
  V: TJSONValue;
begin
  Result := ADefault;
  V := GetValue(AName);
  // As in Delphi, null means "use the default" here.
  if (V <> nil) and not (V is TJSONNull) then
    ConvertJSONValue(V, TypeInfo(T), @Result);
end;

procedure TJSONObject.Write(ABuilder: TStringBuilder; AIndent, ALevel: Integer;
  AEscape: Boolean);
var
  I: Integer;
begin
  ABuilder.Append('{');
  for I := 0 to Count - 1 do
  begin
    if I > 0 then
      ABuilder.Append(',');
    NewLine(ABuilder, AIndent, ALevel + 1);
    WriteText(ABuilder, Pairs[I].JsonString.Value, AEscape);
    ABuilder.Append(':');
    if AIndent >= 0 then
      ABuilder.Append(' ');
    Pairs[I].JsonValue.Write(ABuilder, AIndent, ALevel + 1, AEscape);
  end;
  NewLine(ABuilder, AIndent, ALevel);
  ABuilder.Append('}');
end;

function TJSONObject.Clone: TJSONValue;
var
  I: Integer;
begin
  Result := TJSONObject.Create;
  for I := 0 to Count - 1 do
    TJSONObject(Result).AddPair(Pairs[I].JsonString.Value,
      Pairs[I].JsonValue.Clone);
end;

{ TJSONParser }

procedure TJSONParser.Fail;
begin
  raise EJSONSyntax.Create('Invalid JSON');
end;

procedure TJSONParser.Enter;
begin
  Inc(FLevel);
  if FLevel > MaxNesting then
    Fail;
end;

{ #0 at the end of the text; a literal #0 is never valid outside a string. }
function TJSONParser.Peek: Char;
begin
  if FPos <= Length(FText) then
    Result := FText[FPos]
  else
    Result := #0;
end;

procedure TJSONParser.SkipSpace;
begin
  while CharInSet(Peek, [' ', #9, #10, #13]) do
    Inc(FPos);
end;

procedure TJSONParser.Expect(const AWord: string);
begin
  if Copy(FText, FPos, Length(AWord)) <> AWord then
    Fail;
  Inc(FPos, Length(AWord));
end;

function TJSONParser.ReadString: string;
var
  B: TStringBuilder;
  C: Char;
  I, Code: Integer;
begin
  Expect('"');
  B := TStringBuilder.Create;
  try
    repeat
      if FPos > Length(FText) then
        Fail;
      C := FText[FPos];
      Inc(FPos);
      if C = '"' then
        Break;
      if C = '\' then
      begin
        C := Peek;
        Inc(FPos);
        case C of
          '"', '\', '/': ;
          'b': C := #8;
          'f': C := #12;
          'n': C := #10;
          'r': C := #13;
          't': C := #9;
          'u':
            begin
              Code := 0;
              for I := 1 to 4 do
              begin
                C := Peek;
                case C of
                  '0'..'9': Code := Code * 16 + Ord(C) - Ord('0');
                  'a'..'f': Code := Code * 16 + Ord(C) - Ord('a') + 10;
                  'A'..'F': Code := Code * 16 + Ord(C) - Ord('A') + 10;
                else
                  Fail;
                end;
                Inc(FPos);
              end;
              C := Char(Code);
            end;
        else
          Fail;
        end;
      end;
      B.Append(C);
    until False;
    Result := B.ToString;
  finally
    B.Free;
  end;
end;

function TJSONParser.ReadNumber: string;
var
  Start, DigitStart: Integer;

  procedure Digits;
  begin
    while CharInSet(Peek, ['0'..'9']) do
      Inc(FPos);
  end;

begin
  Start := FPos;
  if Peek = '-' then
    Inc(FPos);
  DigitStart := FPos;
  Digits;
  if (FPos = DigitStart) or
     ((FText[DigitStart] = '0') and (FPos > DigitStart + 1)) then
    Fail;
  if Peek = '.' then
  begin
    Inc(FPos);
    DigitStart := FPos;
    Digits;
    if FPos = DigitStart then
      Fail;
  end;
  if CharInSet(Peek, ['e', 'E']) then
  begin
    Inc(FPos);
    if CharInSet(Peek, ['+', '-']) then
      Inc(FPos);
    DigitStart := FPos;
    Digits;
    if FPos = DigitStart then
      Fail;
  end;
  Result := Copy(FText, Start, FPos - Start);
end;

function TJSONParser.ReadObject: TJSONValue;
var
  Name: string;
begin
  Expect('{');
  Enter;
  Result := TJSONObject.Create;
  try
    SkipSpace;
    if Peek <> '}' then
      repeat
        SkipSpace;
        Name := ReadString;
        SkipSpace;
        Expect(':');
        TJSONObject(Result).AddPair(Name, ReadValue);
        SkipSpace;
        if Peek <> ',' then
          Break;
        Inc(FPos);
      until False;
    Expect('}');
    Dec(FLevel);
  except
    Result.Free;
    raise;
  end;
end;

function TJSONParser.ReadArray: TJSONValue;
begin
  Expect('[');
  Enter;
  Result := TJSONArray.Create;
  try
    SkipSpace;
    if Peek <> ']' then
      repeat
        TJSONArray(Result).AddElement(ReadValue);
        SkipSpace;
        if Peek <> ',' then
          Break;
        Inc(FPos);
      until False;
    Expect(']');
    Dec(FLevel);
  except
    Result.Free;
    raise;
  end;
end;

function TJSONParser.ReadValue: TJSONValue;
begin
  Result := nil;
  SkipSpace;
  case Peek of
    '{': Result := ReadObject;
    '[': Result := ReadArray;
    '"': Result := TJSONString.Create(ReadString);
    '-', '0'..'9': Result := TJSONNumber.CreateText(ReadNumber);
    't': begin Expect('true'); Result := TJSONTrue.Create; end;
    'f': begin Expect('false'); Result := TJSONFalse.Create; end;
    'n': begin Expect('null'); Result := TJSONNull.Create; end;
  else
    Fail;
  end;
end;

function TJSONParser.Parse(const AText: string): TJSONValue;
begin
  FText := AText;
  FPos := 1;
  FLevel := 0;
  Result := nil;
  try
    Result := ReadValue;
    // Delphi accepts white space after an object or array only.
    if (Result is TJSONObject) or (Result is TJSONArray) then
      SkipSpace;
    if FPos <= Length(FText) then
      Fail;
  except
    on EJSONSyntax do
      FreeAndNil(Result);
  end;
end;

initialization
  JSONFormat := DefaultFormatSettings;
  JSONFormat.DecimalSeparator := '.';
  JSONFormat.ThousandSeparator := ',';

end.
