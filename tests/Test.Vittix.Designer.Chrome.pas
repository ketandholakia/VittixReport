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
  System.Types,
  Winapi.Windows,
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
  Frm.Main.SelectionSync,
  Frm.Main.InsertMenuHelpers,
  Frm.Main.PropertyPanelHelpers,
  Frm.Main.PropertyPanelState,
  Frm.Main.TemplateMenu,
  Frm.Main.Problems,
  Frm.CommandPalette,
  Frm.Main.ViewHelpers,
  Frm.DesignerOptions,
  Frm.DataConnection,
  Frm.DataConnection.Helpers,
  Vittix.Report.Model,
  Vittix.Report.DesignerControl,
  DesignerPreferences;

type
  [TestFixture]
  TDesignerChromeTests = class
  private
    FTree: TTreeView;
    FTreeDesigner: TVittixReportDesigner;
    FTreeUpdating: Boolean;
    procedure AssertBannerPainted(AForm: TCustomForm);
    procedure TreeChange(Sender: TObject; Node: TTreeNode);
    procedure DummyClick(Sender: TObject);
    function RegisteredObjects: TArray<TReportObjectClass>;
    function BandNumber(AType: TReportBandType): string;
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
    [Test] procedure Test_CommandLine_SavesBackToTheOpenedFile;
    [Test] procedure Test_Status_ComponentEditorAndProblemCounts;
    [Test] procedure Test_Options_UnitsAreNamedAndSized;
    [Test] procedure Test_Keyboard_CoarseStepFollowsTheGridUnit;
    [Test] procedure Test_DataConnection_WindowAndQueryBox;
    [Test] procedure Test_Status_SelectedObjectIsNamedLikeTheTree;
    [Test] procedure Test_BandMenu_MirrorsTheInsertMenu;
    [Test] procedure Test_Status_SelectedBandIsReported;
    [Test] procedure Test_InsertMenu_DetailBandIsListedOnce;
    [Test] procedure Test_Tree_FollowingASelectionKeepsAllOfIt;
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

function TDesignerChromeTests.RegisteredObjects: TArray<TReportObjectClass>;
begin
  Result := GetRegisteredReportObjects;
end;

function TDesignerChromeTests.BandNumber(AType: TReportBandType): string;
begin
  Result := IntToStr(Ord(AType));
end;

procedure TDesignerChromeTests.Test_InsertMenu_HasNoUnknownObject;
var
  Menu: TPopupMenu;
  I: Integer;
begin
  Menu := TPopupMenu.Create(nil);
  try
    BuildInsertMenu(Menu.Items, nil, nil, nil, nil, nil,
      RegisteredObjects, BandNumber);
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

procedure TDesignerChromeTests.TreeChange(Sender: TObject; Node: TTreeNode);
begin
  StructureTreeChange(FTree, FTreeDesigner, FTreeUpdating, Sender, Node);
end;

{ The Lazarus tree calls OnChange a moment after its selection changed, which
  left only one object of a multi-selection. }
procedure TDesignerChromeTests.Test_Tree_FollowingASelectionKeepsAllOfIt;
var
  Form: TForm;
  Model: TReportModel;
  Band: TReportBand;
  Item: TReportTextObject;
  I: Integer;
  Started: Cardinal;
begin
  Form := TForm.CreateNew(nil);
  FTreeDesigner := TVittixReportDesigner.Create(nil);
  try
    FTree := TTreeView.Create(Form);
    FTree.Parent := Form;
    FTree.HandleNeeded;
    FTree.OnChange := TreeChange;
    Model := TReportModel.Create;
    Band := TReportBand.Create;
    Model.Objects.Add(Band);
    FTree.Items.Add(nil, 'Report');
    for I := 1 to 3 do
    begin
      Item := TReportTextObject.Create;
      Band.Children.Add(Item);
      FTree.Items.Add(nil, 'Text').Data := Item;
    end;
    FTreeDesigner.LoadReport(Model, True);

    FTreeDesigner.SelectAllObjects;
    I := FTreeDesigner.SelectedCount;
    Assert.IsTrue(I >= 3);
    SyncReportStructureSelection(FTree, FTreeDesigner.PrimarySelected, FTreeUpdating);
    Started := GetTickCount;
    while GetTickCount - Started < 400 do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
    Assert.AreEqual(I, FTreeDesigner.SelectedCount);
  finally
    FTreeDesigner.Free;
    Form.Free;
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

