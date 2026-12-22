unit Test.Vittix.Designer.PreviewFind;

{
  Find in preview (section 12 item 5, slice 1): the pure search over the
  rendered export document, the preview control's highlight API and scroll
  helper, and guards that the preview form wires Ctrl+F / F3 to the search.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  DUnitX.TestFramework,
  Vittix.Report.Export.Commands,
  Vittix.Report.Preview,
  Frm.Preview.Find;

type
  [TestFixture]
  TPreviewFindTests = class
  private
    function AddText(APage: TReportExportPage; const AText: string;
      ALeft, ATop: Integer): TReportExportTextCommand;
    function TwoPageDoc: TReportExportDocument;
    function ReadSource(const ARelPath: string): string;
  public
    // search
    [Test] procedure Test_Find_EmptyQueryOrNilDocGivesNone;
    [Test] procedure Test_Find_MatchesAcrossPagesInOrder;
    [Test] procedure Test_Find_ReadingOrderWithinAPage;
    [Test] procedure Test_Find_CaseInsensitiveByDefault;
    [Test] procedure Test_Find_MatchCaseOption;
    [Test] procedure Test_Find_UsesRichRunsText;
    [Test] procedure Test_Find_ReportsObjectBounds;
    [Test] procedure Test_Find_OneMatchPerObject;
    [Test] procedure Test_Find_CapsAndReportsTruncation;
    // counter + stepping
    [Test] procedure Test_Counter_Texts;
    [Test] procedure Test_Step_WrapsBothWays;
    [Test] procedure Test_Step_NoMatchesGivesMinusOne;
    // control
    [Test] procedure Test_Control_HighlightsStoredAndCleared;
    [Test] procedure Test_Scroll_VisibleRectLeavesOffsetAlone;
    [Test] procedure Test_Scroll_RectAboveScrollsUp;
    [Test] procedure Test_Scroll_RectBelowScrollsDown;
    [Test] procedure Test_Scroll_NeverNegative;
    // guards
    [Test] procedure Test_Form_WiresFindShortcuts;
    [Test] procedure Test_Form_HighlightsMatchesOnTheControl;
    [Test] procedure Test_Form_EscapeClosesFindBarBeforeThePreview;
  end;

implementation

function TPreviewFindTests.AddText(APage: TReportExportPage; const AText: string;
  ALeft, ATop: Integer): TReportExportTextCommand;
begin
  Result := TReportExportTextCommand.Create;
  Result.Text := AText;
  Result.Bounds := Rect(ALeft, ATop, ALeft + 100, ATop + 20);
  APage.Commands.Add(Result);
end;

function TPreviewFindTests.TwoPageDoc: TReportExportDocument;
var
  P: TReportExportPage;
begin
  Result := TReportExportDocument.Create;
  P := Result.AddPage(800, 1000);
  AddText(P, 'Acme Retail', 10, 10);
  AddText(P, 'Zeta Corp', 10, 40);
  P := Result.AddPage(800, 1000);
  AddText(P, 'Another ACME order', 10, 10);
end;

function TPreviewFindTests.ReadSource(const ARelPath: string): string;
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

procedure TPreviewFindTests.Test_Find_EmptyQueryOrNilDocGivesNone;
var
  D: TReportExportDocument;
  Trunc: Boolean;
begin
  D := TwoPageDoc;
  try
    Assert.AreEqual(0, Length(FindInDocument(D, '', False, 100, Trunc)));
    Assert.AreEqual(0, Length(FindInDocument(nil, 'acme', False, 100, Trunc)));
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_MatchesAcrossPagesInOrder;
var
  D: TReportExportDocument;
  M: TFindMatches;
  Trunc: Boolean;
begin
  D := TwoPageDoc;
  try
    M := FindInDocument(D, 'acme', False, 100, Trunc);
    Assert.AreEqual(2, Length(M));
    Assert.AreEqual(0, M[0].PageIndex);
    Assert.AreEqual(1, M[1].PageIndex);
    Assert.IsFalse(Trunc);
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_ReadingOrderWithinAPage;
var
  D: TReportExportDocument;
  P: TReportExportPage;
  M: TFindMatches;
  Trunc: Boolean;
begin
  D := TReportExportDocument.Create;
  try
    P := D.AddPage(800, 1000);
    AddText(P, 'item B', 10, 200);   // added first, but lower on the page
    AddText(P, 'item A', 10, 50);
    AddText(P, 'item C', 300, 50);   // same row as A, further right
    M := FindInDocument(D, 'item', False, 100, Trunc);
    Assert.AreEqual(3, Length(M));
    Assert.AreEqual(50, M[0].Bounds.Top);
    Assert.AreEqual(10, M[0].Bounds.Left);
    Assert.AreEqual(300, M[1].Bounds.Left);
    Assert.AreEqual(200, M[2].Bounds.Top);
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_CaseInsensitiveByDefault;
var
  D: TReportExportDocument;
  Trunc: Boolean;
begin
  D := TwoPageDoc;
  try
    Assert.AreEqual(2, Length(FindInDocument(D, 'ACME', False, 100, Trunc)));
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_MatchCaseOption;
var
  D: TReportExportDocument;
  Trunc: Boolean;
begin
  D := TwoPageDoc;
  try
    Assert.AreEqual(1, Length(FindInDocument(D, 'ACME', True, 100, Trunc)));
    Assert.AreEqual(1, Length(FindInDocument(D, 'Acme', True, 100, Trunc)));
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_UsesRichRunsText;
var
  D: TReportExportDocument;
  P: TReportExportPage;
  C: TReportExportTextCommand;
  Trunc: Boolean;
begin
  D := TReportExportDocument.Create;
  try
    P := D.AddPage(800, 1000);
    C := AddText(P, 'ignored plain text', 10, 10);
    SetLength(C.Runs, 2);
    C.Runs[0].Text := 'Hello ';
    C.Runs[1].Text := 'World';
    Assert.AreEqual('Hello World', CommandPlainText(C));
    Assert.AreEqual(1, Length(FindInDocument(D, 'o w', False, 100, Trunc)),
      'a match may span two runs');
    Assert.AreEqual(0, Length(FindInDocument(D, 'ignored', False, 100, Trunc)),
      'rich runs replace the plain Text');
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_ReportsObjectBounds;
var
  D: TReportExportDocument;
  M: TFindMatches;
  Trunc: Boolean;
begin
  D := TwoPageDoc;
  try
    M := FindInDocument(D, 'Zeta', False, 100, Trunc);
    Assert.AreEqual(1, Length(M));
    Assert.IsTrue(M[0].Bounds = Rect(10, 40, 110, 60));
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_OneMatchPerObject;
var
  D: TReportExportDocument;
  P: TReportExportPage;
  Trunc: Boolean;
begin
  D := TReportExportDocument.Create;
  try
    P := D.AddPage(800, 1000);
    AddText(P, 'aaa aaa aaa', 10, 10);
    Assert.AreEqual(1, Length(FindInDocument(D, 'aaa', False, 100, Trunc)));
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Find_CapsAndReportsTruncation;
var
  D: TReportExportDocument;
  P: TReportExportPage;
  I: Integer;
  M: TFindMatches;
  Trunc: Boolean;
begin
  D := TReportExportDocument.Create;
  try
    P := D.AddPage(800, 1000);
    for I := 0 to 9 do
      AddText(P, 'row', 10, I * 20);
    M := FindInDocument(D, 'row', False, 4, Trunc);
    Assert.AreEqual(4, Length(M));
    Assert.IsTrue(Trunc);
    M := FindInDocument(D, 'row', False, 10, Trunc);
    Assert.AreEqual(10, Length(M));
    Assert.IsFalse(Trunc, 'exactly at the cap with nothing left is not truncated');
  finally
    D.Free;
  end;
end;

procedure TPreviewFindTests.Test_Counter_Texts;
begin
  Assert.AreEqual('3 of 12', FindCounterText(2, 12, False));
  Assert.AreEqual('No matches', FindCounterText(-1, 0, False));
  Assert.AreEqual('3 of 5000+', FindCounterText(2, 5000, True));
end;

procedure TPreviewFindTests.Test_Step_WrapsBothWays;
begin
  Assert.AreEqual(1, StepMatchIndex(0, 3, True));
  Assert.AreEqual(0, StepMatchIndex(2, 3, True));
  Assert.AreEqual(2, StepMatchIndex(0, 3, False));
  Assert.AreEqual(1, StepMatchIndex(2, 3, False));
  Assert.AreEqual(0, StepMatchIndex(-1, 3, True), 'first Next from nothing = first match');
  Assert.AreEqual(2, StepMatchIndex(-1, 3, False), 'first Previous from nothing = last match');
end;

procedure TPreviewFindTests.Test_Step_NoMatchesGivesMinusOne;
begin
  Assert.AreEqual(-1, StepMatchIndex(0, 0, True));
  Assert.AreEqual(-1, StepMatchIndex(-1, 0, False));
end;

procedure TPreviewFindTests.Test_Control_HighlightsStoredAndCleared;
var
  P: TVittixReportPreview;
  H: TArray<TPreviewHighlight>;
begin
  P := TVittixReportPreview.Create(nil);
  try
    Assert.AreEqual(0, P.HighlightCount);
    SetLength(H, 2);
    H[0].PageIndex := 0; H[0].Bounds := Rect(1, 2, 3, 4);
    H[1].PageIndex := 1; H[1].Bounds := Rect(5, 6, 7, 8);
    P.SetHighlights(H, 1);
    Assert.AreEqual(2, P.HighlightCount);
    P.ClearHighlights;
    Assert.AreEqual(0, P.HighlightCount);
    P.ScrollToPageRect(Rect(0, 0, 10, 10)); // no pages: must not raise
  finally
    P.Free;
  end;
end;

procedure TPreviewFindTests.Test_Scroll_VisibleRectLeavesOffsetAlone;
begin
  Assert.AreEqual(100, TVittixReportPreview.ScrollYToReveal(150, 200, 100, 500));
end;

procedure TPreviewFindTests.Test_Scroll_RectAboveScrollsUp;
begin
  // rect at 300..320, view scrolled to 1000: show it with a 20px margin above
  Assert.AreEqual(280, TVittixReportPreview.ScrollYToReveal(300, 320, 1000, 500));
end;

procedure TPreviewFindTests.Test_Scroll_RectBelowScrollsDown;
begin
  // view shows 0..500; rect at 800..820 -> bottom edge + 20px margin
  Assert.AreEqual(340, TVittixReportPreview.ScrollYToReveal(800, 820, 0, 500));
end;

procedure TPreviewFindTests.Test_Scroll_NeverNegative;
begin
  Assert.AreEqual(0, TVittixReportPreview.ScrollYToReveal(5, 25, 300, 500));
end;

procedure TPreviewFindTests.Test_Form_WiresFindShortcuts;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('VK_F3', Src) > 0, 'F3 = find next');
  Assert.IsTrue(Pos('Ord(''F'')', Src) > 0, 'Ctrl+F opens the find bar');
end;

procedure TPreviewFindTests.Test_Form_HighlightsMatchesOnTheControl;
var
  Src: string;
begin
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('FindInDocument', Src) > 0);
  Assert.IsTrue(Pos('SetHighlights', Src) > 0);
end;

procedure TPreviewFindTests.Test_Form_EscapeClosesFindBarBeforeThePreview;
var
  Src: string;
begin
  // btnClosePreview is the form's Cancel button: Escape is consumed as its click
  // via CM_DIALOGKEY before OnKeyDown, so the form must intercept it there.
  Src := ReadSource('vittixdesigner' + PathDelim + 'Frm.Preview.pas');
  Assert.IsTrue(Pos('CM_DIALOGKEY', Src) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TPreviewFindTests);

end.
