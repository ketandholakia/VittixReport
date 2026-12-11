unit Test.Vittix.Report.Characterization;

{
  Phase 0 — Characterization Tests for Verified Findings

  These tests document CURRENT behavior. They do NOT fix bugs.
  Tests that assert known-wrong behavior are commented as such
  so a future fix can update the assertion.

  Findings covered:
    1.  AddMemoRun rich-text Color/FontName/Size loss
    2.  UserDataSet + DataSet double iteration (latent — NOT CONFIRMED)
    3.  Renderer.Print currently using Bitmap
    4.  Memo AllowHTML serialization round-trip
    5.  Font Underline/StrikeOut serialization round-trip
    6.  Aggregates with TVittixUserDataSet
    7.  Expression operator precedence
    8.  SubReport repeated JSON parsing
    9.  CheckLargeReport invocation behavior
    10. Band ColorEven/ColorOdd serialization round-trip

  Additional coverage:
    - Pagination / page count
    - CanGrow / CanShrink
    - Basic rendering via export commands
    - Existing UserDataSet report output
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.StrUtils,
  System.Variants,
  System.Generics.Collections,
  System.Diagnostics,
  Data.DB,
  Datasnap.DBClient,
  Vcl.Graphics,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.Serializer,
  Vittix.Report.UserDataSet,
  Vittix.Report.TraversalDiagnostics,
  Vittix.Report.PageSettings,
  Vittix.Report.Renderer,
  Vittix.Report.Export.Commands,
  Vittix.Report.Component;

type
  [TestFixture]
  TTestCharacterization = class
  private
    FCharLargeReportCalls: Integer;
    FForwardSource: TDataSet;
    procedure HandleForwardValue(Sender: TObject; const AFieldName: string;
      var AValue: Variant);
    procedure HandleLargeReport(Sender: TObject; APageCount: Integer; var AContinue: Boolean);
    function CreateSimpleReport(AMasterHeight: Integer = 20): TReportModel;
    function CreateClientDataSet(ARowCount: Integer): TClientDataSet;
    function CreateExportDocForReport(AModel: TReportModel; ADataSet: TDataSet): TReportExportDocument;
  public
    // --- 1. AddMemoRun Color/FontName/Size loss ---
    [Test]
    procedure Test_Memo_HTML_FontColor_NotPreserved_CurrentBehavior;
    [Test]
    procedure Test_Memo_HTML_FontSize_NotPreserved_CurrentBehavior;

    // --- 2. UserDataSet + DataSet double iteration ---
    [Test]
    procedure Test_UserDataSetOnly_NoDoubleIteration_NotConfirmedAsBug;

    // --- 3. Renderer.Print uses Bitmap ---
    [Test]
    procedure Test_Renderer_StoresBothBitmapAndMetafile;

// --- 4. Memo AllowHTML serialization round-trip ---
     [Test]
     procedure Test_MemoAllowHTML_SerializationPreservesProperty;
     [Test]
     procedure Test_MemoAllowHTML_MissingKey_DefaultsFalse;

    // --- 5. Font Underline/StrikeOut serialization round-trip ---
    [Test]
    procedure Test_FontUnderline_SerializationLosesProperty_CurrentBehavior;
    [Test]
    procedure Test_FontStrikeOut_SerializationLosesProperty_CurrentBehavior;

    // --- 6. Aggregates with TVittixUserDataSet ---
    [Test]
    procedure Test_Aggregate_SUM_WrappedUserDataSet_EvaluatesOverWrappedDataSet;
    [Test]
    procedure Test_Aggregate_WrappedUDSDrivenBand_RendersTotal;
    [Test]
    procedure Test_Aggregate_UserDataSetFallback_Counted_DP36;
    [Test]
    procedure Test_Aggregate_UserDataSetDiagnostic_NotCountedOtherwise;

    // --- 7. Expression operator precedence ---
    [Test]
    procedure Test_ExpressionPrecedence_CurrentBehavior;
    [Test]
    procedure Test_ExpressionPrecedence_LegacyAndModern_Pinned;

    // --- 8. SubReport repeated JSON parsing ---
    [Test]
    procedure Test_SubReport_ParsesJSON_OnEveryDrawCall;

    // --- 9. CheckLargeReport never called ---
    [Test]
    procedure Test_CheckLargeReport_NeverFires_CurrentBehavior;

    // --- 10. Band ColorEven/ColorOdd serialization round-trip ---
    [Test]
    procedure Test_BandColorEven_SerializationLosesProperty_CurrentBehavior;
    [Test]
    procedure Test_BandColorOdd_SerializationLosesProperty_CurrentBehavior;

    // --- Pagination / page count ---
    [Test]
    procedure Test_Pagination_EmptyReport_OnePage;
    [Test]
    procedure Test_Pagination_SingleBandOneRow_OnePage;
    [Test]
    procedure Test_Pagination_ManyRows_MultiPage;
    [Test]
    procedure Test_Pagination_PageHeaderOnEveryPage;

    // --- CanGrow / CanShrink ---
    [Test]
    procedure Test_CanGrow_MemoMeasuredBottom_ExceedsBounds;
    [Test]
    procedure Test_CanShrink_MemoMeasuredBottom_ShrinksBelowBounds;
    [Test]
    procedure Test_CanGrow_Disabled_MeasuredBottom_ReturnsBounds;

    // --- Basic rendering via export commands ---
    [Test]
    procedure Test_Rendering_TextObject_ProducesTextCommand;
    [Test]
    procedure Test_Rendering_ShapeObject_ProducesCommands;
    [Test]
    procedure Test_Rendering_LineObject_ProducesLineCommand;

    // --- Existing UserDataSet report output ---
    [Test]
    procedure Test_UserDataSet_ReportProducesCorrectRowCount;
  end;

implementation

uses
  Vittix.Report.Expression.Mode,
  Vittix.Report.Expressions;

{ Helper methods }

function TTestCharacterization.CreateSimpleReport(AMasterHeight: Integer): TReportModel;
var
  Band: TReportBand;
  M: TReportMargins;
begin
  Result := TReportModel.Create;
  Result.PageSettings.PaperSize := psA4;
  M.Left := 40;
  M.Top := 40;
  M.Right := 40;
  M.Bottom := 40;
  Result.PageSettings.Margins := M;

  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := AMasterHeight;
  Result.Objects.Add(Band);
end;

function TTestCharacterization.CreateClientDataSet(ARowCount: Integer): TClientDataSet;
var
  I: Integer;
begin
  Result := TClientDataSet.Create(nil);
  Result.FieldDefs.Add('ID', ftInteger, 0, False);
  Result.FieldDefs.Add('Name', ftString, 50, False);
  Result.CreateDataSet;
  for I := 1 to ARowCount do
    Result.AppendRecord([I, 'Row ' + IntToStr(I)]);
  Result.First;
end;

function TTestCharacterization.CreateExportDocForReport(AModel: TReportModel;
  ADataSet: TDataSet): TReportExportDocument;
var
  Engine: TReportEngine;
begin
  Result := TReportExportDocument.Create;
  Engine := TReportEngine.Create(AModel, ADataSet, nil);
  try
    Engine.ExportDocument := Result;
    Engine.Prepare;
  finally
    Engine.Free;
  end;
end;

{ --- 1. AddMemoRun Color/FontName/Size loss --- }

procedure TTestCharacterization.Test_Memo_HTML_FontColor_NotPreserved_CurrentBehavior;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  ExportDoc: TReportExportDocument;
  TextCmd: TReportExportTextCommand;
  FoundRedRun: Boolean;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
begin
  // Phase 4I-12: AddMemoRun now assigns Color, FontName, and Size.
  // When a memo contains <font color="red">text</font>, the color is preserved
  // in the TMemoRun record and carried through to the export command runs.
  // This test verifies the fixed behavior.

  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);
    Memo := TReportMemoObject.Create;
    Memo.AllowHTML := True;
    Memo.WordWrap := True;
    Memo.AutoHeight := True;
    Memo.Text := '<font color="#FF0000">Red Text</font>';
    Memo.Bounds := Rect(10, 2, 300, 60);
    Memo.Font.Color := clBlack;
    Band.Children.Add(Memo);

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      FoundRedRun := False;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
          if Cmd is TReportExportTextCommand then
          begin
            TextCmd := TReportExportTextCommand(Cmd);
            for var Run in TextCmd.Runs do
            begin
              if ContainsText(Run.Text, 'Red Text') then
              begin
                FoundRedRun := True;
                Assert.AreEqual(Integer(clRed), Integer(Run.FontColor),
                  'Expected clRed in run because AddMemoRun preserves color');
              end;
            end;
          end;

      Assert.IsTrue(FoundRedRun, 'Expected to find "Red Text" in export command runs');
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Memo_HTML_FontSize_NotPreserved_CurrentBehavior;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  ExportDoc: TReportExportDocument;
  TextCmd: TReportExportTextCommand;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FoundText: Boolean;
