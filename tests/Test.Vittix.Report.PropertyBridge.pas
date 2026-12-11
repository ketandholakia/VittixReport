unit Test.Vittix.Report.PropertyBridge;

(*
  Tests for TReportPropertyBridge.SaveGridToObject enum handling.

  GetEnumValue returns -1 for an unknown name; the bridge must not write that
  (or any out-of-range ordinal) into the target property. Rejected input must
  leave the property untouched and must not raise.
*)

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.TypInfo,
  Vcl.ValEdit,
  Vittix.Report.PropertyBridge;

type
  TBridgeMode = (bmNarrow, bmNormal, bmWide);

  {$M+}
  TBridgeTarget = class(TPersistent)
  private
    FMode: TBridgeMode;
    FCount: Integer;
  public
    constructor Create;
  published
    property Mode: TBridgeMode read FMode write FMode;
    property Count: Integer read FCount write FCount;
  end;
  {$M-}

  [TestFixture]
  TTestPropertyBridgeEnum = class
  private
    FGrid: TValueListEditor;
    FTarget: TBridgeTarget;
    procedure Save(const AValue: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_ValidEnumName_IsApplied;
    [Test] procedure Test_ValidEnumName_RoundTripsThroughGrid;
    [Test] procedure Test_UnknownEnumName_LeavesPropertyUntouched;
    [Test] procedure Test_NumericEnumInput_LeavesPropertyUntouched;
    [Test] procedure Test_OutOfRangeAndGarbageInput_LeavesPropertyUntouched;
    [Test] procedure Test_EmptyAndWhitespace_LeavesPropertyUntouched;
  end;

implementation

constructor TBridgeTarget.Create;
begin
  inherited Create;
  FMode := bmNormal;
  FCount := 5;
end;

procedure TTestPropertyBridgeEnum.Setup;
begin
  FGrid := TValueListEditor.Create(nil);
  FTarget := TBridgeTarget.Create;
end;

procedure TTestPropertyBridgeEnum.TearDown;
begin
  FTarget.Free;
  FGrid.Free;
end;

procedure TTestPropertyBridgeEnum.Save(const AValue: string);
begin
  FGrid.Strings.Clear;
  FGrid.Strings.Add('Mode=' + AValue);
  TReportPropertyBridge.SaveGridToObject(FTarget, FGrid);
end;

procedure TTestPropertyBridgeEnum.Test_ValidEnumName_IsApplied;
begin
  Save('bmWide');
  Assert.AreEqual(Ord(bmWide), Ord(FTarget.Mode));
  Save('bmNarrow');
  Assert.AreEqual(Ord(bmNarrow), Ord(FTarget.Mode));
end;

procedure TTestPropertyBridgeEnum.Test_ValidEnumName_RoundTripsThroughGrid;
var
  Other: TBridgeTarget;
begin
  FTarget.Mode := bmWide;
  TReportPropertyBridge.LoadObjectToGrid(FTarget, FGrid);
  Other := TBridgeTarget.Create;
  try
    Other.Mode := bmNarrow;
    TReportPropertyBridge.SaveGridToObject(Other, FGrid);
    Assert.AreEqual(Ord(bmWide), Ord(Other.Mode));
  finally
    Other.Free;
  end;
end;

procedure TTestPropertyBridgeEnum.Test_UnknownEnumName_LeavesPropertyUntouched;
begin
  FTarget.Mode := bmWide;
  Assert.WillNotRaise(procedure begin Save('bmDoesNotExist'); end);
  Assert.AreEqual(Ord(bmWide), Ord(FTarget.Mode),
    'an unknown name must not write GetEnumValue''s -1');
end;

procedure TTestPropertyBridgeEnum.Test_NumericEnumInput_LeavesPropertyUntouched;
begin
  // Enums are edited by name; numeric text is not a valid enum value.
  FTarget.Mode := bmNarrow;
  Assert.WillNotRaise(procedure begin Save('-1'); end);
  Assert.AreEqual(Ord(bmNarrow), Ord(FTarget.Mode));
  Assert.WillNotRaise(procedure begin Save('2'); end);
  Assert.AreEqual(Ord(bmNarrow), Ord(FTarget.Mode));
end;

procedure TTestPropertyBridgeEnum.Test_OutOfRangeAndGarbageInput_LeavesPropertyUntouched;
begin
  FTarget.Mode := bmNormal;
  Assert.WillNotRaise(procedure begin Save('9999'); end);
  Assert.AreEqual(Ord(bmNormal), Ord(FTarget.Mode));
  Assert.WillNotRaise(procedure begin Save('!!garbage??'); end);
  Assert.AreEqual(Ord(bmNormal), Ord(FTarget.Mode));
end;

procedure TTestPropertyBridgeEnum.Test_EmptyAndWhitespace_LeavesPropertyUntouched;
begin
  FTarget.Mode := bmWide;
  Assert.WillNotRaise(procedure begin Save(''); end);
  Assert.AreEqual(Ord(bmWide), Ord(FTarget.Mode));
  Assert.WillNotRaise(procedure begin Save('   '); end);
  Assert.AreEqual(Ord(bmWide), Ord(FTarget.Mode));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestPropertyBridgeEnum);

end.
