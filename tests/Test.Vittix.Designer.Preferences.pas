unit Test.Vittix.Designer.Preferences;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TDesignerPreferencesTests = class
  public
    [Test] procedure Test_BeginEndSession_BatchesIniWriteUntilEndSession;
    [Test] procedure Test_StandaloneSave_FlushesImmediately;
    [Test] procedure Test_AddRecentFile_DeduplicatesAndCapsMaxCount;
    [Test] procedure Test_MetadataCommand_ExecuteAndRollback;
    [Test] procedure Test_CollectReportProblems_DetectsZeroHeightBandAndMissingField;
    [Test] procedure Test_WindowBounds_SaveAndLoad;
    [Test] procedure Test_DarkPalette_HasReadableContrast;
    [Test] procedure Test_TitleBar_UsesRealEmDash_NotMojibake;
    [Test] procedure Test_MarkReportSaved_RefreshesFileStatusPanel;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  System.IOUtils,
  System.Types,
  System.Generics.Collections,
  Vcl.StdCtrls,
  Vcl.Forms,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  DesignerPreferences,
  Frm.Main.Commands,
  Frm.Main.Problems,
  Frm.Main.Theme,
  Frm.Main.UiStateHelpers;

procedure TDesignerPreferencesTests.Test_BeginEndSession_BatchesIniWriteUntilEndSession;
var
  IniPath: string;
  Svc, Reader: TDesignerPreferencesService;
  H1, H2, H3: Integer;
  C1, C2, C3, C4: Boolean;
  Files: TList<string>;
begin
  IniPath := TPath.Combine(TPath.GetTempPath,
    'vittix_pref_batch_' + TGUID.NewGuid.ToString + '.ini');
  Svc := TDesignerPreferencesService.Create(IniPath);
  Reader := TDesignerPreferencesService.Create(IniPath);
  Files := TList<string>.Create;
  try
    Svc.BeginSession;
    try
      Svc.SaveThemeName('Midnight');
      Svc.SaveSidebarSectionHeights(110, 120, 130);
      Svc.SaveSidebarCollapsed(True, False, True, False);
      Files.Add('a.vrt');
      Files.Add('b.vrt');
      Svc.SaveRecentFiles(Files);
      // File must not be written to disk until EndSession
      Assert.IsFalse(TFile.Exists(IniPath),
        'Batch session must defer INI flush until EndSession');
    finally
      Svc.EndSession;
    end;

    Assert.IsTrue(TFile.Exists(IniPath), 'EndSession must flush INI file');
    Assert.AreEqual('Midnight', Reader.LoadThemeName('Default'));
    H1 := 0; H2 := 0; H3 := 0;
    Reader.LoadSidebarSectionHeights(H1, H2, H3);
    Assert.AreEqual(110, H1);
    Assert.AreEqual(120, H2);
    Assert.AreEqual(130, H3);

    C1 := False; C2 := True; C3 := False; C4 := True;
    Reader.LoadSidebarCollapsed(C1, C2, C3, C4);
    Assert.IsTrue(C1);
    Assert.IsFalse(C2);
    Assert.IsTrue(C3);
    Assert.IsFalse(C4);

    Files.Clear;
    Reader.LoadRecentFiles(Files);
    Assert.AreEqual(2, Files.Count);
    Assert.AreEqual('a.vrt', Files[0]);
    Assert.AreEqual('b.vrt', Files[1]);
  finally
    Files.Free;
    Reader.Free;
    Svc.Free;
    if TFile.Exists(IniPath) then
      TFile.Delete(IniPath);
  end;
end;

procedure TDesignerPreferencesTests.Test_StandaloneSave_FlushesImmediately;
var
  IniPath: string;
  Svc: TDesignerPreferencesService;
begin
  IniPath := TPath.Combine(TPath.GetTempPath,
    'vittix_pref_single_' + TGUID.NewGuid.ToString + '.ini');
  Svc := TDesignerPreferencesService.Create(IniPath);
  try
    Svc.SaveThemeName('Slate');
    Assert.IsTrue(TFile.Exists(IniPath));
    Assert.AreEqual('Slate', Svc.LoadThemeName('Default'));
  finally
    Svc.Free;
    if TFile.Exists(IniPath) then
      TFile.Delete(IniPath);
  end;
