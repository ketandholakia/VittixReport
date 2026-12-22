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

uses
  System.SysUtils,
  System.StrUtils,
  System.Generics.Collections,
  System.Generics.Defaults;

function CommandPlainText(ACmd: TReportExportTextCommand): string;
var
  I: Integer;
begin
  if Length(ACmd.Runs) = 0 then
    Exit(ACmd.Text);
  Result := '';
  for I := 0 to High(ACmd.Runs) do
    if ACmd.Runs[I].IsBreak then
      Result := Result + ' '
    else
      Result := Result + ACmd.Runs[I].Text;
end;

function FindInDocument(ADoc: TReportExportDocument; const AQuery: string;
  AMatchCase: Boolean; AMaxMatches: Integer; out ATruncated: Boolean): TFindMatches;
var
  PageIdx, I, N: Integer;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  Hits: TList<TRect>;
  R: TRect;
  Hit: Boolean;
  Txt: string;
begin
  Result := nil;
  ATruncated := False;
  if (ADoc = nil) or (AQuery = '') or (AMaxMatches <= 0) then
    Exit;
  N := 0;
  Hits := TList<TRect>.Create;
  try
    for PageIdx := 0 to ADoc.Pages.Count - 1 do
    begin
      Page := ADoc.Pages[PageIdx];
      Hits.Clear;
      for Cmd in Page.Commands do
      begin
        if not (Cmd is TReportExportTextCommand) then
          Continue;
        Txt := CommandPlainText(TReportExportTextCommand(Cmd));
        if AMatchCase then
          Hit := ContainsStr(Txt, AQuery)
        else
          Hit := ContainsText(Txt, AQuery);
        if Hit then
          Hits.Add(TReportExportTextCommand(Cmd).Bounds);
      end;
      Hits.Sort(TComparer<TRect>.Construct(
        function(const A, B: TRect): Integer
        begin
          Result := A.Top - B.Top;
          if Result = 0 then
            Result := A.Left - B.Left;
        end));
      for I := 0 to Hits.Count - 1 do
      begin
        if N >= AMaxMatches then
        begin
          ATruncated := True;
          Exit;
        end;
        R := Hits[I];
        SetLength(Result, N + 1);
        Result[N].PageIndex := PageIdx;
        Result[N].Bounds := R;
        Inc(N);
      end;
    end;
  finally
    Hits.Free;
  end;
end;

function FindCounterText(ACurrent, ACount: Integer; ATruncated: Boolean): string;
begin
  if ACount <= 0 then
    Exit('No matches');
  if ATruncated then
    Result := Format('%d of %d+', [ACurrent + 1, ACount])
  else
    Result := Format('%d of %d', [ACurrent + 1, ACount]);
end;

function StepMatchIndex(ACurrent, ACount: Integer; AForward: Boolean): Integer;
begin
  if ACount <= 0 then
    Exit(-1);
  if ACurrent < 0 then
  begin
    if AForward then Exit(0) else Exit(ACount - 1);
  end;
  if AForward then
    Result := (ACurrent + 1) mod ACount
  else
    Result := (ACurrent - 1 + ACount) mod ACount;
end;

end.
