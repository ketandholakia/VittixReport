unit Vittix.Compat.Printers;

{
  Free Pascal only: the LCL printer plus GetPrinter and SetPrinter, which the
  VCL has and the LCL does not. Needs the Printer4Lazarus package.
}

interface

uses
  Classes, SysUtils, Windows, Printers, OSPrinters;

type
  TPrinterHelper = class helper for TPrinter
    { ADeviceMode is a copy of the current settings, valid until the next
      call. Do not free it. Pass it to SetPrinter to apply changes. }
    procedure GetPrinter(ADevice, ADriver, APort: PWideChar;
      var ADeviceMode: THandle);
    procedure SetPrinter(ADevice, ADriver, APort: PWideChar;
      ADeviceMode: THandle);
  end;

function Printer: TPrinter;

function DeviceCapabilities(ADevice, APort: PWideChar; ACapability: Word;
  AOutput: PWideChar; ADeviceMode: Pointer): Integer; stdcall;
  external 'winspool.drv' name 'DeviceCapabilitiesW';

implementation

uses
  WinUtilPrn;

const
  NameSize = 256; // what callers allocate, as in the VCL

var
  GDeviceMode: THandle;

function Printer: TPrinter;
begin
  Result := Printers.Printer;
end;

function CurrentDevice(APrinter: TPrinter): TPrinterDevice;
begin
  if (APrinter.PrinterIndex < 0) or
     (APrinter.PrinterIndex >= APrinter.Printers.Count) then
    raise EPrinter.Create('There is no default printer selected');
  Result := TPrinterDevice(APrinter.Printers.Objects[APrinter.PrinterIndex]);
end;

procedure TPrinterHelper.GetPrinter(ADevice, ADriver, APort: PWideChar;
  var ADeviceMode: THandle);
var
  Device: TPrinterDevice;
  Data: Pointer;
begin
  Device := CurrentDevice(Self);
  StrPLCopy(ADevice, UTF8ToString(Device.Name), NameSize - 1);
  StrPLCopy(ADriver, UTF8ToString(Device.Driver), NameSize - 1);
  StrPLCopy(APort, UTF8ToString(Device.Port), NameSize - 1);
  ADeviceMode := 0;
  if GDeviceMode <> 0 then
    GlobalFree(GDeviceMode);
  GDeviceMode := 0;
  if (Device.DevModeW = nil) or (Device.DevModeSize <= 0) then
    Exit;
  GDeviceMode := GlobalAlloc(GHND, Device.DevModeSize);
  ADeviceMode := GDeviceMode;
  Data := GlobalLock(ADeviceMode);
  if Data = nil then
    RaiseLastOSError;
  Move(Device.DevModeW^, Data^, Device.DevModeSize);
  GlobalUnlock(ADeviceMode);
end;

procedure TPrinterHelper.SetPrinter(ADevice, ADriver, APort: PWideChar;
  ADeviceMode: THandle);
var
  Device: TPrinterDevice;
  Data: Pointer;
begin
  if ADeviceMode = 0 then
    Exit;
  Device := CurrentDevice(Self);
  Data := GlobalLock(ADeviceMode);
  if Data = nil then
    RaiseLastOSError;
  Move(Data^, Device.DevModeW^, Device.DevModeSize);
  GlobalUnlock(ADeviceMode);
end;

finalization
  if GDeviceMode <> 0 then
    GlobalFree(GDeviceMode);

end.
