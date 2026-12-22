unit Test.Vittix.Report.PageVariants;

{
  First-page header/footer (slice 1) and odd/even variants (slice 2),
  section 12 item 6.

  Selection rule per page N (header and footer chosen independently):
    1. N = 1 and a first-page band exists -> it
    2. otherwise the band whose PageVariant matches the parity of N
       (odd/even), when one exists
    3. otherwise the normal ("All") band, when one exists
    4. otherwise nothing.

  The safety property: a report that uses none of the new bands or the
  PageVariant property renders exactly as before.
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Data.DB,
  Datasnap.DBClient,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands;

type
  [TestFixture]
  TPageVariantTests = class
  private
    function AddBand(AModel: TReportModel; AType: TReportBandType;
      const AName, AText: string; AHeight: Integer = 30): TReportBand;
    function NewModel: TReportModel;
    { Runs AModel over ARows rows; fills Pages[] with '|'-joined texts. }
    procedure Run(AModel: TReportModel; ARows: Integer;
      out APages: TArray<string>);
    function CountOf(const ASub, AText: string): Integer;
    function ReadSource(const ARelPath: string): string;
  public
    { slice 1 - first page }
    [Test] procedure Test_FirstPageBandTypes_AreAppendedAtEleven_Twelve;
    [Test] procedure Test_FirstHeader_ReplacesNormalOnPageOneOnly;
    [Test] procedure Test_NoFirstHeader_PageOneUsesNormal;
    [Test] procedure Test_FirstFooter_ReplacesNormalOnPageOneOnly;
    [Test] procedure Test_FirstHeaderOnly_LaterPagesHaveNoHeader;
    [Test] procedure Test_TallerFirstHeader_PutsFewerRowsOnPageOne;
    [Test] procedure Test_TallerFirstFooter_PutsFewerRowsOnPageOne;
    [Test] procedure Test_FirstHeaderAndFooter_AreChosenIndependently;
    [Test] procedure Test_EmptyDataset_StillPrintsFirstHeader;
    [Test] procedure Test_Reports_WithoutNewBands_AreUnchanged;
    [Test] procedure Test_Json_RoundTripKeepsFirstPageBands;
    [Test] procedure Test_Designer_KnowsFirstPageBands;
    { slice 2 - odd / even }
    [Test] procedure Test_PageVariant_DefaultsToAll;
    [Test] procedure Test_Json_RoundTripKeepsPageVariant;
    [Test] procedure Test_Json_DefaultVariantWritesNoKey;
    [Test] procedure Test_OddEvenHeaders_AlternateByPage;
    [Test] procedure Test_OddEvenFooters_AlternateByPage;
    [Test] procedure Test_OddOnly_EvenPagesFallBackToNormal;
    [Test] procedure Test_EvenOnly_OddPagesFallBackToNormal;
    [Test] procedure Test_OddOnly_NoNormal_EvenPagesHaveNoHeader;
    [Test] procedure Test_FirstPageBand_WinsOverOddOnPageOne;
    [Test] procedure Test_PageOne_WithoutFirstBand_UsesOddVariant;
    [Test] procedure Test_DifferentOddEvenHeights_ChangeRowsPerPage;
    [Test] procedure Test_Designer_PanelKnowsPageVariant;
    [Test] procedure Test_Regression_ReportAndBaselineExist;
  end;

implementation

function TPageVariantTests.ReadSource(const ARelPath: string): string;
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

function TPageVariantTests.CountOf(const ASub, AText: string): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := Pos(ASub, AText);
  while P > 0 do
  begin
    Inc(Result);
    P := Pos(ASub, AText, P + Length(ASub));
  end;
end;

function TPageVariantTests.AddBand(AModel: TReportModel; AType: TReportBandType;
  const AName, AText: string; AHeight: Integer): TReportBand;
var
  L: TReportLabelObject;
begin
  Result := TReportBand.Create;
  Result.BandType := AType;
  Result.Name := AName + 'Band';
  Result.Height := AHeight;
  L := TReportLabelObject.Create;
  L.Name := AName;
  L.Bounds := Rect(0, 0, 200, 20);
  L.Text := AText;
  Result.Children.Add(L);
  AModel.Objects.Add(Result);
end;

{ Master band 'ROW' (height 20) only; callers add the page bands. }
function TPageVariantTests.NewModel: TReportModel;
begin
  Result := TReportModel.Create;
  AddBand(Result, btMasterData, 'row', 'ROW', 20);
end;

procedure TPageVariantTests.Run(AModel: TReportModel; ARows: Integer;
  out APages: TArray<string>);
var
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  E: TReportEngine;
  I: Integer;
  Cmd: TReportExportCommand;
  S: string;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Id', ftInteger);
  DS.CreateDataSet;
  for I := 1 to ARows do
    DS.AppendRecord([I]);
  DS.First;
  Doc := TReportExportDocument.Create;
  E := TReportEngine.Create(AModel, DS, nil, nil);
  try
    E.ExportDocument := Doc;
    E.Prepare;
    SetLength(APages, Doc.Pages.Count);
    for I := 0 to Doc.Pages.Count - 1 do
    begin
      S := '';
      for Cmd in Doc.Pages[I].Commands do
        if Cmd is TReportExportTextCommand then
        begin
          if S <> '' then S := S + '|';
          S := S + TReportExportTextCommand(Cmd).Text;
        end;
      APages[I] := S;
    end;
  finally
    E.DetachDataSet;
    E.Free;
    Doc.Free;
    DS.Free;
  end;
end;

{ ---------------------------- slice 1 ---------------------------- }

procedure TPageVariantTests.Test_FirstPageBandTypes_AreAppendedAtEleven_Twelve;
begin
  Assert.AreEqual(11, Ord(btFirstPageHeader));
  Assert.AreEqual(12, Ord(btFirstPageFooter));
end;

procedure TPageVariantTests.Test_FirstHeader_ReplacesNormalOnPageOneOnly;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    AddBand(M, btFirstPageHeader, 'fh', 'FH');
    Run(M, 200, P);
    Assert.IsTrue(Length(P) >= 3, 'needs several pages');
    Assert.IsTrue(Pos('FH', P[0]) > 0, 'page 1 has the first-page header');
    Assert.AreEqual(0, Pos('NH', P[0]), 'page 1 must not also print the normal one');
    Assert.IsTrue(Pos('NH', P[1]) > 0);
    Assert.AreEqual(0, Pos('FH', P[1]));
    Assert.IsTrue(Pos('NH', P[2]) > 0);
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_NoFirstHeader_PageOneUsesNormal;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    Run(M, 200, P);
    Assert.IsTrue(Pos('NH', P[0]) > 0);
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_FirstFooter_ReplacesNormalOnPageOneOnly;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageFooter, 'nf', 'NF');
    AddBand(M, btFirstPageFooter, 'ff', 'FF');
    Run(M, 200, P);
    Assert.IsTrue(Length(P) >= 3);
    Assert.IsTrue(Pos('FF', P[0]) > 0);
    Assert.AreEqual(0, Pos('NF', P[0]));
    Assert.IsTrue(Pos('NF', P[1]) > 0);
    Assert.AreEqual(0, Pos('FF', P[1]));
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_FirstHeaderOnly_LaterPagesHaveNoHeader;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btFirstPageHeader, 'fh', 'FH');
    Run(M, 200, P);
    Assert.IsTrue(Pos('FH', P[0]) > 0);
    Assert.AreEqual(0, Pos('FH', P[1]), 'it is for page 1 only');
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_TallerFirstHeader_PutsFewerRowsOnPageOne;
var
  Plain, Tall: TReportModel;
  PP, PT: TArray<string>;
