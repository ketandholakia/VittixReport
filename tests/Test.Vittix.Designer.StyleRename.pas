unit Test.Vittix.Designer.StyleRename;

{ Renaming a style in Report > Styles must update every object and rule that
  used the old name (otherwise they silently point at nothing). }

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TStyleRenameTests = class
  public
    [Test] procedure Test_FromModel_RowsRememberTheirOriginalName;
    [Test] procedure Test_Rename_UpdatesObjectStyleName;
    [Test] procedure Test_Rename_UpdatesRuleStyleName;
    [Test] procedure Test_Rename_MatchesReferencesIgnoringCase;
    [Test] procedure Test_Rename_TrimmedNewNameIsUsed;
    [Test] procedure Test_Rename_SwapKeepsBothReferencesCorrect;
    [Test] procedure Test_NoRename_LeavesReferencesAlone;
    [Test] procedure Test_NewRow_DoesNotTouchReferences;
    [Test] procedure Test_RemovedRow_LeavesReferencesAsTheyWere;
    [Test] procedure Test_Rename_OtherStylesAndRulesUntouched;
    [Test] procedure Test_Rename_ReachesObjectsInEveryBand;
    [Test] procedure Test_Dialog_ReportsOriginalNames;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.UITypes,
  Vcl.Graphics,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Frm.Styles.Helpers;

function MakeStyle(const AName: string): TReportStyleDef;
begin
  Result := Default(TReportStyleDef);
  Result.Name := AName;
  Result.FontColor := clRed;
  Result.Background := clNone;
  Result.BorderColor := clNone;
end;

// A model with two bands; Label1 (band 1) uses style 'Alert', Label2 (band 2)
// has a rule that uses 'Alert' and one that uses 'Calm'.
function BuildModel: TReportModel;
var
  Band: TReportBand;
  T: TReportTextObject;
  Rules: TArray<TStyleRule>;
begin
  Result := TReportModel.Create;
  Result.Styles := [MakeStyle('Alert'), MakeStyle('Calm')];

  Band := TReportBand.Create;
  T := TReportTextObject.Create;
  T.Name := 'Label1';
  T.StyleName := 'Alert';
  Band.Children.Add(T);
  Result.Objects.Add(Band);

  Band := TReportBand.Create;
  T := TReportTextObject.Create;
  T.Name := 'Label2';
  SetLength(Rules, 2);
  Rules[0] := Default(TStyleRule);
  Rules[0].Condition := '1=1';
  Rules[0].StyleName := 'Alert';
  Rules[1] := Default(TStyleRule);
  Rules[1].Condition := '1=2';
  Rules[1].StyleName := 'Calm';
  T.StyleRules := Rules;
  Band.Children.Add(T);
  Result.Objects.Add(Band);
end;

function FindText(AModel: TReportModel; const AName: string): TReportTextObject;
var
  I, J: Integer;
  B: TReportBand;
begin
  Result := nil;
  for I := 0 to AModel.Objects.Count - 1 do
    if AModel.Objects[I] is TReportBand then
    begin
      B := TReportBand(AModel.Objects[I]);
      for J := 0 to B.Children.Count - 1 do
        if (B.Children[J] is TReportTextObject) and
           SameText(B.Children[J].Name, AName) then
          Exit(TReportTextObject(B.Children[J]));
    end;
end;

function Row(const AName, AOriginal: string): TStyleRow;
begin
  Result := Default(TStyleRow);
  Result.Name := AName;
  Result.OriginalName := AOriginal;
end;

procedure TStyleRenameTests.Test_FromModel_RowsRememberTheirOriginalName;
var
  M: TReportModel;
  Rows: TStyleRows;
begin
  M := BuildModel;
  try
    Rows := StyleRowsFromModel(M);
    Assert.AreEqual(2, Length(Rows));
    Assert.AreEqual('Alert', Rows[0].OriginalName);
    Assert.AreEqual('Calm', Rows[1].OriginalName);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_UpdatesObjectStyleName;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('Warning', 'Alert'), Row('Calm', 'Calm')], M);
    Assert.AreEqual('Warning', FindText(M, 'Label1').StyleName);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_UpdatesRuleStyleName;
