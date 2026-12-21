unit Test.Vittix.Designer.ParameterDeclarations;

{
  Parameters slice B: the designer editor for report parameter declarations.

  Pure logic (validation, model <-> rows) is tested directly. The dialog and
  menu wiring are guarded by source scans because the designer forms are not
  linked into the test project.
}

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Serializer,
  Frm.ParameterDeclarations.Helpers;

type
  [TestFixture]
  TDesignerParameterDeclarationTests = class
  private
    function Row(const AName, AType, ADefault: string;
      const ACaption: string = ''): TParameterRow;
    function Check(const ARows: TParameterRows; out AMsg: string): Boolean;
    function ReadSource(const ARelPath: string): string;
  public
    [Test] procedure Test_Name_AcceptsIdentifiers;
    [Test] procedure Test_Name_RejectsBlankAndBadCharacters;
    [Test] procedure Test_Validate_NoRowsIsValid;
    [Test] procedure Test_Validate_ValidRowsPass;
    [Test] procedure Test_Validate_BlankNameFailsWithRowNumber;
    [Test] procedure Test_Validate_DuplicateNameIsCaseInsensitive;
    [Test] procedure Test_Validate_UnknownTypeFails;
    [Test] procedure Test_Validate_DefaultMustMatchType;
    [Test] procedure Test_Validate_EmptyDefaultAlwaysOk;
    [Test] procedure Test_Rows_RoundTripThroughModel;
    [Test] procedure Test_Apply_ReplacesExistingDeclarations;
    [Test] procedure Test_Apply_OutputSurvivesJsonRoundTrip;
    [Test] procedure Test_MainForm_HasParametersMenuUsingSnapshotUndo;
    [Test] procedure Test_Dialog_StartsOnFirstDataRowNotTheHeader;
  end;

implementation

function TDesignerParameterDeclarationTests.Row(const AName, AType,
  ADefault, ACaption: string): TParameterRow;
begin
  Result.Name := AName;
  Result.TypeName := AType;
  Result.DefaultValue := ADefault;
  Result.Caption := ACaption;
end;

function TDesignerParameterDeclarationTests.Check(const ARows: TParameterRows;
  out AMsg: string): Boolean;
begin
  Result := ValidateParameterRows(ARows, AMsg);
end;

function TDesignerParameterDeclarationTests.ReadSource(const ARelPath: string): string;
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

procedure TDesignerParameterDeclarationTests.Test_Name_AcceptsIdentifiers;
begin
  Assert.IsTrue(IsValidParameterName('Region'));
  Assert.IsTrue(IsValidParameterName('_x1'));
  Assert.IsTrue(IsValidParameterName('From_Date2'));
end;

procedure TDesignerParameterDeclarationTests.Test_Name_RejectsBlankAndBadCharacters;
begin
  Assert.IsFalse(IsValidParameterName(''));
  Assert.IsFalse(IsValidParameterName('   '));
  Assert.IsFalse(IsValidParameterName('1abc'));
  Assert.IsFalse(IsValidParameterName('a b'));
  Assert.IsFalse(IsValidParameterName('a.b'));
  Assert.IsFalse(IsValidParameterName('a-b'));
  Assert.IsFalse(IsValidParameterName('a]'));
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_NoRowsIsValid;
var
  Msg: string;
begin
  Assert.IsTrue(Check(nil, Msg));
  Assert.AreEqual('', Msg);
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_ValidRowsPass;
var
  Msg: string;
  Rows: TParameterRows;
begin
  Rows := [Row('Region', 'String', 'North'), Row('Limit', 'Integer', '10'),
    Row('Rate', 'Float', '1.5'), Row('From', 'Date', '2026-01-31'),
    Row('Active', 'Boolean', 'true')];
  Assert.IsTrue(Check(Rows, Msg), Msg);
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_BlankNameFailsWithRowNumber;
var
  Msg: string;
begin
  Assert.IsFalse(Check([Row('A', 'String', ''), Row('', 'String', 'x')], Msg));
  Assert.IsTrue(Pos('2', Msg) > 0, 'message must name row 2: ' + Msg);
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_DuplicateNameIsCaseInsensitive;
var
  Msg: string;
begin
  Assert.IsFalse(Check([Row('Region', 'String', ''), Row('REGION', 'String', '')], Msg));
  Assert.IsTrue(Pos('Region', Msg) > 0, Msg);
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_UnknownTypeFails;
var
  Msg: string;
