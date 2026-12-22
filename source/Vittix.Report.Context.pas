unit Vittix.Report.Context;

{
  Vittix.Report.Context
  =====================
  TExpressionContext is the immutable snapshot passed to every Draw call and
  to the expression evaluator.  It carries all the runtime information an
  object or band needs to resolve field tokens, aggregate functions, and
  built-in system variables.

  Built-in expression tokens (resolved by TReportExpression)
  -----------------------------------------------------------
    [PageNo]        Current page number (1-based)
    [TotalPages]    Total page count after engine Prepare
    [RowNumber]     Current master row number (1-based)
    [Param.Name]    Runtime report parameter value
    [ReportTitle]   TReportModel.Title
    [ReportDate]    Date the report was generated (formatted by engine)
    [FieldName]     Value of a dataset field
    SUM([F]), COUNT([F]), AVG([F]), MIN([F]), MAX([F])  — aggregate functions

  Phase 4G-1: PrecheckedObjectForPrintWhen is a per-render reentrancy guard.
  It is set by DrawReportObjectWithHooks (Vittix.Report.Objects.pas) just
  before AObject.Draw and cleared in the matching finally. ShouldPrintObject
  reads it to short-circuit re-evaluation of Self.PrintWhen while Self is
  being drawn. Replaces the previous unit-level global of the same name.
  Typed as TObject to avoid a unit cycle (TExpressionContext is a leaf
  unit that must not import any other VittixReport unit); the only writer
  always assigns a real TReportObject, so the cast at the read site is safe.

  Dependency
  ----------
  This unit must NOT reference any other VittixReport unit
  so all units can freely import it without cycles.
}

interface

uses
  Data.DB,
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vittix.Report.Expression.Mode;