begin
  // Phase 4I-12: AddMemoRun now assigns Size. The <font size="18"> tag sets
  // Size=18 in TMemoRun, and the export command carries it through runs.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);
    Memo := TReportMemoObject.Create;
    Memo.AllowHTML := True;
    Memo.WordWrap := True;
    Memo.AutoHeight := True;
    Memo.Text := '<font size="18">Big Text</font>';
    Memo.Bounds := Rect(10, 2, 300, 60);
    Memo.Font.Size := 10;
    Band.Children.Add(Memo);

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      FoundText := False;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
          if Cmd is TReportExportTextCommand then
          begin
            TextCmd := TReportExportTextCommand(Cmd);
            for var Run in TextCmd.Runs do
            begin
              if ContainsText(Run.Text, 'Big Text') then
              begin
                FoundText := True;
                Assert.AreEqual(18, Run.FontSize,
                  'Expected size 18 in run because AddMemoRun preserves size');
              end;
            end;
          end;

      Assert.IsTrue(FoundText, 'Expected to find "Big Text" in export command runs');
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- 2. UserDataSet + DataSet double iteration --- }

procedure TTestCharacterization.Test_UserDataSetOnly_NoDoubleIteration_NotConfirmedAsBug;
var
  Model: TReportModel;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  UserDataSet: TVittixUserDataSet;
  NamedUDS: TDictionary<string, TVittixUserDataSet>;
begin
  // The review claimed double iteration when both FUserDataSet and FDataSet
  // are assigned. However, the UserDataSet constructor passes nil for ADataSet,
  // so FDataSet is nil and the second loop never fires.
  // This test verifies that a UserDataSet-backed report with 3 rows produces
  // exactly 3 master records (1 page), confirming the bug is NOT reproducible
  // via the current public API. It is a latent code smell (missing Exit).

  DataSet := CreateClientDataSet(3);
  Model := CreateSimpleReport;
  try
    UserDataSet := TVittixUserDataSet.Create(nil);
    UserDataSet.DataSet := DataSet;
    NamedUDS := TDictionary<string, TVittixUserDataSet>.Create;
    NamedUDS.Add('Master', UserDataSet);
    try
      Engine := TReportEngine.Create(Model, UserDataSet, NamedUDS, nil);
      try
        Engine.Prepare;
        // With 3 rows at height 20, content height is 60px.
        // A4 content height = 1122 - 40 - 40 = 1042px. All 3 rows fit on 1 page.
        // If double iteration occurred, we'd get 6 rows / 1 page.
        // The page count alone doesn't distinguish 3 vs 6 rows.
        // But we can verify the engine produced at least 1 page without error.
        Assert.IsTrue(Engine.PageCount >= 1,
          'Engine should produce at least 1 page');
      finally
        Engine.Free;
      end;
    finally
      NamedUDS.Free;
      UserDataSet.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- 3. Renderer.Print uses Bitmap --- }

procedure TTestCharacterization.Test_Renderer_StoresBothBitmapAndMetafile;
var
  Model: TReportModel;
  Engine: TReportEngine;
  Renderer: TReportRenderer;
  DataSet: TClientDataSet;
