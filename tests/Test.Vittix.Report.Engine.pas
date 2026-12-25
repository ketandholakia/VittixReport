unit Test.Vittix.Report.Engine;

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  System.Variants,
  Vcl.Graphics,
  Vcl.Imaging.PNGImage,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.PageSettings,
  Vittix.Report.Engine,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Context,
  Vittix.Report.LayoutBookmarks,
  Vittix.Report.Objects.Chart,
  Vittix.Report.Objects.CrossTab,
  Vittix.Report.UserDataSet,
  Vittix.Report.Serializer,
  Vittix.Report.Renderer,
  Vittix.Report.Expressions,
  Vittix.Report.Interfaces,
  Vittix.Report.Scripting,
  Vittix.Report.TraversalDiagnostics,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TTestReportEngine = class
  private
    FReport: TReportModel;
    FDataSet: TClientDataSet;
    FEngine: TReportEngine;
    FRaiseOnContinuationRow: Boolean;
    FContinuationFailureRow: Integer;
    class function BitmapsDiffer(const A, B: TBitmap): Boolean;
    procedure AlignFailureInject(AReport: TReportModel;
      AObject: TReportObject; const Script: string;
      var Context: TExpressionContext);
    procedure RaiseOnContinuationObject(AReport: TReportModel;
      AObject: TReportObject; const Script: string;
      var Context: TExpressionContext; var ACanPrint: Boolean);
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure Test_H01_DatasetStatePreservation;

    [Test]
    procedure Test_C01_FooterPageBreakRecursion;

    [Test]
    procedure Test_CrossTabCache_ResetBetweenPrepares;
    [Test]
    procedure Test_ChartCache_ResetBetweenPrepares;
    [Test]
    procedure Test_GroupBreak_NullTransitions_Fire;
    [Test]
    procedure Test_GroupBreak_TypeFlap_Fires;
    [Test]
    procedure Test_NestedGroupAggregates_UseOuterRange;
    [Test]
    procedure Test_ExplicitPageBreak_RepeatsColumnHeader;
    [Test]
    procedure Test_ChildPageBreak_RepeatsColumnHeader;
    [Test]
    procedure Test_SubReport_MeasuresDuringCountingPass;
    [Test]
    procedure Test_SubReport_PageBoundary_TwoPassPageCountStable;
    [Test]
    procedure Test_NestedSubReport_PageBoundary_CompletesAndRestoresDataSets;
    procedure Test_SubReport_FlatRowsContinueAcrossOrdinaryPages;
    [Test]
    procedure Test_SubReport_FlatContinuation_CancelAfterBoundaryThenPrepare;
    [Test]
    procedure Test_SubReport_FlatContinuation_RenderFailureThenPrepare;
    [Test]
    procedure Test_SubReport_NestedRowsContinueAcrossOrdinaryPages;
    [Test]
    procedure Test_SubReport_ThreeLevelNesting_StreamsAndRestores;
    [Test]
    procedure Test_SubReport_OverflowPagination_AndOversizedRowsForcedBreakClip;
    [Test]
    procedure Test_SubReport_LinkedTraversal_RequiresControlsEnabled;
    [Test]
    procedure Test_SubReport_FlushAlign_FailsWhenParentSnapshotLost;
    [Test]
    procedure Test_SubReport_FlushAlign_FailsWhenLinkParentUnresolvable;
    [Test]
    procedure Test_DP18_CrossTabTallerThanBand_NoBleedIntoNextBand;
    [Test]
    procedure Test_DP29_RowScopedAggregates_DoNotGrowCache;
    [Test]
    procedure Test_DP29_AggregateCache_CapEnforced_FIFO;
  end;

  TContinuationTestProgress = class(TInterfacedObject, IReportProgress)
  public
    CancelAtAdvance: Integer;
    AdvanceCount: Integer;
    Total: Integer;
    procedure SetTotal(const ATotal: Integer);
    procedure Advance(const ACurrent: Integer);
    function IsCancelled: Boolean;
  end;

  { Event harness for a purely event-driven TVittixUserDataSet whose group
    column returns deliberately type-flapped Variants. }
  TUDSFlapHarness = class
  public
    Row: Integer;
    GValues: TArray<Variant>;
    procedure DoFirst(Sender: TObject);
    procedure DoNext(Sender: TObject);
    procedure DoEof(Sender: TObject; var AEof: Boolean);
    procedure DoGetValue(Sender: TObject; const AFieldName: string;
      var AValue: Variant);
  end;

  { DP-34 / M-22: counts the bookmark calls the engine makes into its
    borrowed dataset, so the lifecycle contract is observable without
    provoking a use-after-free. }
  TBookmarkCountingDataSet = class(TClientDataSet)
  public
    GetBookmarkCalls: Integer;
    FreeBookmarkCalls: Integer;
    function GetBookmark: TBookmark; override;
    procedure FreeBookmark(Bookmark: TBookmark); override;
  end;

  { Bookmark restore contract under a failing dataset: RestoreDataSetBookmark
    must free the captured bookmark even when GotoBookmark raises, and the
    original exception must stay primary when the free itself also fails.
    TDataSet.GotoBookmark is static and dispatches to the virtual
    InternalGotoBookmark, so the raise hook lives there - the observable
    behavior ("GotoBookmark raises") is the same for RestoreDataSetBookmark. }
  EBookmarkTestPrimary = class(Exception);
  EBookmarkTestCleanup = class(Exception);

  TBookmarkFailingDataSet = class(TClientDataSet)
  protected
    procedure InternalGotoBookmark(Bookmark: {$IFDEF FPC}Pointer{$ELSE}TBookmark{$ENDIF}); override;
  public
    GotoBookmarkCalls: Integer;
    FreeBookmarkCalls: Integer;
    RaiseOnGotoBookmark: ExceptClass;
    RaiseOnFreeBookmark: ExceptClass;
    procedure FreeBookmark(Bookmark: TBookmark); override;
  end;

  [TestFixture]
  TBookmarkRestoreExceptionTests = class
  private
    function BuildDataSetWithBookmark: TBookmarkFailingDataSet;
  public
    [Test]
    procedure Test_GotoBookmarkRaises_BookmarkStillFreed;
    [Test]
    procedure Test_FreeBookmarkAlsoRaises_OriginalExceptionWins;
    [Test]
    procedure Test_NormalRestore_FreesBookmarkOnce;
  end;

  { DP-34 / M-22: the engine borrows its dataset; while prepared it may hold
    dataset-owned bookmarks.  The contract:
      - DetachDataSet releases those bookmarks while the dataset is valid
        and forgets the dataset (safe to call repeatedly);
      - after detach (or when no bookmarks are held) the destroy path must
        not touch the borrowed dataset at all. }
  [TestFixture]
  TEngineDataSetLifetimeTests = class
  private
    function BuildGroupedDataSet: TBookmarkCountingDataSet;
    function BuildGroupedReport: TReportModel;
  public
    [Test]
    procedure Test_DetachDataSet_ReleasesHeldBookmarksWhileValid;
    [Test]
    procedure Test_Destroy_NoHeldBookmarks_DoesNotTouchDataSet;
    [Test]
    procedure Test_PostDetach_DatasetMayDieFirst;
  end;

implementation

{ TTestReportEngine }

procedure TTestReportEngine.Setup;
begin
  FReport := TReportModel.Create;
  FDataSet := TClientDataSet.Create(nil);
  FDataSet.FieldDefs.Add('ID', ftInteger, 0, False);
  FDataSet.FieldDefs.Add('Name', ftString, 50, False);
  FDataSet.CreateDataSet;
  
  // Add some sample data
  FDataSet.AppendRecord([1, 'First']);
  FDataSet.AppendRecord([2, 'Second']);
  FDataSet.AppendRecord([3, 'Third']);
  
  FEngine := TReportEngine.Create(FReport, FDataSet);
end;

procedure TTestReportEngine.TearDown;
begin
  FEngine.Free;
  FDataSet.Free;
  FReport.Free;
end;

procedure TTestReportEngine.Test_H01_DatasetStatePreservation;
var
  ExpectedID: Integer;
  LMasterBand: TReportBand;
begin
  // Set dataset to a specific position
  FDataSet.First;
  FDataSet.Next; // Now at ID = 2
  ExpectedID := FDataSet.FieldByName('ID').AsInteger;
  
  // Add a master band so the engine actually traverses the dataset
  LMasterBand := TReportBand.Create;
  LMasterBand.BandType := btMasterData;
  LMasterBand.Height := 20;
  FReport.Objects.Add(LMasterBand);

  // Run the report
  FEngine.Prepare;

  // Verify the dataset is NOT at EOF and is at the same record
  Assert.IsFalse(FDataSet.Eof, 'Dataset should not be at EOF after Prepare');
  Assert.AreEqual(ExpectedID, FDataSet.FieldByName('ID').AsInteger, 'Dataset position should be restored');
end;

procedure TTestReportEngine.Test_C01_FooterPageBreakRecursion;
var
  LFooterBand: TReportBand;
  LChildObj: TReportTextObject;
  LMasterBand: TReportBand;
begin
  // Set up a simple master band to force at least one page
  LMasterBand := TReportBand.Create;
  LMasterBand.BandType := btMasterData;
  LMasterBand.Height := 20;
  FReport.Objects.Add(LMasterBand);

  // Set up a footer band with an object that requests a page break
  LFooterBand := TReportBand.Create;
  LFooterBand.BandType := btPageFooter;
  LFooterBand.Height := 50;

  LChildObj := TReportTextObject.Create;
  LChildObj.PageBreakBefore := True; // This is the malicious property causing C-01
  LFooterBand.Children.Add(LChildObj);
  FReport.Objects.Add(LFooterBand);

  // If C-01 is present, this will cause a Stack Overflow
  // If guarded properly, Prepare will complete successfully
  FEngine.Prepare;

  // If we reach here without a stack overflow, the test passes
  Assert.Pass('No infinite recursion triggered by footer page break');
end;

{ DP-12 / H-6 helpers }

function LoadPngBitmap(const APath: string): TBitmap;
var
  Png: TPngImage;
begin
  Png := TPngImage.Create;
  try
    Png.LoadFromFile(APath);
    Result := TBitmap.Create;
    try
      Result.PixelFormat := pf32bit;
      Result.Assign(Png);
    except
      Result.Free;
      raise;
    end;
  finally
    Png.Free;
  end;
end;

class function TTestReportEngine.BitmapsDiffer(const A, B: TBitmap): Boolean;
var
  X, Y: Integer;
  RowA, RowB: PByteArray;
begin
  Result := False;
  if (A.Width <> B.Width) or (A.Height <> B.Height) then
    Exit(True);
  for Y := 0 to A.Height - 1 do
  begin
    RowA := A.ScanLine[Y];
    RowB := B.ScanLine[Y];
    for X := 0 to (A.Width * 4) - 1 do
      if RowA[X] <> RowB[X] then
        Exit(True);
  end;
end;

procedure TTestReportEngine.RaiseOnContinuationObject(AReport: TReportModel;
  AObject: TReportObject; const Script: string;
  var Context: TExpressionContext; var ACanPrint: Boolean);
begin
  if FRaiseOnContinuationRow and not Context.IsCountingPass and
     Assigned(Context.DataSet) and
     (Context.DataSet.FieldByName('ID').AsInteger = FContinuationFailureRow) then
    raise Exception.Create('injected continuation render failure');
end;

procedure TContinuationTestProgress.SetTotal(const ATotal: Integer);
begin
  Total := ATotal;
end;

procedure TContinuationTestProgress.Advance(const ACurrent: Integer);
begin
  Inc(AdvanceCount);
end;

function TContinuationTestProgress.IsCancelled: Boolean;
begin
  Result := (CancelAtAdvance > 0) and
    (AdvanceCount >= CancelAtAdvance);
end;

procedure BuildFlatContinuationFixture(AMasterDS, AChildDS: TClientDataSet;
  ANamedDataSets: TDictionary<string, TDataSet>; AModel, AChildModel: TReportModel;
  const APrefix: string; out AMarker: TReportTextObject;
  out AFooterBand: TReportBand);
var
  MasterBand, ChildBand: TReportBand;
  SubReport: TReportSubReportObject;
  FooterText: TReportTextObject;
  MasterID, RowID: Integer;
