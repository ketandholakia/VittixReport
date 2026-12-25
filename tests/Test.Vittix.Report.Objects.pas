unit Test.Vittix.Report.Objects;

{
  Phase 4G-1: render-global removal tests.

  These tests pin the new per-render reentrancy-guard behavior after
  eliminating the four unit-level render globals (GNamedDataSets,
  GBeforeObjectPrint, GAfterObjectPrint, GPrecheckedObjectForPrintWhen)
  from Vittix.Report.Objects.pas.

  The tests cover the four preflight-defined contracts:

  1. A default TExpressionContext has PrecheckedObjectForPrintWhen = nil
     (preserves the pre-R1 behavior for callers that build a context by
     hand without going through DrawReportObjectWithHooks).

  2. ShouldPrintObject short-circuits to True when AObj matches the
     prechecked object stored in the context (the actual reentrancy guard).

  3. ShouldPrintObject does NOT short-circuit for a different object; it
     evaluates the object as a normal PrintWhen expression. This proves
     the guard is per-object, not a global escape hatch.

  4. DrawReportObjectWithHooks sets Context.PrecheckedObjectForPrintWhen
     to the object before calling AObject.Draw and clears it in the
     matching finally. The capture is done by a derived class whose Draw
     records the pre/post value observed inside the call.

  The tests intentionally do not exercise the engine, the renderer, the
  designer, or any IReportRenderHooks path. They isolate the per-render
  reentrancy-guard contract that replaces the previous global.
}

interface

uses
  DUnitX.TestFramework,
  Vcl.Graphics,
  System.Classes,
  System.SysUtils,
  System.Variants,
  Data.DB,
  Data.FmtBcd,
  Data.SqlTimSt,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.UserDataSet,
  Vittix.Report.Objects;

type
  [TestFixture]
  TRenderObjectInternalsTests = class
  private
    FCapturedDuringDraw: TObject;
    procedure ResetCapture;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure Test_DefaultContext_HasNilPrechecked;

    [Test]
    procedure Test_ShouldPrintObject_ReentrancyGuardRespected;

    [Test]
    procedure Test_ShouldPrintObject_GuardDoesNotApplyToOtherObject;

    [Test]
    procedure Test_DrawReportObjectWithHooks_SetsAndClearsContextField;
  end;

  { DP-33 / M-12: TReportTextObject.Font write semantics.  Assignment must
    copy into the object's own font instance (the CrossTab pattern), never
    adopt or alias the caller's TFont object. }
  [TestFixture]
  TTextObjectFontTests = class
  public
    [Test]
    procedure Test_FontAssignment_CopiesIntoOwnedInstance_NoAliasing;
    [Test]
    procedure Test_TimestampVariant_UsesDateDisplayFormat;
  end;

  { DisplayFormat on Firebird-style DECIMAL/NUMERIC fields.  These arrive as
    FMTBcd custom variants and used to be formatted as dates, so '0.00'
    printed 0.00 for every amount. }
  [TestFixture]
  TFieldDisplayFormatTests = class
  private
    FSavedSettings: TFormatSettings;
    FSourceValue: Variant;
    procedure SourceGetValue(Sender: TObject; const AFieldName: string;
      var AValue: Variant);
    procedure SourceEof(Sender: TObject; var AEof: Boolean);
    { Formats AValue as delivered by a TVittixUserDataSet. }
    function FormatVariant(const AValue: Variant;
      const ADisplayFormat: string): string;
    { Round-trips AValue ('' = NULL) through an ftFMTBcd dataset field. }
    function FormatBcdField(const AValue, ADisplayFormat: string;
      AScale: Integer = 2): string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test] procedure Test_Bcd_Amount_FixedDecimals;
    [Test] procedure Test_Bcd_Quantity_OptionalDecimals;
    [Test] procedure Test_Bcd_Negative;
    [Test] procedure Test_Bcd_Zero;
    [Test] procedure Test_Bcd_Null_IsBlank;
    [Test] procedure Test_RoundsToZero_AndEmptySections;
    [Test] procedure Test_Bcd_HalfRoundsAwayFromZero;
    [Test] procedure Test_Bcd_Scientific;
    [Test] procedure Test_Bcd_LargeAmounts_KeepAllDigits;
    [Test] procedure Test_OtherNumericVariants_UseNumberFormat;
    [Test] procedure Test_SQLTimeStamp_StillUsesDateFormat;
  end;

  { Minimal TReportObject derivative whose Draw records the
    pre-checked-object value observed during the call. Only used to
    test the reentrancy guard and the DrawReportObjectWithHooks
    field-bookkeeping. }
  TCaptureObject = class(TReportObject)
  public
    Owner: TRenderObjectInternalsTests;
    constructor Create(AOwner: TRenderObjectInternalsTests);
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
  end;

