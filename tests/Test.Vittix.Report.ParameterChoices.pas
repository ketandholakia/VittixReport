unit Test.Vittix.Report.ParameterChoices;

{
  Parameters slice D: lookup lists. A declaration may carry a fixed list of
  allowed values ("Choices"); the designer prompt then shows a drop-down.

  Covered: the optional .vrt key (round trip, omitted when empty, malformed
  values reported), the editor's '; '-separated text form, validation of the
  list against type and default, prompt rows (choices carried, stale remembered
  value dropped, value must be a choice), and source-scan guards for the
  editor column and the prompt's combo box.
}

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Frm.ParameterDeclarations.Helpers,
  Frm.ParameterPrompt.Helpers;

type
  [TestFixture]
  TParameterChoicesTests = class
  private
    function Row(const AName, AType, ADefault, AChoices: string): TParameterRow;
    function Check(const ARow: TParameterRow; out AMsg: string): Boolean;
    function ModelWithChoices(const AType, ADefault: string;
      const AChoices: array of string): TReportModel;
    function ReadSource(const ARelPath: string): string;
    function RegionJson(const AChoicesJson: string): string;
  public
    // model + file
    [Test] procedure Test_Decl_DefaultHasNoChoices;
    [Test] procedure Test_Json_RoundTripKeepsChoicesInOrder;
    [Test] procedure Test_Json_EmptyChoicesWritesNoKey;
    [Test] procedure Test_Json_ChoicesMustBeAnArray;
    [Test] procedure Test_Json_ChoiceItemsMustBeStrings;
    // editor text form
    [Test] procedure Test_Split_TrimsAndDropsEmptyItems;
    [Test] procedure Test_Split_EmptyTextGivesNoChoices;
    [Test] procedure Test_Join_UsesSemicolonSpace;
    [Test] procedure Test_Rows_RoundTripChoicesThroughModel;
    // validation
    [Test] procedure Test_Validate_AcceptsAGoodList;
    [Test] procedure Test_Validate_DuplicateChoiceIsCaseInsensitive;
    [Test] procedure Test_Validate_ChoiceMustMatchType;
    [Test] procedure Test_Validate_DefaultMustBeAChoice;
    [Test] procedure Test_Validate_EmptyDefaultWithChoicesIsFine;
    [Test] procedure Test_Validate_BooleanCannotHaveChoices;
    // prompt rows
    [Test] procedure Test_Prompt_RowCarriesChoices;
    [Test] procedure Test_Prompt_StaleRememberedValueFallsBackToDefault;
    [Test] procedure Test_Prompt_ValueMustBeAChoice;
    [Test] procedure Test_Prompt_NoChoicesStillFreeEntry;
    // UI guards
    [Test] procedure Test_Editor_HasChoicesColumn;
    [Test] procedure Test_Prompt_UsesComboWhenChoicesExist;
  end;

implementation

function TParameterChoicesTests.Row(const AName, AType, ADefault,
  AChoices: string): TParameterRow;
begin
  Result.Name := AName;
  Result.TypeName := AType;
  Result.DefaultValue := ADefault;
  Result.Caption := '';
  Result.Choices := AChoices;
end;

function TParameterChoicesTests.Check(const ARow: TParameterRow;
  out AMsg: string): Boolean;
var
  Rows: TParameterRows;
begin
  SetLength(Rows, 1);
  Rows[0] := ARow;
  Result := ValidateParameterRows(Rows, AMsg);
end;

function TParameterChoicesTests.ModelWithChoices(const AType, ADefault: string;
  const AChoices: array of string): TReportModel;
var
  D: TReportParameterDecl;
  T: TReportParameterType;
  C: TArray<string>;
  I: Integer;
begin
  Result := TReportModel.Create;
  D := TReportParameterDecl.Create;
  D.Name := 'Region';
  if TryParseReportParameterType(AType, T) then
    D.DataType := T;
  D.DefaultValue := ADefault;
  SetLength(C, Length(AChoices));
  for I := 0 to High(AChoices) do
    C[I] := AChoices[I];
  D.Choices := C;
  Result.ParameterDeclarations.Add(D);
end;

function TParameterChoicesTests.ReadSource(const ARelPath: string): string;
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

