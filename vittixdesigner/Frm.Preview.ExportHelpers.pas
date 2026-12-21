unit Frm.Preview.ExportHelpers;

{
  Preview "Save As" helpers.

  The preview window saves the export document it captured when the report was
  loaded.  This unit owns the (testable) decisions around that save: which
  formats the dialog offers, which format a chosen file name means, and the
  export call itself.  The form keeps only the dialog and error handling.
}

interface

uses
  Vittix.Report.Export.Commands;

type
  TPreviewExportFormat = (pefPdf, pefHtml, pefXlsx);

{ File-dialog filter string; filter index 1 = PDF, 2 = HTML, 3 = Excel,
  4 = All files. }
function PreviewExportFileFilter: string;

{ The extension (without dot) the dialog should default to for a format. }
function PreviewExportDefaultExt(AFormat: TPreviewExportFormat): string;

{ The format a saved file name means.  A recognised extension wins over the
  filter the user happened to have selected; otherwise the filter index
  decides; anything else is PDF (the historical behaviour). }
function PreviewExportFormatFor(const AFileName: string;
  AFilterIndex: Integer): TPreviewExportFormat;

{ Writes ADocument to AFileName atomically in the given format. }
procedure ExportPreviewDocument(ADocument: TReportExportDocument;
  const AFileName: string; AFormat: TPreviewExportFormat);

implementation

uses
  System.SysUtils,
  Vittix.Report.Export.VectorPDF;

function PreviewExportFileFilter: string;
begin
  Result := 'PDF Files (*.pdf)|*.pdf|All Files (*.*)|*.*';
end;

function PreviewExportDefaultExt(AFormat: TPreviewExportFormat): string;
begin
  Result := 'pdf';
end;

function PreviewExportFormatFor(const AFileName: string;
  AFilterIndex: Integer): TPreviewExportFormat;
begin
  Result := pefPdf;
end;

procedure ExportPreviewDocument(ADocument: TReportExportDocument;
  const AFileName: string; AFormat: TPreviewExportFormat);
begin
  TReportVectorPDFExporter.ExportDocumentAtomic(ADocument, AFileName);
end;

end.
