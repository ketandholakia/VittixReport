unit Vittix.Report.Export.PDF;

{
  Vittix.Report.Export.PDF
  ========================
  Compatibility PDF exporter: prints a rendered report (a list of TMetafile
  pages) to the "Microsoft Print to PDF" virtual printer built into
  Windows 10 / 11.

  Role
  ----
  This is NOT the default PDF path.  The default is the native vector writer
  (Vittix.Report.Export.VectorPDF), reached through TVittixReport.ExportToPDF /
  ExportToVectorPDF and every normal user-facing "Export PDF" action.  This
  unit is the explicit compatibility path behind
  TVittixReport.ExportToPrinterPDF and the designers' printer action - see
  docs/ADR-Export-PDF.md.

  API
  ---
  • TReportPDFExporter implements IReportExporter (ExportPages / FormatName /
    DefaultExtension), so any TObjectList<TMetafile> can be passed in - pages
    may come from TReportEngine, a cache, or any other producer.
  • class function ExportToFile(const Pages: TObjectList<TMetafile>;
    const FileName: string) is a convenience wrapper around ExportPages.

  Limitations
  -----------
  • Relies on "Microsoft Print to PDF" being available (Win10+).
  • Does not select a custom output path natively; Windows may show a Save
    dialog if the printer's port is not pre-configured.  For silent,
    printer-independent PDF generation use the vector exporter.
}

interface

uses
  Classes,
  Generics.Collections,
  Graphics,
{$IFDEF FPC}
  Vittix.Compat.Graphics,
{$ENDIF}
  Vittix.Report.Interfaces;   // IReportExporter

type
  TReportPDFExporter = class(TInterfacedObject, IReportExporter)
  public
    { IReportExporter }
    procedure ExportPages(
      const Pages: TObjectList<TMetafile>;
      const FileName: string);
    function FormatName: string;
    function DefaultExtension: string;

    { Convenience class method — backward-compatible, wraps ExportPages }
    class procedure ExportToFile(
      const Pages: TObjectList<TMetafile>;
      const FileName: string);
  end;

implementation

uses
  SysUtils,
  Printers,
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
  Vittix.Report.PrintMapping;

// ---------------------------------------------------------------------------
// IReportExporter
// ---------------------------------------------------------------------------

function TReportPDFExporter.FormatName: string;
begin
  Result := 'PDF Document';
end;

function TReportPDFExporter.DefaultExtension: string;
begin
  Result := 'pdf';
end;

procedure TReportPDFExporter.ExportPages(
  const Pages: TObjectList<TMetafile>;
  const FileName: string);
var
  i:    Integer;
  MF:   TMetafile;
  Dest: TRect;
  ReportW: Integer;
  ReportH: Integer;
  PrinterW: Integer;
  PrinterH: Integer;
  SizeTolerance: Integer;
begin
  if not Assigned(Pages) or (Pages.Count = 0) then
    raise Exception.Create('Nothing to export: the page list is empty.');

  { Locate "Microsoft Print to PDF" virtual printer }
  Printer.PrinterIndex :=
    Printer.Printers.IndexOf('Microsoft Print to PDF');

  if Printer.PrinterIndex < 0 then
    raise Exception.Create(
      '"Microsoft Print to PDF" printer not found. ' +
      'This feature requires Windows 10 or later.');

  Printer.Title := ChangeFileExt(ExtractFileName(FileName), '');

  Printer.BeginDoc;
  try
    // Diagnostic only: report (never block on) a material page-size difference.
    // This used to be a modal ShowMessage, which hung non-interactive /
    // server-side export; it is now a non-interactive debug-channel diagnostic
    // so no UI unit is linked into this exporter.
    SizeTolerance := 2;
    ReportW := Pages[0].Width;
    ReportH := Pages[0].Height;
    PrinterW := Printer.PageWidth;
    PrinterH := Printer.PageHeight;
    if IsPrintSizeMismatch(ReportW, ReportH, PrinterW, PrinterH, SizeTolerance) then
      OutputDebugString(PChar(Format(
        'VittixReport PDF export: page size differs from the printer page. ' +
        'Report: %d x %d, Printer: %d x %d. Output may be scaled.',
        [ReportW, ReportH, PrinterW, PrinterH])));

    for i := 0 to Pages.Count - 1 do
    begin
      if i > 0 then
        Printer.NewPage;

      MF   := Pages[i];
      // Shared mapping (GAP-005/P3). Full stretch is the previous default and
      // keeps exported geometry identical.
      Dest := CalculatePrintDestRect(MF.Width, MF.Height,
        Printer.PageWidth, Printer.PageHeight, prsFullStretch);
      Printer.Canvas.StretchDraw(Dest, MF);
    end;
    Printer.EndDoc;
  except
    Printer.Abort;
    raise;
  end;
end;

// ---------------------------------------------------------------------------
// Class convenience wrapper
// ---------------------------------------------------------------------------

class procedure TReportPDFExporter.ExportToFile(
  const Pages: TObjectList<TMetafile>;
  const FileName: string);
var
  Exporter: TReportPDFExporter;
begin
  Exporter := TReportPDFExporter.Create;
  try
    Exporter.ExportPages(Pages, FileName);
  finally
    Exporter.Free;
  end;
end;

end.
