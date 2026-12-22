unit Test.Vittix.PrintJobOptions;

{
  Print job options, slice 1 (DEVELOPMENT_PLAN / section 12 P1 item 1).

  Verified without a printer:
    * the pure page-range resolver and copies normaliser in
      Vittix.Report.PrintMapping (defaults must reproduce "print everything,
      once", i.e. the behaviour before this feature);
    * source guards that both printer loops iterate the resolved pages and that
      the designer's Print button asks for the job options with a print dialog.

  Not verified (needs a device): copies, collate and page selection as actually
  honoured by a printer driver - that stays on the manual TESTING.md checklist.
}

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  Vittix.Report.PrintMapping;

type
  [TestFixture]
  TPrintJobOptionsTests = class
  private
    function ReadSource(const ARelPath: string): string;
    function Join(const APages: TArray<Integer>): string;
  public
    [Test] procedure Test_Defaults_PrintEverythingOnce;
    [Test] procedure Test_Resolve_DefaultsReturnAllPagesInOrder;
    [Test] procedure Test_Resolve_NoPagesReturnsEmpty;
    [Test] procedure Test_Resolve_RangeIsInclusiveAndOneBased;
    [Test] procedure Test_Resolve_SinglePage;
    [Test] procedure Test_Resolve_ToPageBeyondCountIsClamped;
    [Test] procedure Test_Resolve_OpenEndedRanges;
    [Test] procedure Test_Resolve_InvertedOrOutOfRangeReturnsEmpty;
    [Test] procedure Test_NormalizeCopies_NeverBelowOne;
    [Test] procedure Test_PrintLoops_UseResolvedPages;
    [Test] procedure Test_DesignerPrint_UsesPrintDialog;
  end;

implementation

function TPrintJobOptionsTests.ReadSource(const ARelPath: string): string;
var
  Path: string;
  SL: TStringList;
begin
  Path := IncludeTrailingPathDelimiter(GetCurrentDir) + ARelPath;
  if not FileExists(Path) then
    Path := IncludeTrailingPathDelimiter(GetCurrentDir) + '..' +
      PathDelim + ARelPath;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(Path, TEncoding.UTF8);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

function TPrintJobOptionsTests.Join(const APages: TArray<Integer>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(APages) do
  begin
    if I > 0 then Result := Result + ',';
    Result := Result + IntToStr(APages[I]);
  end;
end;

procedure TPrintJobOptionsTests.Test_Defaults_PrintEverythingOnce;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  Assert.AreEqual(0, O.FromPage);
  Assert.AreEqual(0, O.ToPage);
  Assert.AreEqual(1, O.Copies);
  Assert.IsFalse(O.Collate);
end;

procedure TPrintJobOptionsTests.Test_Resolve_DefaultsReturnAllPagesInOrder;
begin
  Assert.AreEqual('0,1,2,3,4',
    Join(ResolvePrintPages(5, DefaultPrintJobOptions)));
end;

procedure TPrintJobOptionsTests.Test_Resolve_NoPagesReturnsEmpty;
begin
  Assert.AreEqual('', Join(ResolvePrintPages(0, DefaultPrintJobOptions)));
  Assert.AreEqual('', Join(ResolvePrintPages(-3, DefaultPrintJobOptions)));
end;

procedure TPrintJobOptionsTests.Test_Resolve_RangeIsInclusiveAndOneBased;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  O.FromPage := 2;
  O.ToPage := 4;
  Assert.AreEqual('1,2,3', Join(ResolvePrintPages(5, O)));
end;

procedure TPrintJobOptionsTests.Test_Resolve_SinglePage;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  O.FromPage := 3;
  O.ToPage := 3;
  Assert.AreEqual('2', Join(ResolvePrintPages(5, O)));
end;

procedure TPrintJobOptionsTests.Test_Resolve_ToPageBeyondCountIsClamped;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  O.FromPage := 4;
  O.ToPage := 99;
  Assert.AreEqual('3,4', Join(ResolvePrintPages(5, O)));
end;

procedure TPrintJobOptionsTests.Test_Resolve_OpenEndedRanges;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  O.FromPage := 0;
  O.ToPage := 2;
  Assert.AreEqual('0,1', Join(ResolvePrintPages(5, O)), 'no start = from page 1');
  O := DefaultPrintJobOptions;
  O.FromPage := 4;
  O.ToPage := 0;
  Assert.AreEqual('3,4', Join(ResolvePrintPages(5, O)), 'no end = to last page');
end;

procedure TPrintJobOptionsTests.Test_Resolve_InvertedOrOutOfRangeReturnsEmpty;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  O.FromPage := 4;
  O.ToPage := 2;
  Assert.AreEqual('', Join(ResolvePrintPages(5, O)), 'inverted range');
  O.FromPage := 9;
  O.ToPage := 12;
  Assert.AreEqual('', Join(ResolvePrintPages(5, O)), 'start past the last page');
end;

procedure TPrintJobOptionsTests.Test_NormalizeCopies_NeverBelowOne;
begin
  Assert.AreEqual(1, NormalizePrintCopies(0));
  Assert.AreEqual(1, NormalizePrintCopies(-3));
  Assert.AreEqual(1, NormalizePrintCopies(1));
  Assert.AreEqual(5, NormalizePrintCopies(5));
end;

procedure TPrintJobOptionsTests.Test_PrintLoops_UseResolvedPages;
begin
  Assert.IsTrue(Pos('ResolvePrintPages',
    ReadSource('source' + PathDelim + 'Vittix.Report.Preview.pas')) > 0,
    'TVittixReportPreview.Print must iterate ResolvePrintPages');
  Assert.IsTrue(Pos('ResolvePrintPages',
    ReadSource('source' + PathDelim + 'Vittix.Report.Renderer.pas')) > 0,
    'TReportRenderer.Print must iterate ResolvePrintPages');
end;

procedure TPrintJobOptionsTests.Test_DesignerPrint_UsesPrintDialog;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('TPrintDialog', Src) > 0,
    'the Print button must show a print dialog (page range, copies, collate)');
end;

initialization
  TDUnitX.RegisterTestFixture(TPrintJobOptionsTests);

end.
