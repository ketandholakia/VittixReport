unit Test.Vittix.Report.DataSources;

{
  The JSON, CSV and REST data sources are scaffolds with no provider logic.
  Every member used to raise EReportDataSourceError, including Active and EOF,
  so wiring one up crashed the report instead of reporting an empty source.

  Contract (same as an inactive TDataSetReportDataSource): a source with no
  provider is inert. Active=False, EOF=True, RecordCount=0, FieldExists=False,
  FieldAsString='', First/Next do nothing, and none of them raise.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.DataSources;

type
  [TestFixture]
  TDataSourceScaffoldTests = class
  private
    procedure AssertInert(ASource: IReportDataSource; const AName: string);
  public
    [Test] procedure Test_Json_IsInert;
    [Test] procedure Test_Csv_IsInert;
    [Test] procedure Test_Rest_IsInert;
    [Test] procedure Test_InactiveDataSetSource_IsTheSameContract;
    [Test] procedure Test_ActiveDataSetSource_StillReadsRows;
  end;

implementation

{ By value: FPC leaks an object created straight into a const interface parameter. }
procedure TDataSourceScaffoldTests.AssertInert(ASource: IReportDataSource;
  const AName: string);
begin
  Assert.WillNotRaise(
    procedure
    begin
      ASource.First;
      ASource.Next;
    end, nil, AName + ': First/Next must not raise');
  Assert.IsFalse(ASource.Active, AName + ': Active');
  Assert.IsTrue(ASource.EOF, AName + ': EOF');
  Assert.AreEqual(0, ASource.RecordCount, AName + ': RecordCount');
  Assert.IsFalse(ASource.FieldExists('Any'), AName + ': FieldExists');
  Assert.AreEqual('', ASource.FieldAsString('Any'), AName + ': FieldAsString');
end;

procedure TDataSourceScaffoldTests.Test_Json_IsInert;
begin
  AssertInert(TJsonReportDataSource.Create, 'JSON');
end;

procedure TDataSourceScaffoldTests.Test_Csv_IsInert;
begin
  AssertInert(TCsvReportDataSource.Create, 'CSV');
end;

procedure TDataSourceScaffoldTests.Test_Rest_IsInert;
begin
  AssertInert(TRestReportDataSource.Create, 'REST');
end;

procedure TDataSourceScaffoldTests.Test_InactiveDataSetSource_IsTheSameContract;
var
  DS: TClientDataSet;
begin
  DS := TClientDataSet.Create(nil);
  try
    AssertInert(TDataSetReportDataSource.Create(DS), 'inactive dataset');
  finally
    DS.Free;
  end;
end;

procedure TDataSourceScaffoldTests.Test_ActiveDataSetSource_StillReadsRows;
var
  DS: TClientDataSet;
  Src: IReportDataSource;
begin
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    DS.AppendRecord(['A']);
    DS.AppendRecord(['B']);
    Src := TDataSetReportDataSource.Create(DS);
    Src.First;
    Assert.IsTrue(Src.Active);
    Assert.IsFalse(Src.EOF);
    Assert.AreEqual(2, Src.RecordCount);
    Assert.IsTrue(Src.FieldExists('Name'));
    Assert.AreEqual('A', Src.FieldAsString('Name'));
    Src.Next;
    Assert.AreEqual('B', Src.FieldAsString('Name'));
    Src.Next;
    Assert.IsTrue(Src.EOF);
    Src := nil;
  finally
    DS.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TDataSourceScaffoldTests);

end.
