unit DUnitX.TestFramework;

{
  Free Pascal only: the small part of DUnitX that the shared tests use.
  FPC 3.2.4 has no attributes or anonymous methods, so port_tests.py registers
  each test by name instead. See docs/lazarus-port-plan.md.
}

interface

uses
  SysUtils;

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
    class procedure AreEqual(AExpected, AActual, ATolerance: Double;
      const AMessage: string = ''); overload;
    class procedure AreNotEqual(const ANotExpected, AActual: string;
      const AMessage: string = '');
    class procedure Contains(const AText, ASubText: string;
      const AMessage: string = '');
  end;

{ ASetup may be nil. A new fixture instance is created for every test. }
procedure RegisterTest(AClass: TClass; const AName: string;
  AMethod, ASetup: Pointer);

{ Runs everything; returns the number of failures. }
function RunRegisteredTests: Integer;

implementation

type
  TEntry = record
    TestClass: TClass;
    Name: string;
    Method, Setup: Pointer;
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

class procedure Assert.Contains(const AText, ASubText, AMessage: string);
begin
  if Pos(UnicodeUpperCase(ASubText), UnicodeUpperCase(AText)) = 0 then
    Fail('"' + AText + '" does not contain "' + ASubText + '". ' + AMessage);
end;

procedure RegisterTest(AClass: TClass; const AName: string;
  AMethod, ASetup: Pointer);
var
  N: Integer;
begin
  N := Length(GEntries);
  SetLength(GEntries, N + 1);
  GEntries[N].TestClass := AClass;
  GEntries[N].Name := AName;
  GEntries[N].Method := AMethod;
  GEntries[N].Setup := ASetup;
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
        Call(Fixture, GEntries[I].Method);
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
