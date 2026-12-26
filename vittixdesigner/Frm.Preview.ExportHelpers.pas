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
  TPreviewExportFormat = (pefPdf, pefHtml, pefXlsx, pefCsv, pefText);

{ File-dialog filter string; filter index 1 = PDF, 2 = HTML, 3 = Excel,
  4 = CSV, 5 = Text, 6 = All files. }
function PreviewExportFileFilter: string;

{ ATitle reduced to a safe file name without extension; 'Report' when nothing
  is left. }
function SafePdfBaseName(const ATitle: string): string;

{ The extension (without dot) the dialog should default to for a format. }
function PreviewExportDefaultExt(AFormat: TPreviewExportFormat): string;

{ The format a saved file name means.  A recognised extension wins over the
  filter the user happened to have selected; otherwise the filter index
  decides; anything else is PDF (the historical behaviour). }
function PreviewExportFormatFor(const AFileName: string;
  AFilterIndex: Integer): TPreviewExportFormat;

{ Writes ADocument to AFileName atomically in the given format.  Text is the
  same as the preview's Copy All: tabs within a line, a blank line between
  pages. }
procedure ExportPreviewDocument(ADocument: TReportExportDocument;
  const AFileName: string; AFormat: TPreviewExportFormat);

implementation

uses
  SysUtils,
  Classes,
  Frm.Preview.CopyText,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.Export.HTML,
  Vittix.Report.Export.XLSX,
  Vittix.Report.Export.CSV;

function PreviewExportFileFilter: string;
begin
  Result :=
    'PDF Files (*.pdf)|*.pdf|' +
    'HTML Files (*.html;*.htm)|*.html;*.htm|' +
    'Excel Workbook (*.xlsx)|*.xlsx|' +
    'CSV (*.csv)|*.csv|' +
    'Text (*.txt)|*.txt|' +
    'All Files (*.*)|*.*';
end;

function SafePdfBaseName(const ATitle: string): string;
var
  C: Char;
begin
  Result := '';
  for C in Trim(ATitle) do
    if CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', ' ', '-', '_']) then
      Result := Result + C;
  Result := Trim(Result);
  if Result = '' then
    Result := 'Report';
end;

function PreviewExportDefaultExt(AFormat: TPreviewExportFormat): string;
begin
  case AFormat of
    pefHtml: Result := 'html';
    pefXlsx: Result := 'xlsx';
    pefCsv:  Result := 'csv';
    pefText: Result := 'txt';
  else
    Result := 'pdf';
  end;
end;

function PreviewExportFormatFor(const AFileName: string;
  AFilterIndex: Integer): TPreviewExportFormat;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(AFileName));
  if Ext = '.pdf' then
    Exit(pefPdf);
  if (Ext = '.html') or (Ext = '.htm') then
    Exit(pefHtml);
  if Ext = '.xlsx' then
    Exit(pefXlsx);
  if Ext = '.csv' then
    Exit(pefCsv);
  if Ext = '.txt' then
    Exit(pefText);
  case AFilterIndex of
    2: Result := pefHtml;
    3: Result := pefXlsx;
    4: Result := pefCsv;
    5: Result := pefText;
  else
    Result := pefPdf;
  end;
end;

type
  TUtf8Lines = class(TStringList)
    { The write step for WriteAtomic. }
    procedure Save(AStream: TStream);
  end;

procedure TUtf8Lines.Save(AStream: TStream);
begin
{$IFDEF FPC}
  WriteBOM := True; // as Delphi does
{$ENDIF}
  SaveToStream(AStream, TEncoding.UTF8);
end;

procedure SaveAsText(ADocument: TReportExportDocument; const AFileName: string);
var
  Lines: TUtf8Lines;
  TooLarge: Boolean;
begin
  Lines := TUtf8Lines.Create;
  try
    // The size limit of Copy All protects the clipboard; a file has none.
    Lines.Text := DocumentToPlainText(ADocument, MaxInt, TooLarge);
    TReportExportFileWriter.WriteAtomic(AFileName, Lines.Save);
  finally
    Lines.Free;
  end;
end;

procedure ExportPreviewDocument(ADocument: TReportExportDocument;
  const AFileName: string; AFormat: TPreviewExportFormat);
begin
  case AFormat of
    pefHtml: TReportHTMLExporter.ExportDocument(ADocument, AFileName);
    pefXlsx: TReportXLSXExporter.ExportToFile(ADocument.Pages, AFileName);
    pefCsv:  TReportCSVExporter.ExportToFile(ADocument.Pages, AFileName);
    pefText: SaveAsText(ADocument, AFileName);
  else
    TReportVectorPDFExporter.ExportDocumentAtomic(ADocument, AFileName);
  end;
end;

end.