end;

procedure TDesignerPreferencesTests.Test_AddRecentFile_DeduplicatesAndCapsMaxCount;
var
  Svc: TDesignerPreferencesService;
  Files: TList<string>;
begin
  Svc := TDesignerPreferencesService.Create('');
  Files := TList<string>.Create;
  try
    Svc.AddRecentFile(Files, 'one.vrt', 3);
    Svc.AddRecentFile(Files, 'two.vrt', 3);
    Svc.AddRecentFile(Files, 'three.vrt', 3);
    Svc.AddRecentFile(Files, 'one.vrt', 3); // moves to front
    Assert.AreEqual(3, Files.Count);
    Assert.AreEqual('one.vrt', Files[0]);
    Assert.AreEqual('three.vrt', Files[1]);
    Assert.AreEqual('two.vrt', Files[2]);

    Svc.AddRecentFile(Files, 'four.vrt', 3); // evicts oldest
    Assert.AreEqual(3, Files.Count);
    Assert.AreEqual('four.vrt', Files[0]);
    Assert.AreEqual('three.vrt', Files[2]);
  finally
    Files.Free;
    Svc.Free;
  end;
end;

procedure TDesignerPreferencesTests.Test_MetadataCommand_ExecuteAndRollback;
var
  Model: TReportModel;
  TitleEdit, AuthorEdit: TEdit;
  Cmd: TReportMetadataChangeCommand;
begin
  Model := TReportModel.Create;
  TitleEdit := TEdit.Create(nil);
  AuthorEdit := TEdit.Create(nil);
  try
    Model.Title := 'OldTitle';
    Model.Author := 'OldAuthor';
    Model.Description := 'OldDesc';
    Cmd := TReportMetadataChangeCommand.Create(
      Model, TitleEdit, AuthorEdit,
      'OldTitle', 'OldAuthor', 'OldDesc',
      'NewTitle', 'NewAuthor', 'NewDesc');
    try
      Cmd.Execute;
      Assert.AreEqual('NewTitle', Model.Title);
      Assert.AreEqual('NewAuthor', Model.Author);
      Assert.AreEqual('NewDesc', Model.Description);
      Assert.AreEqual('NewTitle', TitleEdit.Text);
      Assert.AreEqual('NewAuthor', AuthorEdit.Text);

      Cmd.Rollback;
      Assert.AreEqual('OldTitle', Model.Title);
      Assert.AreEqual('OldAuthor', Model.Author);
      Assert.AreEqual('OldDesc', Model.Description);
      Assert.AreEqual('OldTitle', TitleEdit.Text);
      Assert.AreEqual('OldAuthor', AuthorEdit.Text);
    finally
      Cmd.Free;
    end;
  finally
    AuthorEdit.Free;
    TitleEdit.Free;
    Model.Free;
  end;
end;

procedure TDesignerPreferencesTests.Test_CollectReportProblems_DetectsZeroHeightBandAndMissingField;
var
  Model: TReportModel;
  Band: TReportBand;
  Fld: TReportFieldObject;
  Problems: TObjectList<TDesignerProblem>;
  Diag: TStringList;
begin
  Model := TReportModel.Create;
  Problems := TObjectList<TDesignerProblem>.Create(True);
  Diag := TStringList.Create;
  try
    Diag.Add('Unknown object ignored');

    Band := TReportBand.Create;
    Band.Name := 'MasterBand1';
    Band.BandType := btMasterData;
    Band.Height := 0; // error
    Fld := TReportFieldObject.Create;
    Fld.Name := 'Field1';
    Fld.Bounds := Rect(4, 4, 100, 20);
    Fld.DataField := 'MissingCol'; // warning
    Band.Children.Add(Fld);
    Model.Objects.Add(Band);

    CollectReportProblems(Model, ['ID', 'Name'], Diag, Problems);

    Assert.AreEqual(3, Problems.Count);
    Assert.AreEqual(dpsWarning, Problems[0].Severity);
    Assert.AreEqual('Unknown object ignored', Problems[0].Text);
    Assert.AreEqual(dpsError, Problems[1].Severity);
    Assert.IsTrue(Pos('MasterBand1', Problems[1].Text) > 0);
    Assert.AreEqual(dpsWarning, Problems[2].Severity);
    Assert.IsTrue(Pos('MissingCol', Problems[2].Text) > 0);
  finally
    Diag.Free;
    Problems.Free;
    Model.Free;
  end;
