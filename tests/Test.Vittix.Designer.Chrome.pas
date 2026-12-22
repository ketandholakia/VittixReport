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
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.StdCtrls,
  Vittix.Report.Objects,
  Vittix.Report.Objects.Chart,
  Vittix.Report.Objects.CrossTab,
  Vittix.Report.Objects.Unknown,
  Vittix.Report.Toolbox,
  Frm.PageSettings,
  Frm.BandManager,
  Frm.Main.Structure;

type
  [TestFixture]
  TDesignerChromeTests = class
  private
    procedure AssertBannerPainted(AForm: TCustomForm);
  public
    [Test] procedure Test_PageSetup_BannerIsPainted;
    [Test] procedure Test_BandManager_BannerIsPainted;
    [Test] procedure Test_BandManager_TitleIsNotGarbled;
    [Test] procedure Test_EveryObjectHasItsOwnToolIcon;
    [Test] procedure Test_TreeIcons_ChartCrossTabUnknown;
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

initialization
  TDUnitX.RegisterTestFixture(TDesignerChromeTests);

end.
