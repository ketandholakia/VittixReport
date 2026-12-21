unit Test.Vittix.Report.LoadFromFileDiagnostics;

{
  Characterization of TReportSerializer.LoadFromFileEx's diagnostic transfer
  (section 12 open question 4). LoadFromFileEx loads through LoadFromJSONEx and
  then moves the model and every diagnostic into the result it returns, using
  Extract-while-iterating on an owning list. The designer's Problems panel
  depends on that keeping count, order and content; ownership mistakes would
  show as leaks (the suite runs with leak detection) or doubled/missing items.

  No production code changes: these tests pin the current, correct behaviour.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer;

type
  [TestFixture]
  TLoadFromFileDiagnosticsTests = class
  private
    FTempFile: string;
    // A report whose Objects hold two unknown classes (preserved, so one
    // diagnostic each) and a known band with a non-array Children value.
    function MessyReportJson: string;
    function Describe(AResult: TReportLoadResult): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_FileMatchesJson_SameDiagnosticsInSameOrder;
    [Test] procedure Test_FileLoad_HasSeveralDiagnostics;
    [Test] procedure Test_FileLoad_TransfersModelAndSuccess;
    [Test] procedure Test_FileLoad_DiagnosticsAreOwnedByTheReturnedResult;
    [Test] procedure Test_MissingFile_ReportsFileNotFoundOnly;
    [Test] procedure Test_UnreadableJson_ReportsDiagnosticAndNoModel;
    [Test] procedure Test_CleanFile_HasNoErrorDiagnostics;
  end;

implementation

procedure TLoadFromFileDiagnosticsTests.Setup;
begin
  FTempFile := TPath.Combine(TPath.GetTempPath,
    'vittix_diag_' + TGUID.NewGuid.ToString + '.vrt');
end;

procedure TLoadFromFileDiagnosticsTests.TearDown;
begin
  if TFile.Exists(FTempFile) then
    TFile.Delete(FTempFile);
end;

function TLoadFromFileDiagnosticsTests.MessyReportJson: string;
begin
  Result :=
    '{"Version":2,"Title":"Messy","Objects":[' +
    '{"Class":"TFutureWidgetA","Name":"a1","X":1},' +
    '{"Class":"TFutureWidgetB","Name":"b1","X":2},' +
    '{"Class":"TReportBand","Name":"band1","BandType":2,"Height":40,' +
    '"Children":"not-an-array"}' +
    ']}';
end;

function TLoadFromFileDiagnosticsTests.Describe(AResult: TReportLoadResult): string;
var
  D: TReportLoadDiagnostic;
begin
  Result := '';
  for D in AResult.Diagnostics do
    Result := Result + Format('%d|%s|%s|%s|%s;',
      [Ord(D.Severity), D.Code, D.Path, D.ObjectClass, D.Message]);
end;

procedure TLoadFromFileDiagnosticsTests.Test_FileMatchesJson_SameDiagnosticsInSameOrder;
var
  FromJson, FromFile: TReportLoadResult;
begin
  TFile.WriteAllText(FTempFile, MessyReportJson, TEncoding.UTF8);
  FromJson := TReportSerializer.LoadFromJSONEx(MessyReportJson);
  FromFile := TReportSerializer.LoadFromFileEx(FTempFile);
  try
    Assert.AreEqual(Describe(FromJson), Describe(FromFile),
      'the file path must yield exactly the diagnostics the text path does');
  finally
    FromFile.Free;
    FromJson.Free;
  end;
end;

procedure TLoadFromFileDiagnosticsTests.Test_FileLoad_HasSeveralDiagnostics;
var
  R: TReportLoadResult;
begin
  TFile.WriteAllText(FTempFile, MessyReportJson, TEncoding.UTF8);
  R := TReportSerializer.LoadFromFileEx(FTempFile);
  try
    Assert.IsTrue(R.Diagnostics.Count >= 3,
      'test setup: two unknown classes plus the bad Children value; got ' +
      IntToStr(R.Diagnostics.Count));
  finally
    R.Free;
  end;
end;

procedure TLoadFromFileDiagnosticsTests.Test_FileLoad_TransfersModelAndSuccess;
var
  FromJson, FromFile: TReportLoadResult;
begin
  TFile.WriteAllText(FTempFile, MessyReportJson, TEncoding.UTF8);
  FromJson := TReportSerializer.LoadFromJSONEx(MessyReportJson);
  FromFile := TReportSerializer.LoadFromFileEx(FTempFile);
  try
    Assert.AreEqual(FromJson.Success, FromFile.Success);
    Assert.IsNotNull(FromFile.Model, 'the model moves to the returned result');
    Assert.AreEqual(FromJson.Model.Objects.Count, FromFile.Model.Objects.Count);
    Assert.AreEqual('Messy', FromFile.Model.Title);
  finally
    FromFile.Free;
    FromJson.Free;
  end;
end;

procedure TLoadFromFileDiagnosticsTests.Test_FileLoad_DiagnosticsAreOwnedByTheReturnedResult;
var
  R: TReportLoadResult;
  Snapshot: string;
begin
  TFile.WriteAllText(FTempFile, MessyReportJson, TEncoding.UTF8);
  R := TReportSerializer.LoadFromFileEx(FTempFile);
  try
    Snapshot := Describe(R);
  finally
    R.Free;   // frees the diagnostics it owns; a double free would raise here
  end;
  Assert.IsTrue(Snapshot <> '', 'diagnostics were readable before the free');
end;

procedure TLoadFromFileDiagnosticsTests.Test_MissingFile_ReportsFileNotFoundOnly;
var
  R: TReportLoadResult;
begin
  R := TReportSerializer.LoadFromFileEx(FTempFile);   // never written
  try
    Assert.AreEqual(1, R.Diagnostics.Count);
    Assert.AreEqual('FILE_NOT_FOUND', R.Diagnostics[0].Code);
    Assert.AreEqual(Ord(rlsError), Ord(R.Diagnostics[0].Severity));
    Assert.IsFalse(R.Success);
  finally
    R.Free;
  end;
end;

procedure TLoadFromFileDiagnosticsTests.Test_UnreadableJson_ReportsDiagnosticAndNoModel;
var
  R: TReportLoadResult;
begin
  TFile.WriteAllText(FTempFile, '{ this is not json', TEncoding.UTF8);
  R := TReportSerializer.LoadFromFileEx(FTempFile);
  try
    Assert.IsFalse(R.Success);
    Assert.IsTrue(R.Diagnostics.Count >= 1, 'a parse failure must be reported');
    Assert.IsNull(R.Model, 'no model for unparseable input');
  finally
    R.Free;
  end;
end;

procedure TLoadFromFileDiagnosticsTests.Test_CleanFile_HasNoErrorDiagnostics;
var
  R: TReportLoadResult;
  D: TReportLoadDiagnostic;
begin
  TFile.WriteAllText(FTempFile,
    '{"Version":2,"Title":"Clean","Objects":[]}', TEncoding.UTF8);
  R := TReportSerializer.LoadFromFileEx(FTempFile);
  try
    Assert.IsTrue(R.Success);
    for D in R.Diagnostics do
      Assert.AreNotEqual(Ord(rlsError), Ord(D.Severity), D.Message);
  finally
    R.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TLoadFromFileDiagnosticsTests);

end.