procedure TDesignerChromeTests.Test_CommandLine_SavesBackToTheOpenedFile;
begin
  Assert.AreEqual('C:\r\a.vrt', CommandLineCurrentFile('C:\r\a.vrt', '', True));
  Assert.AreEqual('', CommandLineCurrentFile('C:\r\a.vrt', 'C:\r\b.vrt', True),
    'component editor');
  Assert.AreEqual('', CommandLineCurrentFile('C:\r\a.vrt', '', False),
    'a file that failed to load must not be overwritten');
end;

procedure TDesignerChromeTests.Test_Status_ComponentEditorAndProblemCounts;
begin
  Assert.AreEqual('Component report *', StatusFileText('', True, True));
  Assert.AreEqual('New report (not saved)', StatusFileText('', False, False));
  Assert.AreEqual('a.vrt', StatusFileText('C:\r\a.vrt', False, False));
  Assert.AreEqual('1 warning', ProblemCountText(0, 1));
  Assert.AreEqual('2 errors, 3 warnings', ProblemCountText(2, 3));
  Assert.AreEqual('1 error', ProblemCountText(1, 0));
  Assert.AreEqual('', ProblemCountText(0, 0));
end;

procedure TDesignerChromeTests.Test_Options_UnitsAreNamedAndSized;
var
  Form: TfrmDesignerOptions;
  Designer: TVittixReportDesigner;
  Group: TRadioGroup;
  Lbl: TLabel;
  Restore: TButton;
  I, J: Integer;

  procedure Check(AUnit: Integer; const ALabel: string; ASize: Integer);
  begin
    Group.ItemIndex := AUnit;
    Assert.AreEqual(ALabel, Lbl.Caption);
    Form.ApplyToDesigner(Designer);
    Assert.AreEqual(ASize, Designer.GridSize, ALabel);
  end;

begin
  Form := TfrmDesignerOptions.Create(nil);
  Designer := TVittixReportDesigner.Create(nil);
  try
    Group := nil;
    Lbl := nil;
    Restore := nil;
    for I := 0 to Form.ComponentCount - 1 do
    begin
      if Form.Components[I] is TRadioGroup then
        Group := TRadioGroup(Form.Components[I]);
      if (Form.Components[I] is TLabel) and
         (Pos('Grid size', TLabel(Form.Components[I]).Caption) = 1) then
        Lbl := TLabel(Form.Components[I]);
    end;
    for J := 0 to Form.ComponentCount - 1 do
      if (Form.Components[J] is TButton) and
         (TButton(Form.Components[J]).Caption = 'Restore Defaults') then
        Restore := TButton(Form.Components[J]);

    Form.LoadFromDesigner(Designer);
    Assert.AreEqual('Units', Group.Caption);
    Assert.AreEqual('Points', Group.Items[3]);
    Assert.AreEqual('Grid size (px)', Lbl.Caption);
    Check(0, 'Grid size (cm)', 1);
    Check(1, 'Grid size (in)', 1);
    Check(3, 'Grid size (pt)', 6);
    Check(2, 'Grid size (px)', 8);
    Group.ItemIndex := 0;
    Restore.OnClick(Restore);
    Assert.AreEqual(2, Group.ItemIndex, 'defaults reset the unit');
  finally
    Designer.Free;
    Form.Free;
  end;
end;

type
  TKeyAccess = class(TVittixReportDesigner);

procedure TDesignerChromeTests.Test_Keyboard_CoarseStepFollowsTheGridUnit;
var
  Designer: TVittixReportDesigner;
  Model: TReportModel;
  Band: TReportBand;
  Obj: TReportTextObject;
  Key: Word;
begin
  Designer := TVittixReportDesigner.Create(nil);
  try
    Model := TReportModel.Create;
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 100;
    Model.Objects.Add(Band);
    Obj := TReportTextObject.Create;
    Obj.Bounds := Rect(10, 10, 60, 30);
    Band.Children.Add(Obj);
    Designer.LoadReport(Model, True);
    Designer.GridUnit := guCentimeters;
    Designer.GridSize := 1;
    Designer.SelectObject(Obj);
    Key := VK_RIGHT;
    TKeyAccess(Designer).KeyDown(Key, [ssCtrl, ssShift]);
    // 1 cm at 96 DPI
    Assert.AreEqual(48, Integer(Obj.Bounds.Left));
  finally
    Designer.Free;
  end;
end;

procedure TDesignerChromeTests.Test_DataConnection_WindowAndQueryBox;
var
  Form: TfrmDataConnection;
  Settings: TDesignerDbSettings;
  Memo: TMemo;
  SQL: string;