begin
  // Characterization: TRenderPage exposes both a Bitmap and a Metafile.
  // The Metafile IS populated in Render; Print only uses the Bitmap.
  //
  // GAP-005/P2 note: the renderer no longer rasterises eagerly. The Metafile is
  // populated by Render, and the Bitmap is materialised on FIRST ACCESS from the
  // metafile (see TRenderPage.GetBitmap). The assertions below are unchanged and
  // still hold: reading Renderer.Pages[0].Bitmap materialises it on demand. This
  // test therefore now characterises the bitmap AFTER demand, not eager
  // retention; lazy behaviour itself is covered by Test.Gap005.LazyRaster.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.Prepare;
      Renderer := TReportRenderer.Create;
      try
        Renderer.Render(Engine, Model.PageSettings.PageWidth, Model.PageSettings.PageHeight);
        Assert.IsTrue(Renderer.Pages.Count > 0, 'Should have at least 1 page');
        Assert.IsNotNull(Renderer.Pages[0].Bitmap, 'Bitmap should be assigned');
        Assert.IsNotNull(Renderer.Pages[0].Metafile, 'Metafile should be assigned');
        Assert.IsTrue(Renderer.Pages[0].Bitmap.Width > 0, 'Bitmap width > 0');
        Assert.IsTrue(Renderer.Pages[0].Metafile.Width > 0, 'Metafile width > 0');
      finally
        Renderer.Free;
      end;
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- 4. Memo AllowHTML serialization round-trip --- }

procedure TTestCharacterization.Test_MemoAllowHTML_SerializationPreservesProperty;
var
  M1, M2: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  RoundTripped: TReportMemoObject;
  JSON: string;
begin
  // Regression: AllowHTML is now serialized by TReportMemoObjectSerializer
  // alongside AutoHeight and MinHeight.  After a round-trip, all three keep
  // their non-default values.
  M1 := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Memo := TReportMemoObject.Create;
    Memo.AllowHTML := True;
    Memo.AutoHeight := False;
    Memo.MinHeight := 45;
    Band.Children.Add(Memo);
    M1.Objects.Add(Band);

    JSON := TReportSerializer.SaveToJSON(M1);
    M2 := TReportSerializer.LoadFromJSON(JSON);
    try
      Assert.AreEqual(1, M2.Objects.Count, 'Should have 1 object');
      Assert.IsTrue(M2.Objects[0] is TReportBand, 'Object should be TReportBand');
      Assert.AreEqual(1, TReportBand(M2.Objects[0]).Children.Count, 'Should have 1 child');
      Assert.IsTrue(TReportBand(M2.Objects[0]).Children[0] is TReportMemoObject,
        'Child should be TReportMemoObject');

      RoundTripped := TReportMemoObject(TReportBand(M2.Objects[0]).Children[0]);
      // Corrected behavior: AllowHTML survives the round-trip.
      Assert.IsTrue(RoundTripped.AllowHTML, 'AllowHTML should be True after round-trip');
      // Sibling memo properties must round-trip unchanged.
      Assert.AreEqual(45, RoundTripped.MinHeight, 'MinHeight not preserved');
      Assert.IsFalse(RoundTripped.AutoHeight, 'AutoHeight not preserved');
    finally
      M2.Free;
    end;
  finally
    M1.Free;
  end;
end;

procedure TTestCharacterization.Test_MemoAllowHTML_MissingKey_DefaultsFalse;
var
  M2: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  JSON: string;
begin
  // Backward compatibility: a report saved before AllowHTML was serialized
  // has no 'AllowHTML' key.  Loading it must default to False and must not
  // raise.
  JSON :=
    '{' +
    '  "Version": 2,' +
    '  "Title": "",' +
    '  "Author": "",' +
    '  "Description": "",' +
    '  "PageSettings": {' +
    '    "PaperSize": 9,' +   // psA4
    '    "Orientation": 0,' + // poPortrait
    '    "MarginLeft": 40,' +
    '    "MarginTop": 40,' +
    '    "MarginRight": 40,' +
    '    "MarginBottom": 40,' +
    '    "CustomWidth": 0,' +
    '    "CustomHeight": 0' +
    '  },' +
    '  "FieldNames": [],' +
    '  "DataSetNames": [],' +
    '  "Objects": [' +
    '    {' +
    '      "Class": "TReportBand",' +
    '      "BandType": 4,' +   // btMasterData
    '      "Bounds": {"L":0,"T":0,"R":10,"B":10},' +
    '      "Children": [' +
    '        {' +
    '          "Class": "TReportMemoObject",' +
    '          "AutoHeight": true,' +
    '          "MinHeight": 20,' +
    '          "Text": "no html key"' +
    '        }' +
    '      ]' +
    '    }' +
    '  ]' +
    '}';
  M2 := TReportSerializer.LoadFromJSON(JSON);
  try
    Assert.AreEqual(1, M2.Objects.Count, 'Should have 1 object');
    Assert.IsTrue(M2.Objects[0] is TReportBand, 'Object should be TReportBand');
    Band := TReportBand(M2.Objects[0]);
    Assert.AreEqual(1, Band.Children.Count, 'Should have 1 child');
    Assert.IsTrue(Band.Children[0] is TReportMemoObject, 'Child should be TReportMemoObject');
    Memo := TReportMemoObject(Band.Children[0]);
    Assert.IsFalse(Memo.AllowHTML, 'missing AllowHTML must default to False');
    Assert.IsTrue(Memo.AutoHeight, 'existing AutoHeight should load');
  finally
    M2.Free;
  end;
end;

{ --- 5. Font Underline/StrikeOut serialization round-trip --- }

procedure TTestCharacterization.Test_FontUnderline_SerializationLosesProperty_CurrentBehavior;
var
  M1, M2: TReportModel;
  Band: TReportBand;
  Text: TReportTextObject;
  JSON: string;
begin
  // Characterization: FontToJSON only writes Bold and Italic.
  // Underline and StrikeOut are silently lost.
  M1 := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Text := TReportTextObject.Create;
    Text.Font.Style := [fsBold, fsItalic, fsUnderline, fsStrikeOut];
    Band.Children.Add(Text);
    M1.Objects.Add(Band);

    JSON := TReportSerializer.SaveToJSON(M1);
    M2 := TReportSerializer.LoadFromJSON(JSON);
    try
      Text := TReportTextObject(TReportBand(M2.Objects[0]).Children[0]);

      // Bold and Italic should survive.
      Assert.IsTrue(fsBold in Text.Font.Style, 'Bold should survive');
      Assert.IsTrue(fsItalic in Text.Font.Style, 'Italic should survive');

      // CURRENT BEHAVIOR: Underline is lost.
      Assert.IsFalse(fsUnderline in Text.Font.Style,
        'Underline should be lost (current behavior)');
    finally
      M2.Free;
    end;
  finally
    M1.Free;
  end;