type
  { A named, reusable text style. clNone (System.UITypes) = colour not set. }
  { Bold / italic in a named style or style rule: keep what came before, or
    switch it on or off. Default(...) gives rsfUnchanged. }
  TReportStyleFlag = (rsfUnchanged, rsfOn, rsfOff);

  TReportStyleDef = record
    Name: string;
    FontColor: TColor;
    Background: TColor;
    BorderColor: TColor;
    Bold: TReportStyleFlag;
    Italic: TReportStyleFlag;
    FontSize: Integer;   // points; 0 = unchanged
    Underline: TReportStyleFlag;
    StrikeOut: TReportStyleFlag;
  end;

  IReportRenderHooks = interface;
  // Phase B/C: engine-implemented subreport row-streaming session.
  // Fully declared after TExpressionContext. It stays forward-declared here so
  // the record below can carry the accessor; the band parameter is typed
  // TObject (not TReportBand) to keep this unit leaf-clean.
  IReportSubReportRowStream = interface;
  // Phase C: one stream's session token (per subreport Draw invocation).
  IReportNestedRowStream = interface;
  IReportImagePathPolicy = interface;
  IReportDiagnosticSink = interface;

  { R-16: classes of failure the engine used to swallow silently (or, for
    rdkImagePathRefused, the R-15 policy refusing a path). }
  TReportDiagnosticKind = (
    rdkBandPrintWhenError,    // band PrintWhen raised; band skipped
    rdkObjectPrintWhenError,  // object PrintWhen raised; object skipped
    rdkAggregateValueError,   // aggregate row value not numeric; row skipped
    rdkSubReportParseError,   // subreport JSON did not parse; object skipped
    rdkBandDataSetNotFound,   // band DataSetName not registered; primary used
    rdkImagePathRefused,      // image path refused by the R-15 policy
    rdkAggregateUnsupportedSource, // BUG-005: aggregate over an unsupported user dataset
    rdkColumnsSubReport       // columns ignored: a sub-report sits in a column band
  );

  TReportDiagnosticSeverity = (rdsWarning, rdsError);

  TReportDiagnostic = record
    Kind: TReportDiagnosticKind;
    Severity: TReportDiagnosticSeverity;
    SourceName: string;  // band/object name, or the expression text for aggregates; may be ''
    Subject: string;     // the offending expression, dataset name or path
    Message: string;     // human-readable summary
  end;

  TExpressionContext = record
    { Dataset access }
    DataSet:    TDataSet;
    UserDataSet: TObject;   // optional TVittixUserDataSet, kept as TObject to avoid unit cycles
    // Borrowed bookmarks owned by the report engine. Do not store context
    // copies beyond the current Draw/PrintBand call.
    GroupStart: TBookmark;  // nil = full dataset
    GroupEnd:   TBookmark;  // nil = end of dataset

    { Page metadata — filled by the engine before each PrintBand call }
    PageNumber:  Integer;   // 1-based current page number
    TotalPages:  Integer;   // 0 until the engine finishes (two-pass becomes possible later)
    RowNumber:   Integer;   // 1-based master row number; 0 outside data rows
    // Row number of the first row of the current group, for running totals:
    // 0 = no group (count from the first row), -1 = not on the master data
    // rows (running totals are then null).
    GroupStartRow: Integer;
    // Page totals. PageFirstRow: in a page footer, the first data row placed on
    // the page, or -1 when it holds none; 0 elsewhere. PageLastRow: in a page
    // header or footer, the last data row placed so far, or -1 when none yet;
    // 0 elsewhere.
    PageFirstRow: Integer;
    PageLastRow: Integer;
    PageBottom:   Integer;   // printable page bottom in the current canvas coordinate space

    { Report metadata }
    ReportTitle: string;
    ReportDate:  TDateTime; // set once when Prepare begins
    Parameters:  TStrings;  // borrowed runtime parameter name/value pairs
    Variables:   TStrings;  // borrowed design-time model variables (name=value)

    { Report-level named styles, borrowed from the model by the engine }
    Styles: TArray<TReportStyleDef>;

    { Pass metadata }
    IsCountingPass: Boolean; // True only during the engine page-count pass

    { Phase B/C: subreport row streaming. RowStreaming is a measurement
      marker set by the engine on contexts used with MeasuredBottom: in that
      state TReportSubReportObject reports only its natural reserve (bounds
      bottom) instead of stacking all subreport rows. RowStream is the
      render-time accessor into the engine's row-stream stack; nil in any
      context that must keep legacy behavior (designer canvases, direct
      callers, bands printed from a continuation flush). Both fields default
      to False/nil via Default(TExpressionContext). }
    RowStreaming: Boolean;
    RowStream: IReportSubReportRowStream;

    { Expression language mode (Phase 4B-2B) }
    // Default(TExpressionContext) yields emLegacy, which is the first enum
    // value, so every existing caller keeps legacy semantics.  The engine
    // sets this from TReportModel.ExpressionLanguageVersion when rendering a
    // report that explicitly opted into ExpressionLanguageVersion = 1.
    ExpressionMode: TExpressionMode;
    
    { Hooks and Context State }
    Hooks: IReportRenderHooks;

    { Phase 4G-1: per-render reentrancy guard. Set by
      DrawReportObjectWithHooks (Vittix.Report.Objects.pas) immediately
      before AObject.Draw; cleared in the matching finally. Read by
      ShouldPrintObject to short-circuit Self.PrintWhen re-evaluation
      while Self is being drawn. nil for any context that was not
      produced by the render path (preserves the pre-R1 behavior in
      tests and direct callers that build a context by hand). }
    PrecheckedObjectForPrintWhen: TObject;
  end;

  { R-15: host-configurable policy for file paths supplied by a data field of a
    data-bound image object. Deliberately a separate interface (queried with
    Supports on Context.Hooks) so existing IReportRenderHooks implementers keep
    compiling. A nil/unsupporting Hooks means no policy: legacy behavior. }
  IReportImagePathPolicy = interface
    ['{B8AEB392-8D9D-4B1C-8917-8D423223471E}']
    { True when the path may be tried as a file; AResolved is the path to use
      (normalized/rewritten), or APath unchanged. Must not touch the file
      system: FileExists on a UNC path is itself the outbound request. }
    function TryResolveImagePath(const APath: string;
      out AResolved: string): Boolean;
  end;

  IReportRenderHooks = interface
    ['{F8D69A64-D72E-4D3B-A162-42DF6ED26226}']
    procedure InvokeBeforeObjectPrint(Sender: TObject; const Context: TExpressionContext; var CanPrint: Boolean);
    procedure InvokeAfterObjectPrint(Sender: TObject; const Context: TExpressionContext);
    function GetNamedDataSet(const AName: string): TDataSet;
    function TryGetAggregateCache(const AExpression: string;
      const AContext: TExpressionContext; out AValue: Variant): Boolean;
    procedure StoreAggregateCache(const AExpression: string;
      const AContext: TExpressionContext; const AValue: Variant);
    function GetSubReportModel(AObject: TObject; const AJSON: string): TObject;
  end;

  { Phase B: subreport row-streaming accessor, implemented by the report
    engine (not reference counted on the engine side). BeginRowStream opens a
    stream for one subreport instance under AMasterBand and returns that
    stream's session token; nil means streaming is unavailable for this call
    (depth cap, unusable band/dataset) and the caller must keep the legacy
    clipped loop. Each session is an independent entry on the engine's stream
    stack, which is what allows Phase C nested continuation: a subreport
    drawn inside another stream's row pushes its own session and the engine
    flushes the stack depth-first at the band boundary. }
  IReportSubReportRowStream = interface
    ['{3D9B8A41-6C2E-4F17-9A55-8E21D0F4B7C3}']
    function BeginRowStream(const AContext: TExpressionContext;
      AMasterBand: TObject; ADS: TDataSet; AMasterField, ADetailField: string;
      AAnchorX, AEntryCursorY, ABoundsLeft, ABoundsTop, ABoundsHeight,
      ABoundsRight, ARowHeight: Integer): IReportNestedRowStream;
  end;

  { Phase C: session token for exactly one stream (one subreport Draw
    invocation). PrepareRow is the planner-owned atomic-row fit decision:
    True = the engine approved the row for immediate draw on the current page;
    False = the row stays pending and is re-emitted at atomic row boundaries by
    the engine's depth-first flush (a False caused by a deeper pending stream
    defers this stream's next row without painting it). RowTop is the
    page-space Y where the row approved by the last PrepareRow call must be
    painted. EndStream restores the logical-stream dataset position and marks
    the session finished; the engine keeps pending rows for the flush and
    releases the state when the band returns. }
  IReportNestedRowStream = interface
    ['{7C1D2E55-4A1B-4C8E-9D63-2F0A8B5E91D1}']
    function PrepareRow(ARowHeight: Integer): Boolean;
    function RowTop: Integer;
    procedure EndStream;
  end;

  { R-16: receives diagnostics from anywhere a TExpressionContext reaches.
    Separate interface (queried with Supports on Context.Hooks) so existing
    IReportRenderHooks implementers keep compiling. }
  IReportDiagnosticSink = interface
    ['{5C0E8E7A-6D0B-4B6B-9E1B-3F7A52C1D9A4}']
    procedure ReportDiagnostic(const ADiagnostic: TReportDiagnostic);
  end;

  { Raised instead of the legacy silent skip when StrictErrors is enabled and
    the diagnostic is error-class. }
  EReportDiagnostic = class(Exception)
  private
    FDiagnostic: TReportDiagnostic;
  public
    constructor Create(const ADiagnostic: TReportDiagnostic);
    property Diagnostic: TReportDiagnostic read FDiagnostic;
  end;