begin
  AMasterDS.FieldDefs.Add('ID', ftInteger);
  AMasterDS.CreateDataSet;
  for MasterID := 1 to 2 do
    AMasterDS.AppendRecord([MasterID]);
  AMasterDS.First;

  AChildDS.FieldDefs.Add('ID', ftInteger);
  AChildDS.FieldDefs.Add('MasterID', ftInteger);
  AChildDS.FieldDefs.Add('Marker', ftString, 40);
  AChildDS.CreateDataSet;
  for MasterID := 1 to 2 do
    for RowID := 1 to 30 do
      AChildDS.AppendRecord([RowID, MasterID,
        Format('%s-%d-%2.2d', [APrefix, MasterID, RowID])]);
  AChildDS.First;
  ANamedDataSets.Add('ChildRows', AChildDS);

  ChildBand := TReportBand.Create;
  ChildBand.BandType := btMasterData;
  ChildBand.Height := 30;
  AMarker := TReportTextObject.Create;
  AMarker.DataField := 'Marker';
  AMarker.OnBeforePrint := 'raise-continuation';
  AMarker.Bounds := Rect(4, 4, 180, 26);
  ChildBand.Children.Add(AMarker);
  AChildModel.Objects.Add(ChildBand);

  MasterBand := TReportBand.Create;
  MasterBand.BandType := btMasterData;
  MasterBand.Height := 40;
  MasterBand.CanGrow := True;
  SubReport := TReportSubReportObject.Create;
  SubReport.ReportJSON := TReportSerializer.SaveToJSON(AChildModel);
  SubReport.DataSetName := 'ChildRows';
  SubReport.MasterField := 'ID';
  SubReport.DetailField := 'MasterID';
  SubReport.Bounds := Rect(5, 2, 260, 170);
  SubReport.Transparent := True;
  SubReport.BorderVisible := False;
  MasterBand.Children.Add(SubReport);
  AModel.Objects.Add(MasterBand);

  AFooterBand := TReportBand.Create;
  AFooterBand.BandType := btPageFooter;
  AFooterBand.Height := 24;
  FooterText := TReportTextObject.Create;
  FooterText.Text := 'CONTINUATION-FOOTER';
  FooterText.Bounds := Rect(4, 2, 220, 20);
  AFooterBand.Children.Add(FooterText);
  AModel.Objects.Add(AFooterBand);

  AModel.PageSettings.PaperSize := psCustom;
  AModel.PageSettings.CustomWidth := 400;
  AModel.PageSettings.CustomHeight := 500;
  AModel.PageSettings.Margins := TReportMargins.Default;
end;

procedure CollectContinuationMarkers(ADocument: TReportExportDocument;
  const APrefix: string; AValues: TStrings; APageIndexes: TList<Integer>);
var
  PageIndex: Integer;
  Page: TReportExportPage;
  Command: TReportExportCommand;
  TextCommand: TReportExportTextCommand;
begin
  for PageIndex := 0 to ADocument.Pages.Count - 1 do
  begin
    Page := ADocument.Pages[PageIndex];
    for Command in Page.Commands do
      if Command is TReportExportTextCommand then
      begin
        TextCommand := TReportExportTextCommand(Command);
        if Copy(TextCommand.Text, 1, Length(APrefix)) = APrefix then
        begin
          AValues.Add(TextCommand.Text);
          if Assigned(APageIndexes) then
            APageIndexes.Add(PageIndex);
        end;
      end;
  end;
end;

function FirstImageSourceForDoc(ADoc: TReportExportDocument): string;
var
  Cmd: TReportExportCommand;
begin
  Result := '';
  for Cmd in ADoc.Pages[0].Commands do
    if Cmd is TReportExportImageCommand then
      Exit(TReportExportImageCommand(Cmd).Source);
end;

{ Builds one summary band (printed once) holding AObj as a band child -
  the normal placement, which is exactly what the engine's per-pass cache
  reset must reach. Renders twice with one mutated Amount value and hands
  back the two captured rasterizations. The export document deletes its
  temp PNGs on free, so the captures are loaded BEFORE the documents die.
  Caller owns both bitmaps. }
procedure RenderCapturedTwice(ADataSet: TClientDataSet; AObj: TReportObject;
  out ABmp1, ABmp2: TBitmap);
var
  Model: TReportModel;
  Band: TReportBand;
  Engine: TReportEngine;
  Doc1, Doc2: TReportExportDocument;
begin
  ABmp1 := nil;
  ABmp2 := nil;
  Model := TReportModel.Create;
  try
    Band := TReportBand.Create;
    Band.BandType := btReportSummary;
    Band.Height := 160;
    AObj.Bounds := Rect(10, 10, 300, 150);
    Band.Children.Add(AObj);
    Model.Objects.Add(Band);

    Doc1 := TReportExportDocument.Create;
    try
      Doc2 := TReportExportDocument.Create;
      try
        Engine := TReportEngine.Create(Model, ADataSet);
        try
          Engine.ExportDocument := Doc1;
          Engine.Prepare;
          ABmp1 := LoadPngBitmap(FirstImageSourceForDoc(Doc1));
          try
            // Change one data value; shape stays the same. A latched data
            // cache re-renders the OLD values (H-6).
            ADataSet.First;
            ADataSet.Edit;
            ADataSet.FieldByName('Amount').AsFloat := 999;
            ADataSet.Post;

            Engine.ExportDocument := Doc2;
            Engine.Prepare;
            ABmp2 := LoadPngBitmap(FirstImageSourceForDoc(Doc2));
          except
            FreeAndNil(ABmp1);
            raise;
          end;
        finally
          Engine.Free;
        end;
      finally
        Doc2.Free;
        Doc1.Free;
      end;
    finally
      Doc1 := nil;
    end;
  finally
    Model.Free;
  end;
end;

procedure TTestReportEngine.Test_CrossTabCache_ResetBetweenPrepares;
var
  DS: TClientDataSet;
  CT: TReportCrossTabObject;
  Bmp1, Bmp2: TBitmap;
begin
  // DP-12 / H-6: FMatrixPrepared latched for the object's lifetime, so
  // re-preparing the same model against changed data drew the stale
  // crosstab. Render twice with one mutated cell; the second capture must
  // differ (pre-fix both captures are identical).
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Region', ftString, 20);
    DS.FieldDefs.Add('Product', ftString, 20);
    DS.FieldDefs.Add('Amount', ftFloat);
    DS.CreateDataSet;
    DS.AppendRecord(['East', 'A', 10.0]);
    DS.AppendRecord(['East', 'B', 20.0]);
    DS.AppendRecord(['West', 'A', 30.0]);
    DS.AppendRecord(['West', 'B', 40.0]);
    DS.First;

    CT := TReportCrossTabObject.Create;
    CT.RowField := 'Region';
    CT.ColumnField := 'Product';
    CT.CellField := 'Amount';
    CT.Aggregate := caSum;

    RenderCapturedTwice(DS, CT, Bmp1, Bmp2);
    try
      Assert.IsTrue(BitmapsDiffer(Bmp1, Bmp2),
        'second render must reflect the changed data; identical captures ' +
        'mean the crosstab data cache stayed latched across prepares');
    finally
      Bmp2.Free;
      Bmp1.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_ChartCache_ResetBetweenPrepares;
var
  DS: TClientDataSet;
  Chart: TReportChartObject;
  Bmp1, Bmp2: TBitmap;
begin
  // Same contract for TReportChartObject (FDataPrepared latch): bar heights
  // must follow the mutated value in the second render.
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Region', ftString, 20);
    DS.FieldDefs.Add('Product', ftString, 20);
    DS.FieldDefs.Add('Amount', ftFloat);
    DS.CreateDataSet;
    DS.AppendRecord(['East', 'A', 10.0]);
    DS.AppendRecord(['East', 'B', 20.0]);
    DS.AppendRecord(['West', 'A', 30.0]);
    DS.AppendRecord(['West', 'B', 40.0]);
    DS.First;

    Chart := TReportChartObject.Create;
    Chart.ChartType := ctBar;
    Chart.DataFieldLabel := 'Product';
    Chart.DataFieldValue := 'Amount';
    Chart.ShowLegend := False;

    RenderCapturedTwice(DS, Chart, Bmp1, Bmp2);
    try
      Assert.IsTrue(BitmapsDiffer(Bmp1, Bmp2),
        'second render must reflect the changed data; identical captures ' +
        'mean the chart data cache stayed latched across prepares');
    finally
      Bmp2.Free;
      Bmp1.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_GroupBreak_NullTransitions_Fire;
var
  DS: TClientDataSet;
  Model: TReportModel;
  GH, GF: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  HeaderCount: Integer;
begin
  // DP-16 / M-6: DetectGroupBreak compared 'NewValue <> FLastGroupValues'.
  // With a non-Null stored value and a NULL field the '<>' yields Null
  // (falsy), so value->NULL transitions NEVER fired a group break, and
  // type-flapped values could be coerced-equal. Trace for [NULL,'A',NULL,'B']:
  // pre-fix only the initial open fires (1 header); post-fix all four
  // transitions fire (4 headers, footer between each).
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('G', ftString, 10);
    DS.CreateDataSet;
    DS.AppendRecord([Null]);
    DS.AppendRecord(['A']);
    DS.AppendRecord([Null]);
    DS.AppendRecord(['B']);
    DS.First;
    // The test is only meaningful if the rows really carry NULL variants.
    Assert.IsTrue(VarIsNull(DS.FieldByName('G').Value), 'fixture row1 must be NULL');
    DS.Next;
    Assert.IsFalse(VarIsNull(DS.FieldByName('G').Value), 'fixture row2 must be ''A''');
    DS.Next;
    Assert.IsTrue(VarIsNull(DS.FieldByName('G').Value), 'fixture row3 must be NULL');
    DS.Next;
    Assert.IsFalse(VarIsNull(DS.FieldByName('G').Value), 'fixture row4 must be ''B''');
    DS.First;

    Model := TReportModel.Create;
    try
      GH := TReportBand.Create;
      GH.BandType := btGroupHeader;
      GH.GroupField := 'G';
      GH.GroupLevel := 0;
      GH.Height := 20;
      Txt := TReportTextObject.Create;
      Txt.Text := 'GRP';
      Txt.Bounds := Rect(10, 2, 100, 18);
      GH.Children.Add(Txt);
      Model.Objects.Add(GH);

      GF := TReportBand.Create;
      GF.BandType := btGroupFooter;
      GF.GroupField := 'G';
      GF.GroupLevel := 0;
      GF.Height := 20;
      Model.Objects.Add(GF);

      Engine := TReportEngine.Create(Model, DS);
      try
        Doc := TReportExportDocument.Create;
        try
          Engine.ExportDocument := Doc;
          Engine.Prepare;

          HeaderCount := 0;
          for Cmd in Doc.Pages[0].Commands do
            if (Cmd is TReportExportTextCommand) and
               (TReportExportTextCommand(Cmd).Text = 'GRP') then
              Inc(HeaderCount);

          Assert.AreEqual(4, HeaderCount,
            'each NULL<->value group transition must fire a header ' +
            '(pre-fix: 1 - value->NULL transitions never broke)');
        finally
          Doc.Free;
        end;
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

{ TUDSFlapHarness }

procedure TUDSFlapHarness.DoFirst(Sender: TObject);
begin
  Row := 0;
end;

procedure TUDSFlapHarness.DoNext(Sender: TObject);
begin
  Inc(Row);
end;

procedure TUDSFlapHarness.DoEof(Sender: TObject; var AEof: Boolean);
begin
  AEof := Row > High(GValues);
end;

procedure TUDSFlapHarness.DoGetValue(Sender: TObject; const AFieldName: string;
  var AValue: Variant);
begin
  if AFieldName = 'G' then
    AValue := GValues[Row];
end;

procedure TTestReportEngine.Test_GroupBreak_TypeFlap_Fires;
var
  UDS: TVittixUserDataSet;
  Harness: TUDSFlapHarness;
  Model: TReportModel;
  GH, GF: TReportBand;
  Txt: TReportTextObject;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Cmd: TReportExportCommand;
  HeaderCount: Integer;
begin
  // DP-16 / M-6 (the coercion face): DetectGroupBreak compared with
  // '<>', which coerces across variant types - integer 1 and string '1'
  // compared equal, so adjacent rows with type-flapped values silently
  // merged into one group. UDS rows are raw Variants, so this is a
  // realistic host-data shape. VarSameValue compares without coercion.
  Harness := TUDSFlapHarness.Create;
  try
    Harness.Row := 0;
    Harness.GValues := TArray<Variant>.Create(1, '1');  // integer vs string

    UDS := TVittixUserDataSet.Create(nil);
    try
      UDS.OnFirst := Harness.DoFirst;
      UDS.OnNext := Harness.DoNext;
      UDS.OnEof := Harness.DoEof;
      UDS.OnGetValue := Harness.DoGetValue;

      Model := TReportModel.Create;
      try
        GH := TReportBand.Create;
        GH.BandType := btGroupHeader;
        GH.GroupField := 'G';
        GH.GroupLevel := 0;
        GH.Height := 20;
        Txt := TReportTextObject.Create;
        Txt.Text := 'GRP';
        Txt.Bounds := Rect(10, 2, 100, 18);
        GH.Children.Add(Txt);
        Model.Objects.Add(GH);

        GF := TReportBand.Create;
        GF.BandType := btGroupFooter;
        GF.GroupField := 'G';
        GF.GroupLevel := 0;
        GF.Height := 20;
        Model.Objects.Add(GF);

        Engine := TReportEngine.Create(Model, UDS, nil, nil);
        try
          Doc := TReportExportDocument.Create;
          try
            Engine.ExportDocument := Doc;
            Engine.Prepare;

            HeaderCount := 0;
            for Cmd in Doc.Pages[0].Commands do
              if (Cmd is TReportExportTextCommand) and
                 (TReportExportTextCommand(Cmd).Text = 'GRP') then
                Inc(HeaderCount);

            Assert.AreEqual(2, HeaderCount,
              'integer 1 and string ''1'' are distinct group values; ' +
              'pre-fix they coerced equal and merged into one group');
          finally
            Doc.Free;
          end;
        finally
          Engine.Free;
        end;
      finally
        Model.Free;
      end;
    finally
      UDS.Free;
    end;
  finally
    Harness.Free;
  end;
end;

