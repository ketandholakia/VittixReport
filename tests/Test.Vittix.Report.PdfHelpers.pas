unit Test.Vittix.Report.PdfHelpers;

(*
  Shared helpers for tests that inspect exported vector-PDF bytes.

  Page content, font files and CMaps are Flate-compressed (M-16), so raw
  substring searches no longer see operators such as BT / Tj. PdfExpandedText
  returns a lossless one-char-per-byte view of the PDF in which every
  non-image Flate stream is replaced by its inflated bytes; existing token
  assertions keep working against that view.
*)

interface

uses
  System.SysUtils;

type
  TPdfStream = record
    ObjNo: Integer;
    Dict: string;       // dictionary text between "<<" and ">>"
    Raw: TBytes;        // stream bytes exactly as written (/Length of them)
    DeclaredLength: Integer;
    IsFlate: Boolean;
    IsImage: Boolean;
  end;

{ Lossless 1 char = 1 byte view. }
function PdfBytesToLatin1(const B: TBytes): string;
function PdfBytesToAnsi(const B: TBytes): AnsiString;

{ Every stream object in the file, in file order. }
function PdfEnumerateStreams(const B: TBytes): TArray<TPdfStream>;

function PdfInflate(const ARaw: TBytes): TBytes;

{ The PDF with every non-image Flate stream replaced by its inflated bytes
  (dictionaries are left as written, so /Length no longer matches). }
function PdfExpandStreams(const B: TBytes): TBytes;
function PdfExpandedText(const B: TBytes): string;
function PdfExpandedAnsi(const B: TBytes): AnsiString;

{ Integer after a "/Key " token in a dictionary string, or -1. }
function PdfDictInt(const ADict, AKey: string): Integer;

implementation

uses
  System.Classes,
  System.StrUtils,
  System.ZLib;

function PdfBytesToLatin1(const B: TBytes): string;
var
  I: Integer;
begin
  SetLength(Result, Length(B));
  for I := 0 to High(B) do
    Result[I + 1] := Chr(B[I]);
end;

function PdfBytesToAnsi(const B: TBytes): AnsiString;
begin
  SetLength(Result, Length(B));
  if Length(B) > 0 then
    Move(B[0], Result[1], Length(B));
end;

function PdfDictInt(const ADict, AKey: string): Integer;
var
  P, I: Integer;
  Digits: string;
begin
  Result := -1;
  P := Pos('/' + AKey + ' ', ADict);
  if P = 0 then
    Exit;
  I := P + Length(AKey) + 2;
  Digits := '';
  while (I <= Length(ADict)) and CharInSet(ADict[I], ['0'..'9']) do
  begin
    Digits := Digits + ADict[I];
    Inc(I);
  end;
  if Digits <> '' then
    Result := StrToInt(Digits);
end;

function LastPosBefore(const ANeedle, S: string; AEnd: Integer): Integer;
var
  I: Integer;
begin
  for I := AEnd - Length(ANeedle) + 1 downto 1 do
    if Copy(S, I, Length(ANeedle)) = ANeedle then
      Exit(I);
  Result := 0;
end;

function PdfEnumerateStreams(const B: TBytes): TArray<TPdfStream>;
const
  Marker = '>>'#10'stream'#10;
var
  S: string;
  P, ObjPos, DictStart, DataStart, N: Integer;
  St: TPdfStream;
  Digits: string;
  J: Integer;
  List: TArray<TPdfStream>;
begin
  S := PdfBytesToLatin1(B);
  SetLength(List, 0);
  P := PosEx(Marker, S, 1);
  while P > 0 do
  begin
    ObjPos := LastPosBefore(' 0 obj'#10, S, P);
    if ObjPos > 0 then
    begin
      // object number = digits immediately before " 0 obj"
      J := ObjPos - 1;
      Digits := '';
      while (J >= 1) and CharInSet(S[J], ['0'..'9']) do
      begin
        Digits := S[J] + Digits;
        Dec(J);
      end;
      DictStart := ObjPos + Length(' 0 obj'#10);
      St.ObjNo := StrToIntDef(Digits, -1);
      St.Dict := Copy(S, DictStart, P + 2 - DictStart);
      St.DeclaredLength := PdfDictInt(St.Dict, 'Length');
      St.IsFlate := Pos('/FlateDecode', St.Dict) > 0;
      St.IsImage := Pos('/Subtype /Image', St.Dict) > 0;
      DataStart := P + Length(Marker);
      N := St.DeclaredLength;
      if (N < 0) or (DataStart - 1 + N > Length(B)) then
        N := 0;
      SetLength(St.Raw, N);
      if N > 0 then
        Move(B[DataStart - 1], St.Raw[0], N);
      SetLength(List, Length(List) + 1);
      List[High(List)] := St;
    end;
    P := PosEx(Marker, S, P + Length(Marker));
  end;
  Result := List;
end;

function PdfInflate(const ARaw: TBytes): TBytes;
begin
  ZDecompress(ARaw, Result);
end;

function PdfExpandStreams(const B: TBytes): TBytes;
var
  S: string;
  Streams: TArray<TPdfStream>;
  St: TPdfStream;
  Dest: TBytesStream;
  Pos0, P, DataStart: Integer;
  Inflated: TBytes;
const
  Marker = '>>'#10'stream'#10;
begin
  S := PdfBytesToLatin1(B);
  Streams := PdfEnumerateStreams(B);
  Dest := TBytesStream.Create;
  try
    Pos0 := 1;
    P := 0;
    for St in Streams do
    begin
      P := PosEx(Marker, S, Pos0);
      if P = 0 then
        Break;
      DataStart := P + Length(Marker);
      // everything up to the stream data
      if DataStart > Pos0 then
        Dest.WriteBuffer(B[Pos0 - 1], DataStart - Pos0);
      if St.IsFlate and not St.IsImage then
      begin
        Inflated := PdfInflate(St.Raw);
        if Length(Inflated) > 0 then
          Dest.WriteBuffer(Inflated[0], Length(Inflated));
      end
      else if Length(St.Raw) > 0 then
        Dest.WriteBuffer(St.Raw[0], Length(St.Raw));
      Pos0 := DataStart + Length(St.Raw);
    end;
    if Pos0 <= Length(B) then
      Dest.WriteBuffer(B[Pos0 - 1], Length(B) - Pos0 + 1);
    Result := Copy(Dest.Bytes, 0, Dest.Size);
  finally
    Dest.Free;
  end;
end;

function PdfExpandedText(const B: TBytes): string;
begin
  Result := PdfBytesToLatin1(PdfExpandStreams(B));
end;

function PdfExpandedAnsi(const B: TBytes): AnsiString;
begin
  Result := PdfBytesToAnsi(PdfExpandStreams(B));
end;

end.
