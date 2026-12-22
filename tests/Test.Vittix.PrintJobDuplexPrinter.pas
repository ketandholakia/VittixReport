unit Test.Vittix.PrintJobDuplexPrinter;

{
  Print job options, slice 2: printer selection by name and duplex.

  Verified without a printer by driving ApplyPrintJobOptionsTo /
  RestorePrintJobOptionsTo against a recording fake of IPrintJobDevice:
    * default and zero-initialised options touch nothing;
    * the named printer is selected (case-insensitive), an unknown name raises
      before anything changes, and everything is restored in reverse order,
      also when applying fails half way;
    * duplex maps to the dmDuplex values, pdDefault leaves it alone, and a
      printer without duplex support is skipped quietly.

  Not verified (needs a device): what a driver does with the device mode.
}

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  Vittix.Report.PrintMapping;

type
  TFakePrintDevice = class(TInterfacedObject, IPrintJobDevice)
  public
    Names: TArray<string>;
    Index: Integer;
    CopiesValue: Integer;
    DuplexSupported: Boolean;
    DuplexValue: Integer;
    FailOnSetDuplex: Boolean;
    Log: TStringList;
    constructor Create;
    destructor Destroy; override;
    function GetPrinterNames: TArray<string>;
    function GetPrinterIndex: Integer;
    procedure SetPrinterIndex(AIndex: Integer);
    function GetCopies: Integer;
    procedure SetCopies(AValue: Integer);
    procedure SetCollate(AValue: Boolean);
    function SupportsDuplex: Boolean;
    function GetDuplex: Integer;
    procedure SetDuplex(AValue: Integer);
  end;

  [TestFixture]
  TPrintJobDuplexPrinterTests = class
  private
    FFake: TFakePrintDevice;
    FDev: IPrintJobDevice;
    function ReadSource(const ARelPath: string): string;
  public
    [Setup] procedure Setup;
    // pure
    [Test] procedure Test_Defaults_HaveNoPrinterAndDefaultDuplex;
    [Test] procedure Test_DuplexToDevMode_Values;
    [Test] procedure Test_FindPrinterIndex_CaseInsensitiveAndTrimmed;
    [Test] procedure Test_FindPrinterIndex_EmptyOrUnknownIsMinusOne;
    // device sequence
    [Test] procedure Test_Apply_DefaultOptionsTouchNothing;
    [Test] procedure Test_Apply_ZeroInitialisedRecordIsTheDefaultJob;
    [Test] procedure Test_Apply_SelectsNamedPrinterAndRestoresIt;
    [Test] procedure Test_Apply_UnknownPrinterRaisesAndChangesNothing;
    [Test] procedure Test_Apply_SetsDuplexAndRestoresIt;
    [Test] procedure Test_Apply_DefaultDuplexLeavesDeviceAlone;
    [Test] procedure Test_Apply_UnsupportedDuplexIsSkippedQuietly;
    [Test] procedure Test_Restore_RevertsDeviceSettingsBeforeSwitchingPrinterBack;
    [Test] procedure Test_Apply_FailureHalfWayRestoresPrinter;
    // guards
    [Test] procedure Test_DesignerPrint_PassesChosenPrinterName;
    [Test] procedure Test_RealDevice_ChecksDuplexCapability;
  end;

implementation

{ TFakePrintDevice }

constructor TFakePrintDevice.Create;
begin
  inherited;
  Log := TStringList.Create;
  Names := TArray<string>.Create('Alpha', 'Beta PDF', 'Gamma');
  Index := 0;
  CopiesValue := 1;
  DuplexSupported := True;
  DuplexValue := 1;
end;

destructor TFakePrintDevice.Destroy;
begin
  Log.Free;
  inherited;
end;

function TFakePrintDevice.GetPrinterNames: TArray<string>;
begin
  Result := Names;
end;

function TFakePrintDevice.GetPrinterIndex: Integer;
begin
  Result := Index;
end;

procedure TFakePrintDevice.SetPrinterIndex(AIndex: Integer);
begin
  Log.Add('printer=' + IntToStr(AIndex));
  Index := AIndex;
end;

function TFakePrintDevice.GetCopies: Integer;
begin
  Result := CopiesValue;
end;

