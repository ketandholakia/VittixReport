unit Test.Vittix.Report.PdfXref;

{
  PDF cross-reference table entry size (ISO 32000-1, 7.5.4).

  Every xref entry must be exactly 20 bytes: a 10-digit offset, a space, a
  5-digit generation, a space, the keyword n or f, then a 2-character end of
  line (space+CR, space+LF or CR+LF). The writer used to emit a trailing space
  AND a CRLF (21 bytes), which strict readers have to repair.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  DUnitX.TestFramework,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.VectorPDF,
  Test.Vittix.Report.PdfHelpers;

type
  [TestFixture]
  TPdfXrefTests = class
  private
    function ExportPdf(ABookmarks: Boolean): string;
    procedure AssertTwentyByteEntries(const APdf: string);
  public
    [Test] procedure Test_Xref_EntriesAreExactlyTwentyBytes;
    [Test] procedure Test_Xref_EntriesAreTwentyBytesWithOutline;
  end;

implementation

function TPdfXrefTests.ExportPdf(ABookmarks: Boolean): string;
var
  D: TReportExportDocument;
  Ms: TMemoryStream;
  B: TBytes;
begin
  D := TReportExportDocument.Create;
  Ms := TMemoryStream.Create;
  try
    D.AddPage(612, 792);
    D.AddPage(612, 792);
    if ABookmarks then
      D.AddBookmark('One', 1, 0, 10);
    TReportVectorPDFExporter.ExportDocument(D, Ms);
    SetLength(B, Ms.Size);
    Ms.Position := 0;
    Ms.ReadBuffer(B[0], Ms.Size);
  finally
    Ms.Free;
    D.Free;
  end;
  Result := PdfBytesToLatin1(B);
end;

procedure TPdfXrefTests.AssertTwentyByteEntries(const APdf: string);
var
  SX, XPos, LinePos, E0, Count, I, Off: Integer;
  Entry, Tag: string;
  StartXrefText: string;
begin
  SX := PosEx('startxref', APdf, Length(APdf) - 80);
  Assert.IsTrue(SX > 0, 'startxref present');
  StartXrefText := Trim(Copy(APdf, SX + 9, 20));
  XPos := StrToInt(Copy(StartXrefText, 1, Pos(#10, StartXrefText + #10) - 1));
  Assert.AreEqual('xref', Copy(APdf, XPos + 1, 4));
  LinePos := XPos + 1 + 5;                           // "0 N" line
  E0 := PosEx(#10, APdf, LinePos) + 1;               // first entry
  Count := StrToInt(Copy(APdf, LinePos + 2, E0 - LinePos - 3));
  for I := 0 to Count - 1 do
  begin
    Entry := Copy(APdf, E0 + 20 * I, 20);
    Assert.IsTrue(
      (Length(Entry) = 20) and (Entry[11] = ' ') and (Entry[17] = ' ') and
      CharInSet(Entry[18], ['n', 'f']) and
      ((Copy(Entry, 19, 2) = ' ' + #13) or (Copy(Entry, 19, 2) = ' ' + #10) or
       (Copy(Entry, 19, 2) = #13#10)),
      Format('xref entry %d must be exactly 20 bytes, got "%s"',
        [I, StringReplace(StringReplace(Entry, #13, '\r', [rfReplaceAll]),
          #10, '\n', [rfReplaceAll])]));
    if I >= 1 then
    begin
      Off := StrToInt(Copy(Entry, 1, 10));
      Tag := IntToStr(I) + ' 0 obj';
      Assert.AreEqual(Tag, Copy(APdf, Off + 1, Length(Tag)),
        'offset of object ' + IntToStr(I));
    end;
  end;
end;

procedure TPdfXrefTests.Test_Xref_EntriesAreExactlyTwentyBytes;
begin
  AssertTwentyByteEntries(ExportPdf(False));
end;

procedure TPdfXrefTests.Test_Xref_EntriesAreTwentyBytesWithOutline;
begin
  AssertTwentyByteEntries(ExportPdf(True));
end;

initialization
  TDUnitX.RegisterTestFixture(TPdfXrefTests);

end.