function TParameterChoicesTests.RegionJson(const AChoicesJson: string): string;
begin
  Result := '{"Version":2,"Title":"T","ParameterDeclarations":[' +
    '{"Name":"Region","Type":"String","Default":"","Choices":' +
    AChoicesJson + '}],"Objects":[]}';
end;

procedure TParameterChoicesTests.Test_Decl_DefaultHasNoChoices;
var
  D: TReportParameterDecl;
begin
  D := TReportParameterDecl.Create;
  try
    Assert.AreEqual(0, Length(D.Choices));
  finally
    D.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Json_RoundTripKeepsChoicesInOrder;
var
  M: TReportModel;
  R: TReportLoadResult;
begin
  M := ModelWithChoices('String', 'South', ['North', 'South', 'East']);
  try
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(R.Success);
    Assert.AreEqual(3, Length(R.Model.ParameterDeclarations[0].Choices));
    Assert.AreEqual('North', R.Model.ParameterDeclarations[0].Choices[0]);
    Assert.AreEqual('South', R.Model.ParameterDeclarations[0].Choices[1]);
    Assert.AreEqual('East', R.Model.ParameterDeclarations[0].Choices[2]);
  finally
    R.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Json_EmptyChoicesWritesNoKey;
var
  M: TReportModel;
begin
  M := ModelWithChoices('String', 'x', []);
  try
    Assert.AreEqual(0, Pos('Choices', TReportSerializer.SaveToJSON(M)),
      'declarations without choices must serialise exactly as before');
  finally
    M.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Json_ChoicesMustBeAnArray;
var
  R: TReportLoadResult;
  D: TReportLoadDiagnostic;
  Found: Boolean;
begin
  R := TReportSerializer.LoadFromJSONEx(RegionJson('"North"'));
  try
    Found := False;
    for D in R.Diagnostics do
      if D.Code = 'INVALID_PARAMETERDECLARATIONS' then
        Found := True;
    Assert.IsTrue(Found, 'a non-array Choices must be reported');
  finally
    R.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Json_ChoiceItemsMustBeStrings;
var
  R: TReportLoadResult;
  D: TReportLoadDiagnostic;
  Found: Boolean;
begin
  R := TReportSerializer.LoadFromJSONEx(RegionJson('["North", 5]'));
  try
    Found := False;
    for D in R.Diagnostics do
      if D.Code = 'INVALID_PARAMETERDECLARATIONS' then
        Found := True;
    Assert.IsTrue(Found, 'a non-string choice must be reported');
  finally
    R.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Split_TrimsAndDropsEmptyItems;
var
  C: TArray<string>;
begin
  C := SplitChoices(' North;  South ;; East; ');
  Assert.AreEqual(3, Length(C));
  Assert.AreEqual('North', C[0]);
  Assert.AreEqual('South', C[1]);
  Assert.AreEqual('East', C[2]);
end;

procedure TParameterChoicesTests.Test_Split_EmptyTextGivesNoChoices;
begin
  Assert.AreEqual(0, Length(SplitChoices('')));
  Assert.AreEqual(0, Length(SplitChoices('  ; ; ')));
end;

procedure TParameterChoicesTests.Test_Join_UsesSemicolonSpace;
begin
  Assert.AreEqual('A; B; C', JoinChoices(TArray<string>.Create('A', 'B', 'C')));
  Assert.AreEqual('', JoinChoices(nil));
end;

procedure TParameterChoicesTests.Test_Rows_RoundTripChoicesThroughModel;
var
  M, M2: TReportModel;
  Rows: TParameterRows;
begin
  M := ModelWithChoices('String', 'B', ['A', 'B']);
  M2 := TReportModel.Create;
  try
    Rows := ParameterRowsFromModel(M);
    Assert.AreEqual('A; B', Rows[0].Choices);
    ApplyParameterRowsToModel(Rows, M2);
    Assert.AreEqual(2, Length(M2.ParameterDeclarations[0].Choices));
    Assert.AreEqual('B', M2.ParameterDeclarations[0].Choices[1]);
  finally
    M2.Free;
    M.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Validate_AcceptsAGoodList;
var
  Msg: string;
begin
  Assert.IsTrue(Check(Row('Region', 'String', 'South', 'North; South'), Msg), Msg);
end;

procedure TParameterChoicesTests.Test_Validate_DuplicateChoiceIsCaseInsensitive;
var
  Msg: string;
