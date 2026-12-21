unit Test.Vittix.Report.ParameterDeclarations;

{
  Report parameter declarations, slice A (section 12 P1 item 4).

  A report file can declare the runtime parameters it uses (name, type,
  default, caption). Slice A is data model + persistence + default merging only:
  values stay strings, the host's Parameters still win, and a file without
  declarations behaves exactly as before. No designer UI or prompt yet.
}

interface

uses
  System.SysUtils,
  System.Classes,
  Data.DB,
  Datasnap.DBClient,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Engine;

type
  [TestFixture]
  TReportParameterDeclarationTests = class
  private
    function NewModel: TReportModel;
    procedure AddDecl(AModel: TReportModel; const AName, ADefault: string;
      AType: TReportParameterType = rptString; const ACaption: string = '');
    function ReloadOk(AModel: TReportModel; out ALoaded: TReportLoadResult): Boolean;
  public
    [Test] procedure Test_NewModel_HasNoDeclarations;
    [Test] procedure Test_Merge_AddsDefaultWhenAbsent;
    [Test] procedure Test_Merge_HostValueWins;
    [Test] procedure Test_Merge_HostEmptyValueStillWins;
    [Test] procedure Test_Merge_NameMatchIsCaseInsensitive;
    [Test] procedure Test_Merge_BlankNameOrBlankDefaultAddsNothing;
    [Test] procedure Test_Json_RoundTripKeepsDeclarations;
    [Test] procedure Test_Json_NoDeclarations_WritesNoKey;
    [Test] procedure Test_Json_ExistingFileLoadsWithoutDeclarations;
    [Test] procedure Test_Json_UnknownTypeIsRejected;
    [Test] procedure Test_Json_DuplicateNameIsRejected;
    [Test] procedure Test_Json_NonArrayIsRejected;
    [Test] procedure Test_Engine_PrepareAppliesDeclaredDefaults;
    [Test] procedure Test_Engine_HostParameterOverridesDefault;
  end;

implementation

function TReportParameterDeclarationTests.NewModel: TReportModel;
begin
  Result := TReportModel.Create;
end;

procedure TReportParameterDeclarationTests.AddDecl(AModel: TReportModel;
  const AName, ADefault: string; AType: TReportParameterType;
  const ACaption: string);
var
  D: TReportParameterDecl;
begin
  D := TReportParameterDecl.Create;
  D.Name := AName;
  D.DefaultValue := ADefault;
  D.DataType := AType;
  D.Caption := ACaption;
  AModel.ParameterDeclarations.Add(D);
end;

function TReportParameterDeclarationTests.ReloadOk(AModel: TReportModel;
  out ALoaded: TReportLoadResult): Boolean;
begin
  ALoaded := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(AModel));
  Result := ALoaded.Success;
end;

procedure TReportParameterDeclarationTests.Test_NewModel_HasNoDeclarations;
var
  M: TReportModel;
begin
  M := NewModel;
  try
    Assert.AreEqual(0, M.ParameterDeclarations.Count);
  finally
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Merge_AddsDefaultWhenAbsent;
var
  M: TReportModel;
  P: TStringList;
begin
  M := NewModel;
  P := TStringList.Create;
  try
    AddDecl(M, 'Region', 'North');
    M.ApplyParameterDefaults(P);
    Assert.AreEqual('North', P.Values['Region']);
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Merge_HostValueWins;
var
  M: TReportModel;
  P: TStringList;
begin
  M := NewModel;
  P := TStringList.Create;
  try
    AddDecl(M, 'Region', 'North');
    P.Values['Region'] := 'South';
    M.ApplyParameterDefaults(P);
    Assert.AreEqual('South', P.Values['Region']);
    Assert.AreEqual(1, P.Count, 'no duplicate entry may be added');
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Merge_HostEmptyValueStillWins;
var
  M: TReportModel;
  P: TStringList;
begin
  M := NewModel;
  P := TStringList.Create;
  try
    AddDecl(M, 'Region', 'North');
    P.Add('Region=');
    M.ApplyParameterDefaults(P);
    Assert.AreEqual('', P.Values['Region'],
      'a supplied (even empty) host value must not be replaced by the default');
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Merge_NameMatchIsCaseInsensitive;
var
  M: TReportModel;
  P: TStringList;
begin
  M := NewModel;
  P := TStringList.Create;
  try
    AddDecl(M, 'Region', 'North');
    P.Values['REGION'] := 'East';
    M.ApplyParameterDefaults(P);
    Assert.AreEqual(1, P.Count);
    Assert.AreEqual('East', P.Values['region']);
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Merge_BlankNameOrBlankDefaultAddsNothing;
var
  M: TReportModel;
  P: TStringList;
