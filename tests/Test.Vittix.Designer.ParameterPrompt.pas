unit Test.Vittix.Designer.ParameterPrompt;

{
  Parameters slice C: the value prompt shown before the designer's Preview.
  The row logic is pure (Frm.ParameterPrompt.Helpers); the dialog and the
  plumbing into the preview engine are guarded by source scans because they
  need a window.
}

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Frm.ParameterPrompt.Helpers;

type
  [TestFixture]
  TDesignerParameterPromptTests = class
  private
    function ModelWith(const ADecls: array of string): TReportModel;
    function ReadSource(const ARelPath: string): string;
  public
    [Test] procedure Test_NoDeclarations_NoRows;
    [Test] procedure Test_NilModel_NoRows;
    [Test] procedure Test_Row_UsesCaptionOrFallsBackToName;
    [Test] procedure Test_Row_DefaultIsTheInitialValue;
    [Test] procedure Test_Row_RememberedValueBeatsDefault;
    [Test] procedure Test_Row_RememberedLookupIsCaseInsensitive;
    [Test] procedure Test_Row_UnnamedDeclarationIsSkipped;
    [Test] procedure Test_Validate_AcceptsGoodValuesAndEmpty;
    [Test] procedure Test_Validate_ReportsFirstBadRowByIndex;
    [Test] procedure Test_Validate_ChecksEachType;
    [Test] procedure Test_ToParameters_WritesEveryRow;
    [Test] procedure Test_ToParameters_ReplacesExistingEntry;
    [Test] procedure Test_Remember_StoresValues;
    [Test] procedure Test_Preview_AcceptsAndAssignsParameters;
    [Test] procedure Test_Main_PromptsOnlyWhenDeclarationsExist;
  end;

implementation

{ ADecls: 'Name|Type|Default|Caption' }
function TDesignerParameterPromptTests.ModelWith(
  const ADecls: array of string): TReportModel;
var
  S: string;
  P: TArray<string>;
  D: TReportParameterDecl;
  T: TReportParameterType;
begin
  Result := TReportModel.Create;
  for S in ADecls do
  begin
    P := S.Split(['|']);
    D := TReportParameterDecl.Create;
    D.Name := P[0];
    if TryParseReportParameterType(P[1], T) then
      D.DataType := T;
    D.DefaultValue := P[2];
    D.Caption := P[3];
    Result.ParameterDeclarations.Add(D);
  end;
end;

function TDesignerParameterPromptTests.ReadSource(const ARelPath: string): string;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) + ARelPath,
      TEncoding.UTF8);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_NoDeclarations_NoRows;
var
  M: TReportModel;
begin
  M := TReportModel.Create;
  try
    Assert.AreEqual(0, Length(BuildPromptRows(M, nil)));
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_NilModel_NoRows;
begin
  Assert.AreEqual(0, Length(BuildPromptRows(nil, nil)));
end;

procedure TDesignerParameterPromptTests.Test_Row_UsesCaptionOrFallsBackToName;
var
  M: TReportModel;
  R: TPromptRows;
begin
  M := ModelWith(['Year|Integer|2024|Fiscal year', 'Region|String||']);
  try
    R := BuildPromptRows(M, nil);
    Assert.AreEqual(2, Length(R));
    Assert.AreEqual('Fiscal year', R[0].Caption);
    Assert.AreEqual('Region', R[1].Caption);
    Assert.AreEqual('Year', R[0].Name);
    Assert.AreEqual('Integer', R[0].TypeName);
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Row_DefaultIsTheInitialValue;
var
  M: TReportModel;
begin
  M := ModelWith(['Year|Integer|2024|']);
  try
    Assert.AreEqual('2024', BuildPromptRows(M, nil)[0].Value);
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Row_RememberedValueBeatsDefault;
var
  M: TReportModel;
  Rem: TStringList;
begin
  M := ModelWith(['Year|Integer|2024|']);
  Rem := TStringList.Create;
  try
    Rem.Values['Year'] := '2019';
    Assert.AreEqual('2019', BuildPromptRows(M, Rem)[0].Value);
  finally
    Rem.Free;
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Row_RememberedLookupIsCaseInsensitive;
var
  M: TReportModel;
  Rem: TStringList;
begin
  M := ModelWith(['Year|Integer|2024|']);
  Rem := TStringList.Create;
  try
    Rem.Values['YEAR'] := '2020';
    Assert.AreEqual('2020', BuildPromptRows(M, Rem)[0].Value);
  finally
    Rem.Free;
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Row_UnnamedDeclarationIsSkipped;
var
  M: TReportModel;