implementation

{ TCaptureObject }

constructor TCaptureObject.Create(AOwner: TRenderObjectInternalsTests);
begin
  inherited Create;
  Owner := AOwner;
  // Use an expression that, IF evaluated, would raise (no engine / no
  // dataset) so a successful test run proves the guard short-circuited
  // the evaluation.
  // An expression that, IF evaluated, would attempt to resolve a token
  // that does not exist (no engine / no dataset). A successful test
  // proves the guard short-circuited the evaluation. We use a string
  // literal that the expression parser does not interpret as a directive
  // (no leading '@' characters, which trigger Delphi compiler directives).
  // PrintWhen intentionally empty: the initial ShouldPrintObject check
  // in DrawReportObjectWithHooks must pass BEFORE the guard is set.
  // The reentrancy guard is exercised by the dedicated unit test.
end;

procedure TCaptureObject.Draw(C: TCanvas; const Context: TExpressionContext);
begin
  // Record the value the render-path just placed in the context. If R1
  // is correctly wired, this is Self (i.e. this TCaptureObject).
  Owner.FCapturedDuringDraw := Context.PrecheckedObjectForPrintWhen;
  inherited Draw(C, Context);
end;

{ TRenderObjectInternalsTests }

procedure TRenderObjectInternalsTests.Setup;
begin
  ResetCapture;
end;

procedure TRenderObjectInternalsTests.TearDown;
begin
  ResetCapture;
end;

procedure TRenderObjectInternalsTests.ResetCapture;
begin
  FCapturedDuringDraw := nil;
end;

procedure TRenderObjectInternalsTests.Test_DefaultContext_HasNilPrechecked;
var
  Ctx: TExpressionContext;
begin
  // Default-initialized record: every field is zero/nil/empty.
  Ctx := Default(TExpressionContext);
  Assert.IsNull(Ctx.PrecheckedObjectForPrintWhen);
end;

procedure TRenderObjectInternalsTests.Test_ShouldPrintObject_ReentrancyGuardRespected;
var
  Ctx: TExpressionContext;
  Obj: TCaptureObject;
begin
  Obj := TCaptureObject.Create(Self);
  try
    Ctx := Default(TExpressionContext);

    // Pre-R1: GPrecheckedObjectForPrintWhen := Obj; => guard returns True.
    // Post-R1: Context.PrecheckedObjectForPrintWhen := Obj; => same effect.
    // Use a non-empty PrintWhen so the guard check is reached
    // (empty PrintWhen would short-circuit before the guard).
    Obj.PrintWhen := 'unresolved_token_name_that_cannot_be_evaluated';
    Ctx.PrecheckedObjectForPrintWhen := Obj;

    // The PrintWhen expression is intentionally invalid; if the guard
    // short-circuits, ShouldPrintObject returns True without ever
    // attempting to parse the expression. If the guard is broken, the
    // expression engine is called and the test fails (exception or
    // non-True result).
    Assert.IsTrue(ShouldPrintObject(Obj, Ctx));
  finally
    Obj.Free;
  end;
end;

procedure TRenderObjectInternalsTests.Test_ShouldPrintObject_GuardDoesNotApplyToOtherObject;
var
  Ctx: TExpressionContext;
  Guarded, Other: TCaptureObject;
begin
  Guarded := TCaptureObject.Create(Self);
  Other   := TCaptureObject.Create(Self);
  try
    Ctx := Default(TExpressionContext);

    // Give Other a non-empty PrintWhen so the guard check is reached.
    Other.PrintWhen := 'unresolved_token_name_that_cannot_be_evaluated';

    // The guard is set for Guarded, not for Other.
    Ctx.PrecheckedObjectForPrintWhen := Guarded;

    // Guarded is short-circuited.
    Assert.IsTrue(ShouldPrintObject(Guarded, Ctx));

    // Other is NOT short-circuited: it must attempt to evaluate
    // PrintWhen. The expression is invalid, so ShouldPrintObject must
    // return False (not True). A True return here would mean the guard
    // leaked or was applied globally.
    Assert.IsFalse(ShouldPrintObject(Other, Ctx));
  finally
    Guarded.Free;
    Other.Free;
  end;