procedure TFakePrintDevice.SetCopies(AValue: Integer);
begin
  Log.Add('copies=' + IntToStr(AValue));
  CopiesValue := AValue;
end;

procedure TFakePrintDevice.SetCollate(AValue: Boolean);
begin
  Log.Add('collate=' + BoolToStr(AValue, True));
end;

function TFakePrintDevice.SupportsDuplex: Boolean;
begin
  Result := DuplexSupported;
end;

function TFakePrintDevice.GetDuplex: Integer;
begin
  Result := DuplexValue;
end;

procedure TFakePrintDevice.SetDuplex(AValue: Integer);
begin
  if FailOnSetDuplex then
    raise Exception.Create('driver refused duplex');
  Log.Add('duplex=' + IntToStr(AValue));
  DuplexValue := AValue;
end;

{ TPrintJobDuplexPrinterTests }

procedure TPrintJobDuplexPrinterTests.Setup;
begin
  FFake := TFakePrintDevice.Create;
  FDev := FFake;
end;

function TPrintJobDuplexPrinterTests.ReadSource(const ARelPath: string): string;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) + ARelPath,
      TEncoding.UTF8);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

procedure TPrintJobDuplexPrinterTests.Test_Defaults_HaveNoPrinterAndDefaultDuplex;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  Assert.AreEqual('', O.PrinterName);
  Assert.IsTrue(O.Duplex = pdDefault);
end;

procedure TPrintJobDuplexPrinterTests.Test_DuplexToDevMode_Values;
begin
  Assert.AreEqual(0, DuplexToDevMode(pdDefault));
  Assert.AreEqual(1, DuplexToDevMode(pdSimplex));      // DMDUP_SIMPLEX
  Assert.AreEqual(2, DuplexToDevMode(pdLongEdge));     // DMDUP_VERTICAL
  Assert.AreEqual(3, DuplexToDevMode(pdShortEdge));    // DMDUP_HORIZONTAL
end;

procedure TPrintJobDuplexPrinterTests.Test_FindPrinterIndex_CaseInsensitiveAndTrimmed;
var
  N: TArray<string>;
begin
  N := TArray<string>.Create('Alpha', 'Beta PDF', 'Gamma');
  Assert.AreEqual(1, FindPrinterIndex(N, 'beta pdf'));
  Assert.AreEqual(2, FindPrinterIndex(N, '  GAMMA '));
end;

procedure TPrintJobDuplexPrinterTests.Test_FindPrinterIndex_EmptyOrUnknownIsMinusOne;
var
  N: TArray<string>;
begin
  N := TArray<string>.Create('Alpha');
  Assert.AreEqual(-1, FindPrinterIndex(N, ''));
  Assert.AreEqual(-1, FindPrinterIndex(N, 'Nope'));
  Assert.AreEqual(-1, FindPrinterIndex(nil, 'Alpha'));
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_DefaultOptionsTouchNothing;
var
  S: TPrintJobDeviceState;
begin
  S := ApplyPrintJobOptionsTo(FDev, DefaultPrintJobOptions);
  RestorePrintJobOptionsTo(FDev, S);
  Assert.AreEqual(0, FFake.Log.Count, FFake.Log.Text);
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_ZeroInitialisedRecordIsTheDefaultJob;
var
  O: TPrintJobOptions;
  S: TPrintJobDeviceState;
begin
  FillChar(O, SizeOf(O), 0);
  S := ApplyPrintJobOptionsTo(FDev, O);
  RestorePrintJobOptionsTo(FDev, S);
  Assert.AreEqual(0, FFake.Log.Count, FFake.Log.Text);
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_SelectsNamedPrinterAndRestoresIt;
var
  O: TPrintJobOptions;
  S: TPrintJobDeviceState;
begin
  O := DefaultPrintJobOptions;
  O.PrinterName := 'beta pdf';
  S := ApplyPrintJobOptionsTo(FDev, O);
  Assert.AreEqual(1, FFake.Index);
  RestorePrintJobOptionsTo(FDev, S);
  Assert.AreEqual(0, FFake.Index, 'the host application keeps its printer');
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_UnknownPrinterRaisesAndChangesNothing;
var
  O: TPrintJobOptions;
  Raised: Boolean;