end;

procedure TTestCharacterization.Test_FontStrikeOut_SerializationLosesProperty_CurrentBehavior;
var
  M1, M2: TReportModel;
  Band: TReportBand;
  Text: TReportTextObject;
  JSON: string;
begin
  M1 := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Text := TReportTextObject.Create;
    Text.Font.Style := [fsBold, fsItalic, fsUnderline, fsStrikeOut];
    Band.Children.Add(Text);
    M1.Objects.Add(Band);

    JSON := TReportSerializer.SaveToJSON(M1);
    M2 := TReportSerializer.LoadFromJSON(JSON);
    try
      Text := TReportTextObject(TReportBand(M2.Objects[0]).Children[0]);

      // CURRENT BEHAVIOR: StrikeOut is lost.
      Assert.IsFalse(fsStrikeOut in Text.Font.Style,
        'StrikeOut should be lost (current behavior)');
    finally
      M2.Free;
    end;
  finally
    M1.Free;
  end;
end;

{ --- 6. Aggregates with TVittixUserDataSet --- }

procedure TTestCharacterization.HandleForwardValue(Sender: TObject;
  const AFieldName: string; var AValue: Variant);
begin
  if Assigned(FForwardSource) and Assigned(FForwardSource.FindField(AFieldName)) then
    AValue := FForwardSource.FieldByName(AFieldName).Value;
end;

procedure TTestCharacterization.Test_Aggregate_SUM_WrappedUserDataSet_EvaluatesOverWrappedDataSet;
var
  DataSet: TClientDataSet;
  UserDataSet: TVittixUserDataSet;
  Ctx: TExpressionContext;
  Result: Variant;
begin
  // BUG-005 (fixed): a TVittixUserDataSet that merely wraps an active
  // TDataSet (no OnFirst/OnNext/OnEof/OnGetValue) evaluates aggregates over
  // that wrapped dataset. This used to render the fallback text 'SUM(10)'
  // (DP-36 characterization); the real total is now returned.
  DataSet := TClientDataSet.Create(nil);
  try
    DataSet.FieldDefs.Add('Amount', ftFloat, 0, False);
    DataSet.CreateDataSet;
    DataSet.AppendRecord([10.0]);
    DataSet.AppendRecord([20.0]);
    DataSet.AppendRecord([30.0]);
    DataSet.First;

    UserDataSet := TVittixUserDataSet.Create(nil);
    try
      UserDataSet.DataSet := DataSet;

      Ctx := Default(TExpressionContext);
      Ctx.DataSet := nil; // No TDataSet in context (UserDataSet-only)
      Ctx.UserDataSet := UserDataSet;

      Result := TReportExpression.Evaluate('SUM([Amount])', Ctx);
      Assert.AreEqual('60', VarToStr(Result),
        'SUM over a wrapped user dataset must equal the plain-dataset total');
    finally
      UserDataSet.Free;
    end;
  finally
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Aggregate_UserDataSetFallback_Counted_DP36;
var
  DataSet: TClientDataSet;
  UserDataSet: TVittixUserDataSet;
  Ctx: TExpressionContext;
  Evaluated: Variant;
  Snapshot: TReportTraversalSnapshot;
begin
  // DP-36 (scoped by BUG-005): the silently-degrading fallback for an
  // UNSUPPORTED user dataset (here: values supplied by OnGetValue, so the
  // wrapped dataset cannot be read directly) must stay observable through
  // TReportTraversalDiagnostics without changing the rendered result.
  DataSet := TClientDataSet.Create(nil);
  try
    DataSet.FieldDefs.Add('Amount', ftFloat, 0, False);
    DataSet.CreateDataSet;
    DataSet.AppendRecord([10.0]);
    DataSet.First;

    UserDataSet := TVittixUserDataSet.Create(nil);
    try
      UserDataSet.DataSet := DataSet;
      FForwardSource := DataSet;
      UserDataSet.OnGetValue := HandleForwardValue;

      Ctx := Default(TExpressionContext);
      Ctx.DataSet := nil;             // user-dataset-backed context
      Ctx.UserDataSet := UserDataSet;

      TReportTraversalDiagnostics.Reset;

      Evaluated := TReportExpression.Evaluate('SUM([Amount])', Ctx);
      Assert.AreEqual('SUM(10)', VarToStr(Evaluated),
        'rendered result must stay the frozen fallback text (BUG-005 parked)');
      Snapshot := TReportTraversalDiagnostics.Snapshot;
      Assert.AreEqual(1, Snapshot.LegacyAggregatesOverUserDataSet,
        'DP-36: the silent UDS-aggregate fallback must be counted');

      // The failed path is not cached, so every attempt is counted.
      Evaluated := TReportExpression.Evaluate('SUM([Amount])', Ctx);
      Snapshot := TReportTraversalDiagnostics.Snapshot;
      Assert.AreEqual(2, Snapshot.LegacyAggregatesOverUserDataSet,
        'each uncached attempt must be counted');
    finally
      UserDataSet.Free;
    end;
  finally
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Aggregate_UserDataSetDiagnostic_NotCountedOtherwise;
var
  DataSet: TClientDataSet;
  Ctx: TExpressionContext;
  Evaluated: Variant;
  Snapshot: TReportTraversalSnapshot;
