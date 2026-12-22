unit Frm.Preview.Email;

{
  Preview "Email..." helpers.

  The report is written as a PDF into a folder of its own under a temporary
  root and handed to a mail program, which shows the new message; nothing is
  sent without the user.  The mail program is a parameter, so tests stand in
  for it.
}

interface

uses
  System.SysUtils,
  Winapi.Windows,
  Vittix.Report.Export.Commands;

type
  { pmrHandedOver: the mail program took the message (sent or saved as a
    draft, which it does not say).  pmrUnavailable: no program took it. }
  TPreviewMailResult = (pmrHandedOver, pmrCancelled, pmrUnavailable);

  TPreviewMailSender = reference to function(const AFileName,
    ASubject: string): TPreviewMailResult;

{ Where the temporary copies go. }
function PreviewMailFolder: string;

{ Writes ADocument as a PDF named after ATitle under ARootFolder and gives it
  to ASender.  AFileName returns the copy.  A cancelled message's copy is
  removed; the others stay, because the mail program may still be reading
  them, and copies older than a day are removed by the next call. }
function EmailPreviewDocument(ADocument: TReportExportDocument;
  const ATitle, ARootFolder: string; const ASender: TPreviewMailSender;
  out AFileName: string): TPreviewMailResult;

{ Opens a new message in the default mail program (Windows Simple MAPI) with
  AFileName attached.  Returns when the message window is closed. }
function SendByMapi(AOwner: HWND; const AFileName,
  ASubject: string): TPreviewMailResult;

implementation

function PreviewMailFolder: string;
begin
  Result := '';
end;

function EmailPreviewDocument(ADocument: TReportExportDocument;
  const ATitle, ARootFolder: string; const ASender: TPreviewMailSender;
  out AFileName: string): TPreviewMailResult;
begin
  AFileName := '';
  Result := pmrUnavailable;
end;

function SendByMapi(AOwner: HWND; const AFileName,
  ASubject: string): TPreviewMailResult;
begin
  Result := pmrUnavailable;
end;

end.
