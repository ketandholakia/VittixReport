unit Test.Vittix.Report.FileCompatibility;

{
  Report files must load and save the same under Delphi and Free Pascal.
  These cases pin what differed while porting; tools/fpc/compare_vrt.ps1
  compares both compilers on every report file in the repository.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  Vittix.Report.Model,
  Vittix.Report.Objects,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer;

type
  [TestFixture]
  TFileCompatibilityTests = class
  private
    function Resave(const AJSON: string): string;
    function PictureReport(const AClass, AData: string): string;
    procedure CheckRejected(const AJSON: string);
  public
    [Test] procedure Test_Unicode_IsWrittenUnescaped;
    [Test] procedure Test_UnknownObject_KeepsNumberTextAndOrder;
    [Test] procedure Test_NullValue_MeansTheDefault;
    [Test] procedure Test_MalformedJSON_IsRejected;
    [Test] procedure Test_Nesting_IsLimitedTo512;
    [Test] procedure Test_AnimatedGif_KeepsItsFrames;
    [Test] procedure Test_Metafile_KeepsItsBytes;
    [Test] procedure Test_Icon_SavesTheSameTwice;
    [Test] procedure Test_File_RoundTripsWithByteOrderMark;
    [Test] procedure Test_File_InvalidUtf8_IsAnError;
  end;

implementation

uses
  System.IOUtils,
  System.NetEncoding;

const
  // 13 x 7 pixels, three frames.
  GifData =
    'R0lGODlhDQAHAIEAAP8AAAAAAAAAAAAAACH5BAAKAAAALAAAAAANAAcAAAgRAAEIHEiw' +
    'oMGDCBMqXMiwYUAAIfkEAQoAAQAsAAAAAA0ABwCBAIAAAAAAAAAAAAAACBEAAQgcSLCg' +
    'wYMIEypcyLBhQAAh+QQBCgABACwAAAAADQAHAIEAAP8AAAAAAAAAAAAIEQABCBxIsKDB' +
    'gwgTKlzIsGFAADs=';
  // One rectangle.
  EmfData =
    'AQAAAGwAAAAFAAAABQAAADsAAAAnAAAAAAAAAAAAAADsCQAA9gQAACBFTUYAAAEAmAAA' +
    'AAMAAAABAAAAAAAAAAAAAAAAAAAAgAcAADgEAADgAQAADgEAAAAAAAAAAAAAAAAAAABT' +
    'BwCwHgQAKwAAABgAAAAFAAAABQAAADsAAAAnAAAADgAAABQAAAAAAAAAEAAAABQAAAA=';

function TFileCompatibilityTests.Resave(const AJSON: string): string;
var
  Loaded: TReportLoadResult;
begin
  // Not strict: unknown objects are kept.
  Loaded := TReportSerializer.LoadFromJSONEx(AJSON, False);
  try
    Assert.IsTrue(Loaded.Model <> nil, 'report did not load');
    Result := TReportSerializer.SaveToJSON(Loaded.Model);
  finally
    Loaded.Free;
  end;
end;

function TFileCompatibilityTests.PictureReport(const AClass,
  AData: string): string;
begin
  Result := '{"Version":2,"Objects":[{"Class":"TReportImageObject",' +
    '"Name":"p","PictureClass":"' + AClass + '","PictureData":"' + AData + '"}]}';
end;

procedure TFileCompatibilityTests.CheckRejected(const AJSON: string);
var
  Loaded: TReportLoadResult;
begin
  Loaded := TReportSerializer.LoadFromJSONEx(AJSON);
  try
    Assert.IsTrue(Loaded.HasErrors, 'accepted: ' + AJSON);
    Assert.AreEqual('INVALID_JSON', Loaded.Diagnostics[0].Code);
  finally
    Loaded.Free;
  end;
end;

procedure TFileCompatibilityTests.Test_Unicode_IsWrittenUnescaped;
var
  S: string;
begin
  // Devanagari, a surrogate pair, and every short escape.
  S := Resave('{"Title":"\u0928\u092e\ud83d\ude00 \"\\\/\b\f\n\r\t","Objects":[]}');
  Assert.IsTrue(Pos('"Title": "' + #$0928#$092E#$D83D#$DE00 +
    ' \"\\/\b\f\n\r\t"', S) > 0, S);
end;

procedure TFileCompatibilityTests.Test_UnknownObject_KeepsNumberTextAndOrder;
var
  S: string;
begin
  S := Resave('{"Version":2,"Objects":[{"Class":"TFuture","Name":"n",' +
    '"z":1.50,"a":1E+05,"big":12345678901234567890.5,"z ":[null,true,{}]}]}');
  Assert.IsTrue(Pos('"z": 1.50,', S) > 0, S);
  Assert.IsTrue(Pos('"z": 1.50,', S) < Pos('"a": 1E+05,', S), S);
  Assert.IsTrue(Pos('"big": 12345678901234567890.5,', S) > 0, S);
  Assert.IsTrue(Pos('"z ": [', S) > 0, S);
end;

procedure TFileCompatibilityTests.Test_NullValue_MeansTheDefault;
var
  S: string;
begin
  S := Resave('{"Version":2,"Objects":[{"Class":"TReportTextObject",' +
    '"Name":"t","Visible":null,"FontName":null,"FontSize":null}]}');
  Assert.IsTrue(Pos('"Visible": true', S) > 0, S);
  Assert.IsTrue(Pos('"FontName": "Tahoma"', S) > 0, S);
  Assert.IsTrue(Pos('"FontSize": 10', S) > 0, S);
end;

procedure TFileCompatibilityTests.Test_MalformedJSON_IsRejected;
begin
  CheckRejected('');
  CheckRejected('{"Objects":[1,]}');
  CheckRejected('{"Objects":[],}');
  CheckRejected('{"Version":02}');
  CheckRejected('{"Version":+2}');
  CheckRejected('{"Version":2.}');
  CheckRejected('{"Version":TRUE}');
  CheckRejected('{"Title":"\x"}');
  CheckRejected('{"Title":"\u12g4"}');
  CheckRejected('{"Version":2} x');
  CheckRejected('{/*x*/"Version":2}');
end;

procedure TFileCompatibilityTests.Test_Nesting_IsLimitedTo512;
begin
  // The outer object is one level.
  Resave('{"X":' + StringOfChar('[', 511) + StringOfChar(']', 511) + '}');
  CheckRejected('{"X":' + StringOfChar('[', 512) + StringOfChar(']', 512) + '}');
end;

procedure TFileCompatibilityTests.Test_AnimatedGif_KeepsItsFrames;
var
  S: string;
  Bytes: TBytes;
  I, P, Frames: Integer;
begin
  S := Resave(PictureReport('TGIFImage', GifData));
  P := Pos('"PictureData": "', S);
  Assert.IsTrue(P > 0, 'picture lost');
  S := Copy(S, P + 16, MaxInt);
  S := StringReplace(Copy(S, 1, Pos('"', S) - 1), '\r\n', '', [rfReplaceAll]);
  Bytes := TNetEncoding.Base64.DecodeStringToBytes(S);
  // Every frame here has a graphic control extension: 21 F9 04.
  Frames := 0;
  for I := 0 to Length(Bytes) - 3 do
    if (Bytes[I] = $21) and (Bytes[I + 1] = $F9) and (Bytes[I + 2] = 4) then
      Inc(Frames);
  Assert.AreEqual(3, Frames);
end;

procedure TFileCompatibilityTests.Test_Metafile_KeepsItsBytes;
var
  S: string;
begin
  S := Resave(PictureReport('TMetafile', EmfData));
  Assert.IsTrue(Pos('"PictureClass": "TMetafile"', S) > 0, S);
  S := StringReplace(S, '\r\n', '', [rfReplaceAll]);
  Assert.IsTrue(Pos('"PictureData": "' + EmfData + '"', S) > 0, S);
end;

procedure TFileCompatibilityTests.Test_Icon_SavesTheSameTwice;
var
  Icon: TBytes;
  First: string;
begin
  // 16 x 16, 32 bits per pixel, opaque black.
  SetLength(Icon, 22 + 40 + 1024 + 64);
  Icon[2] := 1; Icon[4] := 1; Icon[6] := 16; Icon[7] := 16; Icon[10] := 1;
  Icon[12] := 32; Icon[14] := (40 + 1024 + 64) and $FF;
  Icon[15] := (40 + 1024 + 64) shr 8; Icon[18] := 22;
  Icon[22] := 40; Icon[26] := 16; Icon[30] := 32; Icon[34] := 1; Icon[36] := 32;
  First := Resave(PictureReport('TIcon', StringReplace(
    TNetEncoding.Base64.EncodeBytesToString(Icon), #13#10, '', [rfReplaceAll])));
  Assert.IsTrue(Pos('"PictureClass": "TIcon"', First) > 0, First);
  Assert.IsTrue(Resave(First) = First, 'second save differs');
end;

procedure TFileCompatibilityTests.Test_File_RoundTripsWithByteOrderMark;
var
  Model: TReportModel;
  Loaded: TReportLoadResult;
  FileName: string;
  Bytes: TBytes;
begin
  FileName := TPath.Combine(TPath.GetTempPath, 'vittix_bom_test.vrt');
  Model := TReportModel.Create;
  try
    Model.Title := #$20AC;
    TReportSerializer.SaveToFile(Model, FileName);
  finally
    Model.Free;
  end;
  try
    Bytes := TFile.ReadAllBytes(FileName);
    Assert.IsTrue((Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF));
    Loaded := TReportSerializer.LoadFromFileEx(FileName);
    try
      Assert.IsTrue(Loaded.Model <> nil, 'did not load');
      Assert.IsTrue(Loaded.Model.Title = #$20AC);
    finally
      Loaded.Free;
    end;
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TFileCompatibilityTests.Test_File_InvalidUtf8_IsAnError;
var
  Loaded: TReportLoadResult;
  FileName: string;
  Bytes: TBytes;
begin
  FileName := TPath.Combine(TPath.GetTempPath, 'vittix_latin1_test.vrt');
  Bytes := TEncoding.UTF8.GetBytes('{"Title":"caf#","Objects":[]}');
  Bytes[13] := $E9; // e acute in Latin-1, over the #
  TFile.WriteAllBytes(FileName, Bytes);
  try
    Loaded := TReportSerializer.LoadFromFileEx(FileName);
    try
      Assert.IsTrue(Loaded.Model = nil, 'loaded damaged text');
      Assert.AreEqual('FILE_READ_ERROR', Loaded.Diagnostics[0].Code);
    finally
      Loaded.Free;
    end;
  finally
    TFile.Delete(FileName);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TFileCompatibilityTests);

end.