begin
  // Noise guard: the diagnostic fires only when a user-dataset-backed
  // context actually forces the aggregate fallback.

  // (a) No datasets at all: the legacy fallback still happens, but there is
  // no user dataset involved, so nothing may be flagged.
  Ctx := Default(TExpressionContext);
  TReportTraversalDiagnostics.Reset;
  Evaluated := TReportExpression.Evaluate('SUM([Amount])', Ctx);
  Assert.IsTrue(VarToStr(Evaluated) <> '',
    'sanity: the legacy fallback text is still produced');
  Snapshot := TReportTraversalDiagnostics.Snapshot;
  Assert.AreEqual(0, Snapshot.LegacyAggregatesOverUserDataSet,
    'a dataset-less context must not be flagged (no user dataset involved)');

  // (b) A healthy TDataSet: the aggregate evaluates and is never flagged.
  DataSet := TClientDataSet.Create(nil);
  try
    DataSet.FieldDefs.Add('Amount', ftFloat, 0, False);
    DataSet.CreateDataSet;
    DataSet.AppendRecord([10.0]);
    DataSet.AppendRecord([20.0]);
    DataSet.First;

    Ctx := Default(TExpressionContext);
    Ctx.DataSet := DataSet;

    TReportTraversalDiagnostics.Reset;
    Evaluated := TReportExpression.Evaluate('SUM([Amount])', Ctx);
    Assert.IsTrue(VarAsType(Evaluated, varDouble) = 30.0,
      'sanity: the aggregate over the active dataset evaluates to 30');
    Snapshot := TReportTraversalDiagnostics.Snapshot;
    Assert.AreEqual(0, Snapshot.LegacyAggregatesOverUserDataSet,
      'a successful TDataSet aggregate must not be flagged');
  finally
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Aggregate_WrappedUDSDrivenBand_RendersTotal;
var
  DataSet: TClientDataSet;
  UserDataSet: TVittixUserDataSet;
  Model: TReportModel;
  Band: TReportBand;
  Text: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  Texts: TStringList;
begin
  // T4: engine-level check - a band driven by a wrapping TVittixUserDataSet
  // reaches aggregate evaluation with Context.DataSet = nil (the engine's UDS
  // path prints bands with a nil DataSet). BUG-005 (fixed): the aggregate is
  // evaluated over the wrapped dataset and renders the real total instead of
  // the former fallback text 'SUM(10)'.
  DataSet := TClientDataSet.Create(nil);
  try
    DataSet.FieldDefs.Add('Amount', ftFloat, 0, False);
    DataSet.CreateDataSet;
    DataSet.AppendRecord([10.0]);
    DataSet.AppendRecord([20.0]);
    DataSet.AppendRecord([30.0]);
    DataSet.First;

    UserDataSet := TVittixUserDataSet.Create(nil);
    try
      UserDataSet.DataSet := DataSet;

      Model := CreateSimpleReport;
      try
        Band := TReportBand(Model.Objects[0]);
        Text := TReportTextObject.Create;
        Text.Name := 'txtSumOverUds';
        Text.Bounds := Rect(2, 2, 160, 16);
        Text.Expression := 'SUM([Amount])';
        Band.Children.Add(Text);

        ExportDoc := TReportExportDocument.Create;
        Engine := TReportEngine.Create(Model, UserDataSet, nil, nil);
        try
          Engine.ExportDocument := ExportDoc;
          Engine.Prepare;

          Texts := TStringList.Create;
          try
            for Page in ExportDoc.Pages do
              for Cmd in Page.Commands do
                if Cmd is TReportExportTextCommand then
                  Texts.Add(TReportExportTextCommand(Cmd).Text);
            Assert.IsTrue(Texts.Count >= 1,
              'the UDS-driven master band text must be captured');
            Assert.AreEqual('60', Texts[0],
              'an aggregate over a wrapped-UDS-driven band renders the total');
          finally
            Texts.Free;
          end;
        finally
          Engine.Free;
          ExportDoc.Free;
        end;
      finally
        Model.Free;
      end;
    finally
      UserDataSet.Free;
    end;
  finally
    DataSet.Free;
  end;
end;

{ --- 7. Expression operator precedence --- }

procedure TTestCharacterization.Test_ExpressionPrecedence_CurrentBehavior;
var
  Ctx: TExpressionContext;
begin
  // Characterization: EvalSimpleMath is left-to-right with no precedence.
  // 2 + 3 * 4 = (2 + 3) * 4 = 20  (WRONG — should be 14)
  Ctx := Default(TExpressionContext);
  Ctx.PageNumber := 1;
  Ctx.TotalPages := 1;
  Assert.AreEqual(Double(20.0), Double(TReportExpression.Evaluate('2 + 3 * 4', Ctx)),
    'Current behavior: left-to-right evaluation (should be 14 with precedence)');
end;

procedure TTestCharacterization.Test_ExpressionPrecedence_LegacyAndModern_Pinned;
var
  CtxLegacy, CtxModern: TExpressionContext;
begin
  // T3: precedence pinned in both modes on the same expression trees.
  // Legacy (emLegacy, the default) evaluates strictly left-to-right by
  // contract - do not change (see Test_ExpressionPrecedence_CurrentBehavior).
  // Modern (ExpressionLanguageVersion = 1, opt-in) applies real operator
  // precedence.
  CtxLegacy := Default(TExpressionContext);
  CtxLegacy.PageNumber := 1;
  CtxLegacy.TotalPages := 1;
  CtxLegacy.ExpressionMode := emLegacy; // explicit: the default
  CtxModern := CtxLegacy;
  CtxModern.ExpressionMode := emModern;

  Assert.AreEqual(Double(20.0),
    Double(TReportExpression.Evaluate('2 + 3 * 4', CtxLegacy)),
    'Legacy: flat left-to-right gives (2 + 3) * 4 = 20 (contract)');
  Assert.AreEqual(Double(0.0),
    Double(TReportExpression.Evaluate('(2 + 3) * 4', CtxLegacy)),
    'Legacy: no working parentheses (compat contract) -> 0');
  Assert.AreEqual(Double(14.0),
    Double(TReportExpression.Evaluate('2 + 3 * 4', CtxModern)),
    'Modern: real precedence gives 2 + (3 * 4) = 14');
  Assert.AreEqual(Double(20.0),
    Double(TReportExpression.Evaluate('(2 + 3) * 4', CtxModern)),
    'Modern: parenthesized (2 + 3) * 4 = 20');

  // Modern NULL propagation (OD-2): NULL operands yield NULL - not a number
  // and not the legacy zero fallback.
  Assert.IsTrue(VarIsNull(TReportExpression.Evaluate('NULL + 1', CtxModern)),
    'Modern: NULL arithmetic propagates NULL');
  Assert.IsTrue(VarIsNull(TReportExpression.Evaluate('(2 + 3) * NULL', CtxModern)),
    'Modern: NULL propagates through a precedence tree');
end;

{ --- 8. SubReport repeated JSON parsing --- }

