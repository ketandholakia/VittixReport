unit Test.Vittix.Designer.PreviewCopyText;

{
  Copy text from the preview (section 12 item 5, slice 3): the pure page ->
  plain text conversion (reading order, same-row grouping with tabs, rich
  runs, whitespace normalisation, size cap) and guards that the preview form
  wires Ctrl+C, Ctrl+Shift+C and a context menu through the clipboard.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  DUnitX.TestFramework,
  Vittix.Report.Export.Commands,
  Frm.Preview.CopyText;

type
  [TestFixture]
  TPreviewCopyTextTests = class
  private
    FDoc: TReportExportDocument;
    FPage: TReportExportPage;
    function Add(const AText: string; ALeft, ATop, AWidth, AHeight: Integer):
      TReportExportTextCommand;
    function ReadSource(const ARelPath: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_Rows_AreInReadingOrder;
    [Test] procedure Test_SameRow_IsJoinedWithTabs;
    [Test] procedure Test_SlightVerticalOffset_StaysOnTheSameRow;
    [Test] procedure Test_TallMemoBesideShortField_AreNotMerged;
    [Test] procedure Test_RowIsSortedLeftToRight;
    [Test] procedure Test_RichRuns_AreJoinedAndBreaksBecomeSpaces;
    [Test] procedure Test_CellWhitespace_IsNormalised;
    [Test] procedure Test_EmptyPage_GivesEmptyString;
    [Test] procedure Test_NonTextCommands_AreIgnored;
    [Test] procedure Test_EmptyAndBlankText_IsSkipped;
    [Test] procedure Test_Document_SeparatesPagesAndSkipsEmptyOnes;
    [Test] procedure Test_Document_NilGivesEmpty;
    [Test] procedure Test_Document_TooLargeIsReportedNotBuilt;
    [Test] procedure Test_CountTextLines_CountsNonEmptyLines;
    [Test] procedure Test_Form_WiresCopyShortcutsAndMenu;
  end;

implementation

procedure TPreviewCopyTextTests.Setup;
begin
  FDoc := TReportExportDocument.Create;
  FPage := FDoc.AddPage(800, 1000);
end;

procedure TPreviewCopyTextTests.TearDown;
begin
  FDoc.Free;
end;

function TPreviewCopyTextTests.Add(const AText: string; ALeft, ATop, AWidth,
  AHeight: Integer): TReportExportTextCommand;
begin
  Result := TReportExportTextCommand.Create;
  Result.Text := AText;
  Result.Bounds := Rect(ALeft, ATop, ALeft + AWidth, ATop + AHeight);
  FPage.Commands.Add(Result);
end;

function TPreviewCopyTextTests.ReadSource(const ARelPath: string): string;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(IncludeTrailingPathDelimiter(GetCurrentDir) + ARelPath,
      TEncoding.UTF8);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

procedure TPreviewCopyTextTests.Test_Rows_AreInReadingOrder;
begin
  Add('third', 10, 90, 100, 20);
  Add('first', 10, 10, 100, 20);
  Add('second', 10, 50, 100, 20);
  Assert.AreEqual('first' + sLineBreak + 'second' + sLineBreak + 'third',
    PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_SameRow_IsJoinedWithTabs;
begin
  Add('Acme', 10, 10, 100, 20);
  Add('Toner', 150, 10, 100, 20);
  Add('629.60', 300, 10, 60, 20);
  Assert.AreEqual('Acme'#9'Toner'#9'629.60', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_SlightVerticalOffset_StaysOnTheSameRow;
begin
  Add('A', 10, 10, 100, 20);
  Add('B', 150, 13, 100, 20);   // 3px lower: same visual row
  Assert.AreEqual('A'#9'B', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_TallMemoBesideShortField_AreNotMerged;
begin
  Add('memo', 10, 10, 100, 100);
  Add('field', 200, 10, 100, 20);
  // centres are 40px apart while the short object is 20px high: separate rows
  Assert.AreEqual('memo' + sLineBreak + 'field', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_RowIsSortedLeftToRight;
begin
  Add('right', 300, 10, 60, 20);   // added first
  Add('left', 10, 12, 100, 20);
  Assert.AreEqual('left'#9'right', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_RichRuns_AreJoinedAndBreaksBecomeSpaces;
var
  C: TReportExportTextCommand;
begin
  C := Add('ignored', 10, 10, 200, 40);
  SetLength(C.Runs, 3);
  C.Runs[0].Text := 'Hello';
  C.Runs[1].IsBreak := True;
  C.Runs[2].Text := 'World';
  Assert.AreEqual('Hello World', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_CellWhitespace_IsNormalised;
begin
  Add('line one' + #13#10 + 'line'#9'two', 10, 10, 200, 40);
  Assert.AreEqual('line one line two', PageToPlainText(FPage),
    'tabs and line breaks inside one object must not break the columns');
end;

procedure TPreviewCopyTextTests.Test_EmptyPage_GivesEmptyString;
begin
  Assert.AreEqual('', PageToPlainText(FPage));
  Assert.AreEqual('', PageToPlainText(nil));
end;

procedure TPreviewCopyTextTests.Test_NonTextCommands_AreIgnored;
begin
  FPage.Commands.Add(TReportExportRectangleCommand.Create);
  FPage.Commands.Add(TReportExportLineCommand.Create);
  Add('only text', 10, 10, 100, 20);
  Assert.AreEqual('only text', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_EmptyAndBlankText_IsSkipped;
begin
  Add('', 10, 10, 100, 20);
  Add('   ', 150, 10, 100, 20);
  Add('kept', 300, 10, 100, 20);
  Assert.AreEqual('kept', PageToPlainText(FPage));
end;

procedure TPreviewCopyTextTests.Test_Document_SeparatesPagesAndSkipsEmptyOnes;
var
  P2, P3: TReportExportPage;
  C: TReportExportTextCommand;
  TooLarge: Boolean;
begin
  Add('page one', 10, 10, 100, 20);
  P2 := FDoc.AddPage(800, 1000);   // empty page
  P3 := FDoc.AddPage(800, 1000);
  C := TReportExportTextCommand.Create;
  C.Text := 'page three';
  C.Bounds := Rect(10, 10, 110, 30);
  P3.Commands.Add(C);
  Assert.IsNotNull(P2);
  Assert.AreEqual('page one' + sLineBreak + sLineBreak + 'page three',
    DocumentToPlainText(FDoc, 1000, TooLarge));
  Assert.IsFalse(TooLarge);
end;

procedure TPreviewCopyTextTests.Test_Document_NilGivesEmpty;
var
  TooLarge: Boolean;
begin
  Assert.AreEqual('', DocumentToPlainText(nil, 1000, TooLarge));
  Assert.IsFalse(TooLarge);
end;

procedure TPreviewCopyTextTests.Test_Document_TooLargeIsReportedNotBuilt;
var
  TooLarge: Boolean;
begin
  Add('this text is longer than ten characters', 10, 10, 300, 20);
  Assert.AreEqual('', DocumentToPlainText(FDoc, 10, TooLarge));
  Assert.IsTrue(TooLarge);
end;

procedure TPreviewCopyTextTests.Test_CountTextLines_CountsNonEmptyLines;
begin
  Assert.AreEqual(0, CountTextLines(''));
  Assert.AreEqual(2, CountTextLines('a' + sLineBreak + 'b'));
  Assert.AreEqual(2, CountTextLines('a' + sLineBreak + sLineBreak + 'b' + sLineBreak));
end;

procedure TPreviewCopyTextTests.Test_Form_WiresCopyShortcutsAndMenu;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('Ord(''C'')', Src) > 0, 'Ctrl+C / Ctrl+Shift+C');
  Assert.IsTrue(Pos('PageToPlainText', Src) > 0);
  Assert.IsTrue(Pos('DocumentToPlainText', Src) > 0);
  Assert.IsTrue(Pos('Clipboard.AsText', Src) > 0);
  Assert.IsTrue(Pos('PopupMenu', Src) > 0, 'context menu on the preview');
end;

initialization
  TDUnitX.RegisterTestFixture(TPreviewCopyTextTests);

end.