begin
  Form := TfrmDataConnection.Create(nil);
  try
    Assert.IsFalse(biMinimize in Form.BorderIcons, 'minimise');
    Memo := Form.FindComponent('mmoSQL') as TMemo;
    Assert.IsTrue(Memo.ScrollBars = ssVertical, 'scrollbars');
    Assert.IsTrue(Memo.WordWrap, 'word wrap');
    // Soft wrapping must not put line breaks into the stored query.
    SQL := 'SELECT ' + StringOfChar('a', 40) + ', ''' + StringOfChar('b', 200) +
      ''' FROM t';
    Settings := Default(TDesignerDbSettings);
    Settings.SQL := SQL;
    Form.HandleNeeded;
    Memo.HandleNeeded;
    Form.LoadSettings(Settings, '');
    Assert.AreEqual(SQL, Form.Settings.SQL);
  finally
    Form.Free;
  end;
end;

procedure TDesignerChromeTests.Test_Status_SelectedObjectIsNamedLikeTheTree;
var
  Obj: TReportTextObject;
begin
  Obj := TReportTextObject.Create;
  try
    Obj.Name := 'txtTitle';
    Obj.Bounds := Rect(40, 5, 240, 25);
    Assert.StartsWith('Selected: Text: txtTitle | X=40 Y=5 W=200 H=20',
      SelectionStatusText(Obj));
  finally
    Obj.Free;
  end;
end;

procedure TDesignerChromeTests.Test_BandMenu_MirrorsTheInsertMenu;
var
  Owner: TComponent;
  Insert, Sep: TMenuItem;
  Popup: TPopupMenu;

  function Add(const ACaption: string; ATag: Integer): TMenuItem;
  begin
    Result := TMenuItem.Create(Owner);
    Result.Caption := ACaption;
    Result.Tag := ATag;
    Insert.Add(Result);
  end;

begin
  Owner := TComponent.Create(nil);
  try
    Insert := TMenuItem.Create(Owner);
    Add('Master Data Band', 2);
    Add('Band: Overlay', 9);
    Sep := Add('-', 0);
    Add('Insert Text', 0);
    Popup := TPopupMenu.Create(Owner);

    FillBandMenu(Insert, Sep, Popup);
    FillBandMenu(Insert, Sep, Popup);

    Assert.AreEqual(2, Integer(Popup.Items.Count), 'bands only, not doubled');
    Assert.AreEqual('Master Data Band', Popup.Items[0].Caption);
    Assert.AreEqual('Band: Overlay', Popup.Items[1].Caption);
    Assert.AreEqual(9, Integer(Popup.Items[1].Tag));
  finally
    Owner.Free;
  end;
end;

procedure TDesignerChromeTests.Test_Status_SelectedBandIsReported;
var
  Form: TForm;
  Bar: TStatusBar;
  Designer: TVittixReportDesigner;
  Model: TReportModel;
  Band: TReportBand;
  I: Integer;
begin
  Form := TForm.CreateNew(nil);
  Designer := TVittixReportDesigner.Create(nil);
  try
    Bar := TStatusBar.Create(Form);
    Bar.Parent := Form;
    for I := 0 to 3 do
      Bar.Panels.Add;
    Model := TReportModel.Create;
    Band := TReportBand.Create;
    Band.BandType := btOverlay;
    Band.Height := 40;
    Model.Objects.Add(Band);
    Designer.LoadReport(Model, True);

    Designer.SelectObject(Band);
    UpdateStatusBar(Bar, Designer, False, '');
    Assert.StartsWith('Selected band: Overlay | Height=40', Bar.Panels[0].Text);

    Band.Name := 'bndStamp';
    UpdateStatusBar(Bar, Designer, False, '');
    Assert.StartsWith('Selected band: Overlay (bndStamp) | Height=40', Bar.Panels[0].Text);

    Designer.SelectObject(nil);
    UpdateStatusBar(Bar, Designer, False, '');
    Assert.AreEqual('No selection', Bar.Panels[0].Text);
  finally
    Designer.Free;
    Form.Free;
  end;
end;

procedure TDesignerChromeTests.Test_InsertMenu_DetailBandIsListedOnce;
var
  Owner: TComponent;
  Insert: TMenuItem;
  I: Integer;
begin
  Owner := TComponent.Create(nil);
  try
    Insert := TMenuItem.Create(Owner);
    BuildInsertMenu(Insert, nil, nil, nil, nil, nil, nil,
      BandNumber);
    // The form's own menu holds the Detail Data band.
    for I := 0 to Insert.Count - 1 do
      Assert.AreNotEqual(Ord(btDetail), Integer(Insert.Items[I].Tag));
    Assert.IsTrue(Insert.Count > 0);
  finally
    Owner.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerChromeTests);

end.