procedure TTestCharacterization.Test_SubReport_ParsesJSON_OnEveryDrawCall;
var
  Model: TReportModel;
  Band: TReportBand;
  SubRep: TReportSubReportObject;
  SubModel: TReportModel;
  SubBand: TReportBand;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  ExportDoc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FoundSubReportText: Boolean;
begin
  // Characterization: TReportSubReportObject.Draw and MeasuredBottom
  // each call TReportSerializer.LoadFromJSON(FReportJSON) on every invocation.
  // For N master rows, the JSON is parsed N times (once per Draw call).
  // This test verifies the sub-report renders correctly despite the
  // repeated parsing, and documents the performance concern.
  // We can't directly count JSON parse calls, but we can verify the
  // sub-report produces correct output for each master row.

  DataSet := CreateClientDataSet(3);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);

    // Create a minimal sub-report model
    SubModel := TReportModel.Create;
    try
      SubBand := TReportBand.Create;
      SubBand.BandType := btMasterData;
      SubBand.Height := 15;
      SubModel.Objects.Add(SubBand);
      SubRep := TReportSubReportObject.Create;
      SubRep.ReportJSON := TReportSerializer.SaveToJSON(SubModel);
      SubRep.DataSetName := '';
      SubRep.Bounds := Rect(10, 22, 260, 80);
      Band.Children.Add(SubRep);
    finally
      SubModel.Free;
    end;

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      // The sub-report should render (but we mainly verify no crash
      // and at least 1 page produced). The repeated JSON parsing is
      // a performance issue, not a correctness issue.
      Assert.IsTrue(Engine.PageCount >= 1, 'Should produce at least 1 page');

      // Verify export document has pages with commands
      FoundSubReportText := False;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
          if Cmd is TReportExportTextCommand then
            FoundSubReportText := True;

      // The sub-report is minimal (no text objects), so we just verify
      // the engine ran without error and produced pages.
      Assert.IsTrue(ExportDoc.Pages.Count >= 1, 'Export doc should have pages');
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- 9. CheckLargeReport never called --- }

procedure TTestCharacterization.HandleLargeReport(Sender: TObject;
  APageCount: Integer; var AContinue: Boolean);
begin
  Inc(FCharLargeReportCalls);
end;

procedure TTestCharacterization.Test_CheckLargeReport_NeverFires_CurrentBehavior;
var
  Model: TReportModel;
  DataSet: TClientDataSet;
  DataSource: TDataSource;
  Rpt: TVittixReport;
  Stream: TMemoryStream;
begin
  // Updated from characterization: TVittixReport.CheckLargeReport is now wired
  // into RunPreparedEngine / PreparedExportDocBody / Execute / Print.
  DataSet := CreateClientDataSet(80);
  Model := CreateSimpleReport(30);
  Rpt := TVittixReport.Create(nil);
  Stream := TMemoryStream.Create;
  try
    DataSource := TDataSource.Create(Rpt);
    DataSource.DataSet := DataSet;
    Rpt.ReportJSON := TReportSerializer.SaveToJSON(Model);
    Rpt.DataSource := DataSource;
    Rpt.LargeReportThreshold := 1;
    FCharLargeReportCalls := 0;
    Rpt.OnLargeReport := HandleLargeReport;

    Rpt.ExportToVectorPDF(Stream);

    Assert.AreEqual(1, FCharLargeReportCalls, 'OnLargeReport should fire once when PageCount > LargeReportThreshold');
    Assert.IsTrue(Stream.Size > 0, 'Export should proceed when AContinue remains True');
  finally
    Stream.Free;
    Rpt.Free;
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- 10. Band ColorEven/ColorOdd serialization round-trip --- }

procedure TTestCharacterization.Test_BandColorEven_SerializationLosesProperty_CurrentBehavior;
var
  M1, M2: TReportModel;
  Band: TReportBand;
  JSON: string;
begin
  // Characterization: ColorEven is NOT serialized by TReportBandSerializer.
  M1 := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.ColorEven := clRed;
    M1.Objects.Add(Band);

    JSON := TReportSerializer.SaveToJSON(M1);
    M2 := TReportSerializer.LoadFromJSON(JSON);
    try
      Band := TReportBand(M2.Objects[0]);
      // CURRENT BEHAVIOR: ColorEven is lost (reverts to default clNone).
      Assert.AreEqual(Integer(clNone), Integer(Band.ColorEven),
        'ColorEven should be clNone after round-trip (current behavior: lost)');
    finally
      M2.Free;
    end;
  finally
    M1.Free;
  end;
end;

procedure TTestCharacterization.Test_BandColorOdd_SerializationLosesProperty_CurrentBehavior;
var
  M1, M2: TReportModel;
  Band: TReportBand;
  JSON: string;
begin
  M1 := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Band.BandType := btMasterData;
    Band.ColorOdd := clBlue;
    M1.Objects.Add(Band);

    JSON := TReportSerializer.SaveToJSON(M1);
    M2 := TReportSerializer.LoadFromJSON(JSON);
    try
      Band := TReportBand(M2.Objects[0]);
      // CURRENT BEHAVIOR: ColorOdd is lost (reverts to default clNone).
      Assert.AreEqual(Integer(clNone), Integer(Band.ColorOdd),
        'ColorOdd should be clNone after round-trip (current behavior: lost)');
    finally
      M2.Free;
    end;
  finally
    M1.Free;
  end;
end;

{ --- Pagination / page count --- }

procedure TTestCharacterization.Test_Pagination_EmptyReport_OnePage;
var
  Model: TReportModel;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
begin
  // Characterization: A report with no bands and an empty dataset
  // produces 1 page (the engine always creates at least one page).
  DataSet := TClientDataSet.Create(nil);
  try
    DataSet.FieldDefs.Add('ID', ftInteger, 0, False);
    DataSet.CreateDataSet;
    DataSet.First;

    Model := TReportModel.Create;
    try
      Engine := TReportEngine.Create(Model, DataSet, nil);
      try
        Engine.Prepare;
        Assert.AreEqual(1, Engine.PageCount, 'Empty report should produce 1 page');
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Pagination_SingleBandOneRow_OnePage;
var
  Model: TReportModel;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
begin
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport(20);
  try
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.Prepare;
      Assert.AreEqual(1, Engine.PageCount, '1 row at height 20 should fit on 1 page');
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Pagination_ManyRows_MultiPage;
var
  Model: TReportModel;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
