unit Test.Vittix.Report.Component;

{
  Phase 4G-3: component-level engine configuration tests.

  TVittixReport.CreateEngine is the single engine-construction path used by
  Execute / Print / Export*.  These tests verify the wiring (parameters,
  two-pass flag, print events) without running a render pass, so they stay
  independent of datasets, GDI and the preview UI.
}

interface

uses
  DUnitX.TestFramework,
  Vittix.Report.Context,
  Vittix.Report.Objects,
  Vittix.Report.Component;

type
  [TestFixture]
  TReportComponentTests = class
  private
    FBeforeObjectCalls: Integer;
    FLargeReportCalls: Integer;
    FLargeReportPages: Integer;
    FLargeReportContinue: Boolean;
    FEventUdsIndex: Integer;
    procedure EventUdsFirst(Sender: TObject);
    procedure EventUdsNext(Sender: TObject);
    procedure EventUdsEof(Sender: TObject; var AEof: Boolean);
    procedure EventUdsGetValue(Sender: TObject; const AFieldName: string;
      var AValue: Variant);
    procedure BeforeObjectHandler(Sender: TObject; AEngine: TObject;
      AObject: TReportObject; const Context: TExpressionContext;
      var ACanPrint: Boolean);
    procedure LargeReportHandler(Sender: TObject; APageCount: Integer;
      var AContinue: Boolean);
    procedure RaiseOnBeforeObjectHandler(Sender: TObject; AEngine: TObject;
      AObject: TReportObject; const Context: TExpressionContext;
      var ACanPrint: Boolean);
  public
    [Test] procedure Test_CreateEngine_WiresParameters;
    [Test] procedure Test_CreateEngine_WiresTwoPassRendering;
    [Test] procedure Test_CreateEngine_WiresPrintEvents;
    [Test] procedure Test_CreateEngine_NoDatasets_NoException;
    [Test] procedure Test_RendererPath_PropagatesTwoPassAndParameters;

    { Vector PDF migration (C-4a): ExportToPDF is the default native Vector PDF
      export; the printer-based implementation is preserved as
      ExportToPrinterPDF (compatibility). }
    [Test] procedure Test_ExportToPDF_RoutesToVectorExporter;
    [Test] procedure Test_ExportToPDF_ProducesValidPdfWithText;
    [Test] procedure Test_ExportToPDF_IndicFixture_EmbedsType0Font;
    [Test] procedure Test_ExportToPDF_RichMemoFixture_ContainsText;
    [Test] procedure Test_PrinterExporter_PreservedAsCompatibilityPath;

    { Source-level guard: the Preview window's default "Export PDF" action must
      stay on the Vector PDF writer. }
    [Test] procedure Test_PreviewDefaultExport_UsesVectorPdfOnly;

    { PDF saving: the renderer must carry an export document so the preview
      can save a Vector PDF without re-running the engine, and the user-facing
      sources must not retain a Simple MAPI path. }
    [Test] procedure Test_Renderer_ExportDocument_CapturesVectorCommands;
    [Test] procedure Test_UserFacingPdfSave_NoSimpleMapi;

    { Large-report gating (Issue 1): CheckLargeReport fires OnLargeReport
      above LargeReportThreshold and aborts cleanly when AContinue = False. }
    [Test] procedure Test_LargeReport_FiresAboveThreshold;
    [Test] procedure Test_LargeReport_DoesNotFireAtOrBelowThreshold;
    [Test] procedure Test_LargeReport_ThresholdZeroDisablesCheck;
    [Test] procedure Test_LargeReport_Abort_AbortsExportEntryPoints;
    [Test] procedure Test_LargeReport_Abort_ExecuteAndPrint;

    { UserDataSet cursor protection (Issue 2): TVittixUserDataSet wrapping a
      TDataSet without custom navigation events must preserve cursor and
      balance DisableControls/EnableControls. }
    [Test] procedure Test_UserDataSet_DataSet_RestoresCursorAfterExport;
    [Test] procedure Test_UserDataSet_DataSet_ControlsDisabledBalancedOnSuccessAndException;
    [Test] procedure Test_UserDataSet_DataSet_SuppressesDataLinkScrollEvents;

    { Named-dataset lookup (Issue 3): case-insensitive lookup and fallback
      diagnostics counter. }
    [Test] procedure Test_NamedDataSets_CaseInsensitive_MasterAndDetailBands;
    [Test] procedure Test_NamedDataSets_FallbackCounter_IncrementsOnlyOnGenuineMiss;

    { Preview Fit Page (Issue 4): MethodAddress('FitPage') is nil because
      FitPage is public, not published; Component.pas must call Preview.FitPage
      directly without InvokePreviewAction or duplicate BtnFitWidth.OnClick. }
    [Test] procedure Test_Preview_FitPage_MethodAddressIsNil_And_ComponentUsesDirectCall;

    { ExportToText event-only UserDataSet (Issue 5): proves ExportToText
      produces empty master rows for event-only TVittixUserDataSet. }
    [Test] procedure Test_ExportToText_EventOnlyUserDataSet_RendersRows;
  end;

{
  Standard Delphi test idiom: a descendant exposing protected members so the
  Execute/Print renderer-configuration seam can be exercised without adding
  public API to the component.
}
type
  TVittixReportAccess = class(TVittixReport);

implementation

uses
  Test.Vittix.Report.PdfHelpers,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.IOUtils,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vcl.Graphics,
  Vcl.Forms,
  Vcl.Controls,
  Vittix.Report.Engine,
  Vittix.Report.UserDataSet,
  Vittix.Report.TraversalDiagnostics,
  Vittix.Report.Preview,
  Vittix.Report.Renderer,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Serializer,
  Vittix.Report.Interfaces,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.Export.PDF;

procedure TReportComponentTests.BeforeObjectHandler(Sender: TObject;
  AEngine: TObject; AObject: TReportObject; const Context: TExpressionContext;
  var ACanPrint: Boolean);
begin
  Inc(FBeforeObjectCalls);
end;

procedure TReportComponentTests.Test_CreateEngine_WiresParameters;
var
  Rpt   : TVittixReport;
  Model : TReportModel;
  Engine: TReportEngine;