begin
  M := ModelWith(['|String|x|', 'Ok|String|y|']);
  try
    Assert.AreEqual(1, Length(BuildPromptRows(M, nil)));
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Validate_AcceptsGoodValuesAndEmpty;
var
  M: TReportModel;
  Msg: string;
  Bad: Integer;
begin
  M := ModelWith(['A|Integer|5|', 'B|Date||']);
  try
    Assert.IsTrue(ValidatePromptRows(BuildPromptRows(M, nil), Msg, Bad), Msg);
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Validate_ReportsFirstBadRowByIndex;
var
  M: TReportModel;
  R: TPromptRows;
  Msg: string;
  Bad: Integer;
begin
  M := ModelWith(['A|Integer|5|', 'B|Integer|6|Second', 'C|Integer|7|']);
  try
    R := BuildPromptRows(M, nil);
    R[1].Value := 'abc';
    R[2].Value := 'zzz';
    Assert.IsFalse(ValidatePromptRows(R, Msg, Bad));
    Assert.AreEqual(1, Bad);
    Assert.IsTrue(Pos('Second', Msg) > 0, 'message names the parameter caption');
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Validate_ChecksEachType;
var
  M: TReportModel;
  R: TPromptRows;
  Msg: string;
  Bad: Integer;
begin
  M := ModelWith(['I|Integer||', 'F|Float||', 'D|Date||', 'B|Boolean||', 'S|String||']);
  try
    R := BuildPromptRows(M, nil);
    R[0].Value := '12'; R[1].Value := '1.5'; R[2].Value := '2024-02-29';
    R[3].Value := 'true'; R[4].Value := 'anything';
    Assert.IsTrue(ValidatePromptRows(R, Msg, Bad), Msg);
    R[2].Value := '2024-13-01';
    Assert.IsFalse(ValidatePromptRows(R, Msg, Bad));
    Assert.AreEqual(2, Bad);
    R[2].Value := '2024-02-29'; R[3].Value := 'maybe';
    Assert.IsFalse(ValidatePromptRows(R, Msg, Bad));
    Assert.AreEqual(3, Bad);
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_ToParameters_WritesEveryRow;
var
  M: TReportModel;
  P: TStringList;
begin
  M := ModelWith(['Year|Integer|2024|', 'Region|String||']);
  P := TStringList.Create;
  try
    PromptRowsToParameters(BuildPromptRows(M, nil), P);
    Assert.AreEqual('2024', P.Values['Year']);
    Assert.IsTrue(P.IndexOfName('Region') >= 0,
      'a cleared value is still supplied (it must beat the default)');
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_ToParameters_ReplacesExistingEntry;
var
  M: TReportModel;
  P: TStringList;
begin
  M := ModelWith(['Year|Integer|2024|']);
  P := TStringList.Create;
  try
    P.Values['Year'] := '1999';
    PromptRowsToParameters(BuildPromptRows(M, nil), P);
    Assert.AreEqual('2024', P.Values['Year']);
    Assert.AreEqual(1, P.Count);
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Remember_StoresValues;
var
  M: TReportModel;
  R: TPromptRows;
  Rem: TStringList;
begin
  M := ModelWith(['Year|Integer|2024|']);
  Rem := TStringList.Create;
  try
    R := BuildPromptRows(M, nil);
    R[0].Value := '2021';
    RememberPromptRows(R, Rem);
    Assert.AreEqual('2021', Rem.Values['Year']);
    Assert.AreEqual('2021', BuildPromptRows(M, Rem)[0].Value);
  finally
    Rem.Free;
    M.Free;
  end;
end;

procedure TDesignerParameterPromptTests.Test_Preview_AcceptsAndAssignsParameters;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('AParameters: TStrings', Src) > 0,
    'LoadReport takes an optional parameter list');
  Assert.IsTrue(Pos('Engine.Parameters.Assign(AParameters)', Src) > 0,
    'the list reaches the engine before Prepare');
end;

procedure TDesignerParameterPromptTests.Test_Main_PromptsOnlyWhenDeclarationsExist;
var
  Src: string;
  P: Integer;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.pas');
  P := Pos('procedure TfrmMain.mnuPreviewClick', Src);
  Assert.IsTrue(P > 0);
  Src := Copy(Src, P, 1800);
  Assert.IsTrue(Pos('ParameterDeclarations.Count > 0', Src) > 0,
    'no prompt for reports without declarations');
  Assert.IsTrue(Pos('PromptForParameters', Src) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerParameterPromptTests);

end.