end;

procedure TRenderObjectInternalsTests.Test_DrawReportObjectWithHooks_SetsAndClearsContextField;
var
  Ctx: TExpressionContext;
  Bitmap: TBitmap;
  Obj: TCaptureObject;
begin
  Bitmap := TBitmap.Create;
  Obj := TCaptureObject.Create(Self);
  try
    Bitmap.SetSize(64, 64);
    Ctx := Default(TExpressionContext);
    Assert.IsNull(Ctx.PrecheckedObjectForPrintWhen);

    DrawReportObjectWithHooks(Obj, Bitmap.Canvas, Ctx);

    // During Draw, the reentrancy guard was set to Obj (captured by the
    // TCaptureObject.Draw override).
    Assert.AreEqual(TObject(Obj), FCapturedDuringDraw);

    // After Draw returns, the finally cleared the field.
    Assert.IsNull(Ctx.PrecheckedObjectForPrintWhen);
  finally
    Obj.Free;
    Bitmap.Free;
  end;
end;

{ TTextObjectFontTests }

procedure TTextObjectFontTests.Test_FontAssignment_CopiesIntoOwnedInstance_NoAliasing;
var
  Obj: TReportTextObject;
  Src: TFont;
  OwnedFont: TFont;
  Replacement: TFont;
  Aliased: Boolean;
begin
  Obj := TReportTextObject.Create;
  Src := TFont.Create;
  Replacement := nil;
  try
    OwnedFont := Obj.Font; // the object's live, owned instance

    Src.Name := 'Courier New';
    Src.Size := 17;
    Src.Style := [fsBold];

    Obj.Font := Src;

    Aliased := (Obj.Font = Src);
    if Aliased then
    begin
      // Legacy behavior: the write adopted (aliased) the caller's object.
      // Detach it so the teardown below cannot double-free in either
      // generation of the setter; the assertion below then reports the old
      // behavior instead of corrupting the heap.
      Replacement := TFont.Create;
      Obj.Font := Replacement;
    end;

    // The core contract: the assignment copies into the owned instance
    // (CrossTab pattern) instead of adopting the caller's object.
    Assert.IsTrue(not Aliased,
      'Font assignment must copy into the owned TFont (CrossTab pattern), ' +
      'not adopt (alias) the caller''s object (M-12)');

    // Values are copied...
    Assert.AreEqual('Courier New', Obj.Font.Name, 'font name must be copied');
    Assert.AreEqual(17, Obj.Font.Size, 'font size must be copied');
    Assert.IsTrue(fsBold in Obj.Font.Style, 'font style must be copied');

    // ...onto the object's OWN instance, not by replacing the reference.
    Assert.IsTrue(Obj.Font = OwnedFont,
      'Font assignment must keep the object''s own TFont instance');

    // Mutating the caller's object afterwards must not leak into the report.
    Src.Size := 42;
    Assert.AreEqual(17, Obj.Font.Size,
      'changes to the caller''s TFont after assignment must not affect ' +
      'the object');
  finally
    if (Replacement <> nil) and (Obj.Font <> Replacement) then
      Replacement.Free; // post-fix: the object never adopted it
    Obj.Free;
    Src.Free;
  end;
end;

procedure TTextObjectFontTests.Test_TimestampVariant_UsesDateDisplayFormat;
var
  DS: TClientDataSet;
  Field: TReportFieldObject;
  Ctx: TExpressionContext;
begin
  DS := TClientDataSet.Create(nil);
  Field := TReportFieldObject.Create;
  try
    DS.FieldDefs.Add('POSTED_AT', ftTimeStamp);
    DS.CreateDataSet;
    DS.Append;
    DS.FieldByName('POSTED_AT').Value :=
      VarSQLTimeStampCreate(EncodeDate(2026, 1, 15) +
        EncodeTime(10, 30, 0, 0));
    DS.Post;
    DS.First;

    Assert.IsTrue(VarIsSQLTimeStamp(DS.FieldByName('POSTED_AT').Value),
      'fixture must expose the SQLTimeStamp custom variant');
    Ctx := Default(TExpressionContext);
    Ctx.DataSet := DS;
    Field.DataField := 'POSTED_AT';
    Field.DisplayFormat := 'yyyy-mm-dd';

    Assert.AreEqual('2026-01-15', Field.ResolveDisplayText(Ctx),
      'SQLTimeStamp custom variants must use date formatting');
  finally
    Field.Free;
    DS.Free;
  end;