begin
  Plain := NewModel;
  Tall := NewModel;
  try
    AddBand(Plain, btPageHeader, 'nh', 'NH', 30);
    AddBand(Tall, btPageHeader, 'nh', 'NH', 30);
    AddBand(Tall, btFirstPageHeader, 'fh', 'FH', 150);
    Run(Plain, 200, PP);
    Run(Tall, 200, PT);
    // 120 px taller header = 6 fewer 20 px rows on page 1; later pages equal.
    Assert.AreEqual(CountOf('ROW', PP[0]) - 6, CountOf('ROW', PT[0]));
    Assert.AreEqual(CountOf('ROW', PP[1]), CountOf('ROW', PT[1]));
  finally
    Plain.Free;
    Tall.Free;
  end;
end;

procedure TPageVariantTests.Test_TallerFirstFooter_PutsFewerRowsOnPageOne;
var
  Plain, Tall: TReportModel;
  PP, PT: TArray<string>;
begin
  Plain := NewModel;
  Tall := NewModel;
  try
    AddBand(Plain, btPageFooter, 'nf', 'NF', 30);
    AddBand(Tall, btPageFooter, 'nf', 'NF', 30);
    AddBand(Tall, btFirstPageFooter, 'ff', 'FF', 150);
    Run(Plain, 200, PP);
    Run(Tall, 200, PT);
    Assert.AreEqual(CountOf('ROW', PP[0]) - 6, CountOf('ROW', PT[0]),
      'footer space is reserved from the first-page footer on page 1');
    Assert.AreEqual(CountOf('ROW', PP[1]), CountOf('ROW', PT[1]));
  finally
    Plain.Free;
    Tall.Free;
  end;
