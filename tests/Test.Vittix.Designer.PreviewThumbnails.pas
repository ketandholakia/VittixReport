unit Test.Vittix.Designer.PreviewThumbnails;

{
  Preview thumbnail strip (section 12 item 5): the control's read-only
  PaintPageThumbnail / FitRectInBox, GDI neutrality of painting many
  thumbnails, and guards that the preview form builds the owner-drawn strip
  with an F4 toggle.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Data.DB,
  Datasnap.DBClient,
  Vcl.Graphics,
  Winapi.Windows,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.Renderer,
  Vittix.Report.Preview;

type
  [TestFixture]
  TPreviewThumbnailTests = class
  private
    FRenderer: TReportRenderer;
    FEngine: TReportEngine;
    FDataSet: TClientDataSet;
    FModel: TReportModel;
    FPreview: TVittixReportPreview;
    procedure LoadPages(ARows: Integer);
    function ReadSource(const ARelPath: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    // geometry
    [Test] procedure Test_Fit_SamePortraitRatioFillsBox;
    [Test] procedure Test_Fit_PortraitInWideBoxIsHeightLimitedAndCentred;
    [Test] procedure Test_Fit_LandscapeInPortraitBoxIsWidthLimitedAndCentred;
    [Test] procedure Test_Fit_ZeroSizedPageGivesEmptyRect;
    // painting
    [Test] procedure Test_Paint_DrawsWhiteSheetInsideDest;
    [Test] procedure Test_Paint_LeavesOutsideOfFittedRectAlone;
    [Test] procedure Test_Paint_InvalidIndexPaintsNothing;
    [Test] procedure Test_Paint_ManyThumbnailsDoNotLeakGdiHandles;
    // guards
    [Test] procedure Test_Form_BuildsOwnerDrawnStripWithF4Toggle;
  end;

implementation

procedure TPreviewThumbnailTests.Setup;
begin
  FRenderer := nil; FEngine := nil; FDataSet := nil; FModel := nil;
  FPreview := TVittixReportPreview.Create(nil);
end;

procedure TPreviewThumbnailTests.TearDown;
begin
  FPreview.Free;
  FRenderer.Free;
  FEngine.Free;
  FModel.Free;
  FDataSet.Free;
end;

procedure TPreviewThumbnailTests.LoadPages(ARows: Integer);
var
  Band: TReportBand;
  Text: TReportTextObject;
  I: Integer;
begin
  FDataSet := TClientDataSet.Create(nil);
  FDataSet.FieldDefs.Add('ID', ftInteger);
  FDataSet.CreateDataSet;
  for I := 1 to ARows do
    FDataSet.AppendRecord([I]);
  FDataSet.First;
  FModel := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := 20;
  Text := TReportTextObject.Create;
  Text.Expression := 'Row [ID]';
  Text.Bounds := Rect(2, 2, 120, 16);
  Band.Children.Add(Text);
  FModel.Objects.Add(Band);
  FEngine := TReportEngine.Create(FModel, FDataSet, nil);
  FRenderer := TReportRenderer.Create;
  FRenderer.Render(FEngine, FModel.PageSettings.PageWidth,
    FModel.PageSettings.PageHeight);
  FPreview.LoadFromRenderer(FRenderer);
end;

function TPreviewThumbnailTests.ReadSource(const ARelPath: string): string;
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

procedure TPreviewThumbnailTests.Test_Fit_SamePortraitRatioFillsBox;
begin
  Assert.IsTrue(TVittixReportPreview.FitRectInBox(100, 200, Rect(0, 0, 50, 100))
    = Rect(0, 0, 50, 100));
end;

procedure TPreviewThumbnailTests.Test_Fit_PortraitInWideBoxIsHeightLimitedAndCentred;
var
  R: TRect;
begin
  // box 200 x 100, page 1:2 -> 50 x 100, centred horizontally
  R := TVittixReportPreview.FitRectInBox(100, 200, Rect(0, 0, 200, 100));
  Assert.AreEqual(100, R.Height);
  Assert.AreEqual(50, R.Width);
  Assert.AreEqual(75, R.Left);
  Assert.AreEqual(0, R.Top);
end;

procedure TPreviewThumbnailTests.Test_Fit_LandscapeInPortraitBoxIsWidthLimitedAndCentred;
var
  R: TRect;
begin
  // box 100 x 200, page 2:1 -> 100 x 50, centred vertically
  R := TVittixReportPreview.FitRectInBox(200, 100, Rect(10, 20, 110, 220));
  Assert.AreEqual(100, R.Width);
  Assert.AreEqual(50, R.Height);
  Assert.AreEqual(10, R.Left);
  Assert.AreEqual(95, R.Top);
end;

procedure TPreviewThumbnailTests.Test_Fit_ZeroSizedPageGivesEmptyRect;
begin
  Assert.IsTrue(TVittixReportPreview.FitRectInBox(0, 100, Rect(0, 0, 50, 50)).IsEmpty);
  Assert.IsTrue(TVittixReportPreview.FitRectInBox(100, 0, Rect(0, 0, 50, 50)).IsEmpty);
end;

procedure TPreviewThumbnailTests.Test_Paint_DrawsWhiteSheetInsideDest;
var
  Bmp: Vcl.Graphics.TBitmap;
begin
  LoadPages(5);
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.SetSize(120, 170);
    Bmp.Canvas.Brush.Color := clBlue;
    Bmp.Canvas.FillRect(Rect(0, 0, 120, 170));
    FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(5, 5, 115, 165), 0);
    // the sheet is white well inside the fitted page (top-right corner area is
    // empty of report content)
    Assert.AreEqual(Integer(clWhite), Integer(Bmp.Canvas.Pixels[100, 12]));
  finally
    Bmp.Free;
  end;
end;

procedure TPreviewThumbnailTests.Test_Paint_LeavesOutsideOfFittedRectAlone;
var
  Bmp: Vcl.Graphics.TBitmap;
begin
  LoadPages(5);
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.SetSize(300, 170);
    Bmp.Canvas.Brush.Color := clBlue;
    Bmp.Canvas.FillRect(Rect(0, 0, 300, 170));
    // wide box: the portrait page cannot touch the far left/right columns
    FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(0, 0, 300, 170), 0);
    Assert.AreEqual(Integer(clBlue), Integer(Bmp.Canvas.Pixels[2, 85]));
    Assert.AreEqual(Integer(clBlue), Integer(Bmp.Canvas.Pixels[297, 85]));
  finally
    Bmp.Free;
  end;
