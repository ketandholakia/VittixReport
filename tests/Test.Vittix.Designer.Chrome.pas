unit Test.Vittix.Designer.Chrome;

{
  Designer chrome: the dark banner of a dialog must be painted dark (its title
  is white), and every report object needs a toolbar and tree icon of its own.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.IniFiles,
  System.IOUtils,
  Vcl.Menus,
  Vcl.Graphics,
  Vcl.ComCtrls,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Objects.Chart,
  Vittix.Report.Objects.CrossTab,
  Vittix.Report.Objects.Unknown,
  Vittix.Report.Toolbox,
  Frm.PageSettings,
  Frm.BandManager,
  Frm.Main.Structure,
  Frm.Main.InsertMenuHelpers,
  Frm.Main.PropertyPanelHelpers,
  Frm.Main.PropertyPanelState,
  Frm.Main.TemplateMenu,
  Frm.Main.Problems,
  Frm.CommandPalette,
  DesignerPreferences;

type
  [TestFixture]
  TDesignerChromeTests = class
  private
    procedure AssertBannerPainted(AForm: TCustomForm);
    procedure DummyClick(Sender: TObject);
  public
    [Test] procedure Test_PageSetup_BannerIsPainted;
    [Test] procedure Test_BandManager_BannerIsPainted;
    [Test] procedure Test_BandManager_TitleIsNotGarbled;
    [Test] procedure Test_EveryObjectHasItsOwnToolIcon;
    [Test] procedure Test_TreeIcons_ChartCrossTabUnknown;
    [Test] procedure Test_TreeIcons_TextSubclasses;
    [Test] procedure Test_SidebarWidth_OldDefaultIsWidened;
    [Test] procedure Test_ProblemText_Wraps;
    [Test] procedure Test_TreeCaption_SaysTypeAndContent;
    [Test] procedure Test_PropertyHeader_AndApplyButton;
    [Test] procedure Test_InsertMenu_HasNoUnknownObject;
    [Test] procedure Test_Palette_CommandsComeBeforeSubmenuLists;
    [Test] procedure Test_Templates_SkipRegressionReports;
  end;

implementation

// A themed panel ignores its Color while ParentBackground is on, which left
// the white title on a light background.
procedure TDesignerChromeTests.AssertBannerPainted(AForm: TCustomForm);
var
  Banner: TPanel;
begin
  Banner := AForm.FindComponent('pnlTop') as TPanel;
  Assert.IsNotNull(Banner, 'banner panel');
  Assert.IsFalse(Banner.ParentBackground, AForm.ClassName);
end;

procedure TDesignerChromeTests.Test_PageSetup_BannerIsPainted;
var
  Form: TfrmPageSettings;
begin
  Form := TfrmPageSettings.Create(nil);
  try
    AssertBannerPainted(Form);
  finally
    Form.Free;
  end;
end;

procedure TDesignerChromeTests.Test_BandManager_BannerIsPainted;
var
  Form: TfrmBandManager;
begin
  Form := TfrmBandManager.Create(nil);
  try
    AssertBannerPainted(Form);
  finally
    Form.Free;
  end;
end;

procedure TDesignerChromeTests.Test_BandManager_TitleIsNotGarbled;
var
  Form: TfrmBandManager;
begin
  Form := TfrmBandManager.Create(nil);
  try
    Assert.Contains((Form.FindComponent('lblTitle') as TLabel).Caption,
      'Band Manager ' + #$2014 + ' Add');
  finally
    Form.Free;
  end;
end;

procedure TDesignerChromeTests.Test_EveryObjectHasItsOwnToolIcon;
var
  C: TReportObjectClass;
  Seen: TStringList;
  Name: string;
begin
  Seen := TStringList.Create;
  try
    for C in GetRegisteredReportObjects do
    begin
      Name := ReportObjectIconName(C);
      // 'description' is the fallback for a class with no icon of its own.
      Assert.AreNotEqual('description', Name, C.ClassName);
      Assert.AreEqual(-1, Seen.IndexOf(Name), C.ClassName + ' shares ' + Name);
      Seen.Add(Name);
    end;
  finally
    Seen.Free;
  end;
end;

procedure TDesignerChromeTests.Test_TreeIcons_ChartCrossTabUnknown;
var
  Classes: array[0..2] of TReportObjectClass;
  C: TReportObjectClass;
  Obj: TReportObject;
begin
  Classes[0] := TReportChartObject;
  Classes[1] := TReportCrossTabObject;
  Classes[2] := TReportUnknownObject;
  for C in Classes do
  begin
    Obj := C.Create;
    try
      Assert.AreNotEqual(StructureObjectIconIndex(nil),
        StructureObjectIconIndex(Obj), C.ClassName);
    finally
      Obj.Free;
    end;
  end;
end;

procedure TDesignerChromeTests.Test_TreeIcons_TextSubclasses;
var
  Text, Field, Memo: TReportObject;
begin
  Text := TReportTextObject.Create;
  Field := TReportFieldObject.Create;
  Memo := TReportMemoObject.Create;
  try
    Assert.AreNotEqual(StructureObjectIconIndex(Text),
      StructureObjectIconIndex(Field), 'data field');
    Assert.AreNotEqual(StructureObjectIconIndex(Text),
      StructureObjectIconIndex(Memo), 'memo');
  finally
    Memo.Free;
    Field.Free;
    Text.Free;
  end;
end;

// 140 was the old default, saved for everyone who never dragged the splitter.
procedure TDesignerChromeTests.Test_SidebarWidth_OldDefaultIsWidened;
var
  Path: string;
  Ini: TMemIniFile;
  Svc: TDesignerPreferencesService;
  Left, Right: TPanel;
begin
  Path := TPath.GetTempFileName;
  Left := TPanel.Create(nil);
  Right := TPanel.Create(nil);
  try
    Ini := TMemIniFile.Create(Path);
    try
      Ini.WriteInteger('Designer', 'LeftSidebarWidth', 140);
      Ini.UpdateFile;
    finally
      Ini.Free;
    end;
    Svc := TDesignerPreferencesService.Create(Path);
    try
      Svc.LoadSidebarWidths(Left, Right);
    finally
      Svc.Free;
    end;
    Assert.AreEqual(220, Left.Width);
  finally
    Right.Free;
    Left.Free;
    TFile.Delete(Path);
  end;
end;

procedure TDesignerChromeTests.Test_ProblemText_Wraps;
var
  Bmp: TBitmap;
  Short, Long: Integer;
begin
  Bmp := TBitmap.Create;
  try
    Short := ProblemItemHeight(Bmp.Canvas, 'Warning', 200);
    Long := ProblemItemHeight(Bmp.Canvas,
      'Warning: InGroupFooter has no matching group header in this report', 100);
    Assert.IsTrue(Long >= Short * 2, Format('%d then %d', [Short, Long]));
  finally
    Bmp.Free;
  end;
end;

procedure TDesignerChromeTests.Test_TreeCaption_SaysTypeAndContent;
var
  Obj: TReportTextObject;
  Field: TReportFieldObject;
begin
  Obj := TReportTextObject.Create;
  Field := TReportFieldObject.Create;
  try
    Obj.Text := 'Sample Grouped Report';
    Assert.AreEqual('Text: Sample Grouped Report', StructureObjectCaption(Obj));
    Obj.Name := 'TitleText';
    Assert.AreEqual('Text: TitleText', StructureObjectCaption(Obj));
    Field.DataField := 'Qty';
    Assert.AreEqual('Data Field: Qty', StructureObjectCaption(Field));
  finally
    Field.Free;
    Obj.Free;
  end;
end;

procedure TDesignerChromeTests.Test_PropertyHeader_AndApplyButton;
var
  Lbl: TLabel;
  Btn: TButton;
  Obj: TReportTextObject;
  Dirty: Boolean;
begin
  Lbl := TLabel.Create(nil);
  Btn := TButton.Create(nil);
  Obj := TReportTextObject.Create;
  try
    UpdatePropertyPanelHeader(nil, Lbl, nil);
    Assert.AreEqual('No object selected', Trim(Lbl.Caption));
    Obj.Name := 'Title';
    UpdatePropertyPanelHeader(nil, Lbl, Obj);
    Assert.AreEqual('Selected: Text (Title)', Trim(Lbl.Caption));
    Dirty := False;
    SetPropertyPanelDirty(Obj, Btn, Dirty, False);
    Assert.AreEqual('Apply Properties', Btn.Caption);
    SetPropertyPanelDirty(Obj, Btn, Dirty, True);
    Assert.AreEqual('Apply Properties *', Btn.Caption);
  finally
    Obj.Free;
    Btn.Free;
    Lbl.Free;
  end;
end;

procedure TDesignerChromeTests.Test_InsertMenu_HasNoUnknownObject;
var
  Menu: TPopupMenu;
  I: Integer;
begin
  Menu := TPopupMenu.Create(nil);
  try
    BuildInsertMenu(Menu.Items, nil, nil, nil, nil, nil,
      function: TArray<TReportObjectClass>
      begin
        Result := GetRegisteredReportObjects;
      end,
      function(AType: TReportBandType): string
      begin
        Result := IntToStr(Ord(AType));
      end);
    Assert.IsTrue(Menu.Items.Count > 0);
    for I := 0 to Menu.Items.Count - 1 do
      Assert.AreNotEqual('Insert Unknown Object', Menu.Items[I].Caption);
  finally
    Menu.Free;
  end;
end;

procedure TDesignerChromeTests.Test_Palette_CommandsComeBeforeSubmenuLists;
var
  Menu: TMainMenu;
  Entries: TStringList;

  function Add(AParent: TMenuItem; const ACaption: string): TMenuItem;
  begin
    Result := TMenuItem.Create(Menu);
    Result.Caption := ACaption;
    AParent.Add(Result);
  end;

var
  FileMenu, Templates: TMenuItem;
begin
  Menu := TMainMenu.Create(nil);
  Entries := TStringList.Create;
  try
    FileMenu := Add(Menu.Items, 'File');
    Templates := Add(FileMenu, 'New from Template');
    Add(Templates, 'invoice').OnClick := DummyClick;
    Add(FileMenu, 'Save').OnClick := DummyClick;
    CollectPaletteEntries(Menu, Entries);
    Assert.AreEqual(2, Integer(Entries.Count));
    Assert.AreEqual('File > Save', Entries[0]);
    Assert.AreEqual('File > New from Template > invoice', Entries[1]);
  finally
    Entries.Free;
    Menu.Free;
  end;
end;

procedure TDesignerChromeTests.DummyClick(Sender: TObject);
begin
end;

procedure TDesignerChromeTests.Test_Templates_SkipRegressionReports;
var
  Folder: string;
begin
  for Folder in TemplateFolderCandidates('C:\app\bin\', 'C:\app') do
    Assert.IsFalse(Folder.EndsWith('reports', True), Folder);
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerChromeTests);

end.