end;

procedure TPageVariantTests.Test_FirstHeaderAndFooter_AreChosenIndependently;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    AddBand(M, btPageFooter, 'nf', 'NF');
    AddBand(M, btFirstPageHeader, 'fh', 'FH');
    Run(M, 200, P);
    Assert.IsTrue(Pos('FH', P[0]) > 0);
    Assert.IsTrue(Pos('NF', P[0]) > 0, 'no first footer: page 1 keeps the normal footer');
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_EmptyDataset_StillPrintsFirstHeader;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    AddBand(M, btFirstPageHeader, 'fh', 'FH');
    Run(M, 0, P);
    Assert.AreEqual(1, Integer(Length(P)));
    Assert.IsTrue(Pos('FH', P[0]) > 0);
    Assert.AreEqual(0, Pos('NH', P[0]));
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_Reports_WithoutNewBands_AreUnchanged;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    AddBand(M, btPageFooter, 'nf', 'NF');
    Run(M, 200, P);
    Assert.IsTrue(Length(P) >= 3);
    Assert.AreEqual(1, CountOf('NH', P[0]));
    Assert.AreEqual(1, CountOf('NF', P[0]));
    Assert.AreEqual(1, CountOf('NH', P[1]));
    Assert.AreEqual(1, CountOf('NF', P[1]));
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_Json_RoundTripKeepsFirstPageBands;
var
  M: TReportModel;
  R: TReportLoadResult;
  O: TReportObject;
  H, F: Boolean;
begin
  M := NewModel;
  try
    AddBand(M, btFirstPageHeader, 'fh', 'FH');
    AddBand(M, btFirstPageFooter, 'ff', 'FF');
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(R.Success);
    H := False;
    F := False;
    for O in R.Model.Objects do
      if O is TReportBand then
      begin
        if TReportBand(O).BandType = btFirstPageHeader then H := True;
        if TReportBand(O).BandType = btFirstPageFooter then F := True;
      end;
    Assert.IsTrue(H and F);
  finally
    R.Free;
  end;
end;

procedure TPageVariantTests.Test_Designer_KnowsFirstPageBands;
var
  F: string;
begin
  for F in TArray<string>.Create('Frm.BandManager.pas', 'Frm.Main.Helpers.pas',
    'Frm.Main.PropertyPanelHelpers.pas', 'Frm.Main.Structure.pas') do
    Assert.IsTrue(Pos('btFirstPageHeader',
      ReadSource('vittixdesigner' + PathDelim + F)) > 0, F);
end;

{ ---------------------------- slice 2 ---------------------------- }

procedure TPageVariantTests.Test_PageVariant_DefaultsToAll;
var
  B: TReportBand;
begin
  B := TReportBand.Create;
  try
    Assert.AreEqual(Ord(pvAll), Ord(B.PageVariant));
  finally
    B.Free;
  end;
end;

procedure TPageVariantTests.Test_Json_RoundTripKeepsPageVariant;
var
  M: TReportModel;
  Bd: TReportBand;
  R: TReportLoadResult;
  O: TReportObject;
  Seen: Integer;
begin
  M := NewModel;
  try
    Bd := AddBand(M, btPageHeader, 'oh', 'OH');
    Bd.PageVariant := pvOdd;
    Bd := AddBand(M, btPageHeader, 'eh', 'EH');
    Bd.PageVariant := pvEven;
    R := TReportSerializer.LoadFromJSONEx(TReportSerializer.SaveToJSON(M));
  finally
    M.Free;
  end;
  try
    Assert.IsTrue(R.Success);
    Seen := 0;
    for O in R.Model.Objects do
      if (O is TReportBand) and (TReportBand(O).BandType = btPageHeader) then
      begin
        if TReportBand(O).Name = 'ohBand' then
          Assert.AreEqual(Ord(pvOdd), Ord(TReportBand(O).PageVariant));
        if TReportBand(O).Name = 'ehBand' then
          Assert.AreEqual(Ord(pvEven), Ord(TReportBand(O).PageVariant));
        Inc(Seen);
      end;
    Assert.AreEqual(2, Seen);
  finally
    R.Free;
  end;
end;

procedure TPageVariantTests.Test_Json_DefaultVariantWritesNoKey;
var
  M: TReportModel;
  J: string;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    J := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
  Assert.AreEqual(0, Pos('PageVariant', J),
    'files that do not use variants stay byte-compatible with older readers');
end;

