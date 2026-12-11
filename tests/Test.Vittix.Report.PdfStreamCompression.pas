unit Test.Vittix.Report.PdfStreamCompression;

(*
  M-16: vector-PDF stream compression.

  Page /Contents, embedded font files, CIDToGIDMaps and ToUnicode CMaps are
  written with /Filter /FlateDecode when that makes them smaller; /Length is
  the stored (compressed) byte count and a font file's /Length1 stays the
  uncompressed size. Streams that do not shrink are written as before.
*)

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.Engine,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.VectorPDF,
  Test.Vittix.Report.PdfHelpers;

type
  [TestFixture]
  TTestPdfStreamCompression = class
  private
    FPdf: TBytes;
    FStreams: TArray<TPdfStream>;
    function StreamByObjNo(AObjNo: Integer): TPdfStream;
    function RefsAfter(const AKey: string): TArray<Integer>;
  public
    [SetupFixture] procedure SetupFixture;
    [Test] procedure Test_PageContents_AreFlate_LengthExact_AndInflateToContent;
    [Test] procedure Test_FontFile_IsFlate_Length1IsUncompressedSize;
    [Test] procedure Test_CIDToGIDMap_And_ToUnicode_AreFlate;
    [Test] procedure Test_File_IsMuchSmallerThanItsExpandedForm;
    [Test] procedure Test_NoStreamIsCompressedUnlessSmaller;
    [Test] procedure Test_XrefOffsets_And_EndstreamCount_AreIntact;
  end;

implementation

function BuildPdf: TBytes;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Ms: TBytesStream;
  I: Integer;
begin
  DS := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  try
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    for I := 1 to 150 do
      DS.AppendRecord(['row' + IntToStr(I)]);
    DS.First;

    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 24;
    Txt := TReportTextObject.Create;
    Txt.Name := 'txtLine';
    Txt.Text := 'Compression test line: the quick brown fox 0123456789';
    Txt.Bounds := Rect(20, 2, 700, 22);
    Txt.Font.Name := 'Arial';
    Txt.Font.Size := 10;
    Band.Children.Add(Txt);
    Model.Objects.Add(Band);

    Doc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DS, nil, nil);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;
      Ms := TBytesStream.Create;
      try
        TReportVectorPDFExporter.ExportDocument(Doc, Ms);
        Result := Copy(Ms.Bytes, 0, Ms.Size);
      finally
        Ms.Free;
      end;
    finally
      Engine.Free;
      Doc.Free;
    end;
  finally
    Model.Free;
    DS.Free;
  end;
end;

procedure TTestPdfStreamCompression.SetupFixture;
begin
  FPdf := BuildPdf;
  FStreams := PdfEnumerateStreams(FPdf);
end;

function TTestPdfStreamCompression.StreamByObjNo(AObjNo: Integer): TPdfStream;
var
  S: TPdfStream;
begin
  for S in FStreams do
    if S.ObjNo = AObjNo then
      Exit(S);
  Result.ObjNo := -1;
  Assert.Fail('stream object ' + IntToStr(AObjNo) + ' not found');
end;

{ Object numbers N from every "/Key N 0 R" in the file. }
function TTestPdfStreamCompression.RefsAfter(const AKey: string): TArray<Integer>;
var
  T: string;
  P, I: Integer;
  Digits: string;
begin
  SetLength(Result, 0);
  T := PdfBytesToLatin1(FPdf);
  P := Pos(AKey + ' ', T);
  while P > 0 do
  begin
    I := P + Length(AKey) + 1;
    Digits := '';
    while (I <= Length(T)) and CharInSet(T[I], ['0'..'9']) do
    begin
      Digits := Digits + T[I];
      Inc(I);
    end;
    if Digits <> '' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := StrToInt(Digits);
    end;
    P := Pos(AKey + ' ', T, P + 1);
  end;
end;

procedure TTestPdfStreamCompression.Test_PageContents_AreFlate_LengthExact_AndInflateToContent;
var
  Refs: TArray<Integer>;
  R: Integer;
  S: TPdfStream;
  Content: string;
begin
  Refs := RefsAfter('/Contents');
  Assert.IsTrue(Length(Refs) >= 2, 'expected a multi-page document');
  for R in Refs do
  begin
    S := StreamByObjNo(R);
    Assert.IsTrue(S.IsFlate, 'page content ' + IntToStr(R) + ' must be FlateDecode');
    Assert.AreEqual(Length(S.Raw), S.DeclaredLength, '/Length must be the stored size');
    Content := PdfBytesToLatin1(PdfInflate(S.Raw));
    Assert.IsTrue(Pos('BT', Content) > 0, 'inflated content must contain text');
    Assert.IsTrue(Pos(' Tj', Content) > 0, 'inflated content must contain glyph runs');
  end;
