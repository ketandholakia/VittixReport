{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit VittixReportDesign;

{$warn 5023 off : no warning about unused units}
interface

uses
  VittixReportLazReg, LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('VittixReportLazReg', @VittixReportLazReg.Register);
end;

initialization
  RegisterPackage('VittixReportDesign', @Register);
end.