end;

{ TFieldDisplayFormatTests }

procedure TFieldDisplayFormatTests.Setup;
begin
  FSavedSettings := FormatSettings;
  FormatSettings := TFormatSettings.Invariant;
end;

procedure TFieldDisplayFormatTests.TearDown;
begin
  FormatSettings := FSavedSettings;
end;

procedure TFieldDisplayFormatTests.SourceGetValue(Sender: TObject;
  const AFieldName: string; var AValue: Variant);
begin
  AValue := FSourceValue;
end;

procedure TFieldDisplayFormatTests.SourceEof(Sender: TObject;
  var AEof: Boolean);
begin
  AEof := False;
end;

function TFieldDisplayFormatTests.FormatVariant(const AValue: Variant;
  const ADisplayFormat: string): string;
var
  Source: TVittixUserDataSet;
  Field: TReportFieldObject;
  Ctx: TExpressionContext;
begin
  FSourceValue := AValue;
  Source := TVittixUserDataSet.Create(nil);
  Field := TReportFieldObject.Create;
  try
    Source.OnGetValue := SourceGetValue;
    Source.OnEof := SourceEof; // marks the source as active
    Ctx := Default(TExpressionContext);
    Ctx.UserDataSet := Source;
    Field.DataField := 'V';
    Field.DisplayFormat := ADisplayFormat;
    Result := Field.ResolveDisplayText(Ctx);
  finally
    Field.Free;
    Source.Free;
  end;
end;

function TFieldDisplayFormatTests.FormatBcdField(const AValue,
  ADisplayFormat: string; AScale: Integer): string;
var
  DS: TClientDataSet;
  Def: TFieldDef;
  Field: TReportFieldObject;
  Ctx: TExpressionContext;
begin
  DS := TClientDataSet.Create(nil);
  Field := TReportFieldObject.Create;
  try
    Def := DS.FieldDefs.AddFieldDef;
    Def.Name := 'AMOUNT';
    Def.DataType := ftFMTBcd;
    Def.Precision := 32;
    Def.Size := AScale;
    DS.CreateDataSet;
    DS.Append;
    if AValue <> '' then
      DS.FieldByName('AMOUNT').AsBCD :=
        StrToBcd(AValue, TFormatSettings.Invariant);
    DS.Post;
    DS.First;

    if AValue <> '' then
      Assert.IsTrue(VarIsFMTBcd(DS.FieldByName('AMOUNT').Value),
        'fixture must expose the FMTBcd custom variant');
    Ctx := Default(TExpressionContext);
    Ctx.DataSet := DS;
    Field.DataField := 'AMOUNT';
    Field.DisplayFormat := ADisplayFormat;
    Result := Field.ResolveDisplayText(Ctx);
  finally
    Field.Free;
    DS.Free;
  end;
end;

procedure TFieldDisplayFormatTests.Test_Bcd_Amount_FixedDecimals;
begin
  Assert.AreEqual('1234.50', FormatBcdField('1234.5', '0.00'));
  Assert.AreEqual('1,234.50', FormatBcdField('1234.5', '#,##0.00'));
end;

procedure TFieldDisplayFormatTests.Test_Bcd_Quantity_OptionalDecimals;
begin
  Assert.AreEqual('2.5', FormatBcdField('2.5', '0.###', 3));
  Assert.AreEqual('12', FormatBcdField('12', '0.###', 3));
  Assert.AreEqual('0.125', FormatBcdField('0.125', '0.###', 3));
end;

procedure TFieldDisplayFormatTests.Test_Bcd_Negative;
begin
  Assert.AreEqual('-1234.50', FormatBcdField('-1234.5', '0.00'));
  Assert.AreEqual('(1,234.50)',
    FormatBcdField('-1234.5', '#,##0.00;(#,##0.00)'));
  Assert.AreEqual('0.00', FormatBcdField('-0.001', '0.00', 3),
    'a value that rounds to zero must not print as -0.00');