procedure TTestReportEngine.Test_NestedGroupAggregates_UseOuterRange;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Band: TReportBand;
  Obj: TReportTextObject;
  Cmd: TReportExportCommand;
  Values: TStringList;
begin
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Region', ftString, 20);
    DS.FieldDefs.Add('Product', ftString, 20);
    DS.FieldDefs.Add('Amount', ftFloat);
    DS.CreateDataSet;
    DS.AppendRecord(['East', 'A', 10.0]);
    DS.AppendRecord(['East', 'B', 20.0]);
    DS.AppendRecord(['West', 'A', 30.0]);
    DS.AppendRecord(['West', 'B', 40.0]);
    DS.First;

    Model := TReportModel.Create;
    try
      Band := TReportBand.Create;
      Band.BandType := btMasterData;
      Band.Height := 20;
      Obj := TReportTextObject.Create;
      Obj.DataField := 'Amount';
      Obj.Bounds := Rect(10, 2, 100, 18);
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Band := TReportBand.Create;
      Band.BandType := btGroupHeader;
      Band.GroupField := 'Region';
      Band.GroupLevel := 0;
      Band.Height := 5;
      Model.Objects.Add(Band);

      Band := TReportBand.Create;
      Band.BandType := btGroupHeader;
      Band.GroupField := 'Product';
      Band.GroupLevel := 1;
      Band.Height := 5;
      Model.Objects.Add(Band);

      Band := TReportBand.Create;
      Band.BandType := btGroupFooter;
      Band.GroupField := 'Product';
      Band.GroupLevel := 1;
      Band.Height := 20;
      Obj := TReportTextObject.Create;
      Obj.Expression := 'SUM([Amount])';
      Obj.Bounds := Rect(10, 2, 100, 18);
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Band := TReportBand.Create;
      Band.BandType := btGroupFooter;
      Band.GroupField := 'Region';
      Band.GroupLevel := 0;
      Band.Height := 20;
      Obj := TReportTextObject.Create;
      Obj.Expression := 'SUM([Amount])';
      Obj.Bounds := Rect(10, 2, 100, 18);
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Doc := TReportExportDocument.Create;
      try
        Engine := TReportEngine.Create(Model, DS);
        try
          Engine.ExportDocument := Doc;
          Engine.Prepare;

          Values := TStringList.Create;
          try
            for Cmd in Doc.Pages[0].Commands do
              if Cmd is TReportExportTextCommand then
                Values.Add(TReportExportTextCommand(Cmd).Text);

            Assert.IsTrue(Values.IndexOf('30') >= 0,
              'nested group output must contain the East region total 30');
            Assert.IsTrue(Values.IndexOf('70') >= 0,
              'nested group output must contain the West region total 70');
          finally
            Values.Free;
          end;
        finally
          Engine.Free;
        end;
      finally
        Doc.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_ExplicitPageBreak_RepeatsColumnHeader;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Band: TReportBand;
  Obj: TReportTextObject;
  Cmd: TReportExportCommand;
  HeaderCount: Integer;
  PageIndex: Integer;
begin
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('ID', ftInteger);
    DS.CreateDataSet;
    DS.AppendRecord([1]);
    DS.AppendRecord([2]);
    DS.First;

    Model := TReportModel.Create;
    try
      Band := TReportBand.Create;
      Band.BandType := btColumnHeader;
      Band.Height := 20;
      Obj := TReportTextObject.Create;
      Obj.Text := 'COLUMN';
      Obj.Bounds := Rect(10, 2, 100, 18);
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Band := TReportBand.Create;
      Band.BandType := btMasterData;
      Band.Height := 100;
      Band.StartNewPage := True;
      Model.Objects.Add(Band);

      Doc := TReportExportDocument.Create;
      try
        Engine := TReportEngine.Create(Model, DS);
        try
          Engine.ExportDocument := Doc;
          Engine.Prepare;
          HeaderCount := 0;
          for Cmd in Doc.Pages[0].Commands do
            if (Cmd is TReportExportTextCommand) and
               (TReportExportTextCommand(Cmd).Text = 'COLUMN') then
              Inc(HeaderCount);
          for PageIndex := 1 to Doc.Pages.Count - 1 do
            for Cmd in Doc.Pages[PageIndex].Commands do
              if (Cmd is TReportExportTextCommand) and
                 (TReportExportTextCommand(Cmd).Text = 'COLUMN') then
                Inc(HeaderCount);
          Assert.AreEqual(Engine.PageCount, HeaderCount,
            'explicit page breaks must repeat the column header once per page');
        finally
          Engine.Free;
        end;
      finally
        Doc.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_ChildPageBreak_RepeatsColumnHeader;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Band: TReportBand;
  Obj: TReportTextObject;
  Cmd: TReportExportCommand;
  HeaderCount: Integer;
  Page: TReportExportPage;
begin
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('ID', ftInteger);
    DS.CreateDataSet;
    DS.AppendRecord([1]);
    DS.First;

    Model := TReportModel.Create;
    try
      Band := TReportBand.Create;
      Band.BandType := btColumnHeader;
      Band.Height := 20;
      Obj := TReportTextObject.Create;
      Obj.Text := 'COLUMN';
      Obj.Bounds := Rect(10, 2, 100, 18);
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Band := TReportBand.Create;
      Band.BandType := btMasterData;
      Band.Height := 100;
      Obj := TReportTextObject.Create;
      Obj.Text := 'ROW';
      Obj.PageBreakBefore := True;
      Obj.Bounds := Rect(10, 2, 100, 18);
      Band.Children.Add(Obj);
      Model.Objects.Add(Band);

      Doc := TReportExportDocument.Create;
      try
        Engine := TReportEngine.Create(Model, DS);
        try
          Engine.ExportDocument := Doc;
          Engine.Prepare;
          HeaderCount := 0;
          for Page in Doc.Pages do
            for Cmd in Page.Commands do
              if (Cmd is TReportExportTextCommand) and
                 (TReportExportTextCommand(Cmd).Text = 'COLUMN') then
                Inc(HeaderCount);
          Assert.AreEqual(Engine.PageCount, HeaderCount,
            'child page breaks must repeat the column header once per page');
        finally
          Engine.Free;
        end;
      finally
        Doc.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_MeasuresDuringCountingPass;
var
  DS: TClientDataSet;
  SubModel: TReportModel;
  SubBand: TReportBand;
  SubReport: TReportSubReportObject;
  Bitmap: TBitmap;
  Context: TExpressionContext;
  Measured: Integer;
  OriginalRecNo: Integer;
begin
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('ID', ftInteger);
    DS.CreateDataSet;
    DS.AppendRecord([1]);
    DS.AppendRecord([2]);
    DS.AppendRecord([3]);
    DS.First;
    OriginalRecNo := DS.RecNo;

    SubModel := TReportModel.Create;
    try
      SubBand := TReportBand.Create;
      SubBand.BandType := btMasterData;
      SubBand.Height := 30;
      SubModel.Objects.Add(SubBand);

      SubReport := TReportSubReportObject.Create;
      try
        SubReport.ReportJSON := TReportSerializer.SaveToJSON(SubModel);
        SubReport.Bounds := Rect(10, 10, 200, 30);

        Bitmap := TBitmap.Create;
        try
          Bitmap.SetSize(400, 400);
          Context := Default(TExpressionContext);
          Context.DataSet := DS;
          Context.IsCountingPass := True;
          Measured := SubReport.MeasuredBottom(Bitmap.Canvas, Context);

          Assert.IsTrue(Measured > SubReport.Bounds.Bottom,
            'counting-pass measurement must include rendered subreport rows');
          Assert.AreEqual(OriginalRecNo, DS.RecNo,
            'subreport measurement must restore the dataset position');
        finally
          Bitmap.Free;
        end;
      finally
        SubReport.Free;
      end;
    finally
      SubModel.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_PageBoundary_TwoPassPageCountStable;
var
  MasterDS, DetailDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, SubModel: TReportModel;
  MasterBand, SubBand: TReportBand;
  SubReport, Marker: TReportObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  I: Integer;
  MasterRecNo, DetailRecNo: Integer;
  Page: TReportExportPage;
begin
  MasterDS := TClientDataSet.Create(nil);
  DetailDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  SubModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;
    MasterRecNo := MasterDS.RecNo;

    DetailDS.FieldDefs.Add('ID', ftInteger);
    DetailDS.FieldDefs.Add('Marker', ftString, 40);
    DetailDS.CreateDataSet;
    for I := 1 to 30 do
      DetailDS.AppendRecord([I, Format('detail-%d', [I])]);
    DetailDS.First;
    DetailRecNo := DetailDS.RecNo;
    NamedDataSets.Add('DetailRows', DetailDS);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := True;
    Model.Objects.Add(MasterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    SubBand := TReportBand.Create;
    SubBand.BandType := btMasterData;
    SubBand.Height := 30;
    Marker := TReportTextObject.Create;
    TReportTextObject(Marker).Text := '[Marker]';
    TReportTextObject(Marker).DataField := 'Marker';
    TReportTextObject(Marker).Bounds := Rect(4, 4, 180, 26);
    SubBand.Children.Add(Marker);
    SubModel.Objects.Add(SubBand);

    SubReport := TReportSubReportObject.Create;
    TReportSubReportObject(SubReport).ReportJSON :=
      TReportSerializer.SaveToJSON(SubModel);
    TReportSubReportObject(SubReport).DataSetName := 'DetailRows';
    TReportSubReportObject(SubReport).Bounds := Rect(5, 2, 260, 170);
    MasterBand.Children.Add(SubReport);

    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      Assert.IsTrue(Engine.PageCount > 1,
        'a tall subreport must force more than one page');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'counting and rendering passes must produce the same page count');
      for Page in ExportDoc.Pages do
        Assert.IsTrue(Page.Commands.Count > 0,
          'subreport pagination must not introduce a blank page');
      Assert.AreEqual(MasterRecNo, MasterDS.RecNo,
        'parent dataset position must be restored');
      Assert.AreEqual(DetailRecNo, DetailDS.RecNo,
        'subreport dataset position must be restored');
    finally
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
    SubModel.Free;
    Model.Free;
    NamedDataSets.Free;
    DetailDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_NestedSubReport_PageBoundary_CompletesAndRestoresDataSets;
var
  MasterDS, DetailDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, OuterModel, InnerModel: TReportModel;
  MasterBand, OuterBand, InnerBand: TReportBand;
  OuterSubReport, InnerSubReport: TReportSubReportObject;
  OuterMarker, InnerMarker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  I: Integer;
  MasterRecNo, DetailRecNo: Integer;
  Page: TReportExportPage;
