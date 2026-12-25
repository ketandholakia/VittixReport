unit Test.Vittix.Report.ExportCapture;

{
  Phase 4I-1: chart/crosstab export-capture correctness tests.

  Verifies that TReportChartObject and TReportCrossTabObject — which have no
  per-primitive capture — are captured as image export commands with correct
  logical bounds, that hidden objects are not captured, and that the export
  document deletes the temporary image files it registered when freed.
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.Engine,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Objects.Chart,
  Vittix.Report.Objects.CrossTab,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TExportCaptureTests = class
  private
    function BuildDataSet: TClientDataSet;
    function BuildBase64Engine(const AFieldValue: string;
      out ADoc: TReportExportDocument;
      out AModel: TReportModel;
      out ADS: TClientDataSet): TReportEngine;
    function BuildShapeEngine(AShape: TReportShapeObject;
      out ADoc: TReportExportDocument;
      out AModel: TReportModel;
      out ADS: TClientDataSet): TReportEngine;
    function BuildTextEngine(AVAlign: TVerticalAlignment; AWordWrap: Boolean;
      out ADoc: TReportExportDocument;
      out AModel: TReportModel;
      out ADS: TClientDataSet): TReportEngine;
    function BuildEngine(AChartVisible, ACrossTabVisible: Boolean;
      out AChart, ACrossTab: TReportObject;
      out ADoc: TReportExportDocument;
      out AModel: TReportModel;
      out ADS: TClientDataSet): TReportEngine;
  public
    [Test] procedure Test_Chart_ProducesImageCommand;
    [Test] procedure Test_CrossTab_ProducesImageCommand;
    [Test] procedure Test_HiddenChart_NoImageCommand;
    [Test] procedure Test_HiddenCrossTab_NoImageCommand;
    [Test] procedure Test_ImageCommands_KeepLogicalBounds;
    [Test] procedure Test_DocumentFree_DeletesTempFiles;
    [Test] procedure Test_EmbeddedPicture_ProducesImageCommand;
    [Test] procedure Test_EmbeddedPicture_TempFileDeletedOnDocumentFree;
    [Test] procedure Test_HiddenEmbeddedPicture_NoCommand;
    [Test] procedure Test_EmbeddedPicture_HTMLExport_ContainsImage;
    [Test] procedure Test_EmbeddedPicture_PictureData_VectorPDF_ContainsImageXObject;
    [Test] procedure Test_TransparentPng_Embedded_FlattenedToWhite_Characterization;
    [Test] procedure Test_TransparentPng_PreviewAndVectorPDF_TransparencyDiscrepancy_Characterization;
    [Test] procedure Test_Base64Field_DataURI_RendersAndExports;
    [Test] procedure Test_Base64Field_BareBase64_Renders;
    [Test] procedure Test_Base64Field_Invalid_NoCommandNoException;
    [Test] procedure Test_Ellipse_FillAndBorder_Captured;
    [Test] procedure Test_Ellipse_FillOnly_NoBorder;
    [Test] procedure Test_Ellipse_BorderOnly_NoFill;
    [Test] procedure Test_RoundRect_ProducesCommands;
    [Test] procedure Test_Rectangle_Capture_Regression;
    [Test] procedure Test_Line_Capture_Regression;
    [Test] procedure Test_Ellipse_HTMLExport_ContainsVectorEllipse;
    [Test] procedure Test_Ellipse_VectorPDF_ContainsBezierContent;
    [Test] procedure Test_VectorPDF_RGBColors_AreNotScaled;
    [Test] procedure Test_FilePathBMP_VectorPDF_ContainsImage;
    [Test] procedure Test_FilePathGIF_VectorPDF_ContainsImage;
    [Test] procedure Test_FilePathPNG_VectorPDF_Regression;
    [Test] procedure Test_FilePathJPEG_VectorPDF_Regression;
    [Test] procedure Test_FilePathInvalidRaster_GracefulSkip;
    [Test] procedure Test_AnsiText_VectorPDF_Cp1252SurvivesEmbeddedPath;
    [Test] procedure Test_NonAnsiText_Rupee_NotSentThroughAnsiPath;
    [Test] procedure Test_TextVAlign_Top_Captured;
    [Test] procedure Test_TextVAlign_Center_Captured;
    [Test] procedure Test_TextVAlign_Bottom_Captured;
    [Test] procedure Test_TextVAlign_VectorPDF_Distinct;

    [Test] procedure Test_Memo_AllowHTML_True_CapturesRuns;
    [Test] procedure Test_Memo_AllowHTML_False_NoRuns;
    [Test] procedure Test_Memo_HTML_Bold_Rendered;
    [Test] procedure Test_Memo_HTML_Italic_Rendered;
    [Test] procedure Test_Memo_HTML_Underline_Rendered;
    [Test] procedure Test_Memo_HTML_FontColor_Rendered;
    [Test] procedure Test_Memo_HTML_FontFace_Rendered;
    [Test] procedure Test_Memo_HTML_FontSize_Rendered;
    [Test] procedure Test_Memo_HTML_MultipleRuns_Rendered;
    [Test] procedure Test_Memo_HTML_LineBreaks_Rendered;
    [Test] procedure Test_Memo_HTML_Escaping_SpecialChars;
    [Test] procedure Test_Memo_HTML_Escaping_ScriptInjection;
    [Test] procedure Test_Memo_HTML_HostileFontName_Escaped;
    [Test] procedure Test_NonMemoText_NoRuns_PlainHTML;
    [Test] procedure Test_Memo_VectorPDF_Bold_Rendered;
    [Test] procedure Test_Memo_VectorPDF_Italic_Rendered;
    [Test] procedure Test_Memo_VectorPDF_Underline_Rendered;
    [Test] procedure Test_Memo_VectorPDF_MultipleRuns_Rendered;
    [Test] procedure Test_Memo_VectorPDF_UnicodeRich_RTLFallback;
    [Test] procedure Test_Memo_VectorPDF_UnicodeRich_MixedRunsWithFallback;
    [Test] procedure Test_Memo_AllowHTML_False_NoRichPath;

    { Corpus fixture guard: reports\43_memo_html.vrt must stay in the current
      (v2 "Objects") format; a legacy top-level "Bands" block is ignored by
      the loader and yields an empty report and a blank Vector PDF. }
    [Test] procedure Test_Corpus_MemoHtml_LoadsAndExportsContent;
  end;

implementation

uses
  Test.Vittix.Report.PdfHelpers,
  System.Types,
  System.StrUtils,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Imaging.pngimage,
  Vcl.Imaging.jpeg,
  Vcl.Imaging.GIFImg,
  System.IOUtils,
  System.NetEncoding,
  Vittix.Report.Serializer,
  Vittix.Report.Export.HTML,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.Renderer;

function TExportCaptureTests.BuildDataSet: TClientDataSet;
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('Region', ftString, 20);
  Result.FieldDefs.Add('Year', ftInteger);
  Result.FieldDefs.Add('Amount', ftFloat);
  Result.CreateDataSet;
  Result.AppendRecord(['North', 2023, 100.0]);
  Result.AppendRecord(['North', 2024, 150.0]);
  Result.AppendRecord(['South', 2023, 80.0]);
  Result.AppendRecord(['South', 2024, 120.0]);
  Result.First;
end;

function TExportCaptureTests.BuildEngine(AChartVisible, ACrossTabVisible: Boolean;
  out AChart, ACrossTab: TReportObject;
  out ADoc: TReportExportDocument;
  out AModel: TReportModel;
  out ADS: TClientDataSet): TReportEngine;
var
  Model: TReportModel;
  Band: TReportBand;
  Chart: TReportChartObject;
  CrossTab: TReportCrossTabObject;
  DS: TClientDataSet;
begin
  DS := BuildDataSet;
  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;

  Chart := TReportChartObject.Create;
  Chart.Name := 'chart1';
  Chart.Bounds := Rect(20, 20, 320, 220);
  Chart.ChartType := ctPie;
  Chart.Title := 'Sales';
  // Unregistered name -> no dataset -> chart draws its built-in demo points.
  Chart.DataSetName := '__demo__';
  Chart.Visible := AChartVisible;
  Band.Children.Add(Chart);
  AChart := Chart;

  CrossTab := TReportCrossTabObject.Create;
  CrossTab.Name := 'crosstab1';
  CrossTab.Bounds := Rect(20, 240, 340, 390);
  CrossTab.RowField := 'Region';
  CrossTab.ColumnField := 'Year';
  CrossTab.CellField := 'Amount';
  CrossTab.Visible := ACrossTabVisible;
  Band.Children.Add(CrossTab);
  ACrossTab := CrossTab;

  Model.Objects.Add(Band);

  ADoc := TReportExportDocument.Create;
  Result := TReportEngine.Create(Model, DS, nil, nil);
  Result.ExportDocument := ADoc;
  AModel := Model;
  ADS := DS;
end;

{ Collect image commands matching the given logical size.  The command
  bounds are page coordinates (object bounds offset by the band position),
  so matching is done on width/height, which are offset-independent. }
function CollectBySize(ADoc: TReportExportDocument;
  AWidth, AHeight: Integer): TArray<TReportExportImageCommand>;
var
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
begin
  SetLength(Result, 0);
  for Page in ADoc.Pages do
    for Cmd in Page.Commands do
      if (Cmd.Kind = eckImage) and
         (TReportExportImageCommand(Cmd).Bounds.Width = AWidth) and
         (TReportExportImageCommand(Cmd).Bounds.Height = AHeight) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := TReportExportImageCommand(Cmd);
      end;
end;

procedure TExportCaptureTests.Test_Chart_ProducesImageCommand;
var
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Img: TArray<TReportExportImageCommand>;
begin
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Engine.Prepare;
    Img := CollectBySize(Doc, 300, 200);
    Assert.IsTrue(Length(Img) = 1, Format('chart image commands=%d', [Length(Img)]));
    Assert.IsTrue(TFile.Exists(Img[0].Source), 'chart temp image file missing');
    Assert.IsTrue(TFile.GetSize(Img[0].Source) > 0, 'chart image data empty');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_CrossTab_ProducesImageCommand;
var
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Img: TArray<TReportExportImageCommand>;
begin
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Engine.Prepare;
    Img := CollectBySize(Doc, 320, 150);
    Assert.IsTrue(Length(Img) = 1, Format('crosstab image commands=%d', [Length(Img)]));
    Assert.IsTrue(TFile.Exists(Img[0].Source), 'crosstab temp image file missing');
    Assert.IsTrue(TFile.GetSize(Img[0].Source) > 0, 'crosstab image data empty');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_HiddenChart_NoImageCommand;
var
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Img: TArray<TReportExportImageCommand>;
begin
  Engine := BuildEngine(False, True, Chart, CrossTab, Doc, Model, DS);
  try
    Engine.Prepare;
    Img := CollectBySize(Doc, 300, 200);
    Assert.IsTrue(Length(Img) = 0, 'hidden chart must not be captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_HiddenCrossTab_NoImageCommand;
var
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Img: TArray<TReportExportImageCommand>;
begin
  Engine := BuildEngine(True, False, Chart, CrossTab, Doc, Model, DS);
  try
    Engine.Prepare;
    Img := CollectBySize(Doc, 320, 150);
    Assert.IsTrue(Length(Img) = 0, 'hidden crosstab must not be captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_ImageCommands_KeepLogicalBounds;
var
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  ImgC, ImgX: TArray<TReportExportImageCommand>;
begin
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Engine.Prepare;
    ImgC := CollectBySize(Doc, 300, 200);
    ImgX := CollectBySize(Doc, 320, 150);
    Assert.IsTrue(Length(ImgC) = 1);
    Assert.IsTrue(Length(ImgX) = 1);
    // Commands must carry the objects' logical SIZE (1:1, no scaling);
    // positions are page coordinates (object bounds + band offset).
    Assert.IsTrue((ImgC[0].Bounds.Width = 300) and (ImgC[0].Bounds.Height = 200));
    Assert.IsTrue((ImgX[0].Bounds.Width = 320) and (ImgX[0].Bounds.Height = 150));
    Assert.IsTrue(ImgC[0].Stretch, 'image must stretch into logical bounds');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_DocumentFree_DeletesTempFiles;
var
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  ImgC: TArray<TReportExportImageCommand>;
  TempPath: string;
begin
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Engine.Prepare;
    ImgC := CollectBySize(Doc, 300, 200);
    Assert.IsTrue(Length(ImgC) = 1);
    TempPath := ImgC[0].Source;
    Assert.IsTrue(TFile.Exists(TempPath));
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
  Assert.IsFalse(TFile.Exists(TempPath),
    'export document must delete registered temp images on free');
end;

procedure TExportCaptureTests.Test_EmbeddedPicture_ProducesImageCommand;
var
  Model: TReportModel;
  DS: TClientDataSet;
  Band: TReportBand;
  Img: TReportImageObject;
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Commands: TArray<TReportExportImageCommand>;
  Bmp: TBitmap;
begin
  // Embedded design-time picture: DataField empty, graphic set via the
  // public Picture property (as the designer does through PictureData).
  // Since the bytes-on-command change, the captured PNG travels with the
  // command and no %TEMP% file is written at all.
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Band := Model.Objects[0] as TReportBand;
    Img := TReportImageObject.Create;
    Img.Name := 'imgEmbedded';
    Img.Bounds := Rect(20, 150, 220, 190);
    Img.DataField := '';
    Img.Stretch := True;
    Img.Center := False;
    Img.Proportional := False;
    Bmp := TBitmap.Create;
    try
      Bmp.SetSize(24, 16);
      Bmp.Canvas.Brush.Color := clRed;
      Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
      Img.Picture.Assign(Bmp);
    finally
      Bmp.Free;
    end;
    Band.Children.Add(Img);

    Engine.Prepare;

    Commands := CollectBySize(Doc, 200, 40);
    Assert.IsTrue(Length(Commands) = 1,
      Format('embedded image commands=%d', [Length(Commands)]));
    Assert.IsTrue(Commands[0].Source = '', 'bytes command must not carry a file source');
    Assert.IsTrue(Commands[0].SourceFormat = 'png', 'bytes command must carry the png hint');
    Assert.IsTrue(Length(Commands[0].Bytes) > 8, 'captured PNG bytes are empty');
    Assert.IsTrue((Commands[0].Bytes[0] = $89) and (Commands[0].Bytes[1] = Ord('P')),
      'captured bytes are not a PNG');
    // Presentation flags preserved from the object.
    Assert.IsTrue(Commands[0].Stretch);
    Assert.IsFalse(Commands[0].Center);
    Assert.IsFalse(Commands[0].Proportional);
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_EmbeddedPicture_TempFileDeletedOnDocumentFree;
var
  Model: TReportModel;
  DS: TClientDataSet;
  Band: TReportBand;
  Img: TReportImageObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Commands: TArray<TReportExportImageCommand>;
  TempDir: string;
  FilesBefore, FilesAfter: TArray<string>;
  Bmp: TBitmap;
begin
  // Since the bytes-on-command change the embedded picture never touches
  // %TEMP%: no vittix_export_* file may be created by the capture at all.
  // The builder is deliberately chart/crosstab-free: those objects still
  // legitimately rasterize through registered temp PNGs.
  TempDir := TPath.GetTempPath;
  FilesBefore := TDirectory.GetFiles(TempDir, 'vittix_export_*');

  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Img := TReportImageObject.Create;
  Img.Bounds := Rect(20, 150, 220, 190);
  Img.DataField := '';
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(16, 16);
    Bmp.Canvas.Brush.Color := clBlue;
    Bmp.Canvas.FillRect(Rect(0, 0, 16, 16));
    Img.Picture.Assign(Bmp);
  finally
    Bmp.Free;
  end;
  Band.Children.Add(Img);
  Model.Objects.Add(Band);

  Doc := TReportExportDocument.Create;
  Engine := TReportEngine.Create(Model, DS, nil, nil);
  try
    Engine.ExportDocument := Doc;
    Engine.Prepare;
    Commands := CollectBySize(Doc, 200, 40);
    Assert.IsTrue(Length(Commands) = 1);
    Assert.IsTrue(Length(Commands[0].Bytes) > 0, 'capture must carry PNG bytes');
    FilesAfter := TDirectory.GetFiles(TempDir, 'vittix_export_*');
    Assert.AreEqual(Length(FilesBefore), Length(FilesAfter),
      'embedded-picture capture must not create vittix_export_* temp files');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_HiddenEmbeddedPicture_NoCommand;
var
  Model: TReportModel;
  DS: TClientDataSet;
  Band: TReportBand;
  Img: TReportImageObject;
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Commands: TArray<TReportExportImageCommand>;
  Bmp: TBitmap;
begin
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Band := Model.Objects[0] as TReportBand;
    Img := TReportImageObject.Create;
    Img.Bounds := Rect(20, 150, 220, 190);
    Img.DataField := '';
    Img.Visible := False;
    Bmp := TBitmap.Create;
    try
      Bmp.SetSize(16, 16);
      Bmp.Canvas.Brush.Color := clBlue;
      Bmp.Canvas.FillRect(Rect(0, 0, 16, 16));
      Img.Picture.Assign(Bmp);
    finally
      Bmp.Free;
    end;
    Band.Children.Add(Img);

    Engine.Prepare;
    Commands := CollectBySize(Doc, 200, 40);
    Assert.IsTrue(Length(Commands) = 0, 'hidden embedded image must not be captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_EmbeddedPicture_HTMLExport_ContainsImage;
var
  Model: TReportModel;
  DS: TClientDataSet;
  Band: TReportBand;
  Img: TReportImageObject;
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Ms: TStringStream;
  HTML: string;
  Bmp: TBitmap;
begin
  // Real-pipeline check: embedded picture -> engine capture -> actual HTML
  // exporter output contains the image.
  Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
  try
    Band := Model.Objects[0] as TReportBand;
    Img := TReportImageObject.Create;
    Img.Bounds := Rect(20, 150, 220, 190);
    Img.DataField := '';
    Img.Stretch := True;
    Bmp := TBitmap.Create;
    try
      Bmp.SetSize(24, 16);
      Bmp.Canvas.Brush.Color := clRed;
      Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
      Img.Picture.Assign(Bmp);
    finally
      Bmp.Free;
    end;
    Band.Children.Add(Img);

    Engine.Prepare;
    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      HTML := Ms.DataString;
    finally
      Ms.Free;
    end;
    Assert.Contains(HTML, '<img class="vrt-img"');
    Assert.Contains(HTML, 'data:image/png;base64,');
    Assert.Contains(HTML, '</html>');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

function ExportToPDF(ADoc: TReportExportDocument): string; forward;

{ T1: a report whose image object stores embedded picture bytes (no external
  file path) must export through the default Vector PDF pipeline with the
  image present as a real image XObject.  The serialize/reload step exercises
  the same PictureData path the designer uses on save/open. }
procedure TExportCaptureTests.Test_EmbeddedPicture_PictureData_VectorPDF_ContainsImageXObject;
var
  Model, LoadedModel: TReportModel;
  Band: TReportBand;
  Img: TReportImageObject;
  LoadedImg: TReportImageObject;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Commands: TArray<TReportExportImageCommand>;
  Json, Pdf: string;
  Bmp: TBitmap;
begin
  Model := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Band.BandType := btPageHeader;
    Band.Height := 400;
    Img := TReportImageObject.Create;
    Img.Name := 'imgPictureData';
    Img.Bounds := Rect(20, 150, 220, 190);
    Img.DataField := '';
    Img.Stretch := True;
    Bmp := TBitmap.Create;
    try
      Bmp.SetSize(24, 16);
      Bmp.Canvas.Brush.Color := clRed;
      Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
      Img.Picture.Assign(Bmp);
    finally
      Bmp.Free;
    end;
    Band.Children.Add(Img);
    Model.Objects.Add(Band);
    Json := TReportSerializer.SaveToJSON(Model);
  finally
    Model.Free;
  end;

  Assert.Contains(Json, '"PictureData"',
    'embedded picture must serialize as PictureData');
  Assert.Contains(Json, '"PictureClass"',
    'PictureData must carry its graphic class');

  LoadedModel := TReportSerializer.LoadFromJSON(Json);
  DS := BuildDataSet;
  Doc := TReportExportDocument.Create;
  try
    LoadedImg := ((LoadedModel.Objects[0] as TReportBand).Children[0]
      as TReportImageObject);
    Assert.IsTrue(Assigned(LoadedImg.Picture.Graphic) and
      not LoadedImg.Picture.Graphic.Empty,
      'PictureData must restore the embedded picture');
    Assert.AreEqual('TBitmap', LoadedImg.Picture.Graphic.ClassName);

    Engine := TReportEngine.Create(LoadedModel, DS, nil, nil);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;

      Commands := CollectBySize(Doc, 200, 40);
      Assert.AreEqual(1, Length(Commands),
        'embedded PictureData image must produce one image command');

      Pdf := ExportToPDF(Doc);
      Assert.Contains(Pdf, '%%EOF', 'vector PDF must be complete');
      Assert.Contains(Pdf, '/Subtype /Image',
        'embedded PictureData image must export as an image XObject');
      Assert.Contains(Pdf, '/Width 24',
        'image XObject must carry the source width');
      Assert.Contains(Pdf, '/Height 16',
        'image XObject must carry the source height');
      Assert.Contains(Pdf, ' Do'#10,
        'image XObject must be drawn on the page');
    finally
      Engine.Free;
    end;
  finally
    Doc.Free;
    DS.Free;
    LoadedModel.Free;
  end;
end;

const
  { 8x4 RGBA PNG fixture (color type 6, generated with .NET): left half
    opaque red, right half fully transparent green.  Used to characterize the
    documented PNG-transparency limitation of the Vector PDF path. }
  TransparentPngFixtureBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAECAYAAACzzX7wAAAAAXNSR0IArs4c6QAAAARnQU1B' +
    'AACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAAXSURBVBhXY/jPwPAfGTP8ZwCRKJjG' +
    'CgDcUC/R+6OT+QAAAABJRU5ErkJggg==';

{ Writes the RGBA fixture to a unique temp file; the caller deletes it. }
function WriteTransparentPngFixture: string;
begin
  Result := TPath.Combine(TPath.GetTempPath,
    'vittix_test_rgba_' + TGUID.NewGuid.ToString + '.png');
  TFile.WriteAllBytes(Result,
    TNetEncoding.Base64.DecodeStringToBytes(TransparentPngFixtureBase64));
end;

{ T2: embedded transparent PNG characterization.  The engine capture draws the
  picture onto a white-filled bitmap, so transparency is baked to white before
  the Vector PDF writer ever sees the image; the writer emits no /SMask for
  images (SMask plumbing is only used by the non-Latin-1 text raster fallback).
  This is the documented M5.5 limitation ("PNG transparency is flattened onto
  white; no alpha channel support"), deferred to v1.1 - this test pins the
  current, documented behavior and must be updated consciously when alpha
  support ships. }
procedure TExportCaptureTests.Test_TransparentPng_Embedded_FlattenedToWhite_Characterization;
var
  Model: TReportModel;
  DS: TClientDataSet;
  Band: TReportBand;
  Img: TReportImageObject;
  Chart, CrossTab: TReportObject;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Commands: TArray<TReportExportImageCommand>;
  PngPath, Pdf: string;
  TempPng: TPngImage;
  PngMs: TMemoryStream;
begin
  PngPath := WriteTransparentPngFixture;
  try
    Engine := BuildEngine(True, True, Chart, CrossTab, Doc, Model, DS);
    try
      Band := Model.Objects[0] as TReportBand;
      Img := TReportImageObject.Create;
      Img.Name := 'imgTransparent';
      Img.Bounds := Rect(20, 150, 220, 190);
      Img.DataField := '';
      Img.Stretch := True;
      Img.Picture.LoadFromFile(PngPath);
      Assert.AreEqual('TPngImage', Img.Picture.Graphic.ClassName);
      Assert.IsTrue(TPngImage(Img.Picture.Graphic).Header.ColorType = COLOR_RGBALPHA,
        'fixture must load as an RGBA (color type 6) PNG');
      Band.Children.Add(Img);

      Engine.Prepare;

      Commands := CollectBySize(Doc, 200, 40);
      Assert.AreEqual(1, Length(Commands), 'embedded image command missing');

      // Capture-level characterization: the carried PNG bytes have no alpha
      // and the transparent half is baked to white.
      TempPng := TPngImage.Create;
      try
        PngMs := TMemoryStream.Create;
        try
          PngMs.WriteBuffer(Commands[0].Bytes[0], Length(Commands[0].Bytes));
          PngMs.Position := 0;
          TempPng.LoadFromStream(PngMs);
        finally
          PngMs.Free;
        end;
        Assert.IsFalse(
          TempPng.Header.ColorType in [COLOR_RGBALPHA, COLOR_GRAYSCALEALPHA],
          'engine capture currently drops alpha (documented limitation)');
        Assert.IsTrue(TempPng.Canvas.Pixels[0, 0] = clRed,
          'opaque half must survive as red');
        Assert.IsTrue(TempPng.Canvas.Pixels[7, 0] = clWhite,
          'transparent half is flattened onto white (documented limitation)');
      finally
        TempPng.Free;
      end;

      // PDF-level characterization: image present, no alpha mask emitted.
      Pdf := ExportToPDF(Doc);
      Assert.Contains(Pdf, '/Subtype /Image', 'image must reach the PDF');
      Assert.IsFalse(ContainsText(Pdf, '/SMask'),
        'images emit no /SMask; transparency is flattened (M5.5 limitation)');
    finally
      Doc.Free;
      Engine.Free;
      Model.Free;
      DS.Free;
    end;
  finally
    TFile.Delete(PngPath);
  end;
end;

{ T2 comparison: preview (renderer metafile -> bitmap) vs Vector PDF export for
  a transparent PNG.  Measured behavior (characterization): the two pipelines
  DISAGREE - the transparent region of a scaled alpha-PNG draw plays back from
  the metafile as black (premultiplied alpha through the EMF record/playback
  path), while the Vector PDF flattens the same pixels onto white (see
  Test_TransparentPng_Embedded_FlattenedToWhite_Characterization above).  Both
  are facets of the deferred v1.1 "PNG alpha" work; update this test
  consciously when alpha support ships. }
procedure TExportCaptureTests.Test_TransparentPng_PreviewAndVectorPDF_TransparencyDiscrepancy_Characterization;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Img: TReportImageObject;
  Engine: TReportEngine;
  Renderer: TReportRenderer;
  Bmp: TBitmap;
  PngPath: string;
  X, Y: Integer;
  RedMinX, RedMaxX, RedMinY, RedMaxY: Integer;
  RedHalfW: Integer;
  HasGreen: Boolean;
  NonBlackSamples: string;
begin
  PngPath := WriteTransparentPngFixture;
  try
    DS := TClientDataSet.Create(nil);
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    DS.AppendRecord(['row1']);
    DS.First;

    Model := TReportModel.Create;
    Band := TReportBand.Create;
    Band.BandType := btPageHeader;
    Band.Height := 400;
    Img := TReportImageObject.Create;
    Img.Name := 'imgPreviewAlpha';
    Img.Bounds := Rect(20, 150, 220, 190);
    Img.DataField := '';
    Img.Stretch := True;
    Img.Picture.LoadFromFile(PngPath);
    Band.Children.Add(Img);
    Model.Objects.Add(Band);

    Engine := TReportEngine.Create(Model, DS, nil, nil);
    Renderer := TReportRenderer.Create;
    try
      Renderer.Render(Engine, Model.PageSettings.PageWidth,
        Model.PageSettings.PageHeight);
      Assert.IsTrue(Renderer.Pages.Count >= 1, 'preview must render one page');
      Bmp := Renderer.Pages[0].Bitmap;
      Assert.IsNotNull(Bmp, 'preview bitmap must materialise');

      // With the object defaults (stretch + proportional + center) the 8x4
      // fixture is drawn as a centered 80x40 copy: opaque red left half,
      // transparent right half of equal width.  Locate the red half; the
      // transparent half is the equally wide run immediately to its right.
      RedMinX := MaxInt;
      RedMaxX := -1;
      RedMinY := MaxInt;
      RedMaxY := -1;
      HasGreen := False;
      for Y := 0 to 450 do
        for X := 0 to 350 do
          if (X < Bmp.Width) and (Y < Bmp.Height) then
          begin
            if Bmp.Canvas.Pixels[X, Y] = clRed then
            begin
              if X < RedMinX then RedMinX := X;
              if X > RedMaxX then RedMaxX := X;
              if Y < RedMinY then RedMinY := Y;
              if Y > RedMaxY then RedMaxY := Y;
            end;
            if Bmp.Canvas.Pixels[X, Y] = clGreen then HasGreen := True;
          end;

      Assert.IsTrue(RedMaxX >= 0, 'preview must show the opaque red half');
      RedHalfW := RedMaxX - RedMinX + 1;
      Assert.IsTrue(RedHalfW >= 20, 'red half must have a plausible size');
      Assert.IsFalse(HasGreen,
        'transparent region must not show the raw RGB color in the preview');

      // Characterization: the transparent half renders BLACK in the
      // metafile/preview pipeline (premultiplied alpha playback), NOT the raw
      // green and NOT the white the Vector PDF produces.  Sampled well inside
      // the transparent run, away from the edges.
      NonBlackSamples := '';
      for X := RedMaxX + 4 to RedMaxX + RedHalfW - 4 do
        for Y := RedMinY + 5 to RedMaxY - 5 do
          if (X >= 0) and (X < Bmp.Width) and (Y >= 0) and (Y < Bmp.Height) then
            if Bmp.Canvas.Pixels[X, Y] <> clBlack then
              if Length(NonBlackSamples) < 240 then
                NonBlackSamples := NonBlackSamples + Format('(%d,%d)=%.6x ',
                  [X, Y, Integer(Bmp.Canvas.Pixels[X, Y])]);
      Assert.IsTrue(NonBlackSamples = '',
        'transparent half must be black in the preview (current behavior); ' +
        'non-black samples: ' + NonBlackSamples);
    finally
      Renderer.Free;
      Engine.Free;
      Model.Free;
      DS.Free;
    end;
  finally
    TFile.Delete(PngPath);
  end;
end;

{ Encodes a small real bitmap as base64 PNG text (optionally wrapped as a
  data-URI).  Real encoder output, not fabricated bytes. }
function RealPngBase64(const AAsDataURI: Boolean): string;
var
  Bmp: TBitmap;
  Png: TPngImage;
  Ms: TMemoryStream;
  Bts: TBytes;
begin
  Bmp := TBitmap.Create;
  Png := TPngImage.Create;
  Ms := TMemoryStream.Create;
  try
    Bmp.SetSize(24, 16);
    Bmp.Canvas.Brush.Color := clGreen;
    Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
    Png.Assign(Bmp);
    Png.SaveToStream(Ms);
    SetLength(Bts, Ms.Size);
    if Ms.Size > 0 then
      Move(Ms.Memory^, Bts[0], Ms.Size);
    Result := TNetEncoding.Base64.EncodeBytesToString(Bts);
    if AAsDataURI then
      Result := 'data:image/png;base64,' + Result;
  finally
    Ms.Free;
    Png.Free;
    Bmp.Free;
  end;
end;

function TExportCaptureTests.BuildBase64Engine(const AFieldValue: string;
  out ADoc: TReportExportDocument;
  out AModel: TReportModel;
  out ADS: TClientDataSet): TReportEngine;
var
  Model: TReportModel;
  Band: TReportBand;
  Img: TReportImageObject;
  DS: TClientDataSet;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('ImgB64', ftString, 2000);
  DS.CreateDataSet;
  DS.AppendRecord([AFieldValue]);
  DS.First;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Img := TReportImageObject.Create;
  Img.Bounds := Rect(20, 150, 220, 190);
  Img.DataField := 'ImgB64';
  Band.Children.Add(Img);
  Model.Objects.Add(Band);

  ADoc := TReportExportDocument.Create;
  Result := TReportEngine.Create(Model, DS, nil, nil);
  Result.ExportDocument := ADoc;
  AModel := Model;
  ADS := DS;
end;

{ Builds a one-band engine containing a single shape object.  Uses an
  in-memory dataset so nothing depends on report fixtures. }
function TExportCaptureTests.BuildShapeEngine(AShape: TReportShapeObject;
  out ADoc: TReportExportDocument;
  out AModel: TReportModel;
  out ADS: TClientDataSet): TReportEngine;
var
  Model: TReportModel;
  Band: TReportBand;
  DS: TClientDataSet;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  AShape.Name := 'shape1';
  AShape.Bounds := Rect(30, 40, 230, 140);

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Band.Children.Add(AShape);
  Model.Objects.Add(Band);

  ADoc := TReportExportDocument.Create;
  Result := TReportEngine.Create(Model, DS, nil, nil);
  Result.ExportDocument := ADoc;
  AModel := Model;
  ADS := DS;
end;

{ Builds a one-band engine containing a single single-line text object. }
function TExportCaptureTests.BuildTextEngine(AVAlign: TVerticalAlignment; AWordWrap: Boolean;
  out ADoc: TReportExportDocument;
  out AModel: TReportModel;
  out ADS: TClientDataSet): TReportEngine;
var
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  DS: TClientDataSet;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  Txt := TReportTextObject.Create;
  Txt.Name := 'txt1';
  Txt.Text := 'Phase 4I-10 vertical alignment';
  Txt.Bounds := Rect(30, 40, 230, 140);
  Txt.VAlign := AVAlign;
  Txt.WordWrap := AWordWrap;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Band.Children.Add(Txt);
  Model.Objects.Add(Band);

  ADoc := TReportExportDocument.Create;
  Result := TReportEngine.Create(Model, DS, nil, nil);
  Result.ExportDocument := ADoc;
  AModel := Model;
  ADS := DS;
end;

{ Collects ellipse commands from all pages. }
function CollectEllipseCommands(ADoc: TReportExportDocument): TArray<TReportExportEllipseCommand>;
var
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
begin
  SetLength(Result, 0);
  for Page in ADoc.Pages do
    for Cmd in Page.Commands do
      if Cmd is TReportExportEllipseCommand then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := TReportExportEllipseCommand(Cmd);
      end;
end;

procedure TExportCaptureTests.Test_Base64Field_DataURI_RendersAndExports;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Commands: TArray<TReportExportImageCommand>;
  Model: TReportModel;
  DS: TClientDataSet;
  Ms: TStringStream;
begin
  Engine := BuildBase64Engine(RealPngBase64(True), Doc, Model, DS);
  try
    Engine.Prepare;
    Commands := CollectBySize(Doc, 200, 40);
    Assert.IsTrue(Length(Commands) = 1,
      Format('data-URI image commands=%d', [Length(Commands)]));
    // The decoded data-URI picture travels on the command as PNG bytes
    // (no %TEMP% round trip).
    Assert.IsTrue(Length(Commands[0].Bytes) > 8, 'captured PNG bytes are empty');
    Assert.IsTrue((Commands[0].Bytes[0] = $89) and (Commands[0].Bytes[1] = Ord('P')),
      'captured bytes are not a PNG');
    // The rendered image must reach the real HTML exporter as base64 output.
    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      Assert.Contains(Ms.DataString, 'data:image/png;base64,');
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Base64Field_BareBase64_Renders;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Commands: TArray<TReportExportImageCommand>;
begin
  Engine := BuildBase64Engine(RealPngBase64(False), Doc, Model, DS);
  try
    Engine.Prepare;
    Commands := CollectBySize(Doc, 200, 40);
    Assert.IsTrue(Length(Commands) = 1,
      Format('bare base64 image commands=%d', [Length(Commands)]));
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Base64Field_Invalid_NoCommandNoException;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Commands: TArray<TReportExportImageCommand>;
begin
  // Not a path, not decodable base64: best-effort placeholder, no crash,
  // no image command.
  Engine := BuildBase64Engine('not!!a@@valid^^image', Doc, Model, DS);
  try
    Engine.Prepare;
    Commands := CollectBySize(Doc, 200, 40);
    Assert.IsTrue(Length(Commands) = 0,
      Format('invalid base64 commands=%d', [Length(Commands)]));
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Ellipse_FillAndBorder_Captured;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Ellipses: TArray<TReportExportEllipseCommand>;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stEllipse;
  Shape.BrushColor := clRed;
  Shape.BrushStyle := bsSolid;
  Shape.PenColor := clBlue;
  Shape.PenWidth := 3;
  Shape.PenStyle := psSolid;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    Ellipses := CollectEllipseCommands(Doc);
    Assert.IsTrue(Length(Ellipses) = 1, Format('ellipse commands=%d', [Length(Ellipses)]));
    // Bounds are page coordinates (object bounds offset by the band
    // position), so assert on the offset-independent size.
    Assert.IsTrue((Ellipses[0].Bounds.Width = 200) and (Ellipses[0].Bounds.Height = 100),
      Format('ellipse bounds=(%d,%d,%d,%d)', [Ellipses[0].Bounds.Left, Ellipses[0].Bounds.Top,
        Ellipses[0].Bounds.Right, Ellipses[0].Bounds.Bottom]));
    Assert.IsTrue(Ellipses[0].HasFill, 'solid fill must be captured');
    Assert.IsTrue(Ellipses[0].FillColor = clRed, 'fill color not preserved');
    Assert.IsTrue(Ellipses[0].HasBorder, 'visible border must be captured');
    Assert.IsTrue(Ellipses[0].BorderColor = clBlue, 'border color not preserved');
    Assert.IsTrue(Ellipses[0].BorderWidth = 3, 'border width not preserved');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Ellipse_FillOnly_NoBorder;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Ellipses: TArray<TReportExportEllipseCommand>;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stEllipse;
  Shape.BrushColor := clGreen;
  Shape.BrushStyle := bsSolid;
  Shape.PenStyle := psClear;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    Ellipses := CollectEllipseCommands(Doc);
    Assert.IsTrue(Length(Ellipses) = 1, Format('ellipse commands=%d', [Length(Ellipses)]));
    Assert.IsTrue(Ellipses[0].HasFill, 'fill must be captured');
    Assert.IsFalse(Ellipses[0].HasBorder, 'clear pen must not produce a border');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Ellipse_BorderOnly_NoFill;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Ellipses: TArray<TReportExportEllipseCommand>;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stEllipse;
  Shape.BrushStyle := bsClear;
  Shape.PenColor := clBlack;
  Shape.PenStyle := psSolid;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    Ellipses := CollectEllipseCommands(Doc);
    Assert.IsTrue(Length(Ellipses) = 1, Format('ellipse commands=%d', [Length(Ellipses)]));
    Assert.IsFalse(Ellipses[0].HasFill, 'non-solid brush must not produce a fill');
    Assert.IsTrue(Ellipses[0].HasBorder, 'border must be captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;


procedure TExportCaptureTests.Test_RoundRect_ProducesCommands;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FillCount, BorderCount, OtherCount: Integer;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stRoundRect;
  Shape.BrushColor := clYellow;
  Shape.BrushStyle := bsSolid;
  Shape.PenColor := clNavy;
  Shape.PenWidth := 2;
  Shape.PenStyle := psSolid;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    // Round-rect must survive export capture: same representation as a
    // rectangle (fill-rectangle + rectangle border commands).
    FillCount := 0;
    BorderCount := 0;
    OtherCount := 0;
    for Page in Doc.Pages do
      for Cmd in Page.Commands do
      begin
        if Cmd is TReportExportFillRectangleCommand then
        begin
          Inc(FillCount);
          Assert.IsTrue(TReportExportFillRectangleCommand(Cmd).FillColor = clYellow,
            'round-rect fill color not preserved');
          Assert.IsTrue(TReportExportFillRectangleCommand(Cmd).Bounds.Width = 200,
            'round-rect bounds not preserved');
        end
        else if Cmd is TReportExportRectangleCommand then
        begin
          Inc(BorderCount);
          Assert.IsTrue(TReportExportRectangleCommand(Cmd).BorderColor = clNavy,
            'round-rect border color not preserved');
          Assert.IsTrue(TReportExportRectangleCommand(Cmd).BorderWidth = 2,
            'round-rect border width not preserved');
        end
        else
          Inc(OtherCount);
      end;
    Assert.IsTrue(FillCount = 1, Format('round-rect fill commands=%d', [FillCount]));
    Assert.IsTrue(BorderCount = 1, Format('round-rect border commands=%d', [BorderCount]));
    Assert.IsTrue(OtherCount = 0, 'round-rect must not produce unexpected commands');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Rectangle_Capture_Regression;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FillCount, BorderCount, OtherCount: Integer;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stRectangle;
  Shape.BrushColor := clRed;
  Shape.BrushStyle := bsSolid;
  Shape.PenColor := clBlack;
  Shape.PenStyle := psSolid;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    // Existing rectangle structure: exactly one fill-rectangle + one
    // rectangle border command, no ellipse commands.
    FillCount := 0;
    BorderCount := 0;
    OtherCount := 0;
    for Page in Doc.Pages do
      for Cmd in Page.Commands do
      begin
        if Cmd is TReportExportFillRectangleCommand then Inc(FillCount)
        else if Cmd is TReportExportRectangleCommand then Inc(BorderCount)
        else Inc(OtherCount);
      end;
    Assert.IsTrue(FillCount = 1, Format('rectangle fill commands=%d', [FillCount]));
    Assert.IsTrue(BorderCount = 1, Format('rectangle border commands=%d', [BorderCount]));
    Assert.IsTrue(OtherCount = 0, 'rectangle must not acquire new command kinds');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Line_Capture_Regression;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  Lines: TArray<TReportExportLineCommand>;
  OtherCount: Integer;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stLine;
  Shape.PenColor := clMaroon;
  Shape.PenWidth := 2;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    SetLength(Lines, 0);
    OtherCount := 0;
    for Page in Doc.Pages do
      for Cmd in Page.Commands do
      begin
        if Cmd is TReportExportLineCommand then
        begin
          SetLength(Lines, Length(Lines) + 1);
          Lines[High(Lines)] := TReportExportLineCommand(Cmd);
        end
        else
          Inc(OtherCount);
      end;
    Assert.IsTrue(Length(Lines) = 1, Format('line commands=%d', [Length(Lines)]));
    Assert.IsTrue(OtherCount = 0, 'line shape must not acquire new command kinds');
    // Horizontal line: mid Y of the object bounds, unchanged semantics
    // (both endpoints share the same page Y; absolute value includes the
    // band offset).
    Assert.IsTrue((Lines[0].Color = clMaroon) and (Lines[0].Width = 2));
    Assert.IsTrue((Lines[0].Y1 = Lines[0].Y2) and (Lines[0].X1 < Lines[0].X2),
      Format('line=(%d,%d)-(%d,%d)', [Lines[0].X1, Lines[0].Y1, Lines[0].X2, Lines[0].Y2]));
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;


procedure TExportCaptureTests.Test_Ellipse_HTMLExport_ContainsVectorEllipse;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Ellipses: TArray<TReportExportEllipseCommand>;
  Ms: TStringStream;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stEllipse;
  Shape.BrushColor := clRed;
  Shape.BrushStyle := bsSolid;
  Shape.PenColor := clBlue;
  Shape.PenWidth := 3;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    Ellipses := CollectEllipseCommands(Doc);
    Assert.IsTrue(Length(Ellipses) = 1);

    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportHTMLExporter.ExportDocument(Doc, Ms);
      // A real vector ellipse element with the captured geometry.
      Assert.Contains(Ms.DataString, '<ellipse cx="');
      Assert.Contains(Ms.DataString, 'rx="100"');
      Assert.Contains(Ms.DataString, 'ry="50"');
      // Fill and border information is represented.
      Assert.Contains(Ms.DataString, '#ff0000');  // clRed fill
      Assert.Contains(Ms.DataString, '#0000ff');  // clBlue border
      Assert.Contains(Ms.DataString, 'stroke-width="3"');
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Ellipse_VectorPDF_ContainsBezierContent;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Shape: TReportShapeObject;
  Ellipses: TArray<TReportExportEllipseCommand>;
  Ms: TStringStream;
  Pdf: string;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stEllipse;
  Shape.BrushColor := clRed;
  Shape.BrushStyle := bsSolid;
  Shape.PenColor := clBlue;
  Shape.PenWidth := 3;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    Ellipses := CollectEllipseCommands(Doc);
    Assert.IsTrue(Length(Ellipses) = 1);

    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportVectorPDFExporter.ExportDocument(Doc, Ms);
      Pdf := PdfExpandedText(Copy(Ms.Bytes, 0, Ms.Size));
      // Structural content-stream assertions: an ellipse is drawn as a
      // closed path of four cubic Bezier arcs (m/c/h) with fill+stroke
      // (B) — no rasterized image fallback.
      Assert.Contains(Pdf, #10'c ');
      Assert.Contains(Pdf, 'h'#10'B'#10);
      // Border color operator (RG) and fill operator (rg) both present.
      Assert.Contains(Pdf, ' RG'#10);
      Assert.Contains(Pdf, ' rg'#10);
      Assert.IsFalse(ContainsText(Pdf, '/Im'), 'ellipse must not be rasterized');
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_VectorPDF_RGBColors_AreNotScaled;
var
  Shape: TReportShapeObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Model: TReportModel;
  DS: TClientDataSet;
  Ms: TStringStream;
  Pdf: string;
begin
  Shape := TReportShapeObject.Create;
  Shape.ShapeType := stRectangle;
  Shape.BrushStyle := bsSolid;
  Shape.BrushColor := clRed;
  Shape.PenColor := clBlue;
  Shape.PenWidth := 2;
  Engine := BuildShapeEngine(Shape, Doc, Model, DS);
  try
    Engine.Prepare;
    Ms := TStringStream.Create('', TEncoding.UTF8);
    try
      TReportVectorPDFExporter.ExportDocument(Doc, Ms);
      Pdf := PdfExpandedText(Copy(Ms.Bytes, 0, Ms.Size));
      Assert.Contains(Pdf, '1 0 0 rg' + #10,
        'red fill must use normalized RGB values');
      Assert.Contains(Pdf, '0 0 1 RG' + #10,
        'blue border must use normalized RGB values');
      Assert.IsFalse(ContainsText(Pdf, '0.75 0 0 rg'),
        'RGB channels must not receive pixel-to-point scaling');
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;


{ ===== File-path BMP/GIF/PNG/JPEG -> VectorPDF (Phase 4I-9) ===== }

{ Creates a real VCL BMP file with visible content. }
function MakeTempBmpFile: string;
var
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(24, 16);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
    Bmp.Canvas.Brush.Color := clBlue;
    Bmp.Canvas.FillRect(Rect(4, 4, 20, 12));
    Result := TPath.Combine(TPath.GetTempPath,
      'vittix_test_' + TGUID.NewGuid.ToString + '.bmp');
    Bmp.SaveToFile(Result);
  finally
    Bmp.Free;
  end;
end;

{ Creates a real VCL GIF file with visible content (TGIFImage). }
function MakeTempGifFile: string;
var
  Bmp: TBitmap;
  Gif: TGIFImage;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(24, 16);
    Bmp.Canvas.Brush.Color := clLime;
    Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
    Bmp.Canvas.Brush.Color := clBlack;
    Bmp.Canvas.FillRect(Rect(4, 4, 20, 12));
    Gif := TGIFImage.Create;
    try
      Gif.Assign(Bmp);
      Result := TPath.Combine(TPath.GetTempPath,
        'vittix_test_' + TGUID.NewGuid.ToString + '.gif');
      Gif.SaveToFile(Result);
    finally
      Gif.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

{ Creates a real VCL PNG file with visible content. }
function MakeTempPngFile: string;
var
  Bmp: TBitmap;
  Png: TPngImage;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(24, 16);
    Bmp.Canvas.Brush.Color := clGreen;
    Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
    Png := TPngImage.Create;
    try
      Png.Assign(Bmp);
      Result := TPath.Combine(TPath.GetTempPath,
        'vittix_test_' + TGUID.NewGuid.ToString + '.png');
      Png.SaveToFile(Result);
    finally
      Png.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

{ Creates a real VCL JPEG file with visible content. }
function MakeTempJpegFile: string;
var
  Bmp: TBitmap;
  Jpeg: TJPEGImage;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(24, 16);
    Bmp.Canvas.Brush.Color := clYellow;
    Bmp.Canvas.FillRect(Rect(0, 0, 24, 16));
    Jpeg := TJPEGImage.Create;
    try
      Jpeg.Assign(Bmp);
      Result := TPath.Combine(TPath.GetTempPath,
        'vittix_test_' + TGUID.NewGuid.ToString + '.jpg');
      Jpeg.SaveToFile(Result);
    finally
      Jpeg.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

{ Renders an image whose DataField resolves to AFilePath through the real
  engine capture and VectorPDF export and returns the PDF text. }
function ExportImageFileToPDF(const AFilePath: string): string;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  Band: TReportBand;
  Img: TReportImageObject;
  DS: TClientDataSet;
  Ms: TBytesStream;
  I: Integer;
begin
  // In-memory model identical to the base64 test builder, but the field
  // value is AFilePath: ResolveImageSource returns it and the file-path
  // capture branch runs exactly as in production.
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('ImgB64', ftString, 2000);
  DS.CreateDataSet;
  DS.AppendRecord([AFilePath]);
  DS.First;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Img := TReportImageObject.Create;
  Img.Bounds := Rect(20, 150, 220, 190);
  Img.DataField := 'ImgB64';
  Band.Children.Add(Img);
  Model.Objects.Add(Band);

  Doc := TReportExportDocument.Create;
  Engine := TReportEngine.Create(Model, DS, nil, nil);
  try
    Engine.ExportDocument := Doc;
    Engine.Prepare;
    Ms := TBytesStream.Create;
    try
      TReportVectorPDFExporter.ExportDocument(Doc, Ms);
      // PDF content is binary (compressed streams): convert bytes to
      // characters losslessly instead of strict UTF-8 decoding.
      Result := PdfExpandedText(Copy(Ms.Bytes, 0, Ms.Size));
    finally
      Ms.Free;
    end;
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_FilePathBMP_VectorPDF_ContainsImage;
var
  BmpPath, Pdf: string;
begin
  BmpPath := MakeTempBmpFile;
  try
    Pdf := ExportImageFileToPDF(BmpPath);
    // Structurally valid PDF with a real embedded image XObject.
    Assert.Contains(Pdf, '%%EOF');
    Assert.Contains(Pdf, '/Subtype /Image');
    Assert.Contains(Pdf, '/FlateDecode');
    Assert.Contains(Pdf, ' Do'#10);
  finally
    TFile.Delete(BmpPath);
  end;
end;

procedure TExportCaptureTests.Test_FilePathGIF_VectorPDF_ContainsImage;
var
  GifPath, Pdf: string;
begin
  GifPath := MakeTempGifFile;
  try
    Pdf := ExportImageFileToPDF(GifPath);
    Assert.Contains(Pdf, '%%EOF');
    Assert.Contains(Pdf, '/Subtype /Image');
    Assert.Contains(Pdf, '/FlateDecode');
    Assert.Contains(Pdf, ' Do'#10);
  finally
    TFile.Delete(GifPath);
  end;
end;

procedure TExportCaptureTests.Test_FilePathPNG_VectorPDF_Regression;
var
  PngPath, Pdf: string;
begin
  PngPath := MakeTempPngFile;
  try
    Pdf := ExportImageFileToPDF(PngPath);
    Assert.Contains(Pdf, '%%EOF');
    Assert.Contains(Pdf, '/Subtype /Image');
    Assert.Contains(Pdf, '/FlateDecode');
    Assert.Contains(Pdf, ' Do'#10);
  finally
    TFile.Delete(PngPath);
  end;
end;

procedure TExportCaptureTests.Test_FilePathJPEG_VectorPDF_Regression;
var
  JpgPath, Pdf: string;
begin
  JpgPath := MakeTempJpegFile;
  try
    Pdf := ExportImageFileToPDF(JpgPath);
    Assert.Contains(Pdf, '%%EOF');
    Assert.Contains(Pdf, '/Subtype /Image');
    Assert.Contains(Pdf, '/DCTDecode');
    Assert.Contains(Pdf, ' Do'#10);
  finally
    TFile.Delete(JpgPath);
  end;
end;

procedure TExportCaptureTests.Test_FilePathInvalidRaster_GracefulSkip;
var
  Pdf: string;
begin
  // Non-existent .bmp path: capture emits no image command and the PDF
  // export must complete without an image object or an exception.
  Pdf := ExportImageFileToPDF(
    TPath.Combine(TPath.GetTempPath, 'vittix_missing_' +
      TGUID.NewGuid.ToString + '.bmp'));
  Assert.Contains(Pdf, '%%EOF');
  Assert.IsFalse(ContainsText(Pdf, '/Im'),
    'missing image must not produce an image XObject');
end;

{ T5: ANSI text must reach the PDF as exact WinAnsi (cp1252) bytes, machine-
  independent.  Every character below passes SupportsPdfAnsiText, so PdfText
  must emit its cp1252 byte directly - not a conversion through the process
  ANSI code page (AnsiString), which is what made the output depend on the
  system code page. }
procedure TExportCaptureTests.Test_AnsiText_VectorPDF_Cp1252SurvivesEmbeddedPath;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Pdf: string;
  OldLiteral: string;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Txt := TReportTextObject.Create;
  Txt.Name := 'txtAnsiBytes';
  Txt.Bounds := Rect(20, 20, 400, 50);
  // 'A' + eacute + ldquo + rdquo + (byte-stuffed U+0093, i.e. the cp1252 0x93
  // character carried as its C1 codepoint) + 'B'.
  Txt.Text := 'A' + #$00E9 + #$201C + #$201D + #$0093 + 'B';
  Band.Children.Add(Txt);
  Model.Objects.Add(Band);

  Doc := TReportExportDocument.Create;
  Engine := TReportEngine.Create(Model, DS, nil, nil);
  try
    Engine.ExportDocument := Doc;
    Engine.Prepare;

    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, '%%EOF', 'vector PDF must be complete');

    // DP-30 / M-14: cp1252-representable text (including the byte-stuffed C1
    // forms) now flows through the embedded glyph pipeline.  The guarantee is
    // still "no character degradation", now provable through the ToUnicode
    // map: eacute maps as U+00E9, and BOTH quote characters - the direct
    // U+201C/U+201D and the byte-stuffed U+0093 (normalised to U+201C) - map
    // as U+201C/U+201D.  The raw C1 code must never leak into the map, and
    // the old Helvetica literal must be gone.
    Assert.Contains(Pdf, '/Type0', 'cp1252 text must use the embedded pipeline');
    Assert.IsTrue(Pos('<00E9>', Pdf) > 0,
      'eacute must survive to the ToUnicode map');
    Assert.IsTrue(Pos('<201C>', Pdf) > 0,
      'ldquo (incl. the byte-stuffed U+0093 form) must map as U+201C');
    Assert.IsTrue(Pos('<201D>', Pdf) > 0, 'rdquo must map as U+201D');
    Assert.IsTrue(Pos('<0093>', Pdf) = 0,
      'no raw C1 code may leak into the ToUnicode map');

    OldLiteral := '(A' + #$00E9 + #$0093 + #$0094 + #$0093 + 'B) Tj';
    Assert.IsTrue(Pos(OldLiteral, Pdf) = 0,
      'ANSI text must no longer be emitted as a cp1252 Helvetica literal');
  finally
    Engine.Free;
    Doc.Free;
    Model.Free;
    DS.Free;
  end;
end;

{ T5: the rupee sign (U+20B9) is not cp1252-representable, so the text line
  must be routed away from the ANSI Helvetica path (to the shaped-glyph or
  raster Unicode pipeline) instead of being degraded to a replacement
  character. }
procedure TExportCaptureTests.Test_NonAnsiText_Rupee_NotSentThroughAnsiPath;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Pdf: string;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Txt := TReportTextObject.Create;
  Txt.Name := 'txtRupee';
  Txt.Bounds := Rect(20, 20, 400, 50);
  Txt.Text := 'Price: ' + #$20B9 + ' 100';
  Band.Children.Add(Txt);
  Model.Objects.Add(Band);

  Doc := TReportExportDocument.Create;
  Engine := TReportEngine.Create(Model, DS, nil, nil);
  try
    Engine.ExportDocument := Doc;
    Engine.Prepare;

    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, '%%EOF', 'vector PDF must be complete');
    // The line contains a non-cp1252 character, so no ANSI Tj literal may be
    // produced for it at all (in particular not 'Price: ?').
    Assert.IsTrue(Pos('(Price:', Pdf) = 0,
      'non-ANSI line must not be emitted through the ANSI Helvetica path');
    // The shaped-glyph path (embedded Type0 font) or the raster fallback must
    // have handled the run.
    Assert.IsTrue(ContainsText(Pdf, '/Type0') or ContainsText(Pdf, ' Do'#10),
      'non-ANSI text must use the shaped/raster Unicode pipeline');
  finally
    Engine.Free;
    Doc.Free;
    Model.Free;
    DS.Free;
  end;
end;


{ ===== Single-line vertical alignment (Phase 4I-10) ===== }

function CollectTextCommands(ADoc: TReportExportDocument): TArray<TReportExportTextCommand>;
var
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
begin
  SetLength(Result, 0);
  for Page in ADoc.Pages do
    for Cmd in Page.Commands do
      if Cmd is TReportExportTextCommand then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := TReportExportTextCommand(Cmd);
      end;
end;

{ Extracts the Y component of the first "x y Td" text-position operator,
  which is the baseline Y in PDF coordinates (page flipped).  Kept for the
  Helvetica fallback path; DP-30 shaped text uses Tm instead (TmBaselineY). }
function TdBaselineY(const APdf: string): Double;
var
  P: Integer;
  Tail: string;
  Tokens: TArray<string>;
begin
  Result := -1;
  P := Pos(' Td', APdf);
  if P <= 0 then Exit;
  Tail := Trim(Copy(APdf, 1, P - 1));
  Tokens := Tail.Split([' ']);
  if Length(Tokens) >= 2 then
    Result := StrToFloat(StringReplace(Tokens[High(Tokens)], ',', '.', [rfReplaceAll]), FormatSettings);
end;

{ DP-30 / M-14: extracts the Y component of the first "1 0 0 1 x y Tm"
  glyph placement emitted by the embedded-font pipeline - the baseline Y in
  PDF coordinates (page flipped). }
function TmBaselineY(const APdf: string): Double;
var
  P: Integer;
  Tail: string;
  Tokens: TArray<string>;
begin
  Result := -1;
  P := Pos(' Tm', APdf);
  if P <= 0 then Exit;
  Tail := Trim(Copy(APdf, 1, P - 1));
  Tokens := Tail.Split([' ']);
  if Length(Tokens) >= 2 then
    Result := StrToFloat(StringReplace(Tokens[High(Tokens)], ',', '.', [rfReplaceAll]), FormatSettings);
end;

procedure TExportCaptureTests.Test_TextVAlign_Top_Captured;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Txts: TArray<TReportExportTextCommand>;
begin
  Engine := BuildTextEngine(taAlignTop, False, Doc, Model, DS);
  try
    Engine.Prepare;
    Txts := CollectTextCommands(Doc);
    Assert.IsTrue(Length(Txts) = 1, Format('text commands=%d', [Length(Txts)]));
    Assert.IsTrue(Txts[0].VAlign = taAlignTop, 'top VAlign not captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_TextVAlign_Center_Captured;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Txts: TArray<TReportExportTextCommand>;
begin
  Engine := BuildTextEngine(taVerticalCenter, False, Doc, Model, DS);
  try
    Engine.Prepare;
    Txts := CollectTextCommands(Doc);
    Assert.IsTrue(Length(Txts) = 1, Format('text commands=%d', [Length(Txts)]));
    Assert.IsTrue(Txts[0].VAlign = taVerticalCenter, 'center VAlign not captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_TextVAlign_Bottom_Captured;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Txts: TArray<TReportExportTextCommand>;
begin
  Engine := BuildTextEngine(taAlignBottom, False, Doc, Model, DS);
  try
    Engine.Prepare;
    Txts := CollectTextCommands(Doc);
    Assert.IsTrue(Length(Txts) = 1, Format('text commands=%d', [Length(Txts)]));
    Assert.IsTrue(Txts[0].VAlign = taAlignBottom, 'bottom VAlign not captured');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_TextVAlign_VectorPDF_Distinct;

  function DoExport(const AVAlign: TVerticalAlignment): string;
  var
    Doc: TReportExportDocument;
    Engine: TReportEngine;
    Model: TReportModel;
    DS: TClientDataSet;
    Ms: TBytesStream;
    I: Integer;
  begin
    Engine := BuildTextEngine(AVAlign, False, Doc, Model, DS);
    try
      Engine.Prepare;
      Ms := TBytesStream.Create;
      try
        TReportVectorPDFExporter.ExportDocument(Doc, Ms);
        Result := PdfExpandedText(Copy(Ms.Bytes, 0, Ms.Size));
      finally
        Ms.Free;
      end;
    finally
      Doc.Free;
      Engine.Free;
      Model.Free;
      DS.Free;
    end;
  end;

var
  PdfTop, PdfCenter, PdfBottom: string;
  YTop, YCenter, YBottom: Double;
begin
  PdfTop    := DoExport(taAlignTop);
  PdfCenter := DoExport(taVerticalCenter);
  PdfBottom := DoExport(taAlignBottom);

  Assert.Contains(PdfTop, ' Tm', 'top PDF missing Tm');
  Assert.Contains(PdfCenter, ' Tm', 'center PDF missing Tm');
  Assert.Contains(PdfBottom, ' Tm', 'bottom PDF missing Tm');

  YTop    := TmBaselineY(PdfTop);
  YCenter := TmBaselineY(PdfCenter);
  YBottom := TmBaselineY(PdfBottom);

  // PDF Y is flipped (page height - logical).  top (smallest logical) is
  // the largest PDF Y; bottom (largest logical) is the smallest.
  Assert.IsTrue(YTop > YCenter, Format('top=%g <= center=%g', [YTop, YCenter]));
  Assert.IsTrue(YCenter > YBottom, Format('center=%g <= bottom=%g', [YCenter, YBottom]));
  // Baseline stays within a plausible page range.
  Assert.IsTrue((YTop < 5000) and (YBottom > -500),
    Format('baselines out of range top=%g bottom=%g', [YTop, YBottom]));
end;

{ ===== Phase 4I-12: Memo rich-text HTML export ===== }

function BuildMemoEngine(const AText: string; AAllowHTML: Boolean;
  out ADoc: TReportExportDocument;
  out AModel: TReportModel;
  out ADS: TClientDataSet): TReportEngine;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  DS: TClientDataSet;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  Memo := TReportMemoObject.Create;
  Memo.Name := 'memo1';
  Memo.Text := AText;
  Memo.AllowHTML := AAllowHTML;
  Memo.Bounds := Rect(10, 10, 300, 80);
  Memo.WordWrap := True;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Band.Children.Add(Memo);
  Model.Objects.Add(Band);

  ADoc := TReportExportDocument.Create;
  Result := TReportEngine.Create(Model, DS, nil, nil);
  Result.ExportDocument := ADoc;
  AModel := Model;
  ADS := DS;
end;

function ExportToHTML(ADoc: TReportExportDocument): string;
var
  Ms: TStringStream;
begin
  Ms := TStringStream.Create('', TEncoding.UTF8);
  try
    TReportHTMLExporter.ExportDocument(ADoc, Ms);
    Result := Ms.DataString;
  finally
    Ms.Free;
  end;
end;

function ExportToPDF(ADoc: TReportExportDocument): string;
var
  Ms: TBytesStream;
  I: Integer;
begin
  Ms := TBytesStream.Create;
  try
    TReportVectorPDFExporter.ExportDocument(ADoc, Ms);
    Result := PdfExpandedText(Copy(Ms.Bytes, 0, Ms.Size));
  finally
    Ms.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_AllowHTML_True_CapturesRuns;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  TextCmds: TArray<TReportExportTextCommand>;
  FoundRuns: Boolean;
  Run: TReportExportTextRun;
begin
  Engine := BuildMemoEngine('<b>Bold</b>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    TextCmds := CollectTextCommands(Doc);
    Assert.IsTrue(Length(TextCmds) = 1, Format('text commands=%d', [Length(TextCmds)]));
    FoundRuns := False;
    for Run in TextCmds[0].Runs do
    begin
      if ContainsText(Run.Text, 'Bold') then
      begin
        FoundRuns := True;
        Assert.IsTrue(fsBold in Run.FontStyle, 'Bold run must have fsBold');
      end;
    end;
    Assert.IsTrue(FoundRuns, 'Expected to find bold run in captured runs');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_AllowHTML_False_NoRuns;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  TextCmds: TArray<TReportExportTextCommand>;
begin
  Engine := BuildMemoEngine('Plain text', False, Doc, Model, DS);
  try
    Engine.Prepare;
    TextCmds := CollectTextCommands(Doc);
    Assert.IsTrue(Length(TextCmds) = 1, Format('text commands=%d', [Length(TextCmds)]));
    Assert.IsTrue(Length(TextCmds[0].Runs) = 0,
      'AllowHTML=False must not produce runs');
    Assert.Contains(TextCmds[0].Text, 'Plain text');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_Bold_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<b>Bold text</b>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'font-weight:bold');
    Assert.Contains(HTML, 'Bold text');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_Italic_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<i>Italic text</i>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'font-style:italic');
    Assert.Contains(HTML, 'Italic text');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_Underline_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<u>Underlined</u>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'text-decoration:underline');
    Assert.Contains(HTML, 'Underlined');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_FontColor_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<font color="#FF0000">Red</font>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'color:#ff0000');
    Assert.Contains(HTML, 'Red');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_FontFace_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<font face="Courier">Courier</font>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'font-family:''Courier''');
    Assert.Contains(HTML, 'Courier');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_FontSize_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<font size="18">Big</font>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'font-size:18pt');
    Assert.Contains(HTML, 'Big');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_MultipleRuns_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine(
    'Normal <b>Bold</b> <i>Italic</i> <u>Under</u>',
    True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'Normal');
    Assert.Contains(HTML, 'font-weight:bold');
    Assert.Contains(HTML, 'Bold');
    Assert.Contains(HTML, 'font-style:italic');
    Assert.Contains(HTML, 'Italic');
    Assert.Contains(HTML, 'text-decoration:underline');
    Assert.Contains(HTML, 'Under');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_LineBreaks_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('Line1'#13#10'Line2'#10'Line3', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'Line1');
    Assert.Contains(HTML, '<br>');
    Assert.Contains(HTML, 'Line2');
    Assert.Contains(HTML, 'Line3');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_Escaping_SpecialChars;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<>&"''', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, '&amp;');
    Assert.Contains(HTML, '&quot;');
    Assert.Contains(HTML, '&#39;');
    Assert.IsFalse(ContainsText(HTML, '<>&"'''),
      'raw special characters must not appear in HTML');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_Escaping_ScriptInjection;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<script>alert(1)</script>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.IsFalse(ContainsText(HTML, '<script>'),
      'script tag must not appear as executable markup');
    Assert.Contains(HTML, 'alert(1)');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_HTML_HostileFontName_Escaped;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  HTML: string;
begin
  Engine := BuildMemoEngine('<font face="Arial&B">Test</font>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'Test');
    Assert.IsFalse(ContainsText(HTML, '<font'),
      'raw font tag must not appear');
    Assert.Contains(HTML, 'Arial&amp;B');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_NonMemoText_NoRuns_PlainHTML;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  TextCmds: TArray<TReportExportTextCommand>;
  HTML: string;
begin
  Engine := BuildTextEngine(taAlignTop, False, Doc, Model, DS);
  try
    Engine.Prepare;
    TextCmds := CollectTextCommands(Doc);
    Assert.IsTrue(Length(TextCmds) = 1, Format('text commands=%d', [Length(TextCmds)]));
    Assert.IsTrue(Length(TextCmds[0].Runs) = 0,
      'non-memo text must not produce runs');
    HTML := ExportToHTML(Doc);
    Assert.Contains(HTML, 'Phase 4I-10 vertical alignment');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

// Report 43 fixture uses btReportSummary which requires processed data rows;
// the fixture itself carries no dataset, so rendering is empty in this harness.
// Skipping Report 43 integration test for now; focused memo-export tests cover
// the same formatting paths.

{ ===== Phase 4I-13: Memo rich-text VectorPDF export ===== }

procedure TExportCaptureTests.Test_Memo_VectorPDF_Bold_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildMemoEngine('<b>Bold text</b>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, 'BT');
    Assert.Contains(Pdf, 'Tf');
    Assert.Contains(Pdf, 'Tm');
    // DP-30 / M-14: rich ANSI runs embed the report font now; bold maps to
    // a "-Bold" embedded face and the literal text no longer appears.
    Assert.Contains(Pdf, '-Bold');
    Assert.Contains(Pdf, '/ToUnicode');
    Assert.IsFalse(ContainsText(Pdf, 'Bold text'),
      'bold run must be drawn as glyphs, not as an ANSI literal');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_VectorPDF_Italic_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildMemoEngine('<i>Italic text</i>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, 'BT');
    Assert.Contains(Pdf, 'Tf');
    Assert.Contains(Pdf, 'Tm');
    // DP-30 / M-14: italic maps to a "-Italic" embedded face; no literal.
    Assert.Contains(Pdf, '-Italic');
    Assert.Contains(Pdf, '/ToUnicode');
    Assert.IsFalse(ContainsText(Pdf, 'Italic text'),
      'italic run must be drawn as glyphs, not as an ANSI literal');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_VectorPDF_Underline_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildMemoEngine('<u>Underlined</u>', True, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, 'BT');
    Assert.Contains(Pdf, 'Tm');
    Assert.Contains(Pdf, '/ToUnicode');
    Assert.IsFalse(ContainsText(Pdf, 'Underlined'),
      'underlined run must be drawn as glyphs, not as an ANSI literal');
    Assert.Contains(Pdf, ' RG');
    Assert.Contains(Pdf, ' w');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_VectorPDF_MultipleRuns_Rendered;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildMemoEngine(
    'Normal <b>Bold</b> <i>Italic</i> <u>Under</u>',
    True, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    // DP-30 / M-14: every ANSI run embeds the report font; bold/italic runs
    // produce their own embedded faces; no literals remain.
    Assert.Contains(Pdf, '/UF');
    Assert.Contains(Pdf, 'Tm');
    Assert.Contains(Pdf, '-Bold');
    Assert.Contains(Pdf, '-Italic');
    Assert.IsFalse(ContainsText(Pdf, 'Normal'),
      'plain run must be drawn as glyphs, not as an ANSI literal');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

function BuildUnicodeMemoEngine(const AText: string; AAllowHTML: Boolean;
  out ADoc: TReportExportDocument;
  out AModel: TReportModel;
  out ADS: TClientDataSet): TReportEngine;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  DS: TClientDataSet;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;

  Memo := TReportMemoObject.Create;
  Memo.Name := 'memo1';
  Memo.Text := AText;
  Memo.AllowHTML := AAllowHTML;
  Memo.Bounds := Rect(10, 10, 300, 80);
  Memo.WordWrap := True;
  Memo.Font.Name := 'Arial';

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 400;
  Band.Children.Add(Memo);
  Model.Objects.Add(Band);

  ADoc := TReportExportDocument.Create;
  Result := TReportEngine.Create(Model, DS, nil, nil);
  Result.ExportDocument := ADoc;
  AModel := Model;
  ADS := DS;
end;

{ ===== Phase 4I-14: VectorPDF Unicode rich-text fallback ===== }

procedure TExportCaptureTests.Test_Memo_VectorPDF_UnicodeRich_RTLFallback;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildUnicodeMemoEngine(#$0645#$0631#$062D#$0628#$0627, True, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, '/Im1 Do', 'RTL rich text must fallback to image XObject');
    Assert.Contains(Pdf, 'cm' + #10, 'fallback image must have transformation matrix');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_VectorPDF_UnicodeRich_MixedRunsWithFallback;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildUnicodeMemoEngine('A <b>' + #$0645#$0631#$062D#$0628#$0627 + '</b> B', True, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    Assert.Contains(Pdf, 'A', 'pre-fallback text must survive');
    Assert.Contains(Pdf, '/Im1 Do', 'fallback image must be present between runs');
    Assert.Contains(Pdf, 'B', 'post-fallback text must survive');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Memo_AllowHTML_False_NoRichPath;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Model: TReportModel;
  DS: TClientDataSet;
  Pdf: string;
begin
  Engine := BuildMemoEngine('Plain text', False, Doc, Model, DS);
  try
    Engine.Prepare;
    Pdf := ExportToPDF(Doc);
    // DP-30 / M-14: plain ANSI memo text embeds the report font now.
    Assert.Contains(Pdf, '/UF');
    Assert.Contains(Pdf, 'Tm');
    Assert.IsFalse(ContainsText(Pdf, '(Plain text)'),
      'the memo text must not be drawn as an ANSI literal any more');
    Assert.IsFalse(ContainsText(Pdf, '/Im'), 'AllowHTML=False must not activate rich-run fallback');
  finally
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TExportCaptureTests.Test_Corpus_MemoHtml_LoadsAndExportsContent;
var
  Path: string;
  DS: TClientDataSet;
  Model: TReportModel;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Ms: TBytesStream;
  Pdf: AnsiString;
  Cmd: TReportExportCommand;
  HasRich: Boolean;
begin
  Path := TPath.Combine(GetCurrentDir, 'reports\43_memo_html.vrt');
  Assert.IsTrue(FileExists(Path), 'corpus fixture missing: ' + Path);

  DS := BuildDataSet;
  Model := TReportSerializer.LoadFromFile(Path);
  try
    Assert.IsTrue(Model.Objects.Count >= 1,
      '43_memo_html must load objects; a legacy top-level "Bands" block is ignored');

    Doc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DS, nil, nil);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;

      Assert.IsTrue(Doc.Pages.Count = 1, 'expected a single page');
      Assert.IsTrue(Doc.Pages[0].Commands.Count >= 1,
        'AllowHTML memo must capture at least one command (was blank with the legacy fixture)');

      HasRich := False;
      for Cmd in Doc.Pages[0].Commands do
        if (Cmd is TReportExportTextCommand) and
           (Length(TReportExportTextCommand(Cmd).Runs) > 0) then
          HasRich := True;
      Assert.IsTrue(HasRich, 'AllowHTML memo must capture rich runs');

      Ms := TBytesStream.Create;
      try
        TReportVectorPDFExporter.ExportDocument(Doc, Ms);
        Pdf := PdfExpandedAnsi(Copy(Ms.Bytes, 0, Ms.Size));
      finally
        Ms.Free;
      end;

      Assert.IsTrue(Pos('Normal text', string(Pdf)) = 0,
        'DP-30 / M-14: memo text is embedded as glyphs, not ANSI literals');
      Assert.IsTrue(Pos('/ToUnicode', string(Pdf)) > 0,
        'Vector PDF must keep the memo text extractable via the ToUnicode map');
    finally
      Engine.Free;
      Doc.Free;
    end;
  finally
    Model.Free;
    DS.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TExportCaptureTests);

end.
