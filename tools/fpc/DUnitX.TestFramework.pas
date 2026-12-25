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
    class procedure IsNull(AObject: TObject; const AMessage: string = '');
    class procedure IsNotNull(AObject: TObject; const AMessage: string = '');
    class procedure IsNotEmpty(const AText: string; const AMessage: string = '');
    class procedure InheritsFrom(ADescendant, AParent: TClass;
      const AMessage: string = '');
    class procedure Pass(const AMessage: string = '');
    class procedure Contains(const AText, ASubText: string;
      const AMessage: string = '');
  end;

{ ASetup and ATearDown may be nil. A new fixture instance is created for every test. }
procedure RegisterTest(AClass: TClass; const AName: string;
  AMethod, ASetup, ATearDown: Pointer);

{ Runs everything; returns the number of failures. }
function RunRegisteredTests: Integer;

implementation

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

class procedure Assert.InheritsFrom(ADescendant, AParent: TClass;
  const AMessage: string);
begin
  IsTrue(ADescendant.InheritsFrom(AParent), AMessage);
end;

class procedure Assert.Pass(const AMessage: string);
begin
  // Reaching this line is the result; the tests that use it end here.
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
  I: Integer;
  Fixture: TObject;
begin
  Result := 0;
  for I := 0 to High(GEntries) do
  begin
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
        on E: Exception do
        begin
          Inc(Result);
          WriteLn('FAILED ', GEntries[I].TestClass.ClassName, '.',
            GEntries[I].Name, ': ', E.ClassName, ': ', E.Message);
        end;
      end;
    finally
      Fixture.Free;
    end;
  end;
  WriteLn('Tests run: ', Length(GEntries), ', passed: ',
    Length(GEntries) - Result, ', failed: ', Result);
end;

end.