begin
  M := NewModel;
  P := TStringList.Create;
  try
    AddDecl(M, '', 'orphan');
    AddDecl(M, 'NoDefault', '');
    M.ApplyParameterDefaults(P);
    Assert.AreEqual(0, P.Count);
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Json_RoundTripKeepsDeclarations;
var
  M: TReportModel;
  R: TReportLoadResult;
  D: TReportParameterDecl;
begin
  M := NewModel;
  try
    AddDecl(M, 'Region', 'North', rptString, 'Sales region');
    AddDecl(M, 'FromDate', '2026-01-01', rptDate, 'From');
    AddDecl(M, 'Limit', '10', rptInteger);
    Assert.IsTrue(ReloadOk(M, R), 'reload');
    try
      Assert.AreEqual(3, R.Model.ParameterDeclarations.Count);
      D := R.Model.ParameterDeclarations[0];
      Assert.AreEqual('Region', D.Name);
      Assert.AreEqual('North', D.DefaultValue);
      Assert.AreEqual('Sales region', D.Caption);
      Assert.IsTrue(D.DataType = rptString);
      D := R.Model.ParameterDeclarations[1];
      Assert.IsTrue(D.DataType = rptDate);
      Assert.AreEqual('2026-01-01', D.DefaultValue);
      Assert.IsTrue(R.Model.ParameterDeclarations[2].DataType = rptInteger);
    finally
      R.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Json_NoDeclarations_WritesNoKey;
var
  M: TReportModel;
begin
  M := NewModel;
  try
    Assert.IsTrue(Pos('ParameterDeclarations', TReportSerializer.SaveToJSON(M)) = 0,
      'files without declarations must serialise exactly as before');
  finally
    M.Free;
  end;
  // And a model that has them must write the key.
  M := NewModel;
  try
    AddDecl(M, 'Region', 'North');
    Assert.IsTrue(Pos('ParameterDeclarations', TReportSerializer.SaveToJSON(M)) > 0);
  finally
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Json_ExistingFileLoadsWithoutDeclarations;
var
  R: TReportLoadResult;
begin
  R := TReportSerializer.LoadFromFileEx(
    IncludeTrailingPathDelimiter(GetCurrentDir) + 'reports' + PathDelim +
    '31_runtime_parameter_values.vrt');
  try
    Assert.IsTrue(R.Success, 'existing parameter report must still load');
    Assert.AreEqual(0, R.Model.ParameterDeclarations.Count);
  finally
    R.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Json_UnknownTypeIsRejected;
var
  J: string;
  R: TReportLoadResult;
  M: TReportModel;
begin
  M := NewModel;
  try
    AddDecl(M, 'Region', 'North');
    J := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
  J := StringReplace(J, '"String"', '"Bogus"', []);
  R := TReportSerializer.LoadFromJSONEx(J);
  try
    Assert.IsFalse(R.Success, 'an unknown parameter type must be reported');
  finally
    R.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Json_DuplicateNameIsRejected;
var
  M: TReportModel;
  R: TReportLoadResult;
begin
  M := NewModel;
  try
    AddDecl(M, 'Region', 'North');
    AddDecl(M, 'region', 'South');
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsFalse(R.Success, 'duplicate parameter names must be reported');
  finally
    R.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Json_NonArrayIsRejected;
var
  M: TReportModel;
  J: string;
  R: TReportLoadResult;
begin
  M := NewModel;
  try
    J := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
  J := StringReplace(J, '"Version"', '"ParameterDeclarations": "oops", "Version"', []);
  Assert.IsTrue(Pos('"oops"', J) > 0, 'test setup: key injected');
  R := TReportSerializer.LoadFromJSONEx(J);
  try
    Assert.IsFalse(R.Success, 'ParameterDeclarations must be a JSON array');
  finally
    R.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Engine_PrepareAppliesDeclaredDefaults;
var
  M: TReportModel;
  DS: TClientDataSet;
  E: TReportEngine;
begin
  M := NewModel;
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('ID', ftInteger);
    DS.CreateDataSet;
    AddDecl(M, 'Region', 'North');
    E := TReportEngine.Create(M, DS, nil);
    try
      E.Prepare;
      Assert.AreEqual('North', E.Parameters.Values['Region']);
    finally
      E.DetachDataSet;
      E.Free;
    end;
  finally
    DS.Free;
    M.Free;
  end;
end;

procedure TReportParameterDeclarationTests.Test_Engine_HostParameterOverridesDefault;
var
  M: TReportModel;
  DS: TClientDataSet;
  E: TReportEngine;
begin
  M := NewModel;
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('ID', ftInteger);
    DS.CreateDataSet;
    AddDecl(M, 'Region', 'North');
    E := TReportEngine.Create(M, DS, nil);
    try
      E.Parameters.Values['Region'] := 'South';
      E.Prepare;
      Assert.AreEqual('South', E.Parameters.Values['Region']);
    finally
      E.DetachDataSet;
      E.Free;
    end;
  finally
    DS.Free;
    M.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TReportParameterDeclarationTests);

end.