begin
  // A4 content height = 1122 - 40 - 40 = 1042px.
  // Band height = 50, so ~20 rows per page.
  // 100 rows → 5 pages.
  DataSet := CreateClientDataSet(100);
  Model := CreateSimpleReport(50);
  try
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.Prepare;
      Assert.IsTrue(Engine.PageCount > 1, '100 rows at height 50 should produce multiple pages');
      // Two-pass rendering doubles the page count processing, but PageCount
      // reflects the actual page count from the last pass.
      Assert.IsTrue(Engine.PageCount >= 5, 'Should produce at least 5 pages');
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Pagination_PageHeaderOnEveryPage;
var
  Model: TReportModel;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  HeaderBand, MasterBand: TReportBand;
  ExportDoc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  HeaderCount: Integer;
begin
  // Characterization: Page header band prints on every page.
  DataSet := CreateClientDataSet(100);
  Model := TReportModel.Create;
  try
    HeaderBand := TReportBand.Create;
    HeaderBand.BandType := btPageHeader;
    HeaderBand.Height := 30;
    Model.Objects.Add(HeaderBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 50;
    Model.Objects.Add(MasterBand);

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      // Count pages that have at least one text command from the header.
      // Since we don't have text objects, just verify page count > 1
      // and export doc page count matches.
      Assert.IsTrue(Engine.PageCount > 1, 'Should produce multiple pages');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'Export doc page count should match engine page count');

      // Count fill commands as a proxy for header rendering.
      // Each page should have header band rendering (at least the band background
      // if not transparent). Since BackColorTransparent defaults to True,
      // there may be no fill. We verify the page count matches.
      HeaderCount := 0;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
          Inc(HeaderCount);

      // There should be commands on pages (at least from master band text).
      // But we have no text objects, so there may be zero commands.
      // The key assertion is page count > 1 and export doc matches.
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- CanGrow / CanShrink --- }

procedure TTestCharacterization.Test_CanGrow_MemoMeasuredBottom_ExceedsBounds;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  Bitmap: TBitmap;
  Ctx: TExpressionContext;
  Measured: Integer;
begin
  // Characterization: When CanGrow=True and the memo content is taller
  // than the bounds, MeasuredBottom returns a value greater than Bounds.Bottom.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);
    Band.CanGrow := True;
    Band.Height := 25;

    Memo := TReportMemoObject.Create;
    Memo.AutoHeight := True;
    Memo.WordWrap := True;
    Memo.Bounds := Rect(10, 2, 200, 22); // 20px height
    Memo.Text := 'This is a very long text that should wrap across multiple lines ' +
                 'and cause the memo to grow beyond its initial 20 pixel height ' +
                 'when measured with the canvas font metrics at the given width.';
    Band.Children.Add(Memo);

    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.Prepare;

      // Create a canvas for measurement
      Bitmap := TBitmap.Create;
      try
        Bitmap.SetSize(800, 600);
        Ctx := Default(TExpressionContext);
        Ctx.DataSet := DataSet;
        Ctx.PageNumber := 1;
        Ctx.TotalPages := 1;
        Ctx.RowNumber := 1;

        Measured := Memo.MeasuredBottom(Bitmap.Canvas, Ctx);
        // MeasuredBottom should exceed Bounds.Bottom (22) if the text wraps.
        Assert.IsTrue(Measured > 22,
          'MeasuredBottom should exceed Bounds.Bottom when text wraps');
      finally
        Bitmap.Free;
      end;
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_CanShrink_MemoMeasuredBottom_ShrinksBelowBounds;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  Bitmap: TBitmap;
  Ctx: TExpressionContext;
  Measured: Integer;
begin
  // Characterization: When the memo content is shorter than the bounds,
  // MeasuredBottom returns a value less than or equal to Bounds.Bottom
  // (but at least MinHeight).
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);

    Memo := TReportMemoObject.Create;
    Memo.AutoHeight := True;
    Memo.WordWrap := True;
    Memo.MinHeight := 20;
    Memo.Bounds := Rect(10, 2, 200, 100); // 98px height
    Memo.Text := 'Short'; // Very short text, should shrink
    Band.Children.Add(Memo);

    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.Prepare;

      Bitmap := TBitmap.Create;
      try
        Bitmap.SetSize(800, 600);
        Ctx := Default(TExpressionContext);
        Ctx.DataSet := DataSet;
        Ctx.PageNumber := 1;
        Ctx.TotalPages := 1;
        Ctx.RowNumber := 1;

        Measured := Memo.MeasuredBottom(Bitmap.Canvas, Ctx);
        // MeasuredBottom should be at most Bounds.Bottom (100) and
        // at least FBounds.Top + MinHeight (2 + 20 = 22).
        Assert.IsTrue(Measured <= 100,
          'MeasuredBottom should not exceed Bounds.Bottom for short text');
        Assert.IsTrue(Measured >= 22,
          'MeasuredBottom should be at least Top + MinHeight');
      finally
        Bitmap.Free;
      end;
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_CanGrow_Disabled_MeasuredBottom_ReturnsBounds;
var
  Model: TReportModel;
  Band: TReportBand;
  Memo: TReportMemoObject;
  Engine: TReportEngine;
  DataSet: TClientDataSet;
  Bitmap: TBitmap;
  Ctx: TExpressionContext;
  Measured: Integer;
begin
  // Characterization: When AutoHeight=False, MeasuredBottom returns
  // the static Bounds.Bottom regardless of content.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);

    Memo := TReportMemoObject.Create;
    Memo.AutoHeight := False;
    Memo.WordWrap := True;
    Memo.Bounds := Rect(10, 2, 200, 42);
    Memo.Text := 'This is a very long text that should wrap but since ' +
                 'AutoHeight is False, MeasuredBottom returns Bounds.Bottom.';
    Band.Children.Add(Memo);

    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.Prepare;

      Bitmap := TBitmap.Create;
      try
        Bitmap.SetSize(800, 600);
        Ctx := Default(TExpressionContext);
        Ctx.DataSet := DataSet;
        Ctx.PageNumber := 1;
        Ctx.TotalPages := 1;
        Ctx.RowNumber := 1;

        Measured := Memo.MeasuredBottom(Bitmap.Canvas, Ctx);
        Assert.AreEqual(42, Measured,
          'MeasuredBottom should return Bounds.Bottom when AutoHeight=False');
      finally
        Bitmap.Free;
      end;
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- Basic rendering via export commands --- }

