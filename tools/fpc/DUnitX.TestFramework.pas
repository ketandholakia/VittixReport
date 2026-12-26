unit DUnitX.TestFramework;

{
  Free Pascal only: the small part of DUnitX that the shared tests use.
  FPC 3.2.4 has no attributes or anonymous methods, so port_tests.py registers
  each test by name instead. See docs/lazarus-port-plan.md.
}

interface

uses
  SysUtils, Types;

type
  ETestFailure = class(Exception);
  ETestPass = class(Exception);
  TTestMethod = procedure of object;

  Assert = class
  public
    class procedure Fail(const AMessage: string = '');
    class procedure IsTrue(ACondition: Boolean; const AMessage: string = '');
    class procedure IsFalse(ACondition: Boolean; const AMessage: string = '');
    class procedure AreEqual(const AExpected, AActual: string;
      const AMessage: string = ''); overload;
    class procedure AreEqual(AExpected, AActual: Integer;
      const AMessage: string = ''); overload;
    class procedure AreEqual(AExpected, AActual: Double;
      const AMessage: string = ''); overload;
    class procedure AreEqual(AExpected, AActual: Boolean;
      const AMessage: string = ''); overload;
    class procedure AreEqual(AExpected, AActual: Currency;
      const AMessage: string = ''); overload;
    class procedure AreEqual(AExpected, AActual: TObject;
      const AMessage: string = ''); overload;
    class procedure AreEqual(const AExpected, AActual: TRect;
      const AMessage: string = ''); overload;
    class procedure AreEqual(AExpected, AActual, ATolerance: Double;
      const AMessage: string = ''); overload;
    class procedure AreNotEqual(const ANotExpected, AActual: string;
      const AMessage: string = ''); overload;
    class procedure AreNotEqual(ANotExpected, AActual: Integer;
      const AMessage: string = ''); overload;
    class procedure AreSame(const AExpected, AActual: TObject; const AMessage: string = '');
    class procedure IsNull(AObject: TObject; const AMessage: string = '');
    class procedure IsNotNull(AObject: TObject; const AMessage: string = '');
    class procedure IsNotEmpty(const AText: string; const AMessage: string = '');
    class procedure InheritsFrom(ADescendant, AParent: TClass;
      const AMessage: string = '');
    class procedure Pass(const AMessage: string = '');
    class procedure Contains(const AText, ASubText: string;
      const AMessage: string = '');
    class procedure StartsWith(const ASubText, AText: string;
      const AMessage: string = '');
    class procedure DoesNotContain(const AText, ASubText: string;
      const AMessage: string = '');
  end;

{ ASetup and ATearDown may be nil. A new fixture instance is created for every test. }
procedure RegisterTest(AClass: TClass; const AName: string;
  AMethod, ASetup, ATearDown: Pointer);

var
  { Names of stress tests that leak tracing makes too slow. The build with
    TRACE_LEAKS leaves them out; the build without it runs only them. }
  StressTests: string;

{ Runs the tests and returns the number of failures. With the program parameters
  FIRST STEP it runs only every STEPth test, so that several processes can
  share the work; a third parameter limits it to the fixture or test with that name. }
function RunRegisteredTests: Integer;

implementation

uses
  Math;

type
  TEntry = record
    TestClass: TClass;
    Name: string;
    Method, Setup, TearDown: Pointer;
  end;

var
  GEntries: array of TEntry;

class procedure Assert.Fail(const AMessage: string);
begin
  raise ETestFailure.Create(AMessage);
end;

