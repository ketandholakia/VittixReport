unit Frm.Preview.Find;

{
  Pure text search over a rendered export document (the preview's find bar).
  No UI here. One match per text object that contains the query; its rectangle
  is the whole object's bounds in page units (the preview highlights the object,
  not the word).
}

interface

uses
  System.Types,
  Vittix.Report.Export.Commands;

const
  FIND_MAX_MATCHES = 5000;

type
  TFindMatch = record
    PageIndex: Integer;
    Bounds: TRect;
  end;
  TFindMatches = TArray<TFindMatch>;

/// <summary>Plain text of a text object: the joined run texts of rich text,
/// else its Text.</summary>
function CommandPlainText(ACmd: TReportExportTextCommand): string;

/// <summary>All matches in reading order (page, then top, then left). An empty
/// query or nil document gives none. ATruncated is set when AMaxMatches was
/// reached.</summary>
function FindInDocument(ADoc: TReportExportDocument; const AQuery: string;
  AMatchCase: Boolean; AMaxMatches: Integer; out ATruncated: Boolean): TFindMatches;

/// <summary>Counter text: "3 of 12", "No matches", "5000+ matches".</summary>
function FindCounterText(ACurrent, ACount: Integer; ATruncated: Boolean): string;

/// <summary>Next/previous match index with wrap-around; -1 when there are none.</summary>
function StepMatchIndex(ACurrent, ACount: Integer; AForward: Boolean): Integer;

implementation

function CommandPlainText(ACmd: TReportExportTextCommand): string;
begin
  Result := '';
end;

function FindInDocument(ADoc: TReportExportDocument; const AQuery: string;
  AMatchCase: Boolean; AMaxMatches: Integer; out ATruncated: Boolean): TFindMatches;
begin
  Result := nil;
  ATruncated := False;
end;

function FindCounterText(ACurrent, ACount: Integer; ATruncated: Boolean): string;
begin
  Result := '';
end;

function StepMatchIndex(ACurrent, ACount: Integer; AForward: Boolean): Integer;
begin
  Result := -1;
end;

end.