{ Builds a diagnostic (severity and message derived from AKind). }
function MakeReportDiagnostic(AKind: TReportDiagnosticKind;
  const ASourceName, ASubject: string): TReportDiagnostic;

{ Delivers a diagnostic to the sink behind AHooks, if any. nil Hooks or hooks
  that do not implement IReportDiagnosticSink = legacy behavior (nothing). }
procedure EmitReportDiagnostic(const AHooks: IReportRenderHooks;
  AKind: TReportDiagnosticKind; const ASourceName, ASubject: string);

{ Case-insensitive lookup; an empty name or no match is False; the first of two
  same-named styles wins. }
function FindReportStyle(const AStyles: TArray<TReportStyleDef>;
  const AName: string; out AStyle: TReportStyleDef): Boolean;

implementation

function FindReportStyle(const AStyles: TArray<TReportStyleDef>;
  const AName: string; out AStyle: TReportStyleDef): Boolean;
var
  I: Integer;
begin
  AStyle := Default(TReportStyleDef);
  Result := False;
  if AName = '' then
    Exit;
  for I := 0 to High(AStyles) do
    if SameText(AStyles[I].Name, AName) then
    begin
      AStyle := AStyles[I];
      Exit(True);
    end;
end;

constructor EReportDiagnostic.Create(const ADiagnostic: TReportDiagnostic);
begin
  inherited Create(ADiagnostic.Message);
  FDiagnostic := ADiagnostic;
end;

function MakeReportDiagnostic(AKind: TReportDiagnosticKind;
  const ASourceName, ASubject: string): TReportDiagnostic;
var
  What: string;
begin
  Result.Kind := AKind;
  Result.SourceName := ASourceName;
  Result.Subject := ASubject;
  Result.Severity := rdsError;
  case AKind of
    rdkBandPrintWhenError:
      What := 'band PrintWhen raised; the band was skipped';
    rdkObjectPrintWhenError:
      What := 'object PrintWhen raised; the object was skipped';
    rdkAggregateValueError:
      What := 'aggregate row value is not numeric; the row was skipped';
    rdkSubReportParseError:
      What := 'subreport JSON could not be parsed; the object was skipped';
    rdkBandDataSetNotFound:
      What := 'band DataSetName is not registered; the primary dataset was used';
    rdkColumnsSubReport:
      begin
        What := 'a sub-report sits in a column band, so the report was printed ' +
          'in one column';
        Result.Severity := rdsWarning;
      end;
    rdkImagePathRefused:
      begin
        What := 'image path was refused by the image path policy';
        Result.Severity := rdsWarning;
      end;
    rdkAggregateUnsupportedSource:
      begin
        What := 'aggregate needs a TDataSet or a TVittixUserDataSet that wraps ' +
          'an active, bidirectional TDataSet; event-driven user datasets are ' +
          'not supported, so the legacy fallback text was printed';
        Result.Severity := rdsWarning;
      end;
  end;
  Result.Message := What;
  if ASourceName <> '' then
    Result.Message := Result.Message + ' [' + ASourceName + ']';
  if ASubject <> '' then
    Result.Message := Result.Message + ': ' + ASubject;
end;

procedure EmitReportDiagnostic(const AHooks: IReportRenderHooks;
  AKind: TReportDiagnosticKind; const ASourceName, ASubject: string);
var
  Sink: IReportDiagnosticSink;
begin
  if Assigned(AHooks) and Supports(AHooks, IReportDiagnosticSink, Sink) then
    Sink.ReportDiagnostic(MakeReportDiagnostic(AKind, ASourceName, ASubject));
end;

end.
