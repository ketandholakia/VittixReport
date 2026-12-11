unit Test.Vittix.Report.UDSAggregates;

{
  BUG-005: aggregates (SUM/COUNT/AVG/MIN/MAX) over a TVittixUserDataSet.

  Design A: a user dataset that only WRAPS a TDataSet (DataSet assigned, none
  of OnFirst/OnNext/OnEof/OnGetValue assigned) evaluates aggregates over that
  dataset, at report level and per group, with results identical to the same
  data in a plain TDataSet.

  Design D: an event-driven user dataset, or a wrapped dataset that is
  inactive or unidirectional, keeps the legacy fallback text, still counts in
  LegacyAggregatesOverUserDataSet, and reports the warning
  rdkAggregateUnsupportedSource (once per Prepare through the engine). A
  warning never raises under StrictErrors.
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Variants,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.Expressions,
  Vittix.Report.UserDataSet,
  Vittix.Report.TraversalDiagnostics,
  Vittix.Report.Export.Commands;

type
  TClientDataSetClass = class of TClientDataSet;

  { Test double: lets a TClientDataSet report IsUniDirectional = True. }
  TUniDirClientDataSet = class(TClientDataSet)
  public
    procedure MakeUniDirectional;
  end;

  { Collects diagnostics delivered through Context.Hooks. }
  TCollectingHooks = class(TInterfacedObject, IReportRenderHooks,
    IReportDiagnosticSink)
  public
    Diags: TList<TReportDiagnostic>;
    constructor Create;
    destructor Destroy; override;
    procedure InvokeBeforeObjectPrint(Sender: TObject;
      const Context: TExpressionContext; var CanPrint: Boolean);
    procedure InvokeAfterObjectPrint(Sender: TObject;
      const Context: TExpressionContext);
    function GetNamedDataSet(const AName: string): TDataSet;
    function TryGetAggregateCache(const AExpression: string;
      const AContext: TExpressionContext; out AValue: Variant): Boolean;
    procedure StoreAggregateCache(const AExpression: string;
      const AContext: TExpressionContext; const AValue: Variant);
    function GetSubReportModel(AObject: TObject; const AJSON: string): TObject;
    procedure ReportDiagnostic(const ADiagnostic: TReportDiagnostic);
  end;

  [TestFixture]
  TUdsAggregateTests = class
  private
    FFeedIndex: Integer;
    FDiags: TList<TReportDiagnostic>;
    procedure FeedFirst(Sender: TObject);
    procedure FeedNext(Sender: TObject);
    procedure FeedEof(Sender: TObject; var AEof: Boolean);
    procedure FeedGetValue(Sender: TObject; const AFieldName: string;
      var AValue: Variant);
    procedure OnDiag(Sender: TObject; const ADiagnostic: TReportDiagnostic);
    function BuildData(AClass: TClientDataSetClass = nil): TClientDataSet;
    function EvalPlain(ADS: TDataSet; const AExpr: string): string;
    function EvalWrapped(AUDS: TVittixUserDataSet; const AExpr: string;
      const AHooks: IReportRenderHooks = nil): string;
    function BuildGroupModel: TReportModel;
    function RenderTexts(AModel: TReportModel; ADS: TDataSet;
      AUDS: TVittixUserDataSet; AStrict: Boolean = False): TStringList;
    function CountKind(AKind: TReportDiagnosticKind): Integer;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;

    // ---- Design A: expression level ----
    [Test] procedure Test_Wrapped_ReportLevel_AllFunctions_MatchPlain;
    [Test] procedure Test_Wrapped_ExactDecimal_CurrencyAndBcd_MatchPlain;
    [Test] procedure Test_Wrapped_ComputedExpression_QtyRate_MatchesPlain;
    [Test] procedure Test_Wrapped_NullValues_MatchPlain;
    [Test] procedure Test_Wrapped_EmptyDataSet_MatchesPlain;
    [Test] procedure Test_Wrapped_CursorAndControls_Restored;
    [Test] procedure Test_Wrapped_NoCounter_NoDiagnostic;

    // ---- Design A: engine level ----
    [Test] procedure Test_Engine_GroupFootersAndSummary_MatchPlain;
    [Test] procedure Test_Engine_Wrapped_PositionAndControls_RestoredAfterPrepare;

    // ---- Design D ----
    [Test] procedure Test_Unsupported_Inactive_FallsBackCountsAndReports;
    [Test] procedure Test_Unsupported_Unidirectional_NoRaiseAndReports;
    [Test] procedure Test_Unsupported_EventDrivenGetValue_FallsBackCountsAndReports;
    [Test] procedure Test_Engine_EventDriven_ReportedOncePerPrepare;
    [Test] procedure Test_Engine_EventDriven_Strict_DoesNotRaise;
    [Test] procedure Test_Engine_Wrapped_ReportsNothing;
    [Test] procedure Test_Pure_NewKind_IsWarning;
  end;

implementation

const
  Rates: array[0..5] of Currency = (19.99, 19.99, 19.99, 5.01, 5.01, 5.01);

{ TUniDirClientDataSet }

procedure TUniDirClientDataSet.MakeUniDirectional;
begin
  SetUniDirectional(True);
end;

{ TCollectingHooks }

constructor TCollectingHooks.Create;
begin
  inherited Create;
  Diags := TList<TReportDiagnostic>.Create;
end;

destructor TCollectingHooks.Destroy;
begin
  Diags.Free;
  inherited;
end;

procedure TCollectingHooks.InvokeBeforeObjectPrint(Sender: TObject;
  const Context: TExpressionContext; var CanPrint: Boolean);
begin
end;

procedure TCollectingHooks.InvokeAfterObjectPrint(Sender: TObject;
  const Context: TExpressionContext);
begin
end;

function TCollectingHooks.GetNamedDataSet(const AName: string): TDataSet;
begin
  Result := nil;
end;

function TCollectingHooks.TryGetAggregateCache(const AExpression: string;
  const AContext: TExpressionContext; out AValue: Variant): Boolean;
begin
  Result := False;
end;

procedure TCollectingHooks.StoreAggregateCache(const AExpression: string;
  const AContext: TExpressionContext; const AValue: Variant);
begin
end;

function TCollectingHooks.GetSubReportModel(AObject: TObject;
  const AJSON: string): TObject;
begin
  Result := nil;
end;

procedure TCollectingHooks.ReportDiagnostic(const ADiagnostic: TReportDiagnostic);
begin
  Diags.Add(ADiagnostic);
end;

{ TUdsAggregateTests }

procedure TUdsAggregateTests.Setup;
begin
  FDiags := TList<TReportDiagnostic>.Create;
  FFeedIndex := 0;
end;

procedure TUdsAggregateTests.TearDown;
begin
  FDiags.Free;
end;

procedure TUdsAggregateTests.OnDiag(Sender: TObject;
  const ADiagnostic: TReportDiagnostic);
begin
  FDiags.Add(ADiagnostic);
end;

function TUdsAggregateTests.CountKind(AKind: TReportDiagnosticKind): Integer;
var
  D: TReportDiagnostic;
begin
  Result := 0;
  for D in FDiags do
    if D.Kind = AKind then
      Inc(Result);
end;

// Event-driven feed: 3 rows, Amount = 10, 20, 30.
procedure TUdsAggregateTests.FeedFirst(Sender: TObject);
begin
  FFeedIndex := 0;
end;

procedure TUdsAggregateTests.FeedNext(Sender: TObject);
begin
  Inc(FFeedIndex);
end;

procedure TUdsAggregateTests.FeedEof(Sender: TObject; var AEof: Boolean);
begin
  AEof := FFeedIndex >= 3;
end;

procedure TUdsAggregateTests.FeedGetValue(Sender: TObject;
  const AFieldName: string; var AValue: Variant);
begin
  if SameText(AFieldName, 'Amount') then
    AValue := (FFeedIndex + 1) * 10.0;
end;

// Six rows in two groups (G1: first three, G2: last three).
function TUdsAggregateTests.BuildData(AClass: TClientDataSetClass): TClientDataSet;
var
  I: Integer;
begin
  if AClass = nil then
    AClass := TClientDataSet;
  Result := AClass.Create(nil);
  Result.FieldDefs.Add('Grp', ftString, 10);
  Result.FieldDefs.Add('Qty', ftInteger);
  Result.FieldDefs.Add('Rate', ftCurrency);
  Result.FieldDefs.Add('Bcd', ftBCD, 2);
  Result.FieldDefs.Add('Amount', ftFloat);
  Result.CreateDataSet;
  for I := 0 to 5 do
  begin
    Result.Append;
    Result.FieldByName('Grp').AsString := 'G' + IntToStr(1 + I div 3);
    Result.FieldByName('Qty').AsInteger := I + 1;
    Result.FieldByName('Rate').AsCurrency := Rates[I];
    Result.FieldByName('Bcd').AsCurrency := Rates[I];
    Result.FieldByName('Amount').AsFloat := (I + 1) * 10.0;
    Result.Post;
  end;
  Result.First;
end;

function TUdsAggregateTests.EvalPlain(ADS: TDataSet; const AExpr: string): string;
var
  Ctx: TExpressionContext;
begin
  Ctx := Default(TExpressionContext);
  Ctx.DataSet := ADS;
  Result := VarToStr(TReportExpression.Evaluate(AExpr, Ctx));
end;

function TUdsAggregateTests.EvalWrapped(AUDS: TVittixUserDataSet;
  const AExpr: string; const AHooks: IReportRenderHooks): string;
var
  Ctx: TExpressionContext;
begin
  Ctx := Default(TExpressionContext);
  Ctx.DataSet := nil;
  Ctx.UserDataSet := AUDS;
  Ctx.Hooks := AHooks;
  Result := VarToStr(TReportExpression.Evaluate(AExpr, Ctx));
end;

function TUdsAggregateTests.BuildGroupModel: TReportModel;
var
  Band: TReportBand;
  Txt: TReportTextObject;
begin
  Result := TReportModel.Create;

  Band := TReportBand.Create;
  Band.BandType := btGroupHeader;
  Band.GroupField := 'Grp';
  Band.Height := 20;
  Result.Objects.Add(Band);

  Band := TReportBand.Create;
  Band.BandType := btGroupFooter;
  Band.Height := 20;
  Txt := TReportTextObject.Create;
  Txt.Expression := 'SUM([Qty]*[Rate])';
  Txt.Bounds := Rect(2, 2, 200, 18);
  Band.Children.Add(Txt);
  Result.Objects.Add(Band);

  Band := TReportBand.Create;
  Band.BandType := btReportSummary;
  Band.Height := 20;
  Txt := TReportTextObject.Create;
  Txt.Expression := 'SUM([Qty]*[Rate])';
  Txt.Bounds := Rect(2, 2, 200, 18);
  Band.Children.Add(Txt);
  Result.Objects.Add(Band);
end;

function TUdsAggregateTests.RenderTexts(AModel: TReportModel; ADS: TDataSet;
  AUDS: TVittixUserDataSet; AStrict: Boolean): TStringList;
var
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
begin
  Result := TStringList.Create;
  Doc := TReportExportDocument.Create;
  if Assigned(AUDS) then
    Engine := TReportEngine.Create(AModel, AUDS, nil, nil)
  else
    Engine := TReportEngine.Create(AModel, ADS, nil);
  try
    Engine.ExportDocument := Doc;
    Engine.TwoPassRendering := False;
    Engine.StrictErrors := AStrict;
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    for Page in Doc.Pages do
      for Cmd in Page.Commands do
        if (Cmd is TReportExportTextCommand) and
           (Trim(TReportExportTextCommand(Cmd).Text) <> '') then
          Result.Add(Trim(TReportExportTextCommand(Cmd).Text));
  finally
    Engine.Free;
    Doc.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Design A: expression level
// ---------------------------------------------------------------------------

procedure TUdsAggregateTests.Test_Wrapped_ReportLevel_AllFunctions_MatchPlain;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Expr, Plain: string;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  try
    UDS.DataSet := DS;
    for Expr in ['SUM([Amount])', 'COUNT([Amount])', 'AVG([Amount])',
                 'MIN([Amount])', 'MAX([Amount])'] do
    begin
      Plain := EvalPlain(DS, Expr);
      Assert.AreEqual(Plain, EvalWrapped(UDS, Expr), Expr + ' over wrapped dataset');
    end;
    Assert.AreEqual('210', EvalWrapped(UDS, 'SUM([Amount])'));
    Assert.AreEqual('6', EvalWrapped(UDS, 'COUNT([Amount])'));
    Assert.AreEqual('35', EvalWrapped(UDS, 'AVG([Amount])'));
    Assert.AreEqual('10', EvalWrapped(UDS, 'MIN([Amount])'));
    Assert.AreEqual('60', EvalWrapped(UDS, 'MAX([Amount])'));
  finally
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Wrapped_ExactDecimal_CurrencyAndBcd_MatchPlain;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Expr: string;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  try
    UDS.DataSet := DS;
    for Expr in ['SUM([Rate])', 'SUM([Bcd])', 'AVG([Rate])', 'MIN([Bcd])',
                 'MAX([Rate])'] do
      Assert.AreEqual(EvalPlain(DS, Expr), EvalWrapped(UDS, Expr), Expr);
    // 3 * 19.99 + 3 * 5.01 = 75 exactly (a Double sum would drift).
    Assert.AreEqual('75', EvalWrapped(UDS, 'SUM([Rate])'));
    Assert.AreEqual('75', EvalWrapped(UDS, 'SUM([Bcd])'));
  finally
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Wrapped_ComputedExpression_QtyRate_MatchesPlain;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  try
    UDS.DataSet := DS;
    Assert.AreEqual(EvalPlain(DS, 'SUM([Qty]*[Rate])'),
      EvalWrapped(UDS, 'SUM([Qty]*[Rate])'));
    // 1*19.99 + 2*19.99 + 3*19.99 + 4*5.01 + 5*5.01 + 6*5.01 = 119.94 + 75.15
    Assert.AreEqual('195.09', EvalWrapped(UDS, 'SUM([Qty]*[Rate])'));
  finally
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Wrapped_NullValues_MatchPlain;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Expr: string;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  try
    DS.RecNo := 2;
    DS.Edit;
    DS.FieldByName('Amount').Clear;
    DS.Post;
    DS.First;
    UDS.DataSet := DS;
    for Expr in ['SUM([Amount])', 'COUNT([Amount])', 'AVG([Amount])',
                 'MIN([Amount])', 'MAX([Amount])'] do
      Assert.AreEqual(EvalPlain(DS, Expr), EvalWrapped(UDS, Expr),
        'null row: ' + Expr);
  finally
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Wrapped_EmptyDataSet_MatchesPlain;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Expr: string;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  try
    DS.EmptyDataSet;
    Assert.AreEqual(0, DS.RecordCount);
    UDS.DataSet := DS;
    TReportTraversalDiagnostics.Reset;
    for Expr in ['SUM([Amount])', 'COUNT([Amount])', 'AVG([Amount])'] do
      Assert.AreEqual(EvalPlain(DS, Expr), EvalWrapped(UDS, Expr),
        'empty: ' + Expr);
    Assert.AreEqual(0, TReportTraversalDiagnostics.Snapshot.LegacyAggregatesOverUserDataSet,
      'an empty but active wrapped dataset is supported, not a fallback');
  finally
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Wrapped_CursorAndControls_Restored;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  try
    UDS.DataSet := DS;
    DS.RecNo := 3;
    Assert.AreEqual('210', EvalWrapped(UDS, 'SUM([Amount])'));
    Assert.AreEqual(3, DS.RecNo, 'cursor must be where the caller left it');
    Assert.IsFalse(DS.ControlsDisabled, 'DisableControls must be balanced');
    Assert.IsTrue(DS.Active);
  finally
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Wrapped_NoCounter_NoDiagnostic;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Hooks: TCollectingHooks;
  HooksIntf: IReportRenderHooks;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  Hooks := TCollectingHooks.Create;
  HooksIntf := Hooks;
  try
    UDS.DataSet := DS;
    TReportTraversalDiagnostics.Reset;
    EvalWrapped(UDS, 'SUM([Amount])', HooksIntf);
    Assert.AreEqual(0, TReportTraversalDiagnostics.Snapshot.LegacyAggregatesOverUserDataSet,
      'LegacyAggregatesOverUserDataSet is scoped to unsupported user datasets');
    Assert.AreEqual(0, Hooks.Diags.Count);
  finally
    HooksIntf := nil;
    UDS.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Design A: engine level
// ---------------------------------------------------------------------------

procedure TUdsAggregateTests.Test_Engine_GroupFootersAndSummary_MatchPlain;
var
  DSPlain, DSWrapped: TClientDataSet;
  UDS: TVittixUserDataSet;
  ModelA, ModelB: TReportModel;
  Plain, Wrapped: TStringList;
begin
  DSPlain := BuildData;
  DSWrapped := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  ModelA := BuildGroupModel;
  ModelB := BuildGroupModel;
  Plain := nil;
  Wrapped := nil;
  try
    UDS.DataSet := DSWrapped;
    Plain := RenderTexts(ModelA, DSPlain, nil);
    Wrapped := RenderTexts(ModelB, nil, UDS);
    Assert.AreEqual(3, Plain.Count, 'two group footers + report summary');
    Assert.AreEqual(Plain.Text, Wrapped.Text,
      'group footers and summary over a wrapped user dataset must match a plain dataset');
    Assert.AreNotEqual(Wrapped[0], Wrapped[2],
      'a group footer must be group-scoped, not the whole-dataset total');
    Assert.AreEqual('195.09', Wrapped[2]);
  finally
    Wrapped.Free;
    Plain.Free;
    ModelB.Free;
    ModelA.Free;
    UDS.Free;
    DSWrapped.Free;
    DSPlain.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Engine_Wrapped_PositionAndControls_RestoredAfterPrepare;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Model: TReportModel;
  Texts: TStringList;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  Model := BuildGroupModel;
  try
    UDS.DataSet := DS;
    DS.RecNo := 4;
    Texts := RenderTexts(Model, nil, UDS);
    try
      Assert.AreEqual(4, DS.RecNo, 'engine must restore the caller''s position');
      Assert.IsFalse(DS.ControlsDisabled);
    finally
      Texts.Free;
    end;
  finally
    Model.Free;
    UDS.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Design D
// ---------------------------------------------------------------------------

procedure TUdsAggregateTests.Test_Unsupported_Inactive_FallsBackCountsAndReports;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Hooks: TCollectingHooks;
  HooksIntf: IReportRenderHooks;
  Text: string;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  Hooks := TCollectingHooks.Create;
  HooksIntf := Hooks;
  try
    UDS.DataSet := DS;
    DS.Active := False;
    TReportTraversalDiagnostics.Reset;
    Assert.WillNotRaise(
      procedure begin Text := EvalWrapped(UDS, 'SUM([Amount])', HooksIntf); end);
    Assert.AreNotEqual('210', Text, 'inactive: no aggregate value');
    Assert.AreEqual(1, TReportTraversalDiagnostics.Snapshot.LegacyAggregatesOverUserDataSet);
    Assert.AreEqual(1, Hooks.Diags.Count);
    Assert.AreEqual(Ord(rdkAggregateUnsupportedSource), Ord(Hooks.Diags[0].Kind));
    Assert.AreEqual(Ord(rdsWarning), Ord(Hooks.Diags[0].Severity));
    Assert.AreEqual('SUM([Amount])', Hooks.Diags[0].Subject);
  finally
    HooksIntf := nil;
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Unsupported_Unidirectional_NoRaiseAndReports;
var
  DS: TUniDirClientDataSet;
  UDS: TVittixUserDataSet;
  Hooks: TCollectingHooks;
  HooksIntf: IReportRenderHooks;
  Text: string;
begin
  DS := TUniDirClientDataSet(BuildData(TUniDirClientDataSet));
  UDS := TVittixUserDataSet.Create(nil);
  Hooks := TCollectingHooks.Create;
  HooksIntf := Hooks;
  try
    UDS.DataSet := DS;
    DS.MakeUniDirectional;
    Assert.IsTrue(DS.IsUniDirectional);
    TReportTraversalDiagnostics.Reset;
    Assert.WillNotRaise(
      procedure begin Text := EvalWrapped(UDS, 'SUM([Amount])', HooksIntf); end,
      nil, 'no bookmark/EDatabaseError on a unidirectional dataset');
    Assert.AreNotEqual('210', Text);
    Assert.AreEqual(1, TReportTraversalDiagnostics.Snapshot.LegacyAggregatesOverUserDataSet);
    Assert.AreEqual(1, Hooks.Diags.Count);
    Assert.AreEqual(Ord(rdkAggregateUnsupportedSource), Ord(Hooks.Diags[0].Kind));
  finally
    HooksIntf := nil;
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Unsupported_EventDrivenGetValue_FallsBackCountsAndReports;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Hooks: TCollectingHooks;
  HooksIntf: IReportRenderHooks;
  Text: string;
begin
  // A wrapped dataset whose values are overridden by OnGetValue is not a
  // plain wrapper: reading the dataset directly would bypass the handler.
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  Hooks := TCollectingHooks.Create;
  HooksIntf := Hooks;
  try
    UDS.DataSet := DS;
    UDS.OnGetValue := FeedGetValue;
    TReportTraversalDiagnostics.Reset;
    Text := EvalWrapped(UDS, 'SUM([Amount])', HooksIntf);
    Assert.AreNotEqual('210', Text);
    Assert.AreEqual(1, TReportTraversalDiagnostics.Snapshot.LegacyAggregatesOverUserDataSet);
    Assert.AreEqual(1, Hooks.Diags.Count);
    Assert.AreEqual(Ord(rdkAggregateUnsupportedSource), Ord(Hooks.Diags[0].Kind));
  finally
    HooksIntf := nil;
    UDS.Free;
    DS.Free;
  end;
end;

function BuildMasterAggregateModel: TReportModel;
var
  Band: TReportBand;
  Txt: TReportTextObject;
begin
  Result := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := 20;
  Txt := TReportTextObject.Create;
  Txt.Expression := 'SUM([Amount])';
  Txt.Bounds := Rect(2, 2, 200, 18);
  Band.Children.Add(Txt);
  Result.Objects.Add(Band);
end;

procedure TUdsAggregateTests.Test_Engine_EventDriven_ReportedOncePerPrepare;
var
  UDS: TVittixUserDataSet;
  Model: TReportModel;
  Texts: TStringList;
begin
  UDS := TVittixUserDataSet.Create(nil);
  Model := BuildMasterAggregateModel;
  try
    UDS.OnFirst := FeedFirst;
    UDS.OnNext := FeedNext;
    UDS.OnEof := FeedEof;
    UDS.OnGetValue := FeedGetValue;
    TReportTraversalDiagnostics.Reset;
    Texts := RenderTexts(Model, nil, UDS);
    try
      Assert.AreEqual(3, Texts.Count, 'one text per row (3 rows)');
      Assert.AreEqual('SUM(10)', Texts[0], 'legacy fallback text is unchanged');
      Assert.IsTrue(TReportTraversalDiagnostics.Snapshot.LegacyAggregatesOverUserDataSet >= 3,
        'the legacy counter still counts every attempt');
      Assert.AreEqual(1, CountKind(rdkAggregateUnsupportedSource),
        'the warning is once per Prepare, not once per row');
      Assert.AreEqual(Ord(rdsWarning), Ord(FDiags[0].Severity));
    finally
      Texts.Free;
    end;
  finally
    Model.Free;
    UDS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Engine_EventDriven_Strict_DoesNotRaise;
var
  UDS: TVittixUserDataSet;
  Model: TReportModel;
  Texts: TStringList;
begin
  UDS := TVittixUserDataSet.Create(nil);
  Model := BuildMasterAggregateModel;
  try
    UDS.OnFirst := FeedFirst;
    UDS.OnNext := FeedNext;
    UDS.OnEof := FeedEof;
    UDS.OnGetValue := FeedGetValue;
    Texts := nil;
    Assert.WillNotRaise(
      procedure begin Texts := RenderTexts(Model, nil, UDS, True); end,
      nil, 'a warning must not raise under StrictErrors');
    Assert.AreEqual(1, CountKind(rdkAggregateUnsupportedSource));
    Texts.Free;
  finally
    Model.Free;
    UDS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Engine_Wrapped_ReportsNothing;
var
  DS: TClientDataSet;
  UDS: TVittixUserDataSet;
  Model: TReportModel;
  Texts: TStringList;
begin
  DS := BuildData;
  UDS := TVittixUserDataSet.Create(nil);
  Model := BuildMasterAggregateModel;
  try
    UDS.DataSet := DS;
    Texts := RenderTexts(Model, nil, UDS, True);
    try
      Assert.AreEqual(6, Texts.Count);
      Assert.AreEqual('210', Texts[0]);
      Assert.AreEqual(0, CountKind(rdkAggregateUnsupportedSource));
    finally
      Texts.Free;
    end;
  finally
    Model.Free;
    UDS.Free;
    DS.Free;
  end;
end;

procedure TUdsAggregateTests.Test_Pure_NewKind_IsWarning;
var
  D: TReportDiagnostic;
begin
  D := MakeReportDiagnostic(rdkAggregateUnsupportedSource, '', 'SUM([X])');
  Assert.AreEqual(Ord(rdsWarning), Ord(D.Severity));
  Assert.Contains(D.Message, 'SUM([X])');
end;

initialization
  TDUnitX.RegisterTestFixture(TUdsAggregateTests);

end.
