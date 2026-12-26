unit Test.Vittix.Designer.PreviewEmail;

{
  Email from the designer's preview: the temporary PDF, what happens to it
  after each answer of the mail program, and the clean-up of old copies.  A
  function stands in for the mail program; nothing is sent.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.IOUtils,
  System.UITypes,
  Vittix.Report.Export.Commands,
  Frm.Preview.Email;

type
  [TestFixture]
  TPreviewEmailTests = class
  private
    FRoot: string;
    FDocument: TReportExportDocument;
    FAnswer: TPreviewMailResult;
    FSentFile, FSentSubject, FHead: string;
    // Stand-ins for the mail program.
    function SendAnswer(const AFileName, ASubject: string): TPreviewMailResult;
    function SendAndRecord(const AFileName, ASubject: string): TPreviewMailResult;
    // Emails with a mail program answering AAnswer; returns the copy's name.
    function Email(const ATitle: string; AAnswer: TPreviewMailResult): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_AttachesAPdfNamedAfterTheReport;
    [Test] procedure Test_AnswerIsPassedOn;
    [Test] procedure Test_Cancelled_RemovesTheCopy;
    [Test] procedure Test_Unavailable_KeepsTheCopy;
    [Test] procedure Test_OldCopies_AreRemoved;
    [Test] procedure Test_TwoMessages_DoNotShareAFile;
    [Test] procedure Test_DefaultFolderIsUnderTemp;
  end;

implementation

procedure TPreviewEmailTests.Setup;
var
  Command: TReportExportTextCommand;
begin
  FRoot := TPath.Combine(TPath.GetTempPath,
    'vittix_mail_test_' + TGUID.NewGuid.ToString);
  FDocument := TReportExportDocument.Create;
  Command := TReportExportTextCommand.Create;
  Command.Bounds := Rect(20, 20, 300, 40);
  Command.Text := 'Total';
  Command.FontName := 'Arial';
  Command.FontSize := 10;
  FDocument.AddPage(600, 800).Commands.Add(Command);
end;

procedure TPreviewEmailTests.TearDown;
begin
  FDocument.Free;
  if TDirectory.Exists(FRoot) then
    TDirectory.Delete(FRoot, True);
end;

function TPreviewEmailTests.SendAnswer(const AFileName,
  ASubject: string): TPreviewMailResult;
begin
  Result := FAnswer;
end;

function TPreviewEmailTests.SendAndRecord(const AFileName,
  ASubject: string): TPreviewMailResult;
var
  Bytes: TBytes;
begin
  FSentFile := AFileName;
  FSentSubject := ASubject;
  Bytes := TFile.ReadAllBytes(AFileName);
  FHead := TEncoding.ANSI.GetString(Bytes, 0, 5);
  Result := pmrHandedOver;
end;

function TPreviewEmailTests.Email(const ATitle: string;
  AAnswer: TPreviewMailResult): string;
begin
  FAnswer := AAnswer;
  EmailPreviewDocument(FDocument, ATitle, FRoot, SendAnswer, Result);
end;

procedure TPreviewEmailTests.Test_AttachesAPdfNamedAfterTheReport;
var
  Copied: string;
begin
  EmailPreviewDocument(FDocument, 'Sales: 2026', FRoot, SendAndRecord, Copied);
  Assert.AreEqual('Sales 2026.pdf', ExtractFileName(FSentFile));
  Assert.AreEqual('Sales: 2026', FSentSubject);
  Assert.AreEqual('%PDF-', FHead);
  Assert.AreEqual(FSentFile, Copied);
  Assert.IsTrue(FSentFile.StartsWith(FRoot), FSentFile);
end;

procedure TPreviewEmailTests.Test_AnswerIsPassedOn;
var
  Answer: TPreviewMailResult;
  Copied: string;
begin
  for Answer := Low(TPreviewMailResult) to High(TPreviewMailResult) do
  begin
    FAnswer := Answer;
    Assert.AreEqual(Ord(Answer), Ord(EmailPreviewDocument(FDocument, 'R', FRoot,
      SendAnswer, Copied)));
  end;
end;

procedure TPreviewEmailTests.Test_Cancelled_RemovesTheCopy;
var
  Name: string;
begin
  Name := Email('R', pmrCancelled);
  Assert.IsTrue(Name <> '');
  Assert.IsFalse(TFile.Exists(Name));
  Assert.IsFalse(TDirectory.Exists(ExtractFileDir(Name)));
end;

procedure TPreviewEmailTests.Test_Unavailable_KeepsTheCopy;
begin
  Assert.IsTrue(TFile.Exists(Email('R', pmrUnavailable)));
end;

procedure TPreviewEmailTests.Test_OldCopies_AreRemoved;
var
  Old, Recent: string;
begin
  Old := Email('Old', pmrHandedOver);
  Recent := Email('Recent', pmrHandedOver);
  TDirectory.SetLastWriteTime(ExtractFileDir(Old), Now - 2);
  Email('New', pmrHandedOver);
  Assert.IsFalse(TFile.Exists(Old), 'two days old');
  Assert.IsTrue(TFile.Exists(Recent), 'made just now');
end;

procedure TPreviewEmailTests.Test_TwoMessages_DoNotShareAFile;
var
  First, Second: string;
begin
  First := Email('Same', pmrHandedOver);
  Second := Email('Same', pmrHandedOver);
  Assert.AreNotEqual(First, Second);
  Assert.IsTrue(TFile.Exists(First));
end;

procedure TPreviewEmailTests.Test_DefaultFolderIsUnderTemp;
begin
  Assert.IsTrue(PreviewMailFolder.StartsWith(TPath.GetTempPath),
    PreviewMailFolder);
end;

initialization
  TDUnitX.RegisterTestFixture(TPreviewEmailTests);

end.
