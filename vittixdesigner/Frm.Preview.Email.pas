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
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
  SysUtils,
  Vittix.Report.Export.Commands;

type
  { pmrHandedOver: the mail program took the message (sent or saved as a
    draft, which it does not say).  pmrUnavailable: no program took it. }
  TPreviewMailResult = (pmrHandedOver, pmrCancelled, pmrUnavailable);

{$IFDEF FPC}
  TPreviewMailSender = function(const AFileName,
    ASubject: string): TPreviewMailResult of object;
{$ELSE}
  TPreviewMailSender = reference to function(const AFileName,
    ASubject: string): TPreviewMailResult;
{$ENDIF}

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

uses
  System.IOUtils,
{$IFDEF FPC}
  Vittix.Compat,
{$ENDIF}
  Frm.Preview.ExportHelpers;

type
  // Winapi.Mapi only declares the ANSI forms, which would mangle a temporary
  // path holding characters outside the system code page.
  TMapiFileDescW = record
    ulReserved: ULONG;
    flFlags: ULONG;
    nPosition: ULONG;
    lpszPathName: PWideChar;
    lpszFileName: PWideChar;
    lpFileType: Pointer;
  end;

  TMapiMessageW = record
    ulReserved: ULONG;
    lpszSubject: PWideChar;
    lpszNoteText: PWideChar;
    lpszMessageType: PWideChar;
    lpszDateReceived: PWideChar;
    lpszConversationID: PWideChar;
    flFlags: ULONG;
    lpOriginator: Pointer;
    nRecipCount: ULONG;
    lpRecips: Pointer;
    nFileCount: ULONG;
    lpFiles: ^TMapiFileDescW;
  end;

  TMapiSendMailW = function(lhSession: ULONG_PTR; ulUIParam: ULONG_PTR;
    var lpMessage: TMapiMessageW; flFlags: ULONG;
    ulReserved: ULONG): ULONG; stdcall;

const
  MAPI_LOGON_UI = $00000001;
  MAPI_DIALOG = $00000008;
  SUCCESS_SUCCESS = 0;
  MAPI_USER_ABORT = 1;

var
  // Stays loaded: mail programs do not expect to be unloaded again.
  MapiLibrary: HMODULE;

function PreviewMailFolder: string;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'VittixReportMail');
end;

procedure RemoveCopy(const AFolder: string);
begin
  // A mail program may still hold the file; the next call tries again.
  try
    TDirectory.Delete(AFolder, True);
  except
    on EInOutError do ;
  end;
end;

procedure RemoveOldCopies(const ARootFolder: string);
var
  Folder: string;
begin
  if not TDirectory.Exists(ARootFolder) then
    Exit;
  for Folder in TDirectory.GetDirectories(ARootFolder) do
    if TDirectory.GetLastWriteTime(Folder) < Now - 1 then
      RemoveCopy(Folder);
end;

function EmailPreviewDocument(ADocument: TReportExportDocument;
  const ATitle, ARootFolder: string; const ASender: TPreviewMailSender;
  out AFileName: string): TPreviewMailResult;
var
  Folder, Subject: string;
begin
  RemoveOldCopies(ARootFolder);
  Folder := TPath.Combine(ARootFolder, TGUID.NewGuid.ToString);
  ForceDirectories(Folder);
  AFileName := TPath.Combine(Folder,
    Copy(SafePdfBaseName(ATitle), 1, 80) + '.pdf');
  try
    ExportPreviewDocument(ADocument, AFileName, pefPdf);
  except
    RemoveCopy(Folder);
    raise;
  end;
  Subject := Trim(ATitle);
  if Subject = '' then
    Subject := 'Report';
  Result := ASender(AFileName, Subject);
  if Result = pmrCancelled then
    RemoveCopy(Folder);
end;

function SendByMapi(AOwner: HWND; const AFileName,
  ASubject: string): TPreviewMailResult;
const
  NoPosition = $FFFFFFFF; // the attachment has no place in the note text
var
  Send: TMapiSendMailW;
  Attachment: TMapiFileDescW;
  Msg: TMapiMessageW;
  CurrentDir: string;
begin
  if MapiLibrary = 0 then
    MapiLibrary := LoadLibrary('mapi32.dll');
  if MapiLibrary = 0 then
    Exit(pmrUnavailable);
  @Send := GetProcAddress(MapiLibrary, 'MAPISendMailW');
  if not Assigned(Send) then
    Exit(pmrUnavailable);

  Attachment := Default(TMapiFileDescW);
  Attachment.nPosition := NoPosition;
  Attachment.lpszPathName := PWideChar(AFileName);
  Msg := Default(TMapiMessageW);
  Msg.lpszSubject := PWideChar(ASubject);
  Msg.lpszNoteText := '';
  Msg.nFileCount := 1;
  Msg.lpFiles := @Attachment;

  // Some mail programs change the current directory.
  CurrentDir := GetCurrentDir;
  try
    case Send(0, ULONG_PTR(AOwner), Msg, MAPI_DIALOG or MAPI_LOGON_UI, 0) of
      SUCCESS_SUCCESS: Result := pmrHandedOver;
      MAPI_USER_ABORT: Result := pmrCancelled;
    else
      Result := pmrUnavailable;
    end;
  finally
    SetCurrentDir(CurrentDir);
  end;
end;

end.