end;

procedure TDesignerPreferencesTests.Test_WindowBounds_SaveAndLoad;
var
  IniPath: string;
  Svc: TDesignerPreferencesService;
  F1, F2: TForm;
begin
  IniPath := TPath.Combine(TPath.GetTempPath,
    'vittix_winbounds_' + TGUID.NewGuid.ToString + '.ini');
  Svc := TDesignerPreferencesService.Create(IniPath);
  F1 := TForm.CreateNew(nil);
  F2 := TForm.CreateNew(nil);
  try
    F1.SetBounds(100, 80, 900, 650);
    F1.WindowState := wsNormal;
    Svc.SaveWindowBounds(F1);

    F2.SetBounds(0, 0, 640, 480);
    Svc.LoadWindowBounds(F2);

    Assert.AreEqual(900, F2.Width);
    Assert.AreEqual(650, F2.Height);
    Assert.AreEqual(wsNormal, F2.WindowState);
  finally
    F2.Free;
    F1.Free;
    Svc.Free;
    if TFile.Exists(IniPath) then
      TFile.Delete(IniPath);
  end;
end;

procedure TDesignerPreferencesTests.Test_DarkPalette_HasReadableContrast;
var
  P: TDesignerPalette;
begin
  P := PaletteByName('Dark');
  Assert.AreEqual('Dark', P.Name);
  Assert.AreNotEqual(P.PanelBackground, P.PanelText,
    'Dark theme PanelText must contrast with PanelBackground');
  Assert.AreNotEqual(P.InputBackground, P.InputText,
    'Dark theme InputText must contrast with InputBackground');
end;

{ The title-bar separator was a literal em dash in a BOM-less UTF-8 source
  file; Delphi read it as ANSI and the caption showed "a-circumflex, euro,
  right quote".  Pin the real U+2014 (built from its code point so this test
  file's own encoding cannot reintroduce the problem). }
procedure TDesignerPreferencesTests.Test_TitleBar_UsesRealEmDash_NotMojibake;
var
  Title: string;
begin
  Title := '';
  UpdateTitleBarText('C:\reports\a.vrt', False, False,
    procedure(const ATitle: string)
    begin
      Title := ATitle;
    end);
  Assert.AreEqual('Vittix Report Designer  ' + Char($2014) + '  a.vrt', Title);

  Title := '';
  UpdateTitleBarText('C:\reports\a.vrt', True, False,
    procedure(const ATitle: string)
    begin
      Title := ATitle;
    end);
  Assert.AreEqual('Vittix Report Designer  ' + Char($2014) + '  a.vrt *', Title);

  Title := '';
  UpdateTitleBarText('', False, False,
    procedure(const ATitle: string)
    begin
      Title := ATitle;
    end);
  Assert.AreEqual('Vittix Report Designer', Title);
end;

{ The main form is not linked into the test project, so this is a source-level
  guard (same approach as the other designer guards).  The status bar's file
  panel is written only by UpdateStatusBar; MarkReportSaved ran after Save and
  Save As without calling it, so the panel kept showing "New report (not
  saved) *" until some later UI event refreshed it. }
procedure TDesignerPreferencesTests.Test_MarkReportSaved_RefreshesFileStatusPanel;
var
  Src, Body: string;
  P, Q: Integer;
begin
  Src := TFile.ReadAllText(
    TPath.Combine(GetCurrentDir, 'vittixdesigner\Frm.Main.pas'));
  P := Pos('procedure TfrmMain.MarkReportSaved;', Src);
  Assert.IsTrue(P > 0, 'MarkReportSaved not found in Frm.Main.pas');
  Body := Copy(Src, P, MaxInt);
  Q := Pos('procedure TfrmMain.', Copy(Body, 10, MaxInt));
  if Q > 0 then
    Body := Copy(Body, 1, Q + 8);
  Assert.IsTrue(Pos('UpdateStatusBar', Body) > 0,
    'MarkReportSaved must refresh the status bar file panel');
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerPreferencesTests);

end.