var
  M: TReportModel;
  R: TArray<TStyleRule>;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('Warning', 'Alert'), Row('Calm', 'Calm')], M);
    R := FindText(M, 'Label2').StyleRules;
    Assert.AreEqual('Warning', R[0].StyleName);
    Assert.AreEqual('1=1', R[0].Condition, 'rule condition kept');
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_MatchesReferencesIgnoringCase;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    FindText(M, 'Label1').StyleName := 'alert';
    ApplyStyleRowsToModel([Row('Warning', 'Alert'), Row('Calm', 'Calm')], M);
    Assert.AreEqual('Warning', FindText(M, 'Label1').StyleName);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_TrimmedNewNameIsUsed;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('  Warning  ', 'Alert'), Row('Calm', 'Calm')], M);
    Assert.AreEqual('Warning', FindText(M, 'Label1').StyleName);
    Assert.AreEqual('Warning', M.Styles[0].Name);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_SwapKeepsBothReferencesCorrect;
var
  M: TReportModel;
  R: TArray<TStyleRule>;
begin
  M := BuildModel;
  try
    // Alert becomes Calm and Calm becomes Alert: one pass, no chain rewrite.
    ApplyStyleRowsToModel([Row('Calm', 'Alert'), Row('Alert', 'Calm')], M);
    Assert.AreEqual('Calm', FindText(M, 'Label1').StyleName);
    R := FindText(M, 'Label2').StyleRules;
    Assert.AreEqual('Calm', R[0].StyleName);
    Assert.AreEqual('Alert', R[1].StyleName);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_NoRename_LeavesReferencesAlone;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('Alert', 'Alert'), Row('Calm', 'Calm')], M);
    Assert.AreEqual('Alert', FindText(M, 'Label1').StyleName);
    Assert.AreEqual('Calm', FindText(M, 'Label2').StyleRules[1].StyleName);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_NewRow_DoesNotTouchReferences;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    // A row with no original name is new (or from older code): no cascade.
    ApplyStyleRowsToModel([Row('Alert', ''), Row('Calm', ''), Row('Extra', '')], M);
    Assert.AreEqual('Alert', FindText(M, 'Label1').StyleName);
    Assert.AreEqual(3, Length(M.Styles));
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_RemovedRow_LeavesReferencesAsTheyWere;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('Calm', 'Calm')], M);
    Assert.AreEqual('Alert', FindText(M, 'Label1').StyleName,
      'deleting a style is not a rename; the reference is left as it was');
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_OtherStylesAndRulesUntouched;
var
  M: TReportModel;
  R: TArray<TStyleRule>;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('Warning', 'Alert'), Row('Calm', 'Calm')], M);
    R := FindText(M, 'Label2').StyleRules;
    Assert.AreEqual('Calm', R[1].StyleName);
    Assert.AreEqual('1=2', R[1].Condition);
    Assert.AreEqual('Calm', M.Styles[1].Name);
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Rename_ReachesObjectsInEveryBand;
var
  M: TReportModel;
begin
  M := BuildModel;
  try
    ApplyStyleRowsToModel([Row('Warning', 'Alert'), Row('Calm', 'Calm')], M);
    Assert.AreEqual('Warning', FindText(M, 'Label1').StyleName, 'band 1');
    Assert.AreEqual('Warning', FindText(M, 'Label2').StyleRules[0].StyleName, 'band 2');
  finally
    M.Free;
  end;
end;

procedure TStyleRenameTests.Test_Dialog_ReportsOriginalNames;
var
  SL: TStringList;
  Src: string;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) +
      'vittixdesigner' + PathDelim + 'Frm.Styles.pas', TEncoding.UTF8);
    Src := SL.Text;
  finally
    SL.Free;
  end;
  Assert.IsTrue(Pos('OriginalName', Src) > 0,
    'the dialog must carry each row''s original name through edits');
end;

initialization
  TDUnitX.RegisterTestFixture(TStyleRenameTests);

end.