class procedure Assert.IsTrue(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
    Fail('expected True. ' + AMessage);
end;

class procedure Assert.IsFalse(ACondition: Boolean; const AMessage: string);
begin
  if ACondition then
    Fail('expected False. ' + AMessage);
end;

class procedure Assert.AreEqual(const AExpected, AActual, AMessage: string);
begin
  // Case matters here; DUnitX ignores it unless told otherwise.
  if AExpected <> AActual then
    Fail('expected "' + AExpected + '" but got "' + AActual + '". ' + AMessage);
end;

class procedure Assert.AreEqual(AExpected, AActual: Integer;
  const AMessage: string);
begin
  if AExpected <> AActual then
    Fail(Format('expected %d but got %d. %s', [AExpected, AActual, AMessage]));
end;

class procedure Assert.AreEqual(AExpected, AActual: Double;
  const AMessage: string);
begin
  if AExpected <> AActual then
    Fail('expected ' + string(FloatToStr(AExpected)) + ' but got ' + string(FloatToStr(AActual)) + '. ' + AMessage);
end;

class procedure Assert.AreEqual(AExpected, AActual: Boolean;
  const AMessage: string);
begin
  if AExpected <> AActual then
    Fail('expected ' + string(BoolToStr(AExpected, True)) + ' but got ' + string(BoolToStr(AActual, True)) + '. ' + AMessage);
end;

class procedure Assert.AreEqual(AExpected, AActual: Currency;
  const AMessage: string);
begin
  if AExpected <> AActual then
    Fail('expected ' + string(CurrToStr(AExpected)) + ' but got ' + string(CurrToStr(AActual)) + '. ' + AMessage);
end;

class procedure Assert.AreEqual(AExpected, AActual: TObject;
  const AMessage: string);
begin
  IsTrue(AExpected = AActual, 'objects differ. ' + AMessage);
end;

class procedure Assert.AreEqual(const AExpected, AActual: TRect;
  const AMessage: string);
begin
  IsTrue(AExpected = AActual, 'rectangles differ. ' + AMessage);
end;

class procedure Assert.AreEqual(AExpected, AActual, ATolerance: Double;
  const AMessage: string);
begin
  if not (Abs(AExpected - AActual) <= ATolerance) then
    Fail(Format('expected %g but got %g. %s', [AExpected, AActual, AMessage]));
end;

class procedure Assert.AreNotEqual(const ANotExpected, AActual, AMessage: string);
begin
  if UnicodeSameText(ANotExpected, AActual) then
    Fail('did not expect "' + AActual + '". ' + AMessage);
end;

class procedure Assert.AreNotEqual(ANotExpected, AActual: Integer;
  const AMessage: string);
begin
  if ANotExpected = AActual then
    Fail(Format('did not expect %d. %s', [AActual, AMessage]));
end;

class procedure Assert.Contains(const AText, ASubText, AMessage: string);
begin
  if Pos(UnicodeUpperCase(ASubText), UnicodeUpperCase(AText)) = 0 then
    Fail('"' + AText + '" does not contain "' + ASubText + '". ' + AMessage);
end;

class procedure Assert.StartsWith(const ASubText, AText, AMessage: string);
begin
  if Pos(UnicodeUpperCase(ASubText), UnicodeUpperCase(AText)) <> 1 then
    Fail('"' + AText + '" does not start with "' + ASubText + '". ' + AMessage);
end;

class procedure Assert.AreSame(const AExpected, AActual: TObject;
  const AMessage: string);
begin
  IsTrue(AExpected = AActual, 'expected the same object. ' + AMessage);
end;

class procedure Assert.IsNull(AObject: TObject; const AMessage: string);
begin
  IsTrue(AObject = nil, AMessage);
end;

class procedure Assert.IsNotNull(AObject: TObject; const AMessage: string);
begin
  IsTrue(AObject <> nil, AMessage);
end;

class procedure Assert.IsNotEmpty(const AText, AMessage: string);
begin
  IsTrue(AText <> '', AMessage);
end;

class procedure Assert.DoesNotContain(const AText, ASubText, AMessage: string);
begin
  if Pos(ASubText, AText) > 0 then
    Fail('did not expect "' + ASubText + '". ' + AMessage);
end;

class procedure Assert.InheritsFrom(ADescendant, AParent: TClass;
  const AMessage: string);
begin
  IsTrue(ADescendant.InheritsFrom(AParent), AMessage);
end;

class procedure Assert.Pass(const AMessage: string);
begin
  raise ETestPass.Create(AMessage); // ends the test, as in DUnitX
end;

procedure RegisterTest(AClass: TClass; const AName: string;
  AMethod, ASetup, ATearDown: Pointer);
var
  N: Integer;
begin
  N := Length(GEntries);
  SetLength(GEntries, N + 1);
  GEntries[N].TestClass := AClass;
  GEntries[N].Name := AName;
  GEntries[N].Method := AMethod;
  GEntries[N].Setup := ASetup;
  GEntries[N].TearDown := ATearDown;
end;

procedure Call(AInstance: TObject; ACode: Pointer);
var
  M: TMethod;
begin
  if ACode = nil then
    Exit;
  M.Code := ACode;
  M.Data := AInstance;
  TTestMethod(M)();
end;

function RunRegisteredTests: Integer;
var
  I, J, First, Step, Count: Integer;
  Fixture: TObject;
  Started: QWord;
begin
  Result := 0;
  Count := 0;
  First := StrToIntDef(ParamStr(1), 1) - 1;
  Step := StrToIntDef(ParamStr(2), 1);
  for I := 0 to High(GEntries) do
  begin
    if {$IFNDEF TRACE_LEAKS}not{$ENDIF}
       (Pos(',' + GEntries[I].Name + ',', ',' + StressTests + ',') > 0) then
      Continue;
    if (I mod Step <> First) or ((ParamStr(3) <> '') and
       not SameText(ParamStr(3), GEntries[I].TestClass.ClassName) and
       not SameText(ParamStr(3), GEntries[I].Name)) then
      Continue;
    Inc(Count);
    Started := GetTickCount64;
    Fixture := GEntries[I].TestClass.Create;
    try
      try
        Call(Fixture, GEntries[I].Setup);
        try
          Call(Fixture, GEntries[I].Method);
        finally
          Call(Fixture, GEntries[I].TearDown);
        end;
      except
        on E: ETestPass do
          if E.Message <> '' then
            WriteLn('NOTE ', GEntries[I].Name, ': ', E.Message);
        on E: Exception do
        begin
          Inc(Result);
          WriteLn('FAILED ', GEntries[I].TestClass.ClassName, '.',
            GEntries[I].Name, ': ', E.ClassName, ': ', E.Message);
          if not (E is ETestFailure) then
          begin
            WriteLn(BackTraceStrFunc(ExceptAddr));
            for J := 0 to Min(ExceptFrameCount, 3) - 1 do
              WriteLn(BackTraceStrFunc(ExceptFrames[J]));
          end;
        end;
      end;
    finally
      Fixture.Free;
    end;
    if GetTickCount64 - Started > 5000 then
      WriteLn('SLOW ', GEntries[I].TestClass.ClassName, '.', GEntries[I].Name, ': ',
        (GetTickCount64 - Started) div 1000, ' s');
  end;
  WriteLn('Tests run: ', Count, ', passed: ',
    Count - Result, ', failed: ', Result);
end;

end.
