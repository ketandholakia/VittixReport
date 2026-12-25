unit Test.Vittix.Report.Columns;

{
  Multi-column pages: rows flow down then across; column, group and detail
  bands live in a column, the other bands span the page.

  The page is 400 x 300 with 10 margins: two columns of 180 with a gap of 20
  start at x = 10 and x = 210, and 280 of height holds five rows of 50.
  A text command sits 2 inside its object, so the places read 12 and 212.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Zip,
  System.Types,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.PageSettings,
  Vittix.Report.Engine,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.CSV,
  Vittix.Report.Export.XLSX;

type
  [TestFixture]
  TReportColumnTests = class
  private
    FModel: TReportModel;
    FData: TClientDataSet;
    // 'page:x,y' of the first command with each text.
    FPlaces: TDictionary<string, string>;
    FCounts: TDictionary<string, Integer>;
    FDiagnostics: TList<TReportDiagnosticKind>;
    FPages: Integer;
    function AddBand(AType: TReportBandType; AHeight: Integer;
      const AText: string = ''): TReportBand;
    procedure Rows(ACount: Integer);
    procedure Run;
    // The model's CSV (line ends shown as '|') or its XLSX worksheet XML.
    function Exported(AXlsx: Boolean): string;
    procedure Check(const AText, APlace: string);
    procedure Diagnostic(Sender: TObject; const ADiagnostic: TReportDiagnostic);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_RowsFlowDownThenAcross;
    [Test] procedure Test_CSV_ReadsColumnByColumn;
    [Test] procedure Test_CSV_Groups_ReadInOrder;
    [Test] procedure Test_XLSX_ReadsColumnByColumn;
    [Test] procedure Test_OneColumn_IsUnchanged;
    [Test] procedure Test_ColumnHeader_RepeatsInEveryColumn;
    [Test] procedure Test_TitleSpansThePage_ColumnsStartBelow;
    [Test] procedure Test_Summary_StartsBelowTheLongestColumn;
    [Test] procedure Test_PageFooter_OncePerPage;
    [Test] procedure Test_GroupNewPage_FromTheSecondColumn;
    [Test] procedure Test_TallTitle_LeavesNoRoom_GoesToTheNextPage;
    [Test] procedure Test_SubReportInColumnBand_PrintsOneColumn;
    [Test] procedure Test_Json_RoundTrip_AndNoKeysForOneColumn;
  end;

implementation

procedure TReportColumnTests.Setup;
var
  Margins: TReportMargins;
begin
  FModel := TReportModel.Create;
  FModel.PageSettings.PaperSize := psCustom;
  FModel.PageSettings.CustomWidth := 400;
  FModel.PageSettings.CustomHeight := 300;
  Margins.Left := 10;
  Margins.Top := 10;
  Margins.Right := 10;
  Margins.Bottom := 10;
  FModel.PageSettings.Margins := Margins;
  FModel.PageSettings.ColumnCount := 2;
  FModel.PageSettings.ColumnGap := 20;
  FData := TClientDataSet.Create(nil);
  FData.FieldDefs.Add('Id', ftInteger);
  FData.FieldDefs.Add('Grp', ftString, 4);
  FData.CreateDataSet;
  FPlaces := TDictionary<string, string>.Create;
  FCounts := TDictionary<string, Integer>.Create;
  FDiagnostics := TList<TReportDiagnosticKind>.Create;
end;

procedure TReportColumnTests.TearDown;
begin
  FDiagnostics.Free;
  FCounts.Free;
  FPlaces.Free;
  FData.Free;
  FModel.Free;
end;

function TReportColumnTests.AddBand(AType: TReportBandType; AHeight: Integer;
  const AText: string): TReportBand;
var
  Obj: TReportTextObject;
begin
  Result := TReportBand.Create;
  Result.BandType := AType;
  Result.Height := AHeight;
  if AText <> '' then
  begin
    Obj := TReportTextObject.Create;
    Obj.Bounds := Rect(0, 0, 100, 15);
    if AText.StartsWith('@') then
      Obj.DataField := AText.Substring(1)
    else
      Obj.Text := AText;
    Result.Children.Add(Obj);
  end;
  FModel.Objects.Add(Result);
end;

// Ids 1..ACount; the first half is group 'A', the rest 'B'.
procedure TReportColumnTests.Rows(ACount: Integer);
var
  I: Integer;
begin
  for I := 1 to ACount do
    if I <= (ACount + 1) div 2 then
      FData.AppendRecord([I, 'A'])
    else
      FData.AppendRecord([I, 'B']);
  FData.First;
end;

procedure TReportColumnTests.Diagnostic(Sender: TObject;
  const ADiagnostic: TReportDiagnostic);
begin
  FDiagnostics.Add(ADiagnostic.Kind);
end;

procedure TReportColumnTests.Run;
var
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  P, Count: Integer;
  Command: TReportExportCommand;
  Text: string;
begin
  Doc := TReportExportDocument.Create;
  try
    Engine := TReportEngine.Create(FModel, FData);
    try
      Engine.ExportDocument := Doc;
      Engine.OnDiagnostic := Diagnostic;
      Engine.Prepare;
    finally
      Engine.Free;
    end;
    FPages := Doc.Pages.Count;
    for P := 0 to Doc.Pages.Count - 1 do
      for Command in Doc.Pages[P].Commands do
        if Command is TReportExportTextCommand then
        begin
          Text := TReportExportTextCommand(Command).Text;
          if not FPlaces.ContainsKey(Text) then
            FPlaces.Add(Text, Format('%d:%d,%d',
              [P + 1, TReportExportTextCommand(Command).Bounds.Left,
               TReportExportTextCommand(Command).Bounds.Top]));
          if not FCounts.TryGetValue(Text, Count) then
            Count := 0;
          FCounts.AddOrSetValue(Text, Count + 1);
        end;
  finally
    Doc.Free;
  end;
end;

procedure TReportColumnTests.Check(const AText, APlace: string);
begin
  Assert.IsTrue(FPlaces.ContainsKey(AText), AText + ' was not printed');
  Assert.AreEqual(APlace, FPlaces[AText], AText);
end;

procedure TReportColumnTests.Test_RowsFlowDownThenAcross;
begin
  AddBand(btMasterData, 50, '@Id');
  Rows(23);
  Run;
  Check('1', '1:12,12');
  Check('5', '1:12,212');
  Check('6', '1:212,12');
  Check('10', '1:212,212');
  Check('11', '2:12,12');
  Check('23', '3:12,112');
  Assert.AreEqual(3, FPages);
end;

function TReportColumnTests.Exported(AXlsx: Boolean): string;
var
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Stream: TStringStream;
  Zip: TZipFile;
  FileName: string;
  Bytes: TBytes;
begin
  Doc := TReportExportDocument.Create;
  try
    Engine := TReportEngine.Create(FModel, FData);
    try
      Engine.ExportDocument := Doc;
      Engine.Prepare;
    finally
      Engine.Free;
    end;

    if not AXlsx then
    begin
      Stream := TStringStream.Create('', TEncoding.UTF8);
      try
        TReportCSVExporter.ExportToStream(Doc.Pages, Stream);
        Exit(Stream.DataString.Replace(#$FEFF, '').Replace(#13#10, '|'));
      finally
        Stream.Free;
      end;
    end;

    FileName := TPath.Combine(TPath.GetTempPath,
      'vx_columns_' + TGUID.NewGuid.ToString + '.xlsx');
    Zip := TZipFile.Create;
    try
      TReportXLSXExporter.ExportToFile(Doc.Pages, FileName);
      Zip.Open(FileName, zmRead);
      Zip.Read('xl/worksheets/sheet1.xml', Bytes);
      Zip.Close;
      Result := TEncoding.UTF8.GetString(Bytes);
    finally
      Zip.Free;
      if TFile.Exists(FileName) then
        TFile.Delete(FileName);
    end;
  finally
    Doc.Free;
  end;
end;

procedure TReportColumnTests.Test_CSV_ReadsColumnByColumn;
var
  Band: TReportBand;
  Group: TReportTextObject;
begin
  AddBand(btReportTitle, 40, 'Title');
  AddBand(btColumnHeader, 20, 'Head');
  Band := AddBand(btMasterData, 50, '@Id');
  Group := TReportTextObject.Create;
  Group.Bounds := Rect(100, 0, 150, 15);
  Group.DataField := 'Grp';
  Band.Children.Add(Group);
  AddBand(btReportSummary, 20, 'Total');
  Rows(8);
  Assert.AreEqual(
    'Title,|Head,|1,A|2,A|3,A|4,A|5,B|6,B|7,B|8,B|Total,|', Exported(False));
end;

procedure TReportColumnTests.Test_CSV_Groups_ReadInOrder;
var
  Group: TReportBand;
begin
  Group := AddBand(btGroupHeader, 20, '@Grp');
  Group.GroupField := 'Grp';
  AddBand(btMasterData, 50, '@Id');
  Rows(8);
  Assert.AreEqual('A|1|2|3|4|B|5|6|7|8|', Exported(False));
end;

procedure TReportColumnTests.Test_XLSX_ReadsColumnByColumn;
var
  Sheet: string;
begin
  AddBand(btColumnHeader, 20, 'Head');
  AddBand(btMasterData, 50, '@Id');
  Rows(8);
  Sheet := Exported(True);
  // Head, 1..5, then the second column's Head, 6..8: all in column A.
  Assert.IsFalse(Sheet.Contains('r="B'), 'a second column was used');
  Assert.IsTrue(Sheet.Contains('r="A10"'), 'ten rows');
end;

procedure TReportColumnTests.Test_OneColumn_IsUnchanged;
begin
  FModel.PageSettings.ColumnCount := 1;
  AddBand(btMasterData, 50, '@Id');
  Rows(7);
  Run;
  Check('5', '1:12,212');
  Check('6', '2:12,12');
end;

procedure TReportColumnTests.Test_ColumnHeader_RepeatsInEveryColumn;
begin
  AddBand(btColumnHeader, 20, 'Head');
  AddBand(btMasterData, 50, '@Id');
  Rows(11);
  Run;
  Check('Head', '1:12,12');
  Check('1', '1:12,32');
  Check('6', '1:212,32');
  Check('11', '2:12,32');
  Assert.AreEqual(3, FCounts['Head']);
end;

procedure TReportColumnTests.Test_TitleSpansThePage_ColumnsStartBelow;
begin
  AddBand(btReportTitle, 60, 'Title');
  AddBand(btMasterData, 50, '@Id');
  Rows(9);
  Run;
  Check('1', '1:12,72');
  Check('5', '1:212,72');
  // Page 2 has no title, so it starts at the top again.
  Check('9', '2:12,12');
end;

procedure TReportColumnTests.Test_Summary_StartsBelowTheLongestColumn;
begin
  AddBand(btMasterData, 50, '@Id');
  AddBand(btReportSummary, 20, 'Total');
  Rows(7);
  Run;
  Check('7', '1:212,62');
  Check('Total', '1:12,262');
  Assert.AreEqual(1, FPages);
end;

procedure TReportColumnTests.Test_PageFooter_OncePerPage;
begin
  AddBand(btMasterData, 50, '@Id');
  AddBand(btPageFooter, 30, 'Foot');
  Rows(11);
  Run;
  Check('Foot', '1:12,262');
  Check('6', '1:212,12');
  Assert.AreEqual(2, FPages);
  Assert.AreEqual(2, FCounts['Foot']);
end;

procedure TReportColumnTests.Test_GroupNewPage_FromTheSecondColumn;
var
  Group: TReportBand;
begin
  Group := AddBand(btGroupHeader, 20, '@Grp');
  Group.GroupField := 'Grp';
  Group.StartNewPage := True;
  AddBand(btMasterData, 50, '@Id');
  Rows(12);
  Run;
  // Six rows of A fill one column and one row of the next.
  Check('6', '1:212,12');
  Check('B', '2:12,12');
  Check('7', '2:12,32');
end;

procedure TReportColumnTests.Test_TallTitle_LeavesNoRoom_GoesToTheNextPage;
begin
  AddBand(btReportTitle, 260, 'Title');
  AddBand(btMasterData, 50, '@Id');
  Rows(2);
  Run;
  Check('1', '2:12,12');
  Check('2', '2:12,62');
  Assert.AreEqual(2, FPages);
end;

procedure TReportColumnTests.Test_SubReportInColumnBand_PrintsOneColumn;
var
  Band: TReportBand;
  Sub: TReportSubReportObject;
begin
  Band := AddBand(btMasterData, 50, '@Id');
  Sub := TReportSubReportObject.Create;
  Sub.Bounds := Rect(0, 20, 100, 40);
  Band.Children.Add(Sub);
  Rows(7);
  Run;
  Check('6', '2:12,12');
  Assert.IsTrue(FDiagnostics.Contains(rdkColumnsSubReport));
end;

procedure TReportColumnTests.Test_Json_RoundTrip_AndNoKeysForOneColumn;
var
  Loaded: TReportModel;
  JSON: string;
begin
  Loaded := TReportSerializer.CloneReport(FModel);
  try
    Assert.AreEqual(2, Loaded.PageSettings.ColumnCount);
    Assert.AreEqual(20, Loaded.PageSettings.ColumnGap);
  finally
    Loaded.Free;
  end;
  FModel.PageSettings.ColumnCount := 1;
  JSON := TReportSerializer.SaveToJSON(FModel);
  Assert.IsFalse(JSON.Contains('ColumnCount'));
  Assert.IsFalse(JSON.Contains('ColumnGap'));
end;

initialization
  TDUnitX.RegisterTestFixture(TReportColumnTests);

end.