end;

procedure TFieldDisplayFormatTests.Test_Bcd_Zero;
begin
  Assert.AreEqual('0.00', FormatBcdField('0', '0.00'));
  Assert.AreEqual('0', FormatBcdField('0', '0.###', 3));
  Assert.AreEqual('-', FormatBcdField('0', '0.00;-0.00;-'));
end;

procedure TFieldDisplayFormatTests.Test_Bcd_Null_IsBlank;
begin
  Assert.AreEqual('', FormatBcdField('', '0.00'));
end;

procedure TFieldDisplayFormatTests.Test_RoundsToZero_AndEmptySections;
begin
  Assert.AreEqual('0.00', FormatVariant(-0.001, '0.00'));
  Assert.AreEqual('0', FormatVariant(-0.00001, '0.###'));
  Assert.AreEqual('', FormatVariant(-0.4, '#'));
  Assert.AreEqual('-1234.6', FormatVariant(-1234.567, '0.0;;'));
  Assert.AreEqual('0.0', FormatVariant(0.0, '0.0;;'));
end;

procedure TFieldDisplayFormatTests.Test_Bcd_HalfRoundsAwayFromZero;
begin
  // Same rounding a float or currency field gets from FormatFloat.
  Assert.AreEqual('0.13', FormatBcdField('0.125', '0.00', 3));
  Assert.AreEqual('-0.13', FormatBcdField('-0.125', '0.00', 3));
end;

procedure TFieldDisplayFormatTests.Test_Bcd_Scientific;
begin
  Assert.AreEqual('1.23E+03', FormatBcdField('1234', '0.00E+00'));
  Assert.AreEqual('1.23E+20',
    FormatBcdField('123000000000000000000', '0.00E+00'));
end;

procedure TFieldDisplayFormatTests.Test_Bcd_LargeAmounts_KeepAllDigits;
begin
  // The whole DECIMAL(18,2) range; a Double keeps only 15-16 digits.
  Assert.AreEqual('1,234,567,890,123,456.78',
    FormatBcdField('1234567890123456.78', '#,##0.00'));
  Assert.AreEqual('-9999999999999999.99',
    FormatBcdField('-9999999999999999.99', '0.00'));
  // Beyond Extended precision as well.
  Assert.AreEqual('92,233,720,368,547,758.07',
    FormatBcdField('92233720368547758.07', '#,##0.00'));
  Assert.AreEqual('123456789012345678901234.56',
    FormatBcdField('123456789012345678901234.56', '0.00'));
end;

procedure TFieldDisplayFormatTests.Test_OtherNumericVariants_UseNumberFormat;
var
  V: Variant;
begin
  V := UInt64(1234);
  Assert.AreEqual(Integer(varUInt64), Integer(VarType(V)));
  Assert.AreEqual('1234.00', FormatVariant(V, '0.00'));
  V := Currency(1234.5);
  Assert.AreEqual('1234.50', FormatVariant(V, '0.00'));
end;

procedure TFieldDisplayFormatTests.Test_SQLTimeStamp_StillUsesDateFormat;
var
  DS: TClientDataSet;
  Field: TReportFieldObject;
  Ctx: TExpressionContext;
begin
  DS := TClientDataSet.Create(nil);
  Field := TReportFieldObject.Create;
  try
    DS.FieldDefs.Add('POSTED_AT', ftTimeStamp);
    DS.CreateDataSet;
    DS.Append;
    DS.FieldByName('POSTED_AT').Value :=
      VarSQLTimeStampCreate(EncodeDate(2026, 1, 15) +
        EncodeTime(10, 30, 0, 0));
    DS.Post;
    DS.First;
    Assert.IsTrue(VarIsSQLTimeStamp(DS.FieldByName('POSTED_AT').Value));
    Ctx := Default(TExpressionContext);
    Ctx.DataSet := DS;
    Field.DataField := 'POSTED_AT';
    Field.DisplayFormat := 'dd/mm/yyyy hh:nn';
    Assert.AreEqual('15/01/2026 10:30', Field.ResolveDisplayText(Ctx));
  finally
    Field.Free;
    DS.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TFieldDisplayFormatTests);
  TDUnitX.RegisterTestFixture(TRenderObjectInternalsTests);
  TDUnitX.RegisterTestFixture(TTextObjectFontTests);

end.