begin
  Assert.IsFalse(Check([Row('A', 'Bogus', '')], Msg));
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_DefaultMustMatchType;
var
  Msg: string;
begin
  Assert.IsFalse(Check([Row('A', 'Integer', 'abc')], Msg), 'integer');
  Assert.IsFalse(Check([Row('A', 'Integer', '1.5')], Msg), 'integer fraction');
  Assert.IsFalse(Check([Row('A', 'Float', 'x')], Msg), 'float');
  Assert.IsFalse(Check([Row('A', 'Date', '2026-13-40')], Msg), 'date');
  Assert.IsFalse(Check([Row('A', 'Date', '31/01/2026')], Msg), 'date format');
  Assert.IsFalse(Check([Row('A', 'Boolean', 'maybe')], Msg), 'boolean');
  Assert.IsTrue(Check([Row('A', 'Boolean', 'FALSE')], Msg), 'boolean case');
end;

procedure TDesignerParameterDeclarationTests.Test_Validate_EmptyDefaultAlwaysOk;
var
  Msg: string;
begin
  Assert.IsTrue(Check([Row('A', 'Integer', ''), Row('B', 'Date', ''),
    Row('C', 'Boolean', '')], Msg), Msg);
end;

procedure TDesignerParameterDeclarationTests.Test_Rows_RoundTripThroughModel;
var
  M: TReportModel;
  Rows: TParameterRows;
begin
  M := TReportModel.Create;
  try
    ApplyParameterRowsToModel([Row('Region', 'String', 'North', 'Sales region'),
      Row('Limit', 'Integer', '10')], M);
    Rows := ParameterRowsFromModel(M);
    Assert.AreEqual(2, Integer(Length(Rows)));
    Assert.AreEqual('Region', Rows[0].Name);
    Assert.AreEqual('String', Rows[0].TypeName);
    Assert.AreEqual('North', Rows[0].DefaultValue);
    Assert.AreEqual('Sales region', Rows[0].Caption);
    Assert.AreEqual('Integer', Rows[1].TypeName);
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterDeclarationTests.Test_Apply_ReplacesExistingDeclarations;
var
  M: TReportModel;
begin
  M := TReportModel.Create;
  try
    ApplyParameterRowsToModel([Row('Old', 'String', 'x')], M);
    ApplyParameterRowsToModel([Row('New', 'Float', '2.5')], M);
    Assert.AreEqual(1, M.ParameterDeclarations.Count);
    Assert.AreEqual('New', M.ParameterDeclarations[0].Name);
    ApplyParameterRowsToModel(nil, M);
    Assert.AreEqual(0, M.ParameterDeclarations.Count, 'clearing must work');
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterDeclarationTests.Test_Apply_OutputSurvivesJsonRoundTrip;
var
  M, C: TReportModel;
begin
  M := TReportModel.Create;
  try
    ApplyParameterRowsToModel([Row('From', 'Date', '2026-01-31', 'From date')], M);
    C := TReportSerializer.CloneReport(M);
    try
      Assert.AreEqual(1, C.ParameterDeclarations.Count);
      Assert.IsTrue(C.ParameterDeclarations[0].DataType = rptDate);
      Assert.AreEqual('From date', C.ParameterDeclarations[0].Caption);
    finally
      C.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TDesignerParameterDeclarationTests.Test_MainForm_HasParametersMenuUsingSnapshotUndo;
var
  Pas, Dfm: string;
  P: Integer;
begin
  Pas := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.pas');
  Dfm := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.dfm');
  Assert.IsTrue(Pos('mnuParameters', Dfm) > 0, 'Report menu needs a Parameters item');
  P := Pos('procedure TfrmMain.mnuParametersClick', Pas);
  Assert.IsTrue(P > 0, 'mnuParametersClick must exist');
  Assert.IsTrue(Pos('ApplyBandManagerSnapshot',
    Copy(Pas, P, 2500)) > 0,
    'edits must go through the snapshot command so they can be undone');
end;

procedure TDesignerParameterDeclarationTests.Test_Dialog_StartsOnFirstDataRowNotTheHeader;
var
  Src: string;
begin
  // Found in the live check: the grid starts with row 0 current, so the first
  // click/typing edited the fixed header cell.
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.ParameterDeclarations.pas');
  Assert.IsTrue(Pos('FGrid.Row := 1', Src) > 0,
    'the dialog must move the grid off the fixed header row');
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerParameterDeclarationTests);

end.