end;

procedure TTestPdfStreamCompression.Test_FontFile_IsFlate_Length1IsUncompressedSize;
var
  S: TPdfStream;
  Found: Boolean;
begin
  Found := False;
  for S in FStreams do
    if PdfDictInt(S.Dict, 'Length1') >= 0 then
    begin
      Found := True;
      Assert.IsTrue(S.IsFlate, 'embedded font file must be FlateDecode');
      Assert.AreEqual(Length(S.Raw), S.DeclaredLength);
      Assert.AreEqual(PdfDictInt(S.Dict, 'Length1'), Length(PdfInflate(S.Raw)),
        '/Length1 must stay the uncompressed font size');
    end;
  Assert.IsTrue(Found, 'expected an embedded font file');
end;

procedure TTestPdfStreamCompression.Test_CIDToGIDMap_And_ToUnicode_AreFlate;
var
  R: Integer;
  S: TPdfStream;
  Refs: TArray<Integer>;
begin
  Refs := RefsAfter('/ToUnicode');
  Assert.IsTrue(Length(Refs) > 0, 'expected a ToUnicode CMap');
  for R in Refs do
  begin
    S := StreamByObjNo(R);
    Assert.IsTrue(S.IsFlate, 'ToUnicode must be FlateDecode');
    Assert.IsTrue(Pos('begincmap', PdfBytesToLatin1(PdfInflate(S.Raw))) > 0);
  end;
  Refs := RefsAfter('/CIDToGIDMap');
  Assert.IsTrue(Length(Refs) > 0, 'expected a CIDToGIDMap');
  for R in Refs do
  begin
    S := StreamByObjNo(R);
    Assert.IsTrue(S.IsFlate, 'CIDToGIDMap must be FlateDecode');
    Assert.IsTrue(Length(PdfInflate(S.Raw)) > 0);
  end;
end;

procedure TTestPdfStreamCompression.Test_File_IsMuchSmallerThanItsExpandedForm;
var
  Expanded: TBytes;
begin
  Expanded := PdfExpandStreams(FPdf);
  Assert.IsTrue(Length(FPdf) * 2 < Length(Expanded),
    Format('file %d bytes vs expanded %d bytes: expected at least 2x smaller',
      [Length(FPdf), Length(Expanded)]));
end;

procedure TTestPdfStreamCompression.Test_NoStreamIsCompressedUnlessSmaller;
var
  S: TPdfStream;
begin
  for S in FStreams do
  begin
    Assert.AreEqual(Length(S.Raw), S.DeclaredLength, 'every /Length is exact');
    if S.IsFlate and not S.IsImage then
      Assert.IsTrue(Length(S.Raw) < Length(PdfInflate(S.Raw)),
        'a stream is only Flate when that made it smaller (obj ' +
        IntToStr(S.ObjNo) + ')');
  end;
end;

procedure TTestPdfStreamCompression.Test_XrefOffsets_And_EndstreamCount_AreIntact;
var
  T, CountLine: string;
  P, Q, Count, Offset, ObjNo, EndCount: Integer;
begin
  T := PdfBytesToLatin1(FPdf);
  P := Pos(#10'xref'#10, T);
  Assert.IsTrue(P > 0, 'xref present');
  Inc(P, Length(#10'xref'#10));
  Q := Pos(#10, T, P);
  CountLine := Copy(T, P, Q - P);                  // "0 N"
  Count := StrToInt(Copy(CountLine, Pos(' ', CountLine) + 1, 20));
  P := Pos(#10, T, Pos('65535 f', T)) + 1;          // first entry after the free one
  for ObjNo := 1 to Count - 1 do
  begin
    Offset := StrToInt(Copy(T, P, 10));
    Assert.AreEqual(IntToStr(ObjNo) + ' 0 obj',
      Copy(T, Offset + 1, Length(IntToStr(ObjNo)) + 6),
      'xref entry ' + IntToStr(ObjNo) + ' must point at its object');
    P := Pos(#10, T, P) + 1;
  end;
  EndCount := 0;
  P := Pos('endstream', T);
  while P > 0 do
  begin
    Inc(EndCount);
    P := Pos('endstream', T, P + 1);
  end;
  Assert.AreEqual(Length(FStreams), EndCount, 'one endstream per stream object');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestPdfStreamCompression);

end.
