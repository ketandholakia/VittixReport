unit Test.Vittix.Designer.StyleCosmetics;

{ Two small designer follow-ups found in the live check of the style editors:
  the Styles / Parameters dialogs recorded their undo entry as "Band Manager
  Changes", and jumping through the History list left the property panel
  showing stale values. }

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TDesignerStyleCosmeticTests = class
  private
    function ReadSource(const ARelPath: string): string;
    function Slice(const ASource, AStart: string; ALen: Integer): string;
  public
    [Test] procedure Test_SnapshotCommand_DefaultNameIsUnchanged;
    [Test] procedure Test_SnapshotCommand_UsesGivenName;
    [Test] procedure Test_StylesDialog_RecordsStylesChange;
    [Test] procedure Test_ParametersDialog_RecordsParametersChange;
    [Test] procedure Test_BandManager_KeepsItsName;
    [Test] procedure Test_HistoryJump_RefreshesThePropertyPanel;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  Frm.Main.Commands;

function TDesignerStyleCosmeticTests.ReadSource(const ARelPath: string): string;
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

function TDesignerStyleCosmeticTests.Slice(const ASource, AStart: string;
  ALen: Integer): string;
var
  P: Integer;
begin
  P := Pos(AStart, ASource);
  Assert.IsTrue(P > 0, AStart + ' must exist');
  Result := Copy(ASource, P, ALen);
end;

procedure TDesignerStyleCosmeticTests.Test_SnapshotCommand_DefaultNameIsUnchanged;
var
  Cmd: TReportSnapshotCommand;
begin
  Cmd := TReportSnapshotCommand.Create(nil, '{}', '{}');
  try
    Assert.AreEqual('Band Manager Changes', Cmd.ActionName);
  finally
    Cmd.Free;
  end;
end;

procedure TDesignerStyleCosmeticTests.Test_SnapshotCommand_UsesGivenName;
var
  Cmd: TReportSnapshotCommand;
begin
  Cmd := TReportSnapshotCommand.Create(nil, '{}', '{}', 'Styles Change');
  try
    Assert.AreEqual('Styles Change', Cmd.ActionName);
  finally
    Cmd.Free;
  end;
end;

procedure TDesignerStyleCosmeticTests.Test_StylesDialog_RecordsStylesChange;
var
  Pas: string;
begin
  Pas := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.pas');
  Assert.IsTrue(Pos('''Styles Change''',
    Slice(Pas, 'procedure TfrmMain.mnuStylesClick', 1400)) > 0);
end;

procedure TDesignerStyleCosmeticTests.Test_ParametersDialog_RecordsParametersChange;
var
  Pas: string;
begin
  Pas := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.pas');
  Assert.IsTrue(Pos('''Parameters Change''',
    Slice(Pas, 'procedure TfrmMain.mnuParametersClick', 1400)) > 0);
end;

procedure TDesignerStyleCosmeticTests.Test_BandManager_KeepsItsName;
var
  Pas: string;
begin
  Pas := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.pas');
  Assert.IsTrue(Pos('''Styles Change''',
    Slice(Pas, 'procedure TfrmMain.mnuBandMgrClick', 900)) = 0);
end;

procedure TDesignerStyleCosmeticTests.Test_HistoryJump_RefreshesThePropertyPanel;
var
  Pas: string;
begin
  Pas := ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.pas');
  Assert.IsTrue(Pos('RefreshAfterUndoRedo',
    Slice(Pas, 'procedure TfrmMain.HistoryListDblClick', 1500)) > 0,
    'jumping through History must refresh the property panel like Undo/Redo');
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerStyleCosmeticTests);

end.