begin
  Assert.IsFalse(Check(Row('Region', 'String', '', 'North; north'), Msg));
  Assert.IsTrue(Pos('Row 1', Msg) > 0, Msg);
  Assert.IsTrue(Pos('north', LowerCase(Msg)) > 0, 'names the duplicate: ' + Msg);
end;

procedure TParameterChoicesTests.Test_Validate_ChoiceMustMatchType;
var
  Msg: string;
begin
  Assert.IsTrue(Check(Row('Year', 'Integer', '', '2023; 2024'), Msg), Msg);
  Assert.IsFalse(Check(Row('Year', 'Integer', '', '2023; abc'), Msg));
  Assert.IsTrue(Pos('abc', Msg) > 0, Msg);
end;

procedure TParameterChoicesTests.Test_Validate_DefaultMustBeAChoice;
var
  Msg: string;
begin
  Assert.IsFalse(Check(Row('Region', 'String', 'West', 'North; South'), Msg));
  Assert.IsTrue(Pos('West', Msg) > 0, Msg);
  Assert.IsTrue(Check(Row('Region', 'String', 'north', 'North; South'), Msg),
    'default matching is case-insensitive like the list itself');
end;

procedure TParameterChoicesTests.Test_Validate_EmptyDefaultWithChoicesIsFine;
var
  Msg: string;
begin
  Assert.IsTrue(Check(Row('Region', 'String', '', 'North; South'), Msg), Msg);
end;

procedure TParameterChoicesTests.Test_Validate_BooleanCannotHaveChoices;
var
  Msg: string;
begin
  Assert.IsFalse(Check(Row('Flag', 'Boolean', '', 'true; false'), Msg));
  Assert.IsTrue(Pos('Boolean', Msg) > 0, Msg);
end;

procedure TParameterChoicesTests.Test_Prompt_RowCarriesChoices;
var
  M: TReportModel;
  R: TPromptRows;
begin
  M := ModelWithChoices('String', 'South', ['North', 'South']);
  try
    R := BuildPromptRows(M, nil);
    Assert.AreEqual(1, Length(R));
    Assert.AreEqual(2, Length(R[0].Choices));
    Assert.AreEqual('South', R[0].Value);
  finally
    M.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Prompt_StaleRememberedValueFallsBackToDefault;
var
  M: TReportModel;
  Rem: TStringList;
begin
  M := ModelWithChoices('String', 'South', ['North', 'South']);
  Rem := TStringList.Create;
  try
    Rem.Add('Region=Gone');
    Assert.AreEqual('South', BuildPromptRows(M, Rem)[0].Value,
      'a remembered value no longer in the list must not be offered');
    Rem.Clear;
    Rem.Add('Region=North');
    Assert.AreEqual('North', BuildPromptRows(M, Rem)[0].Value);
  finally
    Rem.Free;
    M.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Prompt_ValueMustBeAChoice;
var
  M: TReportModel;
  R: TPromptRows;
  Msg: string;
  Bad: Integer;
begin
  M := ModelWithChoices('String', 'South', ['North', 'South']);
  try
    R := BuildPromptRows(M, nil);
    Assert.IsTrue(ValidatePromptRows(R, Msg, Bad), Msg);
    R[0].Value := 'West';
    Assert.IsFalse(ValidatePromptRows(R, Msg, Bad));
    Assert.AreEqual(0, Bad);
  finally
    M.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Prompt_NoChoicesStillFreeEntry;
var
  M: TReportModel;
  R: TPromptRows;
  Msg: string;
  Bad: Integer;
begin
  M := ModelWithChoices('String', 'x', []);
  try
    R := BuildPromptRows(M, nil);
    R[0].Value := 'anything at all';
    Assert.IsTrue(ValidatePromptRows(R, Msg, Bad), Msg);
  finally
    M.Free;
  end;
end;

procedure TParameterChoicesTests.Test_Editor_HasChoicesColumn;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.ParameterDeclarations.pas');
  Assert.IsTrue(Pos('COL_CHOICES', Src) > 0, 'the editor grid needs a Choices column');
end;

procedure TParameterChoicesTests.Test_Prompt_UsesComboWhenChoicesExist;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.ParameterPrompt.pas');
  Assert.IsTrue(Pos('TComboBox', Src) > 0,
    'a parameter with choices is picked from a drop-down');
end;

initialization
  TDUnitX.RegisterTestFixture(TParameterChoicesTests);

end.