begin
  MasterDS := TClientDataSet.Create(nil);
  DetailDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  OuterModel := TReportModel.Create;
  InnerModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;
    MasterRecNo := MasterDS.RecNo;

    DetailDS.FieldDefs.Add('ID', ftInteger);
    DetailDS.CreateDataSet;
    for I := 1 to 24 do
      DetailDS.AppendRecord([I]);
    DetailDS.First;
    DetailRecNo := DetailDS.RecNo;
    NamedDataSets.Add('NestedRows', DetailDS);

    InnerBand := TReportBand.Create;
    InnerBand.BandType := btMasterData;
    InnerBand.Height := 28;
    InnerMarker := TReportTextObject.Create;
    InnerMarker.Text := 'inner';
    InnerMarker.Bounds := Rect(4, 4, 180, 24);
    InnerBand.Children.Add(InnerMarker);
    InnerModel.Objects.Add(InnerBand);

    OuterBand := TReportBand.Create;
    OuterBand.BandType := btMasterData;
    OuterBand.Height := 35;
    OuterMarker := TReportTextObject.Create;
    OuterMarker.Text := 'outer';
    OuterMarker.Bounds := Rect(4, 4, 180, 24);
    OuterBand.Children.Add(OuterMarker);
    InnerSubReport := TReportSubReportObject.Create;
    InnerSubReport.ReportJSON := TReportSerializer.SaveToJSON(InnerModel);
    InnerSubReport.DataSetName := 'NestedRows';
    InnerSubReport.Bounds := Rect(5, 25, 260, 155);
    OuterBand.Children.Add(InnerSubReport);
    OuterModel.Objects.Add(OuterBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := True;
    OuterSubReport := TReportSubReportObject.Create;
    OuterSubReport.ReportJSON := TReportSerializer.SaveToJSON(OuterModel);
    OuterSubReport.DataSetName := 'NestedRows';
    OuterSubReport.Bounds := Rect(5, 2, 260, 180);
    MasterBand.Children.Add(OuterSubReport);
    Model.Objects.Add(MasterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      Assert.IsTrue(Engine.PageCount > 1,
        'nested subreport fixture must cross a page boundary');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'nested subreport counting and rendering page counts must agree');
      for Page in ExportDoc.Pages do
        Assert.IsTrue(Page.Commands.Count > 0,
          'nested subreport pagination must not create blank pages');
      Assert.AreEqual(MasterRecNo, MasterDS.RecNo,
        'parent dataset position must be restored');
      Assert.AreEqual(DetailRecNo, DetailDS.RecNo,
        'nested subreport dataset position must be restored');
    finally
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
    InnerModel.Free;
    OuterModel.Free;
    Model.Free;
    NamedDataSets.Free;
    DetailDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_FlatRowsContinueAcrossOrdinaryPages;
var
  MasterDS, ChildDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, ChildModel: TReportModel;
  MasterBand, ChildBand: TReportBand;
  FooterBand: TReportBand;
  SubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  FooterText: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Command: TReportExportCommand;
  TextCommand: TReportExportTextCommand;
  MarkerCount: Integer;
  FooterCount: Integer;
  MarkerValues: TStringList;
  MarkerPages: TList<Integer>;
  Page: TReportExportPage;
  PageIndex: Integer;
  ExpectedPageIndex: Integer;
  ExpectedY: Integer;
  ExpectedRowTop: Integer;
  PrintableBottom: Integer;
  I: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  ChildDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  ChildModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;

    ChildDS.FieldDefs.Add('ID', ftInteger);
    ChildDS.FieldDefs.Add('Marker', ftString, 32);
    ChildDS.CreateDataSet;
    for I := 1 to 30 do
      ChildDS.AppendRecord([I, Format('ROW-%4.4d', [I])]);
    ChildDS.First;
    NamedDataSets.Add('ChildRows', ChildDS);

    ChildBand := TReportBand.Create;
    ChildBand.BandType := btMasterData;
    ChildBand.Height := 30;
    Marker := TReportTextObject.Create;
    Marker.DataField := 'Marker';
    Marker.Bounds := Rect(4, 4, 180, 26);
    ChildBand.Children.Add(Marker);
    ChildModel.Objects.Add(ChildBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := True;
    SubReport := TReportSubReportObject.Create;
    SubReport.ReportJSON := TReportSerializer.SaveToJSON(ChildModel);
    SubReport.DataSetName := 'ChildRows';
    SubReport.Bounds := Rect(5, 2, 260, 170);
    SubReport.Transparent := True;
    SubReport.BorderVisible := False;
    MasterBand.Children.Add(SubReport);
    Model.Objects.Add(MasterBand);
    FooterBand := TReportBand.Create;
    FooterBand.BandType := btPageFooter;
    FooterBand.Height := 24;
    FooterText := TReportTextObject.Create;
    FooterText.Text := 'CONTINUATION-FOOTER';
    FooterText.Bounds := Rect(4, 2, 220, 20);
    FooterBand.Children.Add(FooterText);
    Model.Objects.Add(FooterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      Assert.IsTrue(Engine.PageCount > 1,
        'ordinary preparation must continue flat child rows across pages');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'continuation must keep metafile and export page counts aligned');
      MarkerCount := 0;
      FooterCount := 0;
      MarkerValues := TStringList.Create;
      MarkerPages := TList<Integer>.Create;
      try
      try
        for PageIndex := 0 to ExportDoc.Pages.Count - 1 do
        begin
          Page := ExportDoc.Pages[PageIndex];
          Assert.IsTrue(Page.Commands.Count > 0,
            'continuation must not create a blank page');
          for Command in Page.Commands do
            if Command is TReportExportTextCommand then
            begin
              TextCommand := TReportExportTextCommand(Command);
              if Copy(TextCommand.Text, 1, 4) = 'ROW-' then
              begin
                Inc(MarkerCount);
                MarkerValues.Add(TextCommand.Text);
                MarkerPages.Add(PageIndex);
                Assert.IsTrue(TextCommand.Bounds.Top >= Model.PageSettings.Margins.Top,
                  'planned continuation rows stay below the printable top margin');
                Assert.IsTrue(TextCommand.Bounds.Bottom <=
                  Page.Height - Model.PageSettings.Margins.Bottom - FooterBand.Height,
                  'planned continuation rows stay above the reserved footer area');
              end;
              if TextCommand.Text = 'CONTINUATION-FOOTER' then
              begin
                Inc(FooterCount);
                Assert.IsTrue(TextCommand.Bounds.Top > (Page.Height div 2),
                  'page footer command is positioned in the lower page area');
              end;
            end;
        end;
        Assert.AreEqual(30, MarkerCount,
          'every child row must be present in the rendered command pages');
        Assert.AreEqual(Engine.PageCount, FooterCount,
          'every completed page has exactly one footer');
        for I := 1 to 30 do
          Assert.AreEqual(Format('ROW-%4.4d', [I]), MarkerValues[I - 1],
            'flat continuation preserves child dataset order');

        { Independently simulate the documented row-height/page-footer
          budget and compare each marker with its expected page. }
        ExpectedPageIndex := 0;
        ExpectedY := Model.PageSettings.Margins.Top;
        PrintableBottom := Model.PageSettings.PageHeight -
          Model.PageSettings.Margins.Bottom - FooterBand.Height;
        for I := 0 to MarkerPages.Count - 1 do
        begin
          ExpectedRowTop := 0;
          if I = 0 then
            ExpectedRowTop := SubReport.Bounds.Top + 2;
          if ExpectedY + ExpectedRowTop + ChildBand.Height > PrintableBottom then
          begin
            Inc(ExpectedPageIndex);
            ExpectedY := Model.PageSettings.Margins.Top;
            ExpectedRowTop := 0;
          end;
          Assert.AreEqual(ExpectedPageIndex, MarkerPages[I],
            'each marker is captured on the page predicted by the row and footer bounds');
          ExpectedY := ExpectedY + ExpectedRowTop + ChildBand.Height;
        end;
        Assert.IsTrue(MarkerPages[0] = 0,
          'the first planned row remains on the first page');
        Assert.IsTrue(MarkerPages[MarkerPages.Count - 1] = Engine.PageCount - 1,
          'the final planned row reaches the last continuation page');
      finally
        MarkerPages.Free;
      end;
      finally
        MarkerValues.Free;
      end;
      Assert.AreEqual(1, MasterDS.RecNo,
        'ordinary continuation must restore the parent cursor');
      Assert.AreEqual(1, ChildDS.RecNo,
        'ordinary continuation must restore the child cursor');
      Engine.Prepare;
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'repeated Prepare replaces captured pages instead of appending duplicates');
    finally
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
    ChildModel.Free;
    Model.Free;
    NamedDataSets.Free;
    ChildDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_FlatContinuation_CancelAfterBoundaryThenPrepare;
var
  MasterDS, ChildDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, ChildModel: TReportModel;
  FooterBand: TReportBand;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  ProgressObject: TContinuationTestProgress;
  Progress: IReportProgress;
  Values, ExpectedValues: TStringList;
  PageIndexes: TList<Integer>;
  I, MasterID, RowID: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  ChildDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  ChildModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  Values := TStringList.Create;
  PageIndexes := TList<Integer>.Create;
  try
    BuildFlatContinuationFixture(MasterDS, ChildDS, NamedDataSets, Model,
      ChildModel, 'CANCEL', Marker, FooterBand);
    MasterDS.First;
    ChildDS.First;
    ProgressObject := TContinuationTestProgress.Create;
    ProgressObject.CancelAtAdvance := 1;
    ProgressObject.AdvanceCount := 0;
    Progress := ProgressObject;
    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, Progress);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      Assert.IsTrue(Engine.PageCount > 1,
        'the first master row crosses a continuation page before cancellation is observed');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'cancelled preparation retains aligned partial metafile and export pages');
      CollectContinuationMarkers(ExportDoc, 'CANCEL-', Values, PageIndexes);
      Assert.AreEqual(30, Values.Count,
        'cancellation after the first master row retains its completed continuation output');
      Assert.IsTrue(PageIndexes[PageIndexes.Count - 1] > 0,
        'the retained partial output proves continuation crossed a page boundary');
      for I := 0 to Values.Count - 1 do
        Assert.AreEqual(Format('CANCEL-1-%2.2d', [I + 1]), Values[I],
          'cancellation retains only the first master row in source order');
      Assert.AreEqual(1, MasterDS.RecNo,
        'cancellation restores the primary dataset position');
      Assert.AreEqual(1, ChildDS.RecNo,
        'cancellation restores the continuation dataset position');
      Assert.IsFalse(MasterDS.ControlsDisabled,
        'cancellation restores primary controls');
      Assert.IsFalse(ChildDS.ControlsDisabled,
        'cancellation restores continuation controls');

      { A caller may prepare again after discarding the partial result. }
      ProgressObject.CancelAtAdvance := 0;
      ProgressObject.AdvanceCount := 0;
      Values.Clear;
      PageIndexes.Clear;
      Engine.Prepare;
      CollectContinuationMarkers(ExportDoc, 'CANCEL-', Values, PageIndexes);
      Assert.AreEqual(60, Values.Count,
        'successful retry replaces partial export commands and renders both masters');
      Assert.AreEqual(Engine.PageCount, Engine.Pages.Count,
        'successful retry replaces partial metafile pages');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'successful retry replaces partial export pages');
      ExpectedValues := TStringList.Create;
      try
        for MasterID := 1 to 2 do
          for RowID := 1 to 30 do
            ExpectedValues.Add(Format('CANCEL-%d-%2.2d', [MasterID, RowID]));
        Assert.AreEqual(ExpectedValues.Text, Values.Text,
          'retry has no stale, duplicated, or omitted continuation rows');
      finally
        ExpectedValues.Free;
      end;
    finally
      Engine.Free;
      Progress := nil;
    end;
  finally
    PageIndexes.Free;
    Values.Free;
    ExportDoc.Free;
    ChildModel.Free;
    Model.Free;
    NamedDataSets.Free;
    ChildDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_FlatContinuation_RenderFailureThenPrepare;
var
  MasterDS, ChildDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, ChildModel: TReportModel;
  FooterBand: TReportBand;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Values, ExpectedValues: TStringList;
  Raised: Boolean;
  I, MasterID, RowID: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  ChildDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  ChildModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  Values := TStringList.Create;
  try
    BuildFlatContinuationFixture(MasterDS, ChildDS, NamedDataSets, Model,
      ChildModel, 'FAIL', Marker, FooterBand);
    MasterDS.First;
    ChildDS.First;
    FRaiseOnContinuationRow := True;
    FContinuationFailureRow := 18; // beyond the first page's planned rows
    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.ScriptEngine.OnObjectBeforePrint := RaiseOnContinuationObject;
      Raised := False;
      try
        Engine.Prepare;
      except
        on E: EReportException do
          Raised := Pos('injected continuation render failure', E.Message) > 0;
      end;
      Assert.IsTrue(Raised,
        'the injected failure occurs while drawing a planned continuation row');
      Assert.IsTrue(Engine.PageCount > 1,
        'the continuation crossed a page before the injected failure');
      Assert.IsTrue(Engine.Pages.Count > 0,
        'the failed preparation retains its documented partial metafile output');
      Assert.IsTrue(ExportDoc.Pages.Count > 0,
        'the failed preparation retains its documented partial export output');
      CollectContinuationMarkers(ExportDoc, 'FAIL-', Values, nil);
      Assert.IsTrue(Values.Count > 0,
        'partial export commands from rows before the failure remain observable');
      Assert.IsTrue(Values.Count < 30,
        'the failed row and following rows are absent from partial output');
      Assert.AreEqual(1, MasterDS.RecNo,
        'render failure restores the primary dataset position');
      Assert.AreEqual(1, ChildDS.RecNo,
        'render failure restores the continuation dataset position');
      Assert.IsFalse(MasterDS.ControlsDisabled,
        'render failure restores primary controls');
      Assert.IsFalse(ChildDS.ControlsDisabled,
        'render failure restores continuation controls');

      FRaiseOnContinuationRow := False;
      Values.Clear;
      Engine.Prepare;
      CollectContinuationMarkers(ExportDoc, 'FAIL-', Values, nil);
      Assert.AreEqual(60, Values.Count,
        'successful retry replaces partial export commands and renders both masters');
      Assert.AreEqual(Engine.PageCount, Engine.Pages.Count,
        'successful retry replaces partial metafile pages');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'successful retry replaces partial export pages');
      ExpectedValues := TStringList.Create;
      try
        for MasterID := 1 to 2 do
          for RowID := 1 to 30 do
            ExpectedValues.Add(Format('FAIL-%d-%2.2d', [MasterID, RowID]));
        Assert.AreEqual(ExpectedValues.Text, Values.Text,
          'retry has no stale, duplicated, or omitted continuation rows');
      finally
        ExpectedValues.Free;
      end;
    finally
      Engine.Free;
    end;
  finally
    FRaiseOnContinuationRow := False;
    Values.Free;
    ExportDoc.Free;
    ChildModel.Free;
    Model.Free;
    NamedDataSets.Free;
    ChildDS.Free;
    MasterDS.Free;
  end;
end;