begin
  Rpt := TVittixReport.Create(nil);
  try
    Rpt.Parameters.Text := 'Company=Acme';
    Model := Rpt.GetModel;
    try
      Engine := Rpt.CreateEngine(Model);
      try
        Assert.AreEqual('Company=Acme', Engine.Parameters.Text.Trim);
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    Rpt.Free;
  end;
end;

procedure TReportComponentTests.Test_CreateEngine_WiresTwoPassRendering;
var
  Rpt   : TVittixReport;
  Model : TReportModel;
  Engine: TReportEngine;
begin
  Rpt := TVittixReport.Create(nil);
  try
    Rpt.TwoPassRendering := False;
    Model := Rpt.GetModel;
    try
      Engine := Rpt.CreateEngine(Model);
      try
        Assert.IsFalse(Engine.TwoPassRendering);
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    Rpt.Free;
  end;
end;

procedure TReportComponentTests.Test_CreateEngine_WiresPrintEvents;
var
  Rpt   : TVittixReport;
  Model : TReportModel;
  Engine: TReportEngine;
begin
  Rpt := TVittixReport.Create(nil);
  try
    Rpt.OnBeforeObject := BeforeObjectHandler;
    Model := Rpt.GetModel;
    try
      Engine := Rpt.CreateEngine(Model);
      try
        // The engine must carry the component's handler, not its own default.
        Assert.IsTrue(
          (TMethod(Engine.OnBeforeObject).Code = TMethod(Rpt.OnBeforeObject).Code) and
          (TMethod(Engine.OnBeforeObject).Data = TMethod(Rpt.OnBeforeObject).Data),
          'OnBeforeObject was not relayed to the engine');
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    Rpt.Free;
  end;
end;

procedure TReportComponentTests.Test_CreateEngine_NoDatasets_NoException;
var
  Rpt   : TVittixReport;
  Model : TReportModel;
  Engine: TReportEngine;
begin
  Rpt := TVittixReport.Create(nil);
  try
    Model := Rpt.GetModel;
    try
      Engine := Rpt.CreateEngine(Model);
      try
        Assert.IsNotNull(Engine);
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    Rpt.Free;
  end;
end;

procedure TReportComponentTests.Test_RendererPath_PropagatesTwoPassAndParameters;
{
  Regression test for the Phase 4G-3 pre-commit audit finding: Execute and
  Print configure the renderer through TVittixReport.ConfigureRenderer, and
  TReportRenderer.Render overwrites the engine's TwoPassRendering from the
  renderer's own flag.  If the component's setting stops being mirrored onto
  the renderer, this test fails — CreateEngine alone was already correct, so
  the seam under test here is the renderer-configuration step itself.
}
var
  Rpt: TVittixReport;
  R  : TReportRenderer;
begin
  Rpt := TVittixReport.Create(nil);
  try
    Rpt.Parameters.Text := 'Company=Acme';

    // Component says two-pass OFF — the renderer must end up OFF too.
    Rpt.TwoPassRendering := False;
    R := TReportRenderer.Create;
    try
      TVittixReportAccess(Rpt).ConfigureRenderer(R);
      Assert.IsFalse(R.TwoPassRendering,
        'Renderer.TwoPassRendering was not set from the component');
      Assert.AreEqual('Company=Acme', R.Parameters.Text.Trim,
        'Renderer.Parameters was not set from the component');
    finally
      R.Free;
    end;

    // Default/True case must keep working as well.
    Rpt.TwoPassRendering := True;
    R := TReportRenderer.Create;
    try
      TVittixReportAccess(Rpt).ConfigureRenderer(R);
      Assert.IsTrue(R.TwoPassRendering);
    finally
      R.Free;
    end;
  finally
    Rpt.Free;
  end;
end;

{ ===================== Vector PDF migration (C-4a) ===================== }

{ A minimal report with a literal-text title band, so it renders without any
  data-bound objects. }
function BuildTinyReportJSON: string;
var
  Model: TReportModel;
  Band : TReportBand;
  Txt  : TReportTextObject;
begin
  Model := TReportModel.Create;
  try
    Model.Title := 'Migration Test';
    Band := TReportBand.Create;
    Band.BandType := btReportTitle;
    Band.Height := 60;
    Txt := TReportTextObject.Create;
    Txt.Text := 'Vector PDF default export';
    Txt.Bounds := Rect(20, 10, 400, 40);
    Band.Children.Add(Txt);
    Model.Objects.Add(Band);
    Result := TReportSerializer.SaveToJSON(Model);
  finally
    Model.Free;
  end;
end;

function MakeReport(const AJSON: string): TVittixReport;
var
  DS: TClientDataSet;
  Src: TDataSource;
begin
  Result := TVittixReport.Create(nil);
  DS := TClientDataSet.Create(Result);
  DS.FieldDefs.Add('Name', ftString, 20);
  DS.CreateDataSet;
  DS.AppendRecord(['row1']);
  DS.First;
  Src := TDataSource.Create(Result);
  Src.DataSet := DS;
  Result.DataSource := Src;
  Result.ReportJSON := AJSON;
end;

function ReadFileBytes(const APath: string): TBytes;
begin
  Result := TFile.ReadAllBytes(APath);
end;

function StartsWithPdfHeader(const ABytes: TBytes): Boolean;
begin
  Result := (Length(ABytes) >= 5) and (ABytes[0] = Ord('%')) and
    (ABytes[1] = Ord('P')) and (ABytes[2] = Ord('D')) and
    (ABytes[3] = Ord('F')) and (ABytes[4] = Ord('-'));
end;

function BytesToAnsi(const ABytes: TBytes): AnsiString;
begin
  SetLength(Result, Length(ABytes));
  if Length(ABytes) > 0 then
    Move(ABytes[0], Result[1], Length(ABytes));
end;

procedure TReportComponentTests.Test_ExportToPDF_RoutesToVectorExporter;
var
  Rpt: TVittixReport;
  DefaultFile, VectorFile: string;
  DefaultBytes, VectorBytes: TBytes;
