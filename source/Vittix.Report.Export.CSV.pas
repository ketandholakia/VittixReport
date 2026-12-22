unit Vittix.Report.Export.CSV;

interface

uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vittix.Report.Export.Commands;

type
  TReportCSVOptions = record
    Delimiter: Char;
    { False: column headers appear once; page headers, page footers and
      overlays are left out. }
    IncludeRepeatedBands: Boolean;
    { Prefixes ' to text a spreadsheet would run as a formula. }
    FormulaProtection: Boolean;
    { Comma, repeated bands left out, formula protection on. }
    class function Defaults: TReportCSVOptions; static;
  end;

  TReportCSVExporter = class
  public
    class procedure ExportToStream(APages: TObjectList<TReportExportPage>;
      AStream: TStream); overload;
    class procedure ExportToStream(APages: TObjectList<TReportExportPage>;
      AStream: TStream; const AOptions: TReportCSVOptions); overload;
    class procedure ExportToFile(APages: TObjectList<TReportExportPage>;
      const AFileName: string); overload;
    class procedure ExportToFile(APages: TObjectList<TReportExportPage>;
      const AFileName: string; const AOptions: TReportCSVOptions); overload;
  end;

implementation

class function TReportCSVOptions.Defaults: TReportCSVOptions;
begin
  Result.Delimiter := ',';
  Result.IncludeRepeatedBands := False;
  Result.FormulaProtection := True;
end;

class procedure TReportCSVExporter.ExportToStream(
  APages: TObjectList<TReportExportPage>; AStream: TStream);
begin
end;

class procedure TReportCSVExporter.ExportToStream(
  APages: TObjectList<TReportExportPage>; AStream: TStream;
  const AOptions: TReportCSVOptions);
begin
end;

class procedure TReportCSVExporter.ExportToFile(
  APages: TObjectList<TReportExportPage>; const AFileName: string);
begin
end;

class procedure TReportCSVExporter.ExportToFile(
  APages: TObjectList<TReportExportPage>; const AFileName: string;
  const AOptions: TReportCSVOptions);
begin
end;

end.
