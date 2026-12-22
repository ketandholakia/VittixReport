unit Test.Vittix.Designer.Columns;

{
  Designer support for column layouts: the page setup dialog edits the two
  settings, and the canvas marks where the first column ends in the bands
  that print inside a column.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.StdCtrls,
  Winapi.Windows,
  Vcl.Graphics,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.PageSettings,
  Vittix.Report.DesignerControl,
  Frm.PageSettings,
  Frm.Main.Helpers;

type
  [TestFixture]
  TDesignerColumnTests = class
  private
    // The x positions holding guide pixels when the model is painted.
    function GuideColumns(AColumns: Integer; ABandType: TReportBandType;
      AShowMargins: Boolean): string;
  public
    [Test] procedure Test_ColumnWidth;
    [Test] procedure Test_ColumnsAloneCountAsAChange;
    [Test] procedure Test_Dialog_ShowsAndSavesColumns;
    [Test] procedure Test_Dialog_CharactersAreNotGarbled;
    [Test] procedure Test_Guide_InAColumnBandOnly;
  end;

implementation

const
  GUIDE_COLOR = TColor($00C040C0);

procedure TDesignerColumnTests.Test_ColumnWidth;
var
  PS: TReportPageSettings;
begin
  PS := TReportPageSettings.Create; // A4: 793 wide, margins 40
  try
    Assert.AreEqual(713, PS.ColumnWidth);
    PS.ColumnCount := 2;
    PS.ColumnGap := 16;
    Assert.AreEqual(348, PS.ColumnWidth);
  finally
    PS.Free;
  end;
end;

procedure TDesignerColumnTests.Test_ColumnsAloneCountAsAChange;
var
  A, B: TReportPageSettings;
begin
  A := TReportPageSettings.Create;
  B := TReportPageSettings.Create;
  try
    Assert.IsTrue(PageSettingsEqual(A, B));
    B.ColumnCount := 2;
    Assert.IsFalse(PageSettingsEqual(A, B), 'count');
    B.ColumnCount := 1;
    B.ColumnGap := 40;
    Assert.IsFalse(PageSettingsEqual(A, B), 'gap');
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TDesignerColumnTests.Test_Dialog_ShowsAndSavesColumns;
var
  Form: TfrmPageSettings;
  Source, Dest: TReportPageSettings;
  Columns, Gap: TEdit;
begin
  Form := TfrmPageSettings.Create(nil);
  Source := TReportPageSettings.Create;
  Dest := TReportPageSettings.Create;
  try
    Source.ColumnCount := 3;
    Source.ColumnGap := 8;
    Form.LoadSettings(Source);
    Columns := Form.FindComponent('edtColumns') as TEdit;
    Gap := Form.FindComponent('edtColumnGap') as TEdit;
    Assert.IsNotNull(Columns, 'edtColumns');
    Assert.IsNotNull(Gap, 'edtColumnGap');
    Assert.AreEqual('3', Columns.Text);
    Assert.AreEqual('8', Gap.Text);

    Columns.Text := '2';
    Gap.Text := '20';
    Form.SaveSettings(Dest);
    Assert.AreEqual(2, Dest.ColumnCount);
    Assert.AreEqual(20, Dest.ColumnGap);
  finally
    Dest.Free;
    Source.Free;
    Form.Free;
  end;
end;

procedure TDesignerColumnTests.Test_Dialog_CharactersAreNotGarbled;
var
  Form: TfrmPageSettings;
  Source: TReportPageSettings;
begin
  Form := TfrmPageSettings.Create(nil);
  Source := TReportPageSettings.Create;
  try
    Form.LoadSettings(Source);
    Assert.Contains((Form.FindComponent('lblCaption') as TLabel).Caption,
      'Page Setup ' + #$2014 + ' ', 'title');
    Assert.Contains((Form.FindComponent('cboPaper') as TComboBox).Items[0],
      '210 ' + #$00D7 + ' 297', 'paper list');
    Assert.Contains((Form.FindComponent('lblDimensions') as TLabel).Caption,
      '793 ' + #$00D7 + ' 1122', 'page size');
  finally
    Source.Free;
    Form.Free;
  end;
end;

function TDesignerColumnTests.GuideColumns(AColumns: Integer;
  ABandType: TReportBandType; AShowMargins: Boolean): string;
var
  Host: TForm;
  Designer: TVittixReportDesigner;
  Model: TReportModel;
  Band: TReportBand;
  Bmp: TBitmap;
  X, Y: Integer;
begin
  Result := '';
  Model := TReportModel.Create;
  Host := TForm.CreateNew(nil);
  Bmp := TBitmap.Create;
  try
    Model.PageSettings.ColumnCount := AColumns;
    Band := TReportBand.Create;
    Band.BandType := ABandType;
    Band.Height := 60;
    Model.Objects.Add(Band);

    // Off screen, but shown: a hidden control paints nothing.
    Host.BorderStyle := bsNone;
    Host.SetBounds(-3000, -3000, 1000, 800);
    ShowWindow(Host.Handle, SW_SHOWNOACTIVATE);
    Host.Visible := True;
    Designer := TVittixReportDesigner.Create(Host);
    Designer.Parent := Host;
    Designer.SetBounds(0, 0, 900, 600);
    Designer.LoadReport(Model);
    Designer.ShowMargins := AShowMargins;

    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(900, 600);
    Designer.PaintTo(Bmp.Canvas.Handle, 0, 0);

    for X := 0 to Bmp.Width - 1 do
      for Y := 0 to Bmp.Height - 1 do
        if Bmp.Canvas.Pixels[X, Y] = GUIDE_COLOR then
        begin
          Result := Result + IntToStr(X) + ';';
          Break;
        end;
  finally
    Bmp.Free;
    Host.Free;
    Model.Free;
  end;
end;

procedure TDesignerColumnTests.Test_Guide_InAColumnBandOnly;
begin
  // The designer fills the 1000 wide host: ruler strip 20 + the 793 page
  // centred in the rest (93) + left margin 40 + column width 348.
  Assert.AreEqual('501;', GuideColumns(2, btMasterData, True));
  Assert.AreEqual('', GuideColumns(1, btMasterData, True), 'one column');
  Assert.AreEqual('', GuideColumns(2, btPageHeader, True), 'page header');
  Assert.AreEqual('', GuideColumns(2, btMasterData, False), 'guides off');
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerColumnTests);

end.