begin
  DefaultFile := TPath.Combine(TPath.GetTempPath, 'vittix_mig_default.pdf');
  VectorFile  := TPath.Combine(TPath.GetTempPath, 'vittix_mig_vector.pdf');
  Rpt := MakeReport(BuildTinyReportJSON);
  try
    Rpt.ExportToPDF(DefaultFile);
    Rpt.ExportToVectorPDF(VectorFile);

    DefaultBytes := ReadFileBytes(DefaultFile);
    VectorBytes  := ReadFileBytes(VectorFile);

    Assert.IsTrue(StartsWithPdfHeader(DefaultBytes), 'ExportToPDF must write a PDF');
    Assert.IsTrue(Length(DefaultBytes) > 200, 'exported PDF is implausibly small');
    Assert.AreEqual(Length(VectorBytes), Length(DefaultBytes),
      'ExportToPDF must route to the same writer as ExportToVectorPDF');
    Assert.IsTrue(CompareMem(VectorBytes, DefaultBytes, Length(DefaultBytes)),
      'ExportToPDF output must be byte-identical to ExportToVectorPDF output');
  finally
    Rpt.Free;
    if FileExists(DefaultFile) then TFile.Delete(DefaultFile);
    if FileExists(VectorFile) then TFile.Delete(VectorFile);
  end;
end;

procedure TReportComponentTests.Test_ExportToPDF_ProducesValidPdfWithText;
var
  Rpt: TVittixReport;
  FileName: string;
  Pdf: AnsiString;
begin
  FileName := TPath.Combine(TPath.GetTempPath, 'vittix_mig_text.pdf');
  Rpt := MakeReport(BuildTinyReportJSON);
  try
    Rpt.ExportToPDF(FileName);
    Pdf := PdfExpandedAnsi(ReadFileBytes(FileName));
    // DP-30 / M-14: the title renders through the embedded-font pipeline
    // now; verify through the embedded font + its ToUnicode map, and ensure
    // it is no longer emitted as a Helvetica literal.
    Assert.IsTrue(Pos('%%EOF', string(Pdf)) > 0, 'PDF must be terminated');
    Assert.IsTrue(Pos('/Type0', string(Pdf)) > 0,
      'the title must render through the embedded font');
    Assert.IsTrue(Pos('/ToUnicode', string(Pdf)) > 0,
      'title text must remain extractable');
    Assert.IsTrue(Pos('Vector PDF default export', string(Pdf)) = 0,
      'the title must not be drawn as an ANSI Helvetica literal');
  finally
    Rpt.Free;
    if FileExists(FileName) then TFile.Delete(FileName);
  end;
end;

procedure TReportComponentTests.Test_ExportToPDF_IndicFixture_EmbedsType0Font;
var
  Rpt: TVittixReport;
  Fixture, FileName: string;
  Pdf: AnsiString;
begin
  Fixture := TPath.Combine(GetCurrentDir, 'tests\indic_hindi.vrt');
  Assert.IsTrue(FileExists(Fixture), 'Indic fixture missing: ' + Fixture);
  FileName := TPath.Combine(TPath.GetTempPath, 'vittix_mig_indic.pdf');

  Rpt := MakeReport(TFile.ReadAllText(Fixture));
  try
    Rpt.ExportToPDF(FileName);
    Pdf := PdfExpandedAnsi(ReadFileBytes(FileName));
    Assert.IsTrue(Pos('/Type0', string(Pdf)) > 0,
      'Indic report must export an embedded Type0 font through the default path');
    Assert.IsTrue(Pos('/FontFile2', string(Pdf)) > 0, 'expected an embedded font file');
  finally
    Rpt.Free;
    if FileExists(FileName) then TFile.Delete(FileName);
  end;
end;

procedure TReportComponentTests.Test_ExportToPDF_RichMemoFixture_ContainsText;
var
  Rpt: TVittixReport;
  Fixture, FileName: string;
  Pdf: AnsiString;
begin
  Fixture := TPath.Combine(GetCurrentDir, 'reports\43_memo_html.vrt');
  Assert.IsTrue(FileExists(Fixture), 'rich memo fixture missing: ' + Fixture);
  FileName := TPath.Combine(TPath.GetTempPath, 'vittix_mig_memo.pdf');

  Rpt := MakeReport(TFile.ReadAllText(Fixture));
  try
    Rpt.ExportToPDF(FileName);
    Pdf := PdfExpandedAnsi(ReadFileBytes(FileName));
    // DP-30 / M-14: rich ANSI segments now embed the report font as well;
    // the literal-text check becomes an embedded-pipeline check.
    Assert.IsTrue(Pos('/Type0', string(Pdf)) > 0,
      'rich memo fixture must export its text through the embedded font pipeline');
    Assert.IsTrue(Pos('Normal text', string(Pdf)) = 0,
      'rich segments must not be drawn as ANSI Helvetica literals');
  finally
    Rpt.Free;
    if FileExists(FileName) then TFile.Delete(FileName);
  end;
end;

procedure TReportComponentTests.Test_PrinterExporter_PreservedAsCompatibilityPath;
var
  Exporter: IReportExporter;
begin
  { The printer implementation must remain reachable and unchanged.  Its
    ExportPages needs the "Microsoft Print to PDF" device (and may show a
    save dialog), so the actual print is deliberately NOT exercised here -
    only the preserved public surface is asserted. }
  Exporter := TReportPDFExporter.Create;
  Assert.AreEqual('PDF Document', Exporter.FormatName);
  Assert.AreEqual('pdf', Exporter.DefaultExtension);
end;

procedure TReportComponentTests.Test_PreviewDefaultExport_UsesVectorPdfOnly;
var
  Path, Src: string;