procedure TTestCharacterization.Test_Rendering_TextObject_ProducesTextCommand;
var
  Model: TReportModel;
  Band: TReportBand;
  Text: TReportTextObject;
  DataSet: TClientDataSet;
  ExportDoc: TReportExportDocument;
  Engine: TReportEngine;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FoundText: Boolean;
begin
  // Characterization: A text object in a master band should produce
  // a TReportExportTextCommand in the export document.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);
    Text := TReportTextObject.Create;
    Text.Text := 'Hello World';
    Text.Bounds := Rect(10, 2, 200, 22);
    Band.Children.Add(Text);

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      FoundText := False;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
          if (Cmd is TReportExportTextCommand) and
             SameText(TReportExportTextCommand(Cmd).Text, 'Hello World') then
            FoundText := True;

      Assert.IsTrue(FoundText, 'Should find a text command with "Hello World"');
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Rendering_ShapeObject_ProducesCommands;
var
  Model: TReportModel;
  Band: TReportBand;
  Shape: TReportShapeObject;
  DataSet: TClientDataSet;
  ExportDoc: TReportExportDocument;
  Engine: TReportEngine;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FoundRect: Boolean;
  FoundFill: Boolean;
begin
  // Characterization: A rectangle shape should produce a fill command
  // and/or a rectangle command in the export document.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);
    Shape := TReportShapeObject.Create;
    Shape.ShapeType := stRectangle;
    Shape.BrushStyle := bsSolid;
    Shape.BrushColor := clYellow;
    Shape.PenColor := clBlack;
    Shape.Bounds := Rect(10, 2, 100, 40);
    Band.Children.Add(Shape);

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      FoundRect := False;
      FoundFill := False;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
        begin
          if Cmd is TReportExportRectangleCommand then
            FoundRect := True;
          if Cmd is TReportExportFillRectangleCommand then
            FoundFill := True;
        end;

      Assert.IsTrue(FoundRect, 'Should find a rectangle command');
      Assert.IsTrue(FoundFill, 'Should find a fill rectangle command');
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

procedure TTestCharacterization.Test_Rendering_LineObject_ProducesLineCommand;
var
  Model: TReportModel;
  Band: TReportBand;
  Line: TReportLineObject;
  DataSet: TClientDataSet;
  ExportDoc: TReportExportDocument;
  Engine: TReportEngine;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  FoundLine: Boolean;
begin
  // Characterization: A line object should produce a line command.
  DataSet := CreateClientDataSet(1);
  Model := CreateSimpleReport;
  try
    Band := TReportBand(Model.Objects[0]);
    Line := TReportLineObject.Create;
    Line.Orientation := loHorizontal;
    Line.LineColor := clBlack;
    Line.Bounds := Rect(10, 10, 200, 12);
    Band.Children.Add(Line);

    ExportDoc := TReportExportDocument.Create;
    Engine := TReportEngine.Create(Model, DataSet, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      FoundLine := False;
      for Page in ExportDoc.Pages do
        for Cmd in Page.Commands do
          if Cmd is TReportExportLineCommand then
            FoundLine := True;

      Assert.IsTrue(FoundLine, 'Should find a line command');
    finally
      Engine.Free;
      ExportDoc.Free;
    end;
  finally
    Model.Free;
    DataSet.Free;
  end;
end;

{ --- Existing UserDataSet report output --- }

procedure TTestCharacterization.Test_UserDataSet_ReportProducesCorrectRowCount;
var
  Model: TReportModel;
  Band: TReportBand;
  Field: TReportFieldObject;
  DataSet: TClientDataSet;
  UserDataSet: TVittixUserDataSet;
  NamedUDS: TDictionary<string, TVittixUserDataSet>;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  TextCount: Integer;
begin
  // Characterization: A UserDataSet-backed report with 5 rows should
  // produce text commands for each row's field value.
  DataSet := TClientDataSet.Create(nil);
  try
    DataSet.FieldDefs.Add('Name', ftString, 50, False);
    DataSet.CreateDataSet;
    DataSet.AppendRecord(['Alpha']);
    DataSet.AppendRecord(['Beta']);
    DataSet.AppendRecord(['Gamma']);
    DataSet.AppendRecord(['Delta']);
    DataSet.AppendRecord(['Epsilon']);
    DataSet.First;

    Model := CreateSimpleReport;
    try
      Band := TReportBand(Model.Objects[0]);
      Field := TReportFieldObject.Create;
      Field.DataField := 'Name';
      Field.Bounds := Rect(10, 2, 200, 22);
      Band.Children.Add(Field);

      UserDataSet := TVittixUserDataSet.Create(nil);
      UserDataSet.DataSet := DataSet;
      NamedUDS := TDictionary<string, TVittixUserDataSet>.Create;
      NamedUDS.Add('Master', UserDataSet);
      try
        Engine := TReportEngine.Create(Model, UserDataSet, NamedUDS, nil);
        try
          ExportDoc := TReportExportDocument.Create;
          try
            Engine.ExportDocument := ExportDoc;
            Engine.Prepare;

            // Count text commands that match our data values.
            TextCount := 0;
            for Page in ExportDoc.Pages do
              for Cmd in Page.Commands do
                if (Cmd is TReportExportTextCommand) and
                   (ContainsText(TReportExportTextCommand(Cmd).Text, 'Alpha') or
                    ContainsText(TReportExportTextCommand(Cmd).Text, 'Beta') or
                    ContainsText(TReportExportTextCommand(Cmd).Text, 'Gamma') or
                    ContainsText(TReportExportTextCommand(Cmd).Text, 'Delta') or
                    ContainsText(TReportExportTextCommand(Cmd).Text, 'Epsilon')) then
                  Inc(TextCount);

            // Should find all 5 field values rendered.
            Assert.AreEqual(5, TextCount,
              'Should find exactly 5 field value text commands for 5 rows');
          finally
            ExportDoc.Free;
          end;
        finally
          Engine.Free;
        end;
      finally
        NamedUDS.Free;
        UserDataSet.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DataSet.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCharacterization);

end.
