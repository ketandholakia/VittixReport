unit Frm.Preview.CopyText;

{
  Plain text of rendered pages (the preview's "copy text"). Pure: no UI and no
  clipboard here.

  Text objects are put in reading order and objects on the same visual row are
  joined by a TAB, so columns paste into Excel or Word as columns. Rows are
  separated by line breaks. Images, charts, barcodes and shapes have no text and
  are skipped.
}

interface

uses
  Vittix.Report.Export.Commands;

const
  /// <summary>Upper bound on the characters "copy all" will build.</summary>
  COPY_TEXT_MAX_CHARS = 10 * 1000 * 1000;

function PageToPlainText(APage: TReportExportPage): string;

/// <summary>All pages, a blank line between non-empty pages. When the result
/// would exceed AMaxChars, ATooLarge is set and the result is empty.</summary>
function DocumentToPlainText(ADoc: TReportExportDocument; AMaxChars: Integer;
  out ATooLarge: Boolean): string;

/// <summary>Number of non-empty lines in AText.</summary>
function CountTextLines(const AText: string): Integer;

implementation

function PageToPlainText(APage: TReportExportPage): string;
begin
  Result := '#stub';
end;

function DocumentToPlainText(ADoc: TReportExportDocument; AMaxChars: Integer;
  out ATooLarge: Boolean): string;
begin
  Result := '#stub';
  ATooLarge := False;
end;

function CountTextLines(const AText: string): Integer;
begin
  Result := -1;
end;

end.