end;

procedure TPreviewThumbnailTests.Test_Paint_InvalidIndexPaintsNothing;
var
  Bmp: Vcl.Graphics.TBitmap;
begin
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.SetSize(50, 50);
    Bmp.Canvas.Brush.Color := clBlue;
    Bmp.Canvas.FillRect(Rect(0, 0, 50, 50));
    FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(0, 0, 50, 50), 0);   // no pages
    LoadPages(2);
    FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(0, 0, 50, 50), -1);
    FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(0, 0, 50, 50), 999);
    Assert.AreEqual(Integer(clBlue), Integer(Bmp.Canvas.Pixels[25, 25]));
  finally
    Bmp.Free;
  end;
end;

procedure TPreviewThumbnailTests.Test_Paint_ManyThumbnailsDoNotLeakGdiHandles;
var
  Bmp: Vcl.Graphics.TBitmap;
  Before, After, I: Integer;
begin
  LoadPages(5);
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.SetSize(110, 156);
    FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(0, 0, 110, 156), 0); // warm up
    Before := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
    for I := 1 to 100 do
      FPreview.PaintPageThumbnail(Bmp.Canvas, Rect(0, 0, 110, 156), I mod 2);
    After := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
    Assert.IsTrue(After - Before <= 1,
      Format('GDI handles grew by %d over 100 thumbnails', [After - Before]));
  finally
    Bmp.Free;
  end;
end;

procedure TPreviewThumbnailTests.Test_Form_BuildsOwnerDrawnStripWithF4Toggle;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('VK_F4', Src) > 0, 'F4 toggles the thumbnail strip');
  Assert.IsTrue(Pos('lbOwnerDrawFixed', Src) > 0, 'only visible rows are painted');
  Assert.IsTrue(Pos('PaintPageThumbnail', Src) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TPreviewThumbnailTests);

end.