begin
  O := DefaultPrintJobOptions;
  O.PrinterName := 'No Such Printer';
  O.Copies := 3;
  Raised := False;
  try
    ApplyPrintJobOptionsTo(FDev, O);
  except
    on E: EReportPrintJob do
    begin
      Raised := True;
      Assert.IsTrue(Pos('No Such Printer', E.Message) > 0, E.Message);
    end;
  end;
  Assert.IsTrue(Raised, 'an unknown printer must not silently print elsewhere');
  Assert.AreEqual(0, FFake.Log.Count, 'nothing may change: ' + FFake.Log.Text);
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_SetsDuplexAndRestoresIt;
var
  O: TPrintJobOptions;
  S: TPrintJobDeviceState;
begin
  O := DefaultPrintJobOptions;
  O.Duplex := pdLongEdge;
  S := ApplyPrintJobOptionsTo(FDev, O);
  Assert.AreEqual(2, FFake.DuplexValue);
  RestorePrintJobOptionsTo(FDev, S);
  Assert.AreEqual(1, FFake.DuplexValue);
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_DefaultDuplexLeavesDeviceAlone;
var
  O: TPrintJobOptions;
begin
  O := DefaultPrintJobOptions;
  O.Copies := 2;     // something else changes, duplex must not
  ApplyPrintJobOptionsTo(FDev, O);
  Assert.AreEqual(-1, FFake.Log.IndexOf('duplex=2'));
  Assert.AreEqual(1, FFake.DuplexValue);
  Assert.AreEqual(0, Pos('duplex', FFake.Log.Text), FFake.Log.Text);
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_UnsupportedDuplexIsSkippedQuietly;
var
  O: TPrintJobOptions;
begin
  FFake.DuplexSupported := False;
  O := DefaultPrintJobOptions;
  O.Duplex := pdShortEdge;
  ApplyPrintJobOptionsTo(FDev, O);   // must not raise
  Assert.AreEqual(0, Pos('duplex', FFake.Log.Text), FFake.Log.Text);
end;

procedure TPrintJobDuplexPrinterTests.Test_Restore_RevertsDeviceSettingsBeforeSwitchingPrinterBack;
var
  O: TPrintJobOptions;
  S: TPrintJobDeviceState;
  DuplexRestore, PrinterRestore: Integer;
begin
  O := DefaultPrintJobOptions;
  O.PrinterName := 'Gamma';
  O.Duplex := pdLongEdge;
  S := ApplyPrintJobOptionsTo(FDev, O);
  FFake.Log.Clear;
  RestorePrintJobOptionsTo(FDev, S);
  DuplexRestore := FFake.Log.IndexOf('duplex=1');
  PrinterRestore := FFake.Log.IndexOf('printer=0');
  Assert.IsTrue(DuplexRestore >= 0, FFake.Log.Text);
  Assert.IsTrue(PrinterRestore > DuplexRestore,
    'duplex belongs to the job printer, so it is reverted first: ' + FFake.Log.Text);
end;

procedure TPrintJobDuplexPrinterTests.Test_Apply_FailureHalfWayRestoresPrinter;
var
  O: TPrintJobOptions;
begin
  FFake.FailOnSetDuplex := True;
  O := DefaultPrintJobOptions;
  O.PrinterName := 'Gamma';
  O.Duplex := pdLongEdge;
  Assert.WillRaise(
    procedure begin ApplyPrintJobOptionsTo(FDev, O); end, Exception);
  Assert.AreEqual(0, FFake.Index, 'a failed job must not leave another printer selected');
end;

procedure TPrintJobDuplexPrinterTests.Test_DesignerPrint_PassesChosenPrinterName;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('PrinterName', Src) > 0,
    'the printer picked in the print dialog is carried in the job options');
end;

procedure TPrintJobDuplexPrinterTests.Test_RealDevice_ChecksDuplexCapability;
var
  Src: string;
begin
  Src := ReadSource('source' + PathDelim + 'Vittix.Report.PrintMapping.pas');
  Assert.IsTrue(Pos('DC_DUPLEX', Src) > 0,
    'duplex is only set on printers that report support for it');
end;

initialization
  TDUnitX.RegisterTestFixture(TPrintJobDuplexPrinterTests);

end.