procedure TTestReportEngine.Test_SubReport_NestedRowsContinueAcrossOrdinaryPages;
var
  MasterDS, OuterDS, InnerDS: TClientDataSet;
  MasterSrc, OuterSrc: TDataSource;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, OuterModel, InnerModel: TReportModel;
  MasterBand, OuterBand, InnerBand: TReportBand;
  OuterSubReport, InnerSubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Command: TReportExportCommand;
  TextCommand: TReportExportTextCommand;
  MarkerCount: Integer;
  Page: TReportExportPage;
  Values, ExpectedValues: TStringList;
  I: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  OuterDS := TClientDataSet.Create(nil);
  InnerDS := TClientDataSet.Create(nil);
  MasterSrc := TDataSource.Create(nil);
  OuterSrc := TDataSource.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  OuterModel := TReportModel.Create;
  InnerModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;

    OuterDS.FieldDefs.Add('ID', ftInteger);
    OuterDS.FieldDefs.Add('MasterID', ftInteger);
    OuterDS.CreateDataSet;
    OuterDS.AppendRecord([10, 1]);
    OuterDS.AppendRecord([11, 1]);
    OuterDS.AppendRecord([20, 1]);
    MasterSrc.DataSet := MasterDS;
    OuterDS.IndexFieldNames := 'MasterID';
    OuterDS.MasterFields := 'ID';
    OuterDS.MasterSource := MasterSrc;
    OuterDS.First;
    NamedDataSets.Add('OuterRows', OuterDS);

    InnerDS.FieldDefs.Add('OuterID', ftInteger);
    InnerDS.FieldDefs.Add('Marker', ftString, 32);
    InnerDS.CreateDataSet;
    // Grouped insertion + 'OuterID;Marker' index: the detail index needs a
    // deterministic tie-breaker, because TClientDataSet's master-link view
    // order within equal OuterID keys is otherwise unspecified (insertion
    // order is not preserved across master navigation). Same logical data.
    for I := 1 to 10 do
      InnerDS.AppendRecord([10, Format('NEST-A%2.2d', [I])]);
    for I := 1 to 10 do
      InnerDS.AppendRecord([11, Format('NEST-B%2.2d', [I])]);
    for I := 1 to 10 do
      InnerDS.AppendRecord([20, Format('NEST-C%2.2d', [I])]);
    OuterSrc.DataSet := OuterDS;
    InnerDS.IndexFieldNames := 'OuterID;Marker';
    InnerDS.MasterFields := 'ID';
    InnerDS.MasterSource := OuterSrc;
    InnerDS.First;
    ExpectedValues := TStringList.Create;
    try
      OuterDS.First;
      while not OuterDS.Eof do
      begin
        InnerDS.First;
        Assert.AreEqual(10, InnerDS.RecordCount,
          'each outer row exposes its own ten inner rows');
        while not InnerDS.Eof do
        begin
          ExpectedValues.Add(InnerDS.FieldByName('Marker').AsString);
          InnerDS.Next;
        end;
        OuterDS.Next;
      end;
    finally
      ExpectedValues.Free;
    end;
    OuterDS.First;
    InnerDS.First;
    NamedDataSets.Add('InnerRows', InnerDS);

    InnerBand := TReportBand.Create;
    InnerBand.BandType := btMasterData;
    InnerBand.Height := 30;
    Marker := TReportTextObject.Create;
    Marker.DataField := 'Marker';
    Marker.Bounds := Rect(4, 4, 180, 26);
    InnerBand.Children.Add(Marker);
    InnerModel.Objects.Add(InnerBand);

    OuterBand := TReportBand.Create;
    OuterBand.BandType := btMasterData;
    OuterBand.Height := 40;
    InnerSubReport := TReportSubReportObject.Create;
    InnerSubReport.ReportJSON := TReportSerializer.SaveToJSON(InnerModel);
    InnerSubReport.DataSetName := 'InnerRows';
    InnerSubReport.MasterField := 'ID';
    InnerSubReport.DetailField := 'OuterID';
    InnerSubReport.Bounds := Rect(5, 2, 250, 170);
    InnerSubReport.Transparent := True;
    InnerSubReport.BorderVisible := False;
    OuterBand.Children.Add(InnerSubReport);
    OuterModel.Objects.Add(OuterBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := True;
    OuterSubReport := TReportSubReportObject.Create;
    OuterSubReport.ReportJSON := TReportSerializer.SaveToJSON(OuterModel);
    OuterSubReport.DataSetName := 'OuterRows';
    OuterSubReport.MasterField := 'ID';
    OuterSubReport.DetailField := 'MasterID';
    OuterSubReport.Bounds := Rect(5, 2, 260, 170);
    OuterSubReport.Transparent := True;
    OuterSubReport.BorderVisible := False;
    MasterBand.Children.Add(OuterSubReport);
    Model.Objects.Add(MasterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      Assert.IsTrue(Engine.PageCount > 1,
        'ordinary preparation must continue nested child rows across pages');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'nested continuation must keep metafile and export page counts aligned');
      MarkerCount := 0;
      Values := TStringList.Create;
      try
      for Page in ExportDoc.Pages do
      begin
        Assert.IsTrue(Page.Commands.Count > 0,
          'nested continuation must not create a blank page');
        for Command in Page.Commands do
          if Command is TReportExportTextCommand then
          begin
            TextCommand := TReportExportTextCommand(Command);
            if Copy(TextCommand.Text, 1, 5) = 'NEST-' then
            begin
              Inc(MarkerCount);
              Values.Add(TextCommand.Text);
            end;
          end;
      end;
      Assert.AreEqual(30, MarkerCount,
        'every nested child row must be present in the rendered command pages');
      ExpectedValues := TStringList.Create;
      try
        OuterDS.First;
        while not OuterDS.Eof do
        begin
          InnerDS.First;
          while not InnerDS.Eof do
          begin
            ExpectedValues.Add(InnerDS.FieldByName('Marker').AsString);
            InnerDS.Next;
          end;
          OuterDS.Next;
        end;
        Assert.AreEqual(ExpectedValues.Text, Values.Text,
          'nested output preserves each changing linked visible set in dataset order');
      finally
        ExpectedValues.Free;
      end;
      finally
        Values.Free;
      end;
      Assert.AreEqual(1, MasterDS.RecNo,
        'nested continuation must restore the parent dataset position');
      Assert.IsFalse(OuterDS.IsEmpty,
        'nested continuation leaves the outer linked view available');
      InnerDS.First;
      Assert.AreEqual(OuterDS.FieldByName('ID').AsInteger,
        InnerDS.FieldByName('OuterID').AsInteger,
        'nested continuation leaves the inner view linked to its current outer row');
      Assert.IsFalse(MasterDS.ControlsDisabled,
        'nested continuation preserves master controls');
      Assert.IsFalse(OuterDS.ControlsDisabled,
        'nested continuation preserves outer linked controls');
      Assert.IsFalse(InnerDS.ControlsDisabled,
        'nested continuation preserves inner linked controls');
    finally
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
    InnerModel.Free;
    OuterModel.Free;
    Model.Free;
    NamedDataSets.Free;
    OuterSrc.Free;
    MasterSrc.Free;
    InnerDS.Free;
    OuterDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_ThreeLevelNesting_StreamsAndRestores;
var
  MasterDS, ChildDS, GrandDS, LeafDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, ChildModel, GrandModel, LeafModel: TReportModel;
  MasterBand, ChildBand, GrandBand, LeafBand: TReportBand;
  RootSubReport, ChildSubReport, GrandSubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Values: TStringList;
  Page: TReportExportPage;
  Command: TReportExportCommand;
  TextCommand: TReportExportTextCommand;
  I: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  ChildDS := TClientDataSet.Create(nil);
  GrandDS := TClientDataSet.Create(nil);
  LeafDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  ChildModel := TReportModel.Create;
  GrandModel := TReportModel.Create;
  LeafModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  Values := TStringList.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;

    ChildDS.FieldDefs.Add('ID', ftInteger);
    ChildDS.FieldDefs.Add('MasterID', ftInteger);
    ChildDS.CreateDataSet;
    ChildDS.AppendRecord([10, 1]);
    ChildDS.First;
    NamedDataSets.Add('ChildRows', ChildDS);

    GrandDS.FieldDefs.Add('ID', ftInteger);
    GrandDS.FieldDefs.Add('ChildID', ftInteger);
    GrandDS.CreateDataSet;
    GrandDS.AppendRecord([100, 10]);
    GrandDS.First;
    NamedDataSets.Add('GrandRows', GrandDS);

    LeafDS.FieldDefs.Add('GrandID', ftInteger);
    LeafDS.FieldDefs.Add('Marker', ftString, 24);
    LeafDS.CreateDataSet;
    for I := 1 to 10 do
      LeafDS.AppendRecord([100, Format('LEGACY-%2.2d', [I])]);
    LeafDS.First;
    NamedDataSets.Add('LeafRows', LeafDS);

    LeafBand := TReportBand.Create;
    LeafBand.BandType := btMasterData;
    LeafBand.Height := 20;
    Marker := TReportTextObject.Create;
    Marker.DataField := 'Marker';
    Marker.Bounds := Rect(2, 1, 150, 18);
    LeafBand.Children.Add(Marker);
    LeafModel.Objects.Add(LeafBand);

    GrandBand := TReportBand.Create;
    GrandBand.BandType := btMasterData;
    GrandBand.Height := 30;
    GrandSubReport := TReportSubReportObject.Create;
    GrandSubReport.ReportJSON := TReportSerializer.SaveToJSON(LeafModel);
    GrandSubReport.DataSetName := 'LeafRows';
    GrandSubReport.MasterField := 'ID';
    GrandSubReport.DetailField := 'GrandID';
    GrandSubReport.Bounds := Rect(0, 0, 170, 55);
    GrandSubReport.Transparent := True;
    GrandSubReport.BorderVisible := False;
    GrandBand.Children.Add(GrandSubReport);
    GrandModel.Objects.Add(GrandBand);

    ChildBand := TReportBand.Create;
    ChildBand.BandType := btMasterData;
    ChildBand.Height := 40;
    ChildSubReport := TReportSubReportObject.Create;
    ChildSubReport.ReportJSON := TReportSerializer.SaveToJSON(GrandModel);
    ChildSubReport.DataSetName := 'GrandRows';
    ChildSubReport.MasterField := 'ID';
    ChildSubReport.DetailField := 'ChildID';
    ChildSubReport.Bounds := Rect(0, 0, 220, 100);
    ChildSubReport.Transparent := True;
    ChildSubReport.BorderVisible := False;
    ChildBand.Children.Add(ChildSubReport);
    ChildModel.Objects.Add(ChildBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 60;
    MasterBand.CanGrow := True;
    RootSubReport := TReportSubReportObject.Create;
    RootSubReport.ReportJSON := TReportSerializer.SaveToJSON(ChildModel);
    RootSubReport.DataSetName := 'ChildRows';
    RootSubReport.MasterField := 'ID';
    RootSubReport.DetailField := 'MasterID';
    RootSubReport.Bounds := Rect(5, 2, 270, 150);
    RootSubReport.Transparent := True;
    RootSubReport.BorderVisible := False;
    MasterBand.Children.Add(RootSubReport);
    Model.Objects.Add(MasterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      // Approved Phase-2 contract: third-level nesting streams through the
      // planner/stream architecture (same envelope the accepted suite uses:
      // bounded page count, every row exactly once, datasets restored).
      Assert.IsTrue(Engine.PageCount <= 12,
        'three-level streaming stays within the accepted page-count envelope');
      for Page in ExportDoc.Pages do
        for Command in Page.Commands do
          if Command is TReportExportTextCommand then
          begin
            TextCommand := TReportExportTextCommand(Command);
            if Copy(TextCommand.Text, 1, 7) = 'LEGACY-' then
              Values.Add(TextCommand.Text);
          end;
      Assert.AreEqual(10, Values.Count,
        'every leaf row is streamed exactly once across all nesting levels');
      for I := 1 to Values.Count do
        Assert.AreEqual(Format('LEGACY-%2.2d', [I]), Values[I - 1],
          'streaming preserves the leaf rows in dataset order');
      Assert.AreEqual(1, MasterDS.RecNo,
        'streaming restores the primary dataset position');
      Assert.AreEqual(1, ChildDS.RecNo,
        'streaming restores the child dataset position');
      Assert.AreEqual(1, GrandDS.RecNo,
        'streaming restores the grandchild dataset position');
      Assert.AreEqual(1, LeafDS.RecNo,
        'streaming restores the leaf dataset position');
      Assert.IsFalse(ChildDS.ControlsDisabled,
        'streaming restores child controls');
      Assert.IsFalse(GrandDS.ControlsDisabled,
        'streaming restores grandchild controls');
      Assert.IsFalse(LeafDS.ControlsDisabled,
        'streaming restores leaf controls');
    finally
      Engine.Free;
    end;
  finally
    Values.Free;
    ExportDoc.Free;
    LeafModel.Free;
    GrandModel.Free;
    ChildModel.Free;
    Model.Free;
    NamedDataSets.Free;
    LeafDS.Free;
    GrandDS.Free;
    ChildDS.Free;
    MasterDS.Free;
  end;
end;


procedure TTestReportEngine.Test_SubReport_OverflowPagination_AndOversizedRowsForcedBreakClip;
var
  ChildDS: TClientDataSet;
  NamedDataSets: TDictionary<string, TDataSet>;
  ChildModel: TReportModel;
  MasterBand, ChildBand: TReportBand;
  SubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc, ExportDoc2: TReportExportDocument;
  Page: TReportExportPage;
  Command: TReportExportCommand;
  TextCommand: TReportExportTextCommand;
  MarkerCount: Integer;
  MarkerCounts: TDictionary<string, Integer>;
  ExpectedMarker: string;
  V: Integer;
  I: Integer;
begin
  ChildDS := TClientDataSet.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  ChildModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    ChildDS.FieldDefs.Add('Marker', ftString, 32);
    ChildDS.CreateDataSet;
    for I := 1 to 30 do
      ChildDS.AppendRecord([Format('OVERFLOW-%2.2d', [I])]);
    ChildDS.First;
    NamedDataSets.Add('OverflowRows', ChildDS);

    ChildBand := TReportBand.Create;
    ChildBand.BandType := btMasterData;
    ChildBand.Height := 30;
    Marker := TReportTextObject.Create;
    Marker.DataField := 'Marker';
    Marker.Bounds := Rect(2, 2, 190, 26);
    ChildBand.Children.Add(Marker);
    ChildModel.Objects.Add(ChildBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := False; // layout the field-based continuation declined
    SubReport := TReportSubReportObject.Create;
    SubReport.ReportJSON := TReportSerializer.SaveToJSON(ChildModel);
    SubReport.DataSetName := 'OverflowRows';
    SubReport.Bounds := Rect(4, 2, 250, 102);
    SubReport.Transparent := True;
    SubReport.BorderVisible := False;
    MasterBand.Children.Add(SubReport);
    FReport.Objects.Add(MasterBand);

    // Small custom page so the streamed overflow genuinely crosses page
    // boundaries (same fixture geometry as the PageBoundary tests).
    FReport.PageSettings.PaperSize := psCustom;
    FReport.PageSettings.CustomWidth := 400;
    FReport.PageSettings.CustomHeight := 500;
    FReport.PageSettings.Margins := TReportMargins.Default;

    Engine := TReportEngine.Create(FReport, FDataSet, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;

      // Approved contract change (planner/stream architecture): the layout
      // the field-based continuation declined now streams and paginates.
      Assert.IsTrue(Engine.PageCount > 1,
        'overflowing subreport content must paginate instead of raising');
      Assert.AreEqual(Engine.PageCount, ExportDoc.Pages.Count,
        'counting and rendering passes must agree on the page count');
      MarkerCount := 0;
      for Page in ExportDoc.Pages do
      begin
        Assert.IsTrue(Page.Commands.Count > 0,
          'subreport pagination must not introduce a blank page');
        for Command in Page.Commands do
          if Command is TReportExportTextCommand then
          begin
            TextCommand := TReportExportTextCommand(Command);
            if Pos('OVERFLOW-', TextCommand.Text) > 0 then
              Inc(MarkerCount);
          end;
      end;
      Assert.AreEqual(FDataSet.RecordCount * 30, MarkerCount,
        'every subreport row must be rendered exactly once per master record');
      Assert.AreEqual(1, ChildDS.RecNo,
        'subreport dataset position must be restored after streaming');
    finally
      Engine.Free;
    end;

    MasterBand.CanGrow := True;
    ChildBand.Height := 2000;
    SubReport.ReportJSON := TReportSerializer.SaveToJSON(ChildModel);
    // Accepted planner/stream contract for oversized rows: a row taller than
    // one printable page is terminated by a single forced break and clipped
    // (mirrors Test_FlatStreaming_OversizedRow_SingleForcedBreak_NoLoop).
    // Page-count bound, derived from that lifecycle: every oversized row
    // consumes at most two pages (one forced-break page + one clipped-paint
    // page), plus at most one lead page and at most one blank page per
    // master record. For childRows=30 x masterRows=3 that is
    // 1 + 2*90 + 3 = 184 - a finite, content-derived bound, not a magic
    // number. The empirically observed count for this fixture is ~93.
    ExportDoc2 := TReportExportDocument.Create;
    Engine := TReportEngine.Create(FReport, FDataSet, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc2;
      Engine.Prepare;
      Assert.IsTrue(Engine.PageCount <= 1 + 2 * (30 * FDataSet.RecordCount) + FDataSet.RecordCount,
        'oversized rows terminate via forced breaks: bounded, content-derived page count');
      // Per-marker occurrence counts: each of OVERFLOW-01..OVERFLOW-30 must
      // appear exactly once per master record. Per-marker counting means a
      // duplicated marker and a missing marker cannot cancel each other out
      // inside an aggregate total.
      MarkerCounts := TDictionary<string, Integer>.Create;
      try
        for Page in ExportDoc2.Pages do
          for Command in Page.Commands do
            if Command is TReportExportTextCommand then
            begin
              TextCommand := TReportExportTextCommand(Command);
              if Pos('OVERFLOW-', TextCommand.Text) > 0 then
              begin
                if not MarkerCounts.TryGetValue(TextCommand.Text, V) then
                  V := 0;
                MarkerCounts.AddOrSetValue(TextCommand.Text, V + 1);
              end;
            end;
        for I := 1 to 30 do
        begin
          ExpectedMarker := Format('OVERFLOW-%2.2d', [I]);
          MarkerCounts.TryGetValue(ExpectedMarker, V);
          Assert.AreEqual(FDataSet.RecordCount, V,
            Format('%s must be clipped-painted exactly once per master record', [ExpectedMarker]));
        end;
      finally
        MarkerCounts.Free;
      end;
      Assert.AreEqual(1, ChildDS.RecNo,
        'oversized-row streams restore the subreport dataset position');
    finally
      Engine.Free;
      ExportDoc2.Free;
    end;
  finally
    ExportDoc.Free;
    NamedDataSets.Free;
    ChildModel.Free;
    ChildDS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_LinkedTraversal_RequiresControlsEnabled;
var
  MasterDS, ChildDS: TClientDataSet;
  LinkSource: TDataSource;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, ChildModel: TReportModel;
  MasterBand, ChildBand: TReportBand;
  SubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  Raised: Boolean;
  I: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  ChildDS := TClientDataSet.Create(nil);
  LinkSource := TDataSource.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  ChildModel := TReportModel.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;

    ChildDS.FieldDefs.Add('ID', ftInteger);
    ChildDS.FieldDefs.Add('ParentID', ftInteger);
    ChildDS.FieldDefs.Add('Label', ftString, 32);
    ChildDS.CreateDataSet;
    for I := 1 to 5 do
      ChildDS.AppendRecord([I, 1, Format('LINKED-%2.2d', [I])]);
    ChildDS.First;

    // Master-linked child dataset whose controls the host suspended: the
    // engine must reject the traversal contract loudly instead of silently
    // re-enabling controls it did not disable.
    LinkSource.DataSet := MasterDS;
    ChildDS.MasterSource := LinkSource;
    ChildDS.IndexFieldNames := 'ParentID';
    ChildDS.DisableControls;
    NamedDataSets.Add('ChildRows', ChildDS);

    ChildBand := TReportBand.Create;
    ChildBand.BandType := btMasterData;
    ChildBand.Height := 30;
    Marker := TReportTextObject.Create;
    Marker.DataField := 'Label';
    Marker.Bounds := Rect(2, 2, 190, 26);
    ChildBand.Children.Add(Marker);
    ChildModel.Objects.Add(ChildBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    SubReport := TReportSubReportObject.Create;
    SubReport.ReportJSON := TReportSerializer.SaveToJSON(ChildModel);
    SubReport.DataSetName := 'ChildRows';
    SubReport.MasterField := 'ID';
    SubReport.DetailField := 'ParentID';
    SubReport.Bounds := Rect(4, 2, 250, 102);
    SubReport.Transparent := True;
    SubReport.BorderVisible := False;
    MasterBand.Children.Add(SubReport);
    Model.Objects.Add(MasterBand);

    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Raised := False;
      try
        Engine.Prepare;
      except
        on E: EReportException do
          Raised := Pos('requires master and detail controls enabled',
            E.Message) > 0;
      end;
      Assert.IsTrue(Raised,
        'linked traversal with suspended dataset controls fails clearly');
    finally
      Engine.Free;
    end;
  finally
    NamedDataSets.Free;
    ChildModel.Free;
    Model.Free;
    LinkSource.Free;
    ChildDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.AlignFailureInject(AReport: TReportModel;
  AObject: TReportObject; const Script: string;
  var Context: TExpressionContext);
var
  ParentDS: TDataSet;
begin
  if (not Context.IsCountingPass) and (Context.DataSet <> nil) and
     (Context.DataSet <> FDataSet) and
     (Context.DataSet.FieldByName('Marker').AsString = 'NEST-B07') then
  begin
    // NEST-B07 is the first flush-painted row of outer row 2's deferred
    // stream. Mutating its parent link value AFTER that row painted makes
    // the stream's captured snapshot (MasterValue = 11) unalignable for the
    // NEXT flush alignment: the flush must refuse to render the unrelated
    // live view (counted via StreamAlignFailures) instead of substituting
    // another parent row's data.
    ParentDS := (Context.DataSet as TClientDataSet).MasterSource.DataSet;
    ParentDS.Edit;
    ParentDS.FieldByName('ID').AsInteger := 99;
    ParentDS.Post;
  end;
end;

procedure TTestReportEngine.Test_SubReport_FlushAlign_FailsWhenParentSnapshotLost;
var
  MasterDS, OuterDS, InnerDS: TClientDataSet;
  MasterSrc, OuterSrc: TDataSource;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, OuterModel, InnerModel: TReportModel;
  MasterBand, OuterBand, InnerBand: TReportBand;
  OuterSubReport, InnerSubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Page: TReportExportPage;
  Command: TReportExportCommand;
  TextCommand: TReportExportTextCommand;
  Counts: TDictionary<string, Integer>;
  ExpectedMarker: string;
  Raised: Boolean;
  V: Integer;
  I: Integer;
begin
  MasterDS := TClientDataSet.Create(nil);
  OuterDS := TClientDataSet.Create(nil);
  InnerDS := TClientDataSet.Create(nil);
  MasterSrc := TDataSource.Create(nil);
  OuterSrc := TDataSource.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  OuterModel := TReportModel.Create;
  InnerModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;

    OuterDS.FieldDefs.Add('ID', ftInteger);
    OuterDS.FieldDefs.Add('MasterID', ftInteger);
    OuterDS.CreateDataSet;
    OuterDS.AppendRecord([10, 1]);
    OuterDS.AppendRecord([11, 1]);
    OuterDS.AppendRecord([20, 1]);
    MasterSrc.DataSet := MasterDS;
    OuterDS.IndexFieldNames := 'MasterID';
    OuterDS.MasterFields := 'ID';
    OuterDS.MasterSource := MasterSrc;
    OuterDS.First;
    NamedDataSets.Add('OuterRows', OuterDS);

    InnerDS.FieldDefs.Add('OuterID', ftInteger);
    InnerDS.FieldDefs.Add('Marker', ftString, 32);
    InnerDS.CreateDataSet;
    for I := 1 to 10 do
      InnerDS.AppendRecord([10, Format('NEST-A%2.2d', [I])]);
    for I := 1 to 10 do
      InnerDS.AppendRecord([11, Format('NEST-B%2.2d', [I])]);
    for I := 1 to 10 do
      InnerDS.AppendRecord([20, Format('NEST-C%2.2d', [I])]);
    OuterSrc.DataSet := OuterDS;
    InnerDS.IndexFieldNames := 'OuterID;Marker';
    InnerDS.MasterFields := 'ID';
    InnerDS.MasterSource := OuterSrc;
    InnerDS.First;
    NamedDataSets.Add('InnerRows', InnerDS);

    InnerBand := TReportBand.Create;
    InnerBand.BandType := btMasterData;
    InnerBand.Height := 60;   // tall rows: the inner stream defers mid-group,
    Marker := TReportTextObject.Create;   // so the band-boundary flush runs
    Marker.DataField := 'Marker';
    Marker.Bounds := Rect(4, 4, 180, 26);
    Marker.OnAfterPrint := 'align-inject';   // fires after the row captured its command
    InnerBand.Children.Add(Marker);
    InnerModel.Objects.Add(InnerBand);

    OuterBand := TReportBand.Create;
    OuterBand.BandType := btMasterData;
    OuterBand.Height := 40;
    InnerSubReport := TReportSubReportObject.Create;
    InnerSubReport.ReportJSON := TReportSerializer.SaveToJSON(InnerModel);
    InnerSubReport.DataSetName := 'InnerRows';
    InnerSubReport.MasterField := 'ID';
    InnerSubReport.DetailField := 'OuterID';
    InnerSubReport.Bounds := Rect(5, 2, 250, 170);
    InnerSubReport.Transparent := True;
    InnerSubReport.BorderVisible := False;
    OuterBand.Children.Add(InnerSubReport);
    OuterModel.Objects.Add(OuterBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := True;
    OuterSubReport := TReportSubReportObject.Create;
    OuterSubReport.ReportJSON := TReportSerializer.SaveToJSON(OuterModel);
    OuterSubReport.DataSetName := 'OuterRows';
    OuterSubReport.MasterField := 'ID';
    OuterSubReport.DetailField := 'MasterID';
    OuterSubReport.Bounds := Rect(5, 2, 260, 170);
    OuterSubReport.Transparent := True;
    OuterSubReport.BorderVisible := False;
    MasterBand.Children.Add(OuterSubReport);
    Model.Objects.Add(MasterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    TReportTraversalDiagnostics.Reset;
    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.ScriptEngine.OnObjectAfterPrint := AlignFailureInject;

      // The flush aligned outer row 2's inner stream, painted NEST-B07, and
      // the injected after-print handler changed that parent row's link
      // value; the NEXT flush alignment cannot locate the captured snapshot
      // and must FAIL the report explicitly instead of silently omitting
      // rows or rendering the unrelated live view (whose rows belong to
      // outer row 3).
      Raised := False;
      try
        Engine.Prepare;
      except
        on E: EReportException do
          Raised := Pos('snapshot cannot be aligned', E.Message) > 0;
      end;
      Assert.IsTrue(Raised,
        'unalignable snapshot must fail the report explicitly with a ' +
        'snapshot-alignment diagnostic');

      Assert.AreEqual(1, TReportTraversalDiagnostics.Snapshot.StreamAlignFailures,
        'the alignment failure must also be counted');

      Counts := TDictionary<string, Integer>.Create;
      try
        for Page in ExportDoc.Pages do
          for Command in Page.Commands do
            if Command is TReportExportTextCommand then
            begin
              TextCommand := TReportExportTextCommand(Command);
              if Pos('NEST-', TextCommand.Text) > 0 then
              begin
                if not Counts.TryGetValue(TextCommand.Text, V) then
                  V := 0;
                Counts.AddOrSetValue(TextCommand.Text, V + 1);
              end;
            end;
        // No duplicates anywhere.
        for ExpectedMarker in Counts.Keys do
        begin
          Counts.TryGetValue(ExpectedMarker, V);
          Assert.AreEqual(1, V,
            Format('%s must not be rendered more than once', [ExpectedMarker]));
        end;
        // Rows painted before the failure render exactly once.
        for I := 1 to 10 do
        begin
          ExpectedMarker := Format('NEST-A%2.2d', [I]);
          Assert.IsTrue(Counts.TryGetValue(ExpectedMarker, V) and (V = 1),
            Format('%s must render exactly once before the failure', [ExpectedMarker]));
        end;
        for I := 1 to 7 do
        begin
          ExpectedMarker := Format('NEST-B%2.2d', [I]);
          Assert.IsTrue(Counts.TryGetValue(ExpectedMarker, V) and (V = 1),
            Format('%s must render exactly once before the failure', [ExpectedMarker]));
        end;
        // NEST-B08..B10 (unalignable stream) and all outer row 3 rows are
        // intentionally absent: rendering them from the unrelated live view
        // is exactly what the fail-fast contract forbids.
        for I := 8 to 10 do
        begin
          ExpectedMarker := Format('NEST-B%2.2d', [I]);
          Assert.IsFalse(Counts.TryGetValue(ExpectedMarker, V) and (V > 0),
            Format('%s must not be rendered from an unrelated parent view', [ExpectedMarker]));
        end;
        for I := 1 to 10 do
        begin
          ExpectedMarker := Format('NEST-C%2.2d', [I]);
          Assert.IsFalse(Counts.TryGetValue(ExpectedMarker, V) and (V > 0),
            Format('%s (next parent row) must not be rendered after the abort', [ExpectedMarker]));
        end;
      finally
        Counts.Free;
      end;

      // Exception-safe stream release: PrintBand's finally released the
      // streams (bookmarks freed, dataset positions restored, controls
      // re-enabled) before the exception reached the caller.
      Assert.IsFalse(MasterDS.ControlsDisabled,
        'stream release must leave the master controls enabled');
      Assert.IsFalse(OuterDS.ControlsDisabled,
        'stream release must re-enable the linked parent controls');
      Assert.IsFalse(InnerDS.ControlsDisabled,
        'stream release must re-enable detail controls');
      Assert.AreEqual(1, MasterDS.RecNo, 'master dataset position restored');
      Assert.AreEqual(1, OuterDS.RecNo, 'linked parent dataset position restored');
      Assert.AreEqual(1, InnerDS.RecNo, 'inner dataset position restored');
    finally
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
    Model.Free;
    OuterModel.Free;
    InnerModel.Free;
    NamedDataSets.Free;
    OuterSrc.Free;
    MasterSrc.Free;
    InnerDS.Free;
    OuterDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_SubReport_FlushAlign_FailsWhenLinkParentUnresolvable;
var
  MasterDS, OuterDS, InnerDS: TClientDataSet;
  MasterSrc, OuterSrc: TDataSource;
  NamedDataSets: TDictionary<string, TDataSet>;
  Model, OuterModel, InnerModel: TReportModel;
  MasterBand, OuterBand, InnerBand: TReportBand;
  OuterSubReport, InnerSubReport: TReportSubReportObject;
  Marker: TReportTextObject;
  Engine: TReportEngine;
  ExportDoc: TReportExportDocument;
  Raised: Boolean;
  I: Integer;
begin
  // A dataset with an ASSIGNED MasterSource whose parent cannot be resolved
  // is a broken linked stream, not an unlinked one: the flush must fail the
  // report instead of silently proceeding as if no alignment were needed.
  MasterDS := TClientDataSet.Create(nil);
  OuterDS := TClientDataSet.Create(nil);
  InnerDS := TClientDataSet.Create(nil);
  MasterSrc := TDataSource.Create(nil);
  OuterSrc := TDataSource.Create(nil);
  NamedDataSets := TDictionary<string, TDataSet>.Create;
  Model := TReportModel.Create;
  OuterModel := TReportModel.Create;
  InnerModel := TReportModel.Create;
  ExportDoc := TReportExportDocument.Create;
  try
    MasterDS.FieldDefs.Add('ID', ftInteger);
    MasterDS.CreateDataSet;
    MasterDS.AppendRecord([1]);
    MasterDS.First;

    OuterDS.FieldDefs.Add('ID', ftInteger);
    OuterDS.FieldDefs.Add('MasterID', ftInteger);
    OuterDS.CreateDataSet;
    OuterDS.AppendRecord([10, 1]);
    OuterDS.AppendRecord([11, 1]);
    OuterDS.AppendRecord([20, 1]);
    MasterSrc.DataSet := MasterDS;
    OuterDS.IndexFieldNames := 'MasterID';
    OuterDS.MasterFields := 'ID';
    OuterDS.MasterSource := MasterSrc;
    OuterDS.First;
    NamedDataSets.Add('OuterRows', OuterDS);

    InnerDS.FieldDefs.Add('OuterID', ftInteger);
    InnerDS.FieldDefs.Add('Marker', ftString, 32);
    InnerDS.CreateDataSet;
    for I := 1 to 10 do
      InnerDS.AppendRecord([10, Format('NEST-A%2.2d', [I])]);
    for I := 1 to 10 do
      InnerDS.AppendRecord([11, Format('NEST-B%2.2d', [I])]);
    for I := 1 to 10 do
      InnerDS.AppendRecord([20, Format('NEST-C%2.2d', [I])]);
    OuterSrc.DataSet := OuterDS;
    InnerDS.IndexFieldNames := 'OuterID;Marker';
    InnerDS.MasterFields := 'ID';
    InnerDS.MasterSource := OuterSrc;
    InnerDS.First;
    NamedDataSets.Add('InnerRows', InnerDS);

    // BREAK the link after both datasets are set up: the MasterSource stays
    // assigned, but its parent dataset reference is cleared.
    OuterSrc.DataSet := nil;

    InnerBand := TReportBand.Create;
    InnerBand.BandType := btMasterData;
    InnerBand.Height := 60;   // tall rows: the inner stream defers and the
    Marker := TReportTextObject.Create;   // band-boundary flush runs
    Marker.DataField := 'Marker';
    Marker.Bounds := Rect(4, 4, 180, 26);
    InnerBand.Children.Add(Marker);
    InnerModel.Objects.Add(InnerBand);

    OuterBand := TReportBand.Create;
    OuterBand.BandType := btMasterData;
    OuterBand.Height := 40;
    InnerSubReport := TReportSubReportObject.Create;
    InnerSubReport.ReportJSON := TReportSerializer.SaveToJSON(InnerModel);
    InnerSubReport.DataSetName := 'InnerRows';
    InnerSubReport.MasterField := 'ID';
    InnerSubReport.DetailField := 'OuterID';
    InnerSubReport.Bounds := Rect(5, 2, 250, 170);
    InnerSubReport.Transparent := True;
    InnerSubReport.BorderVisible := False;
    OuterBand.Children.Add(InnerSubReport);
    OuterModel.Objects.Add(OuterBand);

    MasterBand := TReportBand.Create;
    MasterBand.BandType := btMasterData;
    MasterBand.Height := 40;
    MasterBand.CanGrow := True;
    OuterSubReport := TReportSubReportObject.Create;
    OuterSubReport.ReportJSON := TReportSerializer.SaveToJSON(OuterModel);
    OuterSubReport.DataSetName := 'OuterRows';
    OuterSubReport.MasterField := 'ID';
    OuterSubReport.DetailField := 'MasterID';
    OuterSubReport.Bounds := Rect(5, 2, 260, 170);
    OuterSubReport.Transparent := True;
    OuterSubReport.BorderVisible := False;
    MasterBand.Children.Add(OuterSubReport);
    Model.Objects.Add(MasterBand);
    Model.PageSettings.PaperSize := psCustom;
    Model.PageSettings.CustomWidth := 400;
    Model.PageSettings.CustomHeight := 500;
    Model.PageSettings.Margins := TReportMargins.Default;

    TReportTraversalDiagnostics.Reset;
    Engine := TReportEngine.Create(Model, MasterDS, NamedDataSets, nil);
    try
      Engine.ExportDocument := ExportDoc;
      Raised := False;
      try
        Engine.Prepare;
      except
        on E: EReportException do
          Raised := Pos('snapshot cannot be aligned', E.Message) > 0;
      end;
      Assert.IsTrue(Raised,
        'an assigned-but-unresolvable MasterSource must fail the report, ' +
        'not proceed as an unlinked stream');
      Assert.IsTrue(TReportTraversalDiagnostics.Snapshot.StreamAlignFailures >= 1,
        'the broken-link failure must be counted');
      Assert.IsFalse(InnerDS.ControlsDisabled,
        'stream release must re-enable detail controls');
    finally
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
    Model.Free;
    OuterModel.Free;
    InnerModel.Free;
    NamedDataSets.Free;
    OuterSrc.Free;
    MasterSrc.Free;
    InnerDS.Free;
    OuterDS.Free;
    MasterDS.Free;
  end;
end;

procedure TTestReportEngine.Test_DP18_CrossTabTallerThanBand_NoBleedIntoNextBand;
var
  DS: TClientDataSet;
  Model: TReportModel;
  TitleBand, SummaryBand: TReportBand;
  CT: TReportCrossTabObject;
  Engine: TReportEngine;
  Renderer: TReportRenderer;
  Probe: TBitmap;
  Pw, Ph: Integer;
  PmLeft, PmTop: Integer;
  X, Y: Integer;
  Row: PByteArray;
  Pixel: Cardinal;
  InsideCount, BelowCount: Integer;
  I: Integer;
begin
  // DP-18 / M-8: the crosstab's prepared matrix is only available during
  // the rendering pass, so the grid can be far taller than the band that
  // hosts it.  Without a clip the grid painted straight over the following
  // band; the fix clips Draw to the object's bounds.
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Region', ftString, 20);
    DS.FieldDefs.Add('Product', ftString, 20);
    DS.FieldDefs.Add('Amount', ftFloat);
    DS.CreateDataSet;
    // 8 regions x 2 products -> a 10-row grid, far taller than the 40px
    // band the object sits in and taller than the object's own bounds.
    for I := 1 to 8 do
    begin
      DS.AppendRecord([Format('R%.2d', [I]), 'A', I * 10.0]);
      DS.AppendRecord([Format('R%.2d', [I]), 'B', I * 20.0]);
    end;
    DS.First;

    Model := TReportModel.Create;
    try
      // Band A: a small title band hosting the over-tall crosstab.
      TitleBand := TReportBand.Create;
      TitleBand.BandType := btReportTitle;
      TitleBand.Height := 40;

      CT := TReportCrossTabObject.Create;
      CT.Name := 'bleedingCrosstab';
      CT.RowField := 'Region';
      CT.ColumnField := 'Product';
      CT.CellField := 'Amount';
      CT.Bounds := Rect(10, 10, 300, 30);
      TitleBand.Children.Add(CT);
      Model.Objects.Add(TitleBand);

      // Band B: an empty summary band directly below band A.  It draws
      // nothing itself, so any non-white pixel in its page area can only be
      // crosstab content that bled out of band A.
      SummaryBand := TReportBand.Create;
      SummaryBand.BandType := btReportSummary;
      SummaryBand.Height := 60;
      Model.Objects.Add(SummaryBand);

      Pw := Model.PageSettings.PageWidth;
      Ph := Model.PageSettings.PageHeight;
      PmLeft := Model.PageSettings.Margins.Left;
      PmTop := Model.PageSettings.Margins.Top;

      Engine := TReportEngine.Create(Model, DS, nil, nil);
      try
        Renderer := TReportRenderer.Create;
        try
          Renderer.Render(Engine, Pw, Ph);
          Assert.IsTrue(Renderer.Pages.Count >= 1, 'report must produce a page');

          Probe := TBitmap.Create;
          try
            Probe.PixelFormat := pf32bit;
            Probe.SetSize(Pw, Ph);
            Probe.Canvas.Brush.Color := clWhite;
            Probe.Canvas.FillRect(Rect(0, 0, Pw, Ph));
            Probe.Canvas.StretchDraw(Rect(0, 0, Pw, Ph),
              Renderer.Pages[0].Metafile);

            // Sanity: the clipped grid must still draw inside the bounds
            // (the fix must clip, not suppress).
            InsideCount := 0;
            for Y := PmTop + 12 to PmTop + 28 do
            begin
              Row := Probe.ScanLine[Y];
              for X := PmLeft + 12 to PmLeft + 288 do
              begin
                Pixel := PCardinal(@Row[X * 4])^ and $00FFFFFF;
                if Pixel <> $00FFFFFF then
                  Inc(InsideCount);
              end;
            end;
            Assert.IsTrue(InsideCount > 0,
              'crosstab grid must still be drawn inside its own bounds');

            // The guard: nothing may appear below band A's bottom edge.
            BelowCount := 0;
            for Y := PmTop + TitleBand.Height + 2 to Ph - 1 do
            begin
              Row := Probe.ScanLine[Y];
              for X := 0 to Pw - 1 do
              begin
                Pixel := PCardinal(@Row[X * 4])^ and $00FFFFFF;
                if Pixel <> $00FFFFFF then
                  Inc(BelowCount);
              end;
            end;
            Assert.AreEqual(0, BelowCount,
              Format('crosstab content must not bleed below its band ' +
                '(%d non-white pixel(s) found below band A)', [BelowCount]));
          finally
            Probe.Free;
          end;
        finally
          Renderer.Free;
        end;
      finally
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_DP29_RowScopedAggregates_DoNotGrowCache;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Context: TExpressionContext;
  I: Integer;
  V: Variant;
  Snapshot: TReportTraversalSnapshot;
begin
  // DP-29 / M-3: a per-row aggregate evaluation used to append one cache
  // entry per row (each with a distinct RowNumber - never reusable by the
  // next row), so a 10k-row pass left 10k entries and quadratic match
  // scans behind it.  Row-scoped duplicates must collapse to a single
  // entry instead.
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Amount', ftFloat);
    DS.CreateDataSet;
    for I := 1 to 24 do
      DS.AppendRecord([I * 10.0]);
    DS.First;

    Model := TReportModel.Create;
    try
      Engine := TReportEngine.Create(Model, DS, nil, nil);
      try
        Context := Default(TExpressionContext);
        Context.DataSet := DS;
        Context.Hooks := Engine;
        Context.Parameters := Engine.Parameters;
        Context.Variables := Model.Variables;

        TReportTraversalDiagnostics.Reset;
        V := Null;
        for I := 1 to 10000 do
        begin
          Context.RowNumber := I;
          V := TReportExpression.Evaluate('SUM([Amount])', Context);
        end;
        Snapshot := TReportTraversalDiagnostics.Snapshot;

        Assert.AreEqual(3000.0, Double(V), 0.0001, 'sum of 10..240');
        Assert.AreEqual(10000, Snapshot.AggregateEvaluations,
          'all row-scoped evaluations must run');
        Assert.IsTrue(Snapshot.AggregateCacheEntries <= 64,
          Format('row-scoped re-evaluations must not accumulate cache ' +
            'entries (%d after 10000 rows)',
            [Snapshot.AggregateCacheEntries]));

        // The collapsed entry still serves its row: re-evaluating in the
        // newest row context must be a cache hit.
        TReportTraversalDiagnostics.Reset;
        V := TReportExpression.Evaluate('SUM([Amount])', Context);
        Snapshot := TReportTraversalDiagnostics.Snapshot;
        Assert.AreEqual(1, Snapshot.AggregateCacheHits,
          'the same-row re-evaluation must be served from the cache');
      finally
        Context.Hooks := nil;
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

procedure TTestReportEngine.Test_DP29_AggregateCache_CapEnforced_FIFO;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Context: TExpressionContext;
  Variables: TStringList;
  I: Integer;
  V: Variant;
  Snapshot: TReportTraversalSnapshot;
begin
  // DP-29 / M-3: entries that legitimately differ (here: a distinct
  // variable text per evaluation) must still be bounded - the oldest
  // entries fall off first once the cache cap is reached.
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Amount', ftFloat);
    DS.CreateDataSet;
    DS.AppendRecord([10.0]);
    DS.First;

    Model := TReportModel.Create;
    try
      Engine := TReportEngine.Create(Model, DS, nil, nil);
      try
        Variables := TStringList.Create;
        try
          Context := Default(TExpressionContext);
          Context.DataSet := DS;
          Context.Hooks := Engine;
          Context.Parameters := Engine.Parameters;
          Context.Variables := Variables;

          TReportTraversalDiagnostics.Reset;
          V := Null;
          for I := 1 to 5000 do
          begin
            Variables.Values['Iter'] := IntToStr(I);
            V := TReportExpression.Evaluate('SUM([Amount])', Context);
          end;
          Snapshot := TReportTraversalDiagnostics.Snapshot;

          Assert.AreEqual(10.0, Double(V), 0.0001);
          Assert.AreEqual(4096, Snapshot.AggregateCacheEntries,
            Format('the aggregate cache must be capped at 4096 entries ' +
              '(got %d after 5000 distinct evaluations)',
              [Snapshot.AggregateCacheEntries]));
        finally
          Variables.Free;
        end;
      finally
        Context.Hooks := nil;
        Engine.Free;
      end;
    finally
      Model.Free;
    end;
  finally
    DS.Free;
  end;
end;

{ TBookmarkCountingDataSet }

function TBookmarkCountingDataSet.GetBookmark: TBookmark;
begin
  Inc(GetBookmarkCalls);
  Result := inherited GetBookmark;
end;

procedure TBookmarkCountingDataSet.FreeBookmark(Bookmark: TBookmark);
begin
  Inc(FreeBookmarkCalls);
  inherited FreeBookmark(Bookmark);
end;

{ TBookmarkFailingDataSet }

procedure TBookmarkFailingDataSet.InternalGotoBookmark(
  Bookmark: {$IFDEF FPC}Pointer{$ELSE}TBookmark{$ENDIF});
begin
  Inc(GotoBookmarkCalls);
  if RaiseOnGotoBookmark <> nil then
    raise RaiseOnGotoBookmark.Create('goto bookmark failed');
  inherited InternalGotoBookmark(Bookmark);
end;

procedure TBookmarkFailingDataSet.FreeBookmark(Bookmark: TBookmark);
begin
  Inc(FreeBookmarkCalls);
  inherited FreeBookmark(Bookmark);
  { Raise after the inherited free so the deliberate failure cannot leak the
    bookmark storage inside the test itself. }
  if RaiseOnFreeBookmark <> nil then
    raise RaiseOnFreeBookmark.Create('free bookmark failed');
end;

{ TEngineDataSetLifetimeTests }

function TEngineDataSetLifetimeTests.BuildGroupedDataSet: TBookmarkCountingDataSet;
begin
  Result := TBookmarkCountingDataSet.Create(nil);
  Result.FieldDefs.Add('G', ftString, 10);
  Result.CreateDataSet;
  Result.AppendRecord(['A']);
  Result.AppendRecord(['A']);
  Result.AppendRecord(['B']);
  Result.AppendRecord(['B']);
  Result.First;
end;

function TEngineDataSetLifetimeTests.BuildGroupedReport: TReportModel;
var
  Master, GH, GF: TReportBand;
begin
  Result := TReportModel.Create;

  Master := TReportBand.Create;
  Master.BandType := btMasterData;
  Master.Height := 20;
  Result.Objects.Add(Master);

  GH := TReportBand.Create;
  GH.BandType := btGroupHeader;
  GH.GroupField := 'G';
  GH.GroupLevel := 0;
  GH.Height := 20;
  Result.Objects.Add(GH);

  GF := TReportBand.Create;
  GF.BandType := btGroupFooter;
  GF.GroupField := 'G';
  GF.GroupLevel := 0;
  GF.Height := 20;
  Result.Objects.Add(GF);
end;

procedure TEngineDataSetLifetimeTests.Test_DetachDataSet_ReleasesHeldBookmarksWhileValid;
var
  DS: TBookmarkCountingDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  FreesBefore, FreesAfterDetach, FreesAfterSecondDetach: Integer;
begin
  DS := BuildGroupedDataSet;
  Model := BuildGroupedReport;
  Engine := TReportEngine.Create(Model, DS, nil);
  try
    Engine.Prepare;
    Assert.IsTrue(DS.GetBookmarkCalls > 0,
      'Precondition: the grouped pass must have captured bookmarks.');

    FreesBefore := DS.FreeBookmarkCalls;
    Engine.DetachDataSet;
    FreesAfterDetach := DS.FreeBookmarkCalls;
    Assert.IsTrue(FreesAfterDetach > FreesBefore,
      'DetachDataSet must release the held bookmarks while the dataset is ' +
      'still valid (DP-34)');

    Engine.DetachDataSet; // nothing left to release
    FreesAfterSecondDetach := DS.FreeBookmarkCalls;
    Assert.AreEqual(FreesAfterDetach, FreesAfterSecondDetach,
      'DetachDataSet must be safe to call repeatedly');
  finally
    Engine.Free; // detached: destroy must not touch the dataset
    Model.Free;
    DS.Free;
  end;
end;

procedure TEngineDataSetLifetimeTests.Test_Destroy_NoHeldBookmarks_DoesNotTouchDataSet;
var
  DS: TBookmarkCountingDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  GetsBefore, FreesBefore: Integer;
begin
  DS := BuildGroupedDataSet;
  Model := BuildGroupedReport;
  Engine := TReportEngine.Create(Model, DS, nil);

  // Deliberately NOT prepared: the engine holds no bookmarks, so its
  // destroy must leave the borrowed dataset completely alone.
  GetsBefore := DS.GetBookmarkCalls;
  FreesBefore := DS.FreeBookmarkCalls;

  Engine.Free;

  Assert.AreEqual(GetsBefore, DS.GetBookmarkCalls,
    'Destroy must not probe the borrowed dataset when no bookmarks are ' +
    'held (DP-34)');
  Assert.AreEqual(FreesBefore, DS.FreeBookmarkCalls,
    'Destroy must not free anything on the borrowed dataset when no ' +
    'bookmarks are held (DP-34)');

  Model.Free;
  DS.Free;
end;

{ C - after DetachDataSet the dataset may be destroyed BEFORE the engine.
  This test cannot be staged red: the legacy destructor dereferences the
  freed dataset (use-after-free), which is the very defect DP-34 fixes. }
procedure TEngineDataSetLifetimeTests.Test_PostDetach_DatasetMayDieFirst;
var
  DS: TBookmarkCountingDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  DS := BuildGroupedDataSet;
  Model := BuildGroupedReport;
  Engine := TReportEngine.Create(Model, DS, nil);
  try
    Engine.Prepare;
    Engine.DetachDataSet;

    FreeAndNil(DS);   // the dataset dies first - legal after detach
    FreeAndNil(Engine); // must not touch the released dataset
  finally
    Engine.Free;
    DS.Free;
    Model.Free;
  end;
end;

{ TBookmarkRestoreExceptionTests }

function TBookmarkRestoreExceptionTests.BuildDataSetWithBookmark: TBookmarkFailingDataSet;
begin
  Result := TBookmarkFailingDataSet.Create(nil);
  Result.FieldDefs.Add('G', ftString, 10);
  Result.CreateDataSet;
  Result.AppendRecord(['A']);
  Result.First;
end;

procedure TBookmarkRestoreExceptionTests.Test_GotoBookmarkRaises_BookmarkStillFreed;
var
  DS: TBookmarkFailingDataSet;
  BM: TBookmark;
begin
  DS := BuildDataSetWithBookmark;
  try
    BM := DS.GetBookmark;
    Assert.IsTrue(BM <> nil, 'Precondition: the dataset must yield a bookmark.');
    DS.RaiseOnGotoBookmark := EBookmarkTestPrimary;

    Assert.WillRaise(
      procedure begin
        RestoreDataSetBookmark(DS, BM, True);
      end,
      EBookmarkTestPrimary,
      'the original GotoBookmark exception must propagate');

    Assert.AreEqual(1, DS.GotoBookmarkCalls, 'GotoBookmark must have been attempted.');
    Assert.AreEqual(1, DS.FreeBookmarkCalls,
      'FreeBookmark must run even when GotoBookmark raises.');
  finally
    DS.Free;
  end;
end;

procedure TBookmarkRestoreExceptionTests.Test_FreeBookmarkAlsoRaises_OriginalExceptionWins;
var
  DS: TBookmarkFailingDataSet;
  BM: TBookmark;
begin
  DS := BuildDataSetWithBookmark;
  try
    BM := DS.GetBookmark;
    DS.RaiseOnGotoBookmark := EBookmarkTestPrimary;
    DS.RaiseOnFreeBookmark := EBookmarkTestCleanup;

    Assert.WillRaise(
      procedure begin
        RestoreDataSetBookmark(DS, BM, True);
      end,
      EBookmarkTestPrimary,
      'the primary GotoBookmark exception must win over the cleanup failure');

    Assert.AreEqual(1, DS.FreeBookmarkCalls,
      'FreeBookmark must still have been attempted.');
  finally
    DS.Free;
  end;
end;

procedure TBookmarkRestoreExceptionTests.Test_NormalRestore_FreesBookmarkOnce;
var
  DS: TBookmarkFailingDataSet;
  BM: TBookmark;
begin
  DS := BuildDataSetWithBookmark;
  try
    BM := DS.GetBookmark;

    RestoreDataSetBookmark(DS, BM, True);   // must not raise

    Assert.AreEqual(1, DS.GotoBookmarkCalls, 'a valid bookmark must be restored.');
    Assert.AreEqual(1, DS.FreeBookmarkCalls, 'the bookmark must be freed exactly once.');
  finally
    DS.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestReportEngine);
  TDUnitX.RegisterTestFixture(TEngineDataSetLifetimeTests);
  TDUnitX.RegisterTestFixture(TBookmarkRestoreExceptionTests);

end.
