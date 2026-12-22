unit Test.Vittix.Report.Diagnostics;

{
  R-16: OnDiagnostic / StrictErrors.

  The engine swallows several failure classes behind frozen fallback
  semantics (band/object PrintWhen exceptions, non-numeric aggregate rows,
  unparsable subreports, unknown band DataSetName). They were only counted in
  a process-wide record nothing outside the test suite read. They are now
  also delivered to OnDiagnostic (once per distinct failure per Prepare) and,
  with StrictErrors, raised as EReportDiagnostic instead of skipped.

  Defaults keep legacy behavior: no handler and StrictErrors=False change
  nothing, and the R-09 counters keep counting.
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Engine,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Component,
  Vittix.Report.TraversalDiagnostics;

type
  TDiagCase = (dcBandPrintWhen, dcObjectPrintWhen, dcAggregate,
    dcSubReportParse, dcDataSetNotFound);

  [TestFixture]
  TDiagnosticsTests = class
  private
    FDiags: TList<TReportDiagnostic>;
    FRaiseInHandler: Boolean;
    procedure OnDiag(Sender: TObject; const ADiagnostic: TReportDiagnostic);
    procedure BuildCase(ACase: TDiagCase; out ADS: TClientDataSet;
      out AModel: TReportModel; out AEngine: TReportEngine);
    function Count(AKind: TReportDiagnosticKind): Integer;
    procedure AssertStrictRaises(ACase: TDiagCase; AKind: TReportDiagnosticKind);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;

    [Test] procedure Test_Pure_MakeDiagnostic_SeverityAndMessage;
    [Test] procedure Test_Pure_Emit_NilHooks_NoOp;

    [Test] procedure Test_Event_BandPrintWhen_OncePerFailureNotPerRow;
    [Test] procedure Test_Event_ObjectPrintWhen_CarriesObjectNameAndExpression;
    [Test] procedure Test_Event_AggregateValueError_Once;
    [Test] procedure Test_Event_SubReportParse_Once;
    [Test] procedure Test_Event_BandDataSetNotFound_CarriesName;
    [Test] procedure Test_Event_ImagePathRefused_IsWarning;
    [Test] procedure Test_Event_ResetsPerPrepare;
    [Test] procedure Test_Event_HandlerException_Propagates;

    [Test] procedure Test_Default_NoHandler_LegacyOutputAndCountersUnchanged;
    [Test] procedure Test_Default_NotStrict_DoesNotRaise;

    [Test] procedure Test_Strict_BandPrintWhen_Raises;
    [Test] procedure Test_Strict_ObjectPrintWhen_Raises;
    [Test] procedure Test_Strict_Aggregate_Raises;
    [Test] procedure Test_Strict_SubReportParse_Raises;
    [Test] procedure Test_Strict_DataSetNotFound_Raises;
    [Test] procedure Test_Strict_Warning_DoesNotRaise;
    [Test] procedure Test_Strict_StillDeliversEventBeforeRaising;

    [Test] procedure Test_Component_CopiedToEngine;
  end;

implementation

procedure TDiagnosticsTests.Setup;
begin
  FDiags := TList<TReportDiagnostic>.Create;
  FRaiseInHandler := False;
end;

procedure TDiagnosticsTests.TearDown;
begin
  FDiags.Free;
end;

procedure TDiagnosticsTests.OnDiag(Sender: TObject;
  const ADiagnostic: TReportDiagnostic);
begin
  FDiags.Add(ADiagnostic);
  if FRaiseInHandler then
    raise EAbort.Create('handler abort');
end;

function TDiagnosticsTests.Count(AKind: TReportDiagnosticKind): Integer;
var
  D: TReportDiagnostic;
begin
  Result := 0;
  for D in FDiags do
    if D.Kind = AKind then
      Inc(Result);
end;

procedure TDiagnosticsTests.BuildCase(ACase: TDiagCase;
  out ADS: TClientDataSet; out AModel: TReportModel;
  out AEngine: TReportEngine);
var
  Band, Footer: TReportBand;
  Obj: TReportTextObject;
  Sub: TReportSubReportObject;
begin
  ADS := TClientDataSet.Create(nil);
  ADS.FieldDefs.Add('ID', ftInteger);
  ADS.FieldDefs.Add('Name', ftString, 50);
  ADS.CreateDataSet;
  ADS.AppendRecord([1, 'First']);
  ADS.AppendRecord([2, 'Second']);
  ADS.AppendRecord([3, 'Third']);
  ADS.First;

  AModel := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btMasterData;
  Band.Height := 40;
  AModel.Objects.Add(Band);

  case ACase of
    dcBandPrintWhen:
      begin
        AModel.ExpressionLanguageVersion := 1;
        Band.PrintWhen := 'IF(';
      end;
    dcObjectPrintWhen:
      begin
        AModel.ExpressionLanguageVersion := 1;
        Obj := TReportTextObject.Create;
        Obj.Name := 'txtBad';
        Obj.Bounds := Rect(10, 10, 200, 30);
        Obj.Text := 'x';
        Obj.PrintWhen := 'IF(';
        Band.Children.Add(Obj);
      end;
    dcAggregate:
      begin
        Footer := TReportBand.Create;
        Footer.BandType := btReportSummary;
        Footer.Height := 40;
        Obj := TReportTextObject.Create;
        Obj.Bounds := Rect(10, 10, 300, 30);
        Obj.Text := 'SUM([Name])';
        Footer.Children.Add(Obj);
        AModel.Objects.Add(Footer);
      end;
    dcSubReportParse:
      begin
        Sub := TReportSubReportObject.Create;
        Sub.Bounds := Rect(10, 10, 200, 35);
        Sub.ReportJSON := '{"objects": this is not json';
        Band.Children.Add(Sub);
      end;
    dcDataSetNotFound:
      begin
        // Same shape as the R-09 fallback-counter test: a detail band that
        // names a dataset, with named datasets registered but no match.
        Band := TReportBand.Create;
        Band.BandType := btDetail;
        Band.Height := 25;
        Band.DataSetName := 'MissingDataSet';
        Obj := TReportTextObject.Create;
        Obj.Expression := '[Name]';
        Obj.Bounds := Rect(10, 4, 150, 20);
        Band.Children.Add(Obj);
        AModel.Objects.Add(Band);
      end;
  end;

  AEngine := TReportEngine.Create(AModel, ADS);
  if ACase = dcDataSetNotFound then
    AEngine.RegisterDataSet('Other', ADS);
end;

procedure TDiagnosticsTests.AssertStrictRaises(ACase: TDiagCase;
  AKind: TReportDiagnosticKind);
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Raised: Boolean;
begin
  BuildCase(ACase, DS, Model, Engine);
  try
    Engine.StrictErrors := True;
    Raised := False;
    try
      Engine.Prepare;
    except
      on E: EReportDiagnostic do
      begin
        Raised := True;
        Assert.AreEqual(Ord(AKind), Ord(E.Diagnostic.Kind));
        Assert.AreEqual(Ord(rdsError), Ord(E.Diagnostic.Severity));
        Assert.AreNotEqual('', E.Message);
      end;
    end;
    Assert.IsTrue(Raised, 'StrictErrors must raise EReportDiagnostic');
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Pure
// ---------------------------------------------------------------------------

procedure TDiagnosticsTests.Test_Pure_MakeDiagnostic_SeverityAndMessage;
var
  D: TReportDiagnostic;
  K: TReportDiagnosticKind;
begin
  for K := Low(TReportDiagnosticKind) to High(TReportDiagnosticKind) do
  begin
    D := MakeReportDiagnostic(K, 'src', 'subj');
    Assert.AreEqual(Ord(K), Ord(D.Kind));
    Assert.AreEqual('src', D.SourceName);
    Assert.AreEqual('subj', D.Subject);
    Assert.Contains(D.Message, 'src');
    Assert.Contains(D.Message, 'subj');
    if K in [rdkImagePathRefused, rdkAggregateUnsupportedSource,
      rdkColumnsSubReport] then
      Assert.AreEqual(Ord(rdsWarning), Ord(D.Severity))
    else
      Assert.AreEqual(Ord(rdsError), Ord(D.Severity));
  end;
end;

procedure TDiagnosticsTests.Test_Pure_Emit_NilHooks_NoOp;
begin
  Assert.WillNotRaise(
    procedure
    begin
      EmitReportDiagnostic(nil, rdkAggregateValueError, 'a', 'b');
    end);
end;

// ---------------------------------------------------------------------------
// Event delivery
// ---------------------------------------------------------------------------

procedure TDiagnosticsTests.Test_Event_BandPrintWhen_OncePerFailureNotPerRow;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcBandPrintWhen, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    Assert.AreEqual(1, Count(rdkBandPrintWhenError),
      'same failing PrintWhen over 3 rows and 2 passes = one diagnostic');
    Assert.AreEqual('IF(', FDiags[0].Subject);
    Assert.AreEqual(Ord(rdsError), Ord(FDiags[0].Severity));
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_ObjectPrintWhen_CarriesObjectNameAndExpression;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcObjectPrintWhen, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    Assert.AreEqual(1, Count(rdkObjectPrintWhenError));
    Assert.AreEqual('txtBad', FDiags[0].SourceName);
    Assert.AreEqual('IF(', FDiags[0].Subject);
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_AggregateValueError_Once;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcAggregate, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    Assert.AreEqual(1, Count(rdkAggregateValueError),
      'one diagnostic per aggregate expression, not per row');
    Assert.Contains(FDiags[0].Subject, 'SUM');
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_SubReportParse_Once;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcSubReportParse, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    Assert.AreEqual(1, Count(rdkSubReportParseError));
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_BandDataSetNotFound_CarriesName;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcDataSetNotFound, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    Assert.AreEqual(1, Count(rdkBandDataSetNotFound));
    Assert.AreEqual('MissingDataSet', FDiags[0].Subject);
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_ImagePathRefused_IsWarning;
var
  Model: TReportModel;
  Engine: TReportEngine;
  Policy: IReportImagePathPolicy;
  Resolved: string;
begin
  Model := TReportModel.Create;
  Engine := TReportEngine.Create(Model, TDataSet(nil), nil, nil);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.ImageRootPath := 'C:\imgs';
    Assert.IsTrue(Supports(Engine, IReportImagePathPolicy, Policy));
    Assert.IsFalse(Policy.TryResolveImagePath('D:\other\a.png', Resolved));
    Assert.AreEqual(1, Count(rdkImagePathRefused));
    Assert.AreEqual(Ord(rdsWarning), Ord(FDiags[0].Severity));
    Assert.AreEqual('D:\other\a.png', FDiags[0].Subject);
    // An allowed path produces nothing.
    FDiags.Clear;
    Assert.IsTrue(Policy.TryResolveImagePath('C:\imgs\a.png', Resolved));
    Assert.AreEqual(0, FDiags.Count);
  finally
    Policy := nil;
    Engine.Free;
    Model.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_ResetsPerPrepare;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcBandPrintWhen, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.Prepare;
    Engine.Prepare;
    Assert.AreEqual(2, Count(rdkBandPrintWhenError),
      'the once-per-failure window is one Prepare');
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Event_HandlerException_Propagates;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
  Raised: Boolean;
begin
  BuildCase(dcBandPrintWhen, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    FRaiseInHandler := True;
    Raised := False;
    try
      Engine.Prepare;
    except
      on E: EReportException do
        // Prepare wraps non-report exceptions; the handler's message survives.
        Raised := Pos('handler abort', E.Message) > 0;
    end;
    Assert.IsTrue(Raised, 'a raising handler is the host''s way to fail the run');
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Defaults
// ---------------------------------------------------------------------------

procedure TDiagnosticsTests.Test_Default_NoHandler_LegacyOutputAndCountersUnchanged;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcBandPrintWhen, DS, Model, Engine);
  try
    TReportTraversalDiagnostics.Reset;
    Assert.WillNotRaise(procedure begin Engine.Prepare; end);
    Assert.IsTrue(TReportTraversalDiagnostics.Snapshot.BandPrintWhenExceptions >= 1,
      'R-09 counters keep counting');
    Assert.IsFalse(Engine.StrictErrors, 'StrictErrors defaults to False');
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Default_NotStrict_DoesNotRaise;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcAggregate, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Assert.WillNotRaise(procedure begin Engine.Prepare; end);
    Assert.IsTrue(FDiags.Count > 0);
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// StrictErrors
// ---------------------------------------------------------------------------

procedure TDiagnosticsTests.Test_Strict_BandPrintWhen_Raises;
begin
  AssertStrictRaises(dcBandPrintWhen, rdkBandPrintWhenError);
end;

procedure TDiagnosticsTests.Test_Strict_ObjectPrintWhen_Raises;
begin
  AssertStrictRaises(dcObjectPrintWhen, rdkObjectPrintWhenError);
end;

procedure TDiagnosticsTests.Test_Strict_Aggregate_Raises;
begin
  AssertStrictRaises(dcAggregate, rdkAggregateValueError);
end;

procedure TDiagnosticsTests.Test_Strict_SubReportParse_Raises;
begin
  AssertStrictRaises(dcSubReportParse, rdkSubReportParseError);
end;

procedure TDiagnosticsTests.Test_Strict_DataSetNotFound_Raises;
begin
  AssertStrictRaises(dcDataSetNotFound, rdkBandDataSetNotFound);
end;

procedure TDiagnosticsTests.Test_Strict_Warning_DoesNotRaise;
var
  Model: TReportModel;
  Engine: TReportEngine;
  Policy: IReportImagePathPolicy;
  Resolved: string;
begin
  Model := TReportModel.Create;
  Engine := TReportEngine.Create(Model, TDataSet(nil), nil, nil);
  try
    Engine.StrictErrors := True;
    Engine.OnDiagnostic := OnDiag;
    Engine.ImageRootPath := 'C:\imgs';
    Supports(Engine, IReportImagePathPolicy, Policy);
    Assert.WillNotRaise(
      procedure begin Policy.TryResolveImagePath('D:\x.png', Resolved); end);
    Assert.AreEqual(1, Count(rdkImagePathRefused),
      'warnings are still reported to the event');
  finally
    Policy := nil;
    Engine.Free;
    Model.Free;
  end;
end;

procedure TDiagnosticsTests.Test_Strict_StillDeliversEventBeforeRaising;
var
  DS: TClientDataSet;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  BuildCase(dcBandPrintWhen, DS, Model, Engine);
  try
    Engine.OnDiagnostic := OnDiag;
    Engine.StrictErrors := True;
    try
      Engine.Prepare;
    except
      on EReportDiagnostic do ;
    end;
    Assert.AreEqual(1, Count(rdkBandPrintWhenError),
      'the host sees the diagnostic even when it is also raised');
  finally
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Component
// ---------------------------------------------------------------------------

procedure TDiagnosticsTests.Test_Component_CopiedToEngine;
var
  Comp: TVittixReport;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  Comp := TVittixReport.Create(nil);
  Model := TReportModel.Create;
  try
    Assert.IsFalse(Comp.StrictErrors, 'default = legacy silent skip');
    Assert.IsFalse(Assigned(Comp.OnDiagnostic));
    Comp.StrictErrors := True;
    Comp.OnDiagnostic := OnDiag;
    Engine := Comp.CreateEngine(Model);
    try
      Assert.IsTrue(Engine.StrictErrors);
      Assert.IsTrue(Assigned(Engine.OnDiagnostic));
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    Comp.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TDiagnosticsTests);

end.