begin
  { Frm.Preview.pas belongs to the designer project, which the test project does
    not link, so the smallest appropriate coverage is a source-level guard: it
    fails if the printer exporter is reintroduced on the Preview default path. }
  Path := TPath.Combine(GetCurrentDir, 'vittixdesigner\Frm.Preview.pas');
  Assert.IsTrue(FileExists(Path), 'Preview unit not found: ' + Path);
  Src := TFile.ReadAllText(Path);
  { The save call itself lives in the preview's export helper unit. }
  Src := Src + TFile.ReadAllText(
    TPath.Combine(GetCurrentDir, 'vittixdesigner\Frm.Preview.ExportHelpers.pas'));

  Assert.IsTrue(Pos('TReportVectorPDFExporter', Src) > 0,
    'The preview must export PDF through the Vector PDF writer');
  Assert.IsFalse(Pos('TReportPDFExporter', Src) > 0,
    'The preview must not reference the printer exporter (its default export must be Vector PDF)');
end;

procedure TReportComponentTests.Test_Renderer_ExportDocument_CapturesVectorCommands;
var
  Rpt: TVittixReport;
  R  : TReportRenderer;
  Model: TReportModel;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Ms: TBytesStream;
begin
  { The e-mail attachment path relies on the renderer carrying an export
    document: Render() frees the engine internally, so a document captured
    during Render is the only way to produce a Vector PDF afterwards. }
  Rpt := MakeReport(BuildTinyReportJSON);
  Model := nil;
  Doc := nil;
  R := nil;
  try
    Model := TReportSerializer.LoadFromJSON(BuildTinyReportJSON);
    Doc := TReportExportDocument.Create;
    R := TReportRenderer.Create;
    try
      R.ExportDocument := Doc;

      Engine := TVittixReportAccess(Rpt).CreateEngine(Model);
      try
        R.Render(Engine, Model.PageSettings.PageWidth, Model.PageSettings.PageHeight);
      finally
        Engine.Free;
      end;

      Assert.IsTrue(Doc.Pages.Count >= 1,
        'Renderer must capture the assigned export document during Render');
      Assert.IsTrue(Doc.Pages[0].Commands.Count >= 1,
        'captured export page must contain commands');

      // The captured document must be usable for Vector PDF without a printer.
      Ms := TBytesStream.Create;
      try
        TReportVectorPDFExporter.ExportDocument(Doc, Ms);
        Assert.IsTrue(Ms.Size > 200, 'captured document must export a Vector PDF');
      finally
        Ms.Free;
      end;
    finally
      R.Free;
      Doc.Free;
      Model.Free;
    end;
  finally
    Rpt.Free;
  end;
end;

procedure TReportComponentTests.Test_UserFacingPdfSave_NoSimpleMapi;
var
  Src: string;
begin
  { The designer forms are not linked into the test project, so these are
    source-level guards that every user-facing preview/save path uses the
    captured Vector PDF document and no Simple MAPI entry point remains. }
  Src := TFile.ReadAllText(TPath.Combine(GetCurrentDir, 'vittixdesigner\Frm.Main.pas'));
  Assert.IsFalse(Pos('SendEmailWithReport', Src) > 0,
    'Designer main window must not use the legacy MAPI exporter');

  Src := TFile.ReadAllText(TPath.Combine(GetCurrentDir, 'vittixdesigner\Frm.Preview.pas'));
  { The save call itself lives in the preview's export helper unit. }
  Src := Src + TFile.ReadAllText(
    TPath.Combine(GetCurrentDir, 'vittixdesigner\Frm.Preview.ExportHelpers.pas'));
  Assert.IsFalse(Pos('SendEmailWithReport', Src) > 0,
    'Designer preview must not use the legacy MAPI exporter');
  Assert.IsTrue(Pos('ExportDocumentAtomic', Src) > 0,
    'Designer preview must save through the atomic Vector PDF path');

  Src := TFile.ReadAllText(TPath.Combine(GetCurrentDir, 'source\Vittix.Report.Component.pas'));
  Assert.IsFalse(Pos('SendEmailWithReport', Src) > 0,
    'Component preview must not use the legacy MAPI exporter');
  Assert.IsTrue(Pos('ExportDocumentAtomic', Src) > 0,
    'Component preview must save through the atomic Vector PDF path');
end;

{ ===================== Large-report gating (Issue 1) ===================== }

type
  TDummyLargeReportExporter = class(TInterfacedObject, IReportExporter)
  public
    Called: Boolean;
    procedure ExportPages(const Pages: TObjectList<TMetafile>;
      const FileName: string);
    function FormatName: string;
    function DefaultExtension: string;
  end;

procedure TDummyLargeReportExporter.ExportPages(
  const Pages: TObjectList<TMetafile>; const FileName: string);
begin
  Called := True;
end;

function TDummyLargeReportExporter.FormatName: string;
begin
  Result := 'Dummy';
end;

function TDummyLargeReportExporter.DefaultExtension: string;
begin
  Result := '.dat';
end;

procedure TReportComponentTests.LargeReportHandler(Sender: TObject;
  APageCount: Integer; var AContinue: Boolean);
begin
  Inc(FLargeReportCalls);
  FLargeReportPages := APageCount;
  AContinue := FLargeReportContinue;
end;

function BuildMultiPageReportJSON(out ADataSet: TClientDataSet;
  ARowCount: Integer = 80): string;
var
  Model: TReportModel;
  Band : TReportBand;
  Txt  : TReportTextObject;
  I    : Integer;
begin
  ADataSet := TClientDataSet.Create(nil);
  ADataSet.FieldDefs.Add('ID', ftInteger);
  ADataSet.CreateDataSet;
  for I := 1 to ARowCount do
    ADataSet.AppendRecord([I]);
  ADataSet.First;

  Model := TReportModel.Create;
  try
    Model.Title := 'Large Report Test';
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.Height := 30;
    Txt := TReportTextObject.Create;
    Txt.Expression := 'Row [ID]';
    Txt.Bounds := Rect(4, 4, 120, 20);
    Band.Children.Add(Txt);
    Model.Objects.Add(Band);
    Result := TReportSerializer.SaveToJSON(Model);
  finally
    Model.Free;
  end;
end;

procedure BindDataSetToReport(ARpt: TVittixReport; ADS: TDataSet);
var
  Src: TDataSource;
begin
  Src := TDataSource.Create(ARpt);
  Src.DataSet := ADS;
  ARpt.DataSource := Src;
end;

procedure TReportComponentTests.Test_LargeReport_FiresAboveThreshold;
var
  DS: TClientDataSet;
  Rpt: TVittixReport;
  Ms: TMemoryStream;
begin
  Rpt := MakeReport(BuildMultiPageReportJSON(DS));
  Ms := TMemoryStream.Create;
  try
    BindDataSetToReport(Rpt, DS);
    Rpt.LargeReportThreshold := 1;
    FLargeReportCalls := 0;
    FLargeReportPages := 0;
    FLargeReportContinue := True;
    Rpt.OnLargeReport := LargeReportHandler;

    Rpt.ExportToVectorPDF(Ms);
    Assert.AreEqual(1, FLargeReportCalls, 'OnLargeReport should fire once');
    Assert.IsTrue(FLargeReportPages > 1, 'Expected > 1 pages');
    Assert.IsTrue(Ms.Size > 0, 'Export should complete when AContinue=True');
  finally
    Ms.Free;
    Rpt.Free;
    DS.Free;
  end;
end;

procedure TReportComponentTests.Test_LargeReport_DoesNotFireAtOrBelowThreshold;
var
  DS: TClientDataSet;
  Rpt: TVittixReport;
  Model: TReportModel;
  Engine: TReportEngine;
  ExactPages: Integer;
  Ms: TMemoryStream;
  JSON: string;
begin
  JSON := BuildMultiPageReportJSON(DS);
  Model := TReportSerializer.LoadFromJSON(JSON);
  try
    Engine := TReportEngine.Create(Model, DS, nil);
    try
      Engine.Prepare;
      ExactPages := Engine.PageCount;
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
  end;

  Assert.IsTrue(ExactPages > 1, 'Fixture should produce multiple pages');
  DS.First;

  Rpt := MakeReport(JSON);
  Ms := TMemoryStream.Create;
  try
    BindDataSetToReport(Rpt, DS);
    FLargeReportCalls := 0;
    FLargeReportContinue := True;
    Rpt.OnLargeReport := LargeReportHandler;

    // At exact threshold: must NOT fire
    Rpt.LargeReportThreshold := ExactPages;
    Rpt.ExportToVectorPDF(Ms);
    Assert.AreEqual(0, FLargeReportCalls, 'OnLargeReport must not fire when PageCount = Threshold');

    // Above page count: must NOT fire
    Ms.Clear;
    DS.First;
    Rpt.LargeReportThreshold := ExactPages + 5;
    Rpt.ExportToVectorPDF(Ms);
    Assert.AreEqual(0, FLargeReportCalls, 'OnLargeReport must not fire when PageCount < Threshold');
  finally
    Ms.Free;
    Rpt.Free;
    DS.Free;
  end;
end;

procedure TReportComponentTests.Test_LargeReport_ThresholdZeroDisablesCheck;
var
  DS: TClientDataSet;
  Rpt: TVittixReport;
  Ms: TMemoryStream;
begin
  Rpt := MakeReport(BuildMultiPageReportJSON(DS));
  Ms := TMemoryStream.Create;
  try
    BindDataSetToReport(Rpt, DS);
    Rpt.LargeReportThreshold := 0;
    FLargeReportCalls := 0;
    FLargeReportContinue := True;
    Rpt.OnLargeReport := LargeReportHandler;

    Rpt.ExportToVectorPDF(Ms);
    Assert.AreEqual(0, FLargeReportCalls, 'Threshold 0 must disable OnLargeReport');
    Assert.IsTrue(Ms.Size > 0);
  finally
    Ms.Free;
    Rpt.Free;
    DS.Free;
  end;
end;

procedure TReportComponentTests.Test_LargeReport_Abort_AbortsExportEntryPoints;
var
  DS: TClientDataSet;
  Rpt: TVittixReport;
  TempDir, PdfFile, HtmlFile, XlsxFile, PrnPdfFile, CustomFile: string;
  Dummy: TDummyLargeReportExporter;
  DummyIntf: IReportExporter;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'vittix_largereport_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TempDir);
  PdfFile := TPath.Combine(TempDir, 'out_vec.pdf');
  HtmlFile := TPath.Combine(TempDir, 'out.html');
  XlsxFile := TPath.Combine(TempDir, 'out.xlsx');
  PrnPdfFile := TPath.Combine(TempDir, 'out_prn.pdf');
  CustomFile := TPath.Combine(TempDir, 'out_custom.dat');

  Rpt := MakeReport(BuildMultiPageReportJSON(DS));
  try
    BindDataSetToReport(Rpt, DS);
    Rpt.LargeReportThreshold := 1;
    FLargeReportCalls := 0;
    FLargeReportContinue := False;
    Rpt.OnLargeReport := LargeReportHandler;

    Rpt.ExportToVectorPDF(PdfFile);
    Assert.IsFalse(TFile.Exists(PdfFile), 'VectorPDF must not be written when aborted');

    DS.First;
    Rpt.ExportToHTML(HtmlFile);
    Assert.IsFalse(TFile.Exists(HtmlFile), 'HTML must not be written when aborted');

    DS.First;
    Rpt.ExportToXLSX(XlsxFile);
    Assert.IsFalse(TFile.Exists(XlsxFile), 'XLSX must not be written when aborted');

    DS.First;
    Rpt.ExportToPrinterPDF(PrnPdfFile);
    Assert.IsFalse(TFile.Exists(PrnPdfFile), 'PrinterPDF must not be written when aborted');

    DS.First;
    Dummy := TDummyLargeReportExporter.Create;
    DummyIntf := Dummy;
    Rpt.ExportWith(DummyIntf, CustomFile);
    Assert.IsFalse(Dummy.Called, 'ExportWith must not invoke exporter when aborted');

    Assert.AreEqual(5, FLargeReportCalls, 'OnLargeReport should have fired for all 5 export calls');
  finally
    Rpt.Free;
    DS.Free;
    if TDirectory.Exists(TempDir) then
      TDirectory.Delete(TempDir, True);
  end;
end;

procedure TReportComponentTests.Test_LargeReport_Abort_ExecuteAndPrint;
var
  DS: TClientDataSet;
  Rpt: TVittixReport;
begin
  Rpt := MakeReport(BuildMultiPageReportJSON(DS));
  try
    BindDataSetToReport(Rpt, DS);
    Rpt.LargeReportThreshold := 1;
    FLargeReportCalls := 0;
    FLargeReportContinue := False;
    Rpt.OnLargeReport := LargeReportHandler;

    // If Execute did not abort, ShowModal would block in console test runner.
    Rpt.Execute;
    DS.First;
    Rpt.Print;

    Assert.AreEqual(2, FLargeReportCalls, 'OnLargeReport should fire in both Execute and Print');
  finally
    Rpt.Free;
    DS.Free;
  end;
end;

{ ===================== UserDataSet cursor protection (Issue 2) ============== }

type
  TTestScrollDataLink = class(TDataLink)
  public
    ScrollCalls: Integer;
    DataSetChangedCalls: Integer;
  protected
    procedure DataSetScrolled(Distance: Integer); override;
    procedure DataSetChanged; override;
  end;

procedure TTestScrollDataLink.DataSetScrolled(Distance: Integer);
begin
  inherited;
  Inc(ScrollCalls);
end;

procedure TTestScrollDataLink.DataSetChanged;
begin
  inherited;
  Inc(DataSetChangedCalls);
end;

procedure TReportComponentTests.RaiseOnBeforeObjectHandler(Sender: TObject;
  AEngine: TObject; AObject: TReportObject; const Context: TExpressionContext;
  var ACanPrint: Boolean);
begin
  raise Exception.Create('Simulated failure mid-traversal');
end;

procedure TReportComponentTests.Test_UserDataSet_DataSet_RestoresCursorAfterExport;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Rpt: TVittixReport;
  Ms: TMemoryStream;
  JSON: string;
begin
  JSON := BuildMultiPageReportJSON(DS, 10);
  DS.Locate('ID', 5, []);
  Assert.AreEqual(5, DS.FieldByName('ID').AsInteger, 'Precondition: cursor at ID=5');

  Rpt := TVittixReport.Create(nil);
  UDS := TVittixUserDataSet.Create(nil);
  Ms := TMemoryStream.Create;
  try
    UDS.Name := 'udsMaster';
    UDS.DataSet := DS;
    Rpt.ReportJSON := JSON;
    Rpt.RegisterUserDataSet(UDS);

    Rpt.ExportToVectorPDF(Ms);

    Assert.IsFalse(DS.Eof, 'Cursor must not be left at Eof');
    Assert.AreEqual(5, DS.FieldByName('ID').AsInteger,
      'Cursor position must be restored to ID=5 after export');
    Assert.IsFalse(DS.ControlsDisabled, 'ControlsDisabled must be False after export');
  finally
    Ms.Free;
    UDS.Free;
    Rpt.Free;
    DS.Free;
  end;
end;

procedure TReportComponentTests.Test_UserDataSet_DataSet_ControlsDisabledBalancedOnSuccessAndException;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Rpt: TVittixReport;
  Ms: TMemoryStream;
  JSON: string;
  Raised: Boolean;
begin
  JSON := BuildMultiPageReportJSON(DS, 10);
  DS.Locate('ID', 4, []);

  Rpt := TVittixReport.Create(nil);
  UDS := TVittixUserDataSet.Create(nil);
  Ms := TMemoryStream.Create;
  try
    UDS.Name := 'udsMaster';
    UDS.DataSet := DS;
    Rpt.ReportJSON := JSON;
    Rpt.RegisterUserDataSet(UDS);

    // 1. Success path
    Rpt.ExportToVectorPDF(Ms);
    Assert.IsFalse(DS.ControlsDisabled, 'ControlsDisabled must be balanced after success');
    Assert.AreEqual(4, DS.FieldByName('ID').AsInteger);

    // 2. Exception path
    Rpt.OnBeforeObject := RaiseOnBeforeObjectHandler;
    Raised := False;
    try
      Rpt.ExportToVectorPDF(Ms);
    except
      on E: Exception do
        Raised := Pos('Simulated failure', E.Message) > 0;
    end;
    Assert.IsTrue(Raised, 'Expected simulated exception');
    Assert.IsFalse(DS.ControlsDisabled, 'ControlsDisabled must be balanced after exception');
    Assert.AreEqual(4, DS.FieldByName('ID').AsInteger,
      'Cursor position must be restored even after exception');
  finally
    Ms.Free;
    UDS.Free;
    Rpt.Free;
    DS.Free;
  end;
end;

procedure TReportComponentTests.Test_UserDataSet_DataSet_SuppressesDataLinkScrollEvents;
var
  DS: TClientDataSet;
  Src: TDataSource;
  Link: TTestScrollDataLink;
  UDS: TVittixUserDataSet;
  Rpt: TVittixReport;
  Ms: TMemoryStream;
  JSON: string;
begin
  JSON := BuildMultiPageReportJSON(DS, 10);
  DS.Locate('ID', 3, []);

  Src := TDataSource.Create(nil);
  Link := TTestScrollDataLink.Create;
  Rpt := TVittixReport.Create(nil);
  UDS := TVittixUserDataSet.Create(nil);
  Ms := TMemoryStream.Create;
  try
    Src.DataSet := DS;
    Link.DataSource := Src;
    Link.ScrollCalls := 0;

    UDS.Name := 'udsMaster';
    UDS.DataSet := DS;
    Rpt.ReportJSON := JSON;
    Rpt.RegisterUserDataSet(UDS);

    Rpt.ExportToVectorPDF(Ms);

    Assert.AreEqual(0, Link.ScrollCalls,
      'DataLink must not receive scroll events while UserDataSet traverses wrapped DataSet');
    Assert.AreEqual(3, DS.FieldByName('ID').AsInteger);
  finally
    Ms.Free;
    UDS.Free;
    Rpt.Free;
    Link.Free;
    Src.Free;
    DS.Free;
  end;
end;

{ ===================== Named-dataset lookup (Issue 3) ===================== }

procedure TReportComponentTests.Test_NamedDataSets_CaseInsensitive_MasterAndDetailBands;
var
  CustDS, OrdDS: TClientDataSet;
  CustUDS, OrdUDS: TVittixUserDataSet;
  Rpt: TVittixReport;
  Model: TReportModel;
  MasterBand, DetailBand: TReportBand;
  MasterTxt, DetailTxt: TReportTextObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  FoundCust, FoundOrder: Boolean;
  PIdx, CIdx: Integer;
  ResolvedDS: TDataSet;
  Cmd: TReportExportCommand;
begin
  CustDS := TClientDataSet.Create(nil);
  OrdDS := TClientDataSet.Create(nil);
  CustUDS := TVittixUserDataSet.Create(nil);
  OrdUDS := TVittixUserDataSet.Create(nil);
  Rpt := TVittixReport.Create(nil);
  Model := TReportModel.Create;
  Doc := TReportExportDocument.Create;
  try
    CustDS.FieldDefs.Add('CustName', ftString, 20);
    CustDS.CreateDataSet;
    CustDS.AppendRecord(['CustA']);
    CustDS.First;

    OrdDS.FieldDefs.Add('OrderNo', ftString, 20);
    OrdDS.CreateDataSet;
    OrdDS.AppendRecord(['ORD-99']);
    OrdDS.First;

    CustUDS.Name := 'Customers';
    CustUDS.DataSet := CustDS;
    OrdUDS.Name := 'Orders';
    OrdUDS.DataSet := OrdDS;

    Rpt.RegisterUserDataSet(CustUDS);
    Rpt.RegisterUserDataSet(OrdUDS);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.DataSetName := 'customers'; // mixed/lower case
    MasterBand.Height := 25;
    MasterTxt := TReportTextObject.Create;
    MasterTxt.Expression := '[CustName]';
    MasterTxt.Bounds := Rect(4, 4, 120, 20);
    MasterBand.Children.Add(MasterTxt);
    Model.Objects.Add(MasterBand);

    DetailBand := TReportBand.Create;
    DetailBand.BandType := btDetail;
    DetailBand.DataSetName := 'oRdErS'; // mixed case
    DetailBand.Height := 25;
    DetailTxt := TReportTextObject.Create;
    DetailTxt.Expression := '[OrderNo]';
    DetailTxt.Bounds := Rect(10, 4, 150, 20);
    DetailBand.Children.Add(DetailTxt);
    Model.Objects.Add(DetailBand);

    Rpt.ReportJSON := TReportSerializer.SaveToJSON(Model);

    TReportTraversalDiagnostics.Reset;
    Engine := Rpt.CreateEngine(Model);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;
    finally
      Engine.DetachDataSet;
      Engine.Free;
    end;

    // Also verify Engine.NamedDataSets (TDataSet path) is case-insensitive
    Engine := TReportEngine.Create(Model, CustDS, nil);
    try
      Engine.RegisterDataSet('Orders', OrdDS);
      Assert.IsTrue(Engine.NamedDataSets.TryGetValue('oRdErS', ResolvedDS),
        'NamedDataSets must match "oRdErS" -> "Orders"');
      Assert.AreSame(OrdDS, ResolvedDS);
    finally
      Engine.Free;
    end;

    FoundCust := False;
    FoundOrder := False;
    for PIdx := 0 to Doc.Pages.Count - 1 do
      for CIdx := 0 to Doc.Pages[PIdx].Commands.Count - 1 do
      begin
        Cmd := Doc.Pages[PIdx].Commands[CIdx];
        if Cmd is TReportExportTextCommand then
        begin
          if Pos('CustA', TReportExportTextCommand(Cmd).Text) > 0 then
            FoundCust := True;
          if Pos('ORD-99', TReportExportTextCommand(Cmd).Text) > 0 then
            FoundOrder := True;
        end;
      end;

    Assert.IsTrue(FoundCust, 'Master band must render CustA');
    Assert.IsTrue(FoundOrder, 'Detail band with DataSetName="oRdErS" must resolve Orders dataset');
    Assert.AreEqual(0, TReportTraversalDiagnostics.Snapshot.BandDataSetNameFallbacks,
      'Matched mixed-case DataSetName must not count as a fallback');
  finally
    Doc.Free;
    Model.Free;
    Rpt.Free;
    OrdUDS.Free;
    CustUDS.Free;
    OrdDS.Free;
    CustDS.Free;
  end;
end;

procedure TReportComponentTests.Test_NamedDataSets_FallbackCounter_IncrementsOnlyOnGenuineMiss;
var
  CustDS, OrdDS: TClientDataSet;
  Model: TReportModel;
  MasterBand, DetailBand: TReportBand;
  DetailTxt: TReportTextObject;
  Engine: TReportEngine;
begin
  CustDS := TClientDataSet.Create(nil);
  OrdDS := TClientDataSet.Create(nil);
  Model := TReportModel.Create;
  try
    CustDS.FieldDefs.Add('CustName', ftString, 20);
    CustDS.CreateDataSet;
    CustDS.AppendRecord(['CustA']);
    CustDS.First;

    OrdDS.FieldDefs.Add('OrderNo', ftString, 20);
    OrdDS.CreateDataSet;
    OrdDS.AppendRecord(['ORD-1']);
    OrdDS.First;

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 25;
    Model.Objects.Add(MasterBand);

    DetailBand := TReportBand.Create;
    DetailBand.BandType := btDetail;
    DetailBand.Height := 25;
    DetailTxt := TReportTextObject.Create;
    DetailTxt.Expression := '[CustName]';
    DetailTxt.Bounds := Rect(10, 4, 150, 20);
    DetailBand.Children.Add(DetailTxt);
    Model.Objects.Add(DetailBand);

    // 1. Empty DataSetName -> no fallback recorded
    TReportTraversalDiagnostics.Reset;
    DetailBand.DataSetName := '';
    Engine := TReportEngine.Create(Model, CustDS, nil);
    try
      Engine.RegisterDataSet('Orders', OrdDS);
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    Assert.AreEqual(0, TReportTraversalDiagnostics.Snapshot.BandDataSetNameFallbacks,
      'Empty DataSetName must not increment fallback counter');

    // 2. Mixed-case hit -> no fallback recorded
    TReportTraversalDiagnostics.Reset;
    DetailBand.DataSetName := 'orders';
    Engine := TReportEngine.Create(Model, CustDS, nil);
    try
      Engine.RegisterDataSet('Orders', OrdDS);
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    Assert.AreEqual(0, TReportTraversalDiagnostics.Snapshot.BandDataSetNameFallbacks,
      'Case-insensitive hit must not increment fallback counter');

    // 3. Genuine miss -> fallback counter increments
    TReportTraversalDiagnostics.Reset;
    DetailBand.DataSetName := 'MissingDataSet';
    Engine := TReportEngine.Create(Model, CustDS, nil);
    try
      Engine.RegisterDataSet('Orders', OrdDS);
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    Assert.IsTrue(TReportTraversalDiagnostics.Snapshot.BandDataSetNameFallbacks > 0,
      'Genuine DataSetName miss must increment fallback counter');
  finally
    Model.Free;
    OrdDS.Free;
    CustDS.Free;
  end;
end;

{ ===================== Preview Fit Page (Issue 4) ===================== }

procedure TReportComponentTests.Test_Preview_FitPage_MethodAddressIsNil_And_ComponentUsesDirectCall;
var
  Rpt: TVittixReport;
  Model: TReportModel;
  Engine: TReportEngine;
  Renderer: TReportRenderer;
  Frm: TForm;
  Preview: TVittixReportPreview;
  Src: string;
  FirstPos, SecondPos: Integer;
begin
  Rpt := MakeReport(BuildTinyReportJSON);
  Model := TReportSerializer.LoadFromJSON(BuildTinyReportJSON);
  Renderer := TReportRenderer.Create;
  Frm := TForm.Create(nil);
  Preview := TVittixReportPreview.Create(Frm);
  try
    Engine := TVittixReportAccess(Rpt).CreateEngine(Model);
    try
      Renderer.Render(Engine, Model.PageSettings.PageWidth, Model.PageSettings.PageHeight);
    finally
      Engine.Free;
    end;

    Frm.Width := 500;
    Frm.Height := 500;
    Preview.Parent := Frm;
    Preview.Align := alClient;
    Preview.HandleNeeded;
    Preview.LoadFromRenderer(Renderer);
    Preview.ZoomPercent := 200;

    // Prove why InvokePreviewAction(..., 'FitPage') was dead: FitPage is public, not published.
    Assert.IsTrue(Preview.MethodAddress('FitPage') = nil,
      'TVittixReportPreview.FitPage is public, so MethodAddress must return nil');

    // Prove direct Preview.FitPage works and changes ZoomPercent.
    Preview.FitPage;
    Assert.IsTrue(Preview.ZoomPercent < 200,
      'Direct Preview.FitPage must update ZoomPercent to fit the viewport');
  finally
    Frm.Free;
    Renderer.Free;
    Model.Free;
    Rpt.Free;
  end;

  Src := TFile.ReadAllText(TPath.Combine(GetCurrentDir, 'source\Vittix.Report.Component.pas'));
  Assert.AreEqual(0, Pos('InvokePreviewAction', Src),
    'Component.pas must not retain dead InvokePreviewAction');
  Assert.AreEqual(0, Pos('TPreviewAction', Src),
    'Component.pas must not retain unused TPreviewAction');
  Assert.IsTrue(Pos('Preview.FitPage;', Src) > 0,
    'Component.pas must call Preview.FitPage directly');

  FirstPos := Pos('BtnFitWidth.OnClick', Src);
  Assert.IsTrue(FirstPos > 0, 'BtnFitWidth.OnClick assignment must exist');
  SecondPos := Pos('BtnFitWidth.OnClick', Src, FirstPos + 1);
  Assert.AreEqual(0, SecondPos,
    'BtnFitWidth.OnClick must not be assigned twice in Execute');
end;

{ ===================== ExportToText event-only UDS (Issue 5) ============== }

procedure TReportComponentTests.EventUdsFirst(Sender: TObject);
begin
  FEventUdsIndex := 0;
end;

procedure TReportComponentTests.EventUdsNext(Sender: TObject);
begin
  Inc(FEventUdsIndex);
end;

procedure TReportComponentTests.EventUdsEof(Sender: TObject; var AEof: Boolean);
begin
  AEof := FEventUdsIndex >= 2;
end;

procedure TReportComponentTests.EventUdsGetValue(Sender: TObject;
  const AFieldName: string; var AValue: Variant);
begin
  if SameText(AFieldName, 'Label') then
  begin
    if FEventUdsIndex = 0 then
      AValue := 'Alpha'
    else
      AValue := 'Beta';
  end;
end;

procedure TReportComponentTests.Test_ExportToText_EventOnlyUserDataSet_RendersRows;
var
  UDS: TVittixUserDataSet;
  Rpt: TVittixReport;
  Model: TReportModel;
  TitleBand, MasterBand: TReportBand;
  TitleTxt, MasterTxt: TReportTextObject;
  TempFile: string;
  Content: string;
  PdfStream: TMemoryStream;
begin
  UDS := TVittixUserDataSet.Create(nil);
  Rpt := TVittixReport.Create(nil);
  Model := TReportModel.Create;
  PdfStream := TMemoryStream.Create;
  TempFile := TPath.Combine(TPath.GetTempPath, 'vittix_text_uds_' + TGUID.NewGuid.ToString + '.txt');
  try
    UDS.Name := 'udsEvents';
    UDS.OnFirst := EventUdsFirst;
    UDS.OnNext := EventUdsNext;
    UDS.OnEof := EventUdsEof;
    UDS.OnGetValue := EventUdsGetValue;

    TitleBand := TReportBand.Create;
    TitleBand.BandType := btReportTitle;
    TitleBand.Height := 25;
    TitleTxt := TReportTextObject.Create;
    TitleTxt.Text := 'Header';
    TitleTxt.Bounds := Rect(4, 4, 120, 20);
    TitleBand.Children.Add(TitleTxt);
    Model.Objects.Add(TitleBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 25;
    MasterTxt := TReportTextObject.Create;
    MasterTxt.Expression := '[Label]';
    MasterTxt.Bounds := Rect(4, 4, 120, 20);
    MasterBand.Children.Add(MasterTxt);
    Model.Objects.Add(MasterBand);

    Rpt.ReportJSON := TReportSerializer.SaveToJSON(Model);
    Rpt.RegisterUserDataSet(UDS);

    // Same setup works in the engine path (e.g. ExportToVectorPDF / Execute)
    Rpt.ExportToVectorPDF(PdfStream);
    Assert.IsTrue(PdfStream.Size > 200, 'Engine path should render event-only UserDataSet');

    // ExportToText bypasses CreateEngine -> produces empty master rows
    Rpt.ExportToText(TempFile);
    Content := TFile.ReadAllText(TempFile, TEncoding.UTF8);
    Assert.IsTrue(Pos('Alpha', Content) > 0,
      'ExportToText must render event-only UserDataSet row "Alpha" (got: "' + Trim(Content) + '")');
  finally
    if TFile.Exists(TempFile) then
      TFile.Delete(TempFile);
    PdfStream.Free;
    Model.Free;
    Rpt.Free;
    UDS.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TReportComponentTests);

end.