procedure TPageVariantTests.Test_OddEvenHeaders_AlternateByPage;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'oh', 'OH').PageVariant := pvOdd;
    AddBand(M, btPageHeader, 'eh', 'EH').PageVariant := pvEven;
    Run(M, 300, P);
    Assert.IsTrue(Length(P) >= 4);
    Assert.IsTrue(Pos('OH', P[0]) > 0); Assert.AreEqual(0, Pos('EH', P[0]));
    Assert.IsTrue(Pos('EH', P[1]) > 0); Assert.AreEqual(0, Pos('OH', P[1]));
    Assert.IsTrue(Pos('OH', P[2]) > 0);
    Assert.IsTrue(Pos('EH', P[3]) > 0);
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_OddEvenFooters_AlternateByPage;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageFooter, 'of', 'OF').PageVariant := pvOdd;
    AddBand(M, btPageFooter, 'ef', 'EF').PageVariant := pvEven;
    Run(M, 300, P);
    Assert.IsTrue(Length(P) >= 3);
    Assert.IsTrue(Pos('OF', P[0]) > 0);
    Assert.IsTrue(Pos('EF', P[1]) > 0);
    Assert.IsTrue(Pos('OF', P[2]) > 0);
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_OddOnly_EvenPagesFallBackToNormal;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    AddBand(M, btPageHeader, 'oh', 'OH').PageVariant := pvOdd;
    Run(M, 300, P);
    Assert.IsTrue(Pos('OH', P[0]) > 0);
    Assert.IsTrue(Pos('NH', P[1]) > 0, 'even page: no even band, so the normal one');
    Assert.AreEqual(0, Pos('OH', P[1]));
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_EvenOnly_OddPagesFallBackToNormal;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'nh', 'NH');
    AddBand(M, btPageHeader, 'eh', 'EH').PageVariant := pvEven;
    Run(M, 300, P);
    Assert.IsTrue(Pos('NH', P[0]) > 0);
    Assert.IsTrue(Pos('EH', P[1]) > 0);
    Assert.IsTrue(Pos('NH', P[2]) > 0);
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_OddOnly_NoNormal_EvenPagesHaveNoHeader;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'oh', 'OH').PageVariant := pvOdd;
    Run(M, 300, P);
    Assert.IsTrue(Pos('OH', P[0]) > 0);
    Assert.AreEqual(0, Pos('OH', P[1]));
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_FirstPageBand_WinsOverOddOnPageOne;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'oh', 'OH').PageVariant := pvOdd;
    AddBand(M, btPageHeader, 'eh', 'EH').PageVariant := pvEven;
    AddBand(M, btFirstPageHeader, 'fh', 'FH');
    Run(M, 300, P);
    Assert.IsTrue(Pos('FH', P[0]) > 0);
    Assert.AreEqual(0, Pos('OH', P[0]));
    Assert.IsTrue(Pos('EH', P[1]) > 0);
    Assert.IsTrue(Pos('OH', P[2]) > 0, 'page 3 is odd again');
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_PageOne_WithoutFirstBand_UsesOddVariant;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'oh', 'OH').PageVariant := pvOdd;
    AddBand(M, btPageHeader, 'eh', 'EH').PageVariant := pvEven;
    Run(M, 10, P);
    Assert.IsTrue(Pos('OH', P[0]) > 0, 'page 1 is an odd page');
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_DifferentOddEvenHeights_ChangeRowsPerPage;
var
  M: TReportModel;
  P: TArray<string>;
begin
  M := NewModel;
  try
    AddBand(M, btPageHeader, 'oh', 'OH', 30).PageVariant := pvOdd;
    AddBand(M, btPageHeader, 'eh', 'EH', 150).PageVariant := pvEven;
    Run(M, 300, P);
    Assert.IsTrue(Length(P) >= 3);
    Assert.AreEqual(CountOf('ROW', P[0]) - 6, CountOf('ROW', P[1]),
      'the 120 px taller even header costs six 20 px rows');
    Assert.AreEqual(CountOf('ROW', P[0]), CountOf('ROW', P[2]));
  finally
    M.Free;
  end;
end;

procedure TPageVariantTests.Test_Designer_PanelKnowsPageVariant;
begin
  Assert.IsTrue(Pos('PageVariant',
    ReadSource('vittixdesigner' + PathDelim + 'Frm.Main.PropertyPanelHelpers.pas')) > 0,
    'the property panel must expose PageVariant for page header/footer bands');
end;

procedure TPageVariantTests.Test_Regression_ReportAndBaselineExist;
begin
  Assert.IsTrue(FileExists(IncludeTrailingPathDelimiter(GetCurrentDir) +
    'reports' + PathDelim + '47_page_variants.vrt'));
  Assert.IsTrue(Pos('47_page_variants.vrt',
    ReadSource('reports' + PathDelim + 'regression_baselines.json')) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TPageVariantTests);

end.
