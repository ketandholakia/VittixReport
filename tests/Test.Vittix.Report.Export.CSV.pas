unit Test.Vittix.Report.Export.CSV;

{
  CSV export: rows and columns from the rendered pages, repeated bands, text
  quoting, formula protection, encoding and the component entry point.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Component,
  Vittix.Report.Serializer,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.CSV;

type
  [TestFixture]
  TCSVExportTests = class
  private
    function AddText(APage: TReportExportPage; X, Y: Integer;
      const AText: string): TReportExportTextCommand;
    function Body(ADoc: TReportExportDocument;
      const AOptions: TReportCSVOptions): string;
    function One(const AText: string; AProtect: Boolean): string;
    function GroupedReport(const AOptions: TReportCSVOptions): string;
  public
    [Test] procedure Test_Encoding_Utf8BomAndCrLf;
    [Test] procedure Test_Columns_StayAlignedWhenACellIsMissing;
    [Test] procedure Test_Pages_FollowEachOther;
    [Test] procedure Test_Quoting;
    [Test] procedure Test_Delimiter_IsSelectable;
    [Test] procedure Test_Delimiter_InvalidRaises;
    [Test] procedure Test_Runs_ExportPlainText;
    [Test] procedure Test_FormulaProtection;
    [Test] procedure Test_Report_DefaultLeavesOutRepeatedBands;
    [Test] procedure Test_Report_CanKeepRepeatedBands;
  end;

implementation

function TCSVExportTests.AddText(APage: TReportExportPage; X, Y: Integer;
  const AText: string): TReportExportTextCommand;
begin
  Result := TReportExportTextCommand.Create;
  Result.Bounds := Rect(X, Y, X + 90, Y + 16);
  Result.Text := AText;
  APage.Commands.Add(Result);
end;

// The exported text without its byte-order mark. Frees nothing.
function TCSVExportTests.Body(ADoc: TReportExportDocument;
  const AOptions: TReportCSVOptions): string;
var
  S: TMemoryStream;
  B: TBytes;
begin
  S := TMemoryStream.Create;
  try
    TReportCSVExporter.ExportToStream(ADoc.Pages, S, AOptions);
    SetLength(B, S.Size);
    if S.Size > 0 then
      Move(S.Memory^, B[0], S.Size);
    Assert.IsTrue((Length(B) >= 3) and (B[0] = $EF) and (B[1] = $BB) and
      (B[2] = $BF), 'UTF-8 byte-order mark');
    Result := TEncoding.UTF8.GetString(B, 3, Length(B) - 3);
  finally
    S.Free;
  end;
end;

function TCSVExportTests.One(const AText: string; AProtect: Boolean): string;
var
  Doc: TReportExportDocument;
  O: TReportCSVOptions;
begin
  O := TReportCSVOptions.Defaults;
  O.FormulaProtection := AProtect;
  Doc := TReportExportDocument.Create;
  try
    AddText(Doc.AddPage(800, 1000), 10, 10, AText);
    Result := Body(Doc, O);
  finally
    Doc.Free;
  end;
end;

procedure TCSVExportTests.Test_Encoding_Utf8BomAndCrLf;
begin
  Assert.AreEqual(#$00E9#$20AC#13#10, One(#$00E9#$20AC, True));
end;

procedure TCSVExportTests.Test_Columns_StayAlignedWhenACellIsMissing;
var
  Doc: TReportExportDocument;
  P: TReportExportPage;
begin
  Doc := TReportExportDocument.Create;
  try
    P := Doc.AddPage(800, 1000);
    AddText(P, 210, 10, 'B1');  // out of order on purpose
    AddText(P, 10, 12, 'A1');   // within the row tolerance
    AddText(P, 210, 40, 'B2');
    AddText(P, 10, 70, 'A3');
    Assert.AreEqual('A1,B1'#13#10',B2'#13#10'A3,'#13#10,
      Body(Doc, TReportCSVOptions.Defaults));
  finally
    Doc.Free;
  end;
end;

procedure TCSVExportTests.Test_Pages_FollowEachOther;
var
  Doc: TReportExportDocument;
begin
  Doc := TReportExportDocument.Create;
  try
    AddText(Doc.AddPage(800, 4000), 10, 3000, 'first');
    AddText(Doc.AddPage(800, 4000), 10, 10, 'second');
    Assert.AreEqual('first'#13#10'second'#13#10,
      Body(Doc, TReportCSVOptions.Defaults));
  finally
    Doc.Free;
  end;
end;

procedure TCSVExportTests.Test_Quoting;
begin
  Assert.AreEqual('"a,b"'#13#10, One('a,b', True));
  Assert.AreEqual('"say ""hi"""'#13#10, One('say "hi"', True));
  Assert.AreEqual('"one'#13#10'two"'#13#10, One('one'#13#10'two', True));
  Assert.AreEqual('" padded "'#13#10, One(' padded ', True));
  Assert.AreEqual('a;b'#13#10, One('a;b', True));
end;

procedure TCSVExportTests.Test_Delimiter_IsSelectable;
var
  Doc: TReportExportDocument;
  P: TReportExportPage;
  O: TReportCSVOptions;
begin
  O := TReportCSVOptions.Defaults;
  O.Delimiter := ';';
  Doc := TReportExportDocument.Create;
  try
    P := Doc.AddPage(800, 1000);
    AddText(P, 10, 10, '1,5');
    AddText(P, 210, 10, 'x;y');
    Assert.AreEqual('1,5;"x;y"'#13#10, Body(Doc, O));
  finally
    Doc.Free;
  end;
end;

procedure TCSVExportTests.Test_Delimiter_InvalidRaises;
var
  Doc: TReportExportDocument;
  O: TReportCSVOptions;
  S: TMemoryStream;
begin
  O := TReportCSVOptions.Defaults;
  O.Delimiter := '"';
  Doc := TReportExportDocument.Create;
  S := TMemoryStream.Create;
  try
    Assert.WillRaise(
      procedure
      begin
        TReportCSVExporter.ExportToStream(Doc.Pages, S, O);
      end, EArgumentException);
  finally
    S.Free;
    Doc.Free;
  end;
end;

procedure TCSVExportTests.Test_Runs_ExportPlainText;
var
  Doc: TReportExportDocument;
  C: TReportExportTextCommand;
begin
  Doc := TReportExportDocument.Create;
  try
    C := AddText(Doc.AddPage(800, 1000), 10, 10, 'a <b>b</b><br>c');
    SetLength(C.Runs, 4);
    C.Runs[0].Text := 'a ';
    C.Runs[1].Text := 'b';
    C.Runs[2].IsBreak := True;
    C.Runs[3].Text := 'c';
    Assert.AreEqual('"a b'#13#10'c"'#13#10, Body(Doc, TReportCSVOptions.Defaults));
  finally
    Doc.Free;
  end;
end;

procedure TCSVExportTests.Test_FormulaProtection;
begin
  Assert.AreEqual('''=1+1'#13#10, One('=1+1', True));
  Assert.AreEqual('''+A1'#13#10, One('+A1', True));
  Assert.AreEqual('''-2+3'#13#10, One('-2+3', True));
  Assert.AreEqual('''@cmd'#13#10, One('@cmd', True));
  Assert.AreEqual('-5'#13#10, One('-5', True), 'numbers are left alone');
  Assert.AreEqual('"-1,234.50"'#13#10, One('-1,234.50', True));
  Assert.AreEqual('+12%'#13#10, One('+12%', True));
  Assert.AreEqual('-'#13#10, One('-', True), 'a lone dash is a placeholder');
  Assert.AreEqual('=1+1'#13#10, One('=1+1', False));
end;

// Title, page header, column header, a group per letter and a page footer,
// with rows tall enough to span several pages.
function TCSVExportTests.GroupedReport(const AOptions: TReportCSVOptions): string;
var
  Model: TReportModel;
  Rpt: TVittixReport;
  DS: TClientDataSet;
  Src: TDataSource;
  S: TMemoryStream;
  B: TBytes;
  Band: TReportBand;
  I: Integer;

  function Add(AType: TReportBandType; AHeight: Integer): TReportBand;
  begin
    Result := TReportBand.Create;
    Result.BandType := AType;
    Result.Height := AHeight;
    Model.Objects.Add(Result);
  end;

  procedure Put(ABand: TReportBand; X: Integer; const AExpr: string);
  var
    T: TReportTextObject;
  begin
    T := TReportTextObject.Create;
    T.Expression := AExpr;
    T.Bounds := Rect(X, 2, X + 100, 20);
    ABand.Children.Add(T);
  end;

begin
  Rpt := TVittixReport.Create(nil);
  Model := TReportModel.Create;
  S := TMemoryStream.Create;
  try
    Model.ExpressionLanguageVersion := 1;
    Put(Add(btReportTitle, 30), 10, '''Title''');
    Put(Add(btPageHeader, 30), 10, '''PageHead''');
    Band := Add(btColumnHeader, 30);
    Put(Band, 10, '''ColA''');
    Put(Band, 210, '''ColB''');
    Band := Add(btGroupHeader, 30);
    Band.GroupField := 'G';
    Put(Band, 10, '[G]');
    Band := Add(btMasterData, 300);
    Put(Band, 10, '[Id]');
    Put(Band, 210, '[Name]');
    Put(Add(btPageFooter, 30), 10, '''PageFoot''');

    DS := TClientDataSet.Create(Rpt);
    DS.FieldDefs.Add('G', ftString, 5);
    DS.FieldDefs.Add('Id', ftInteger);
    DS.FieldDefs.Add('Name', ftString, 10);
    DS.CreateDataSet;
    for I := 1 to 6 do
      DS.AppendRecord(['grp', I, 'n' + IntToStr(I)]);
    DS.First;
    Src := TDataSource.Create(Rpt);
    Src.DataSet := DS;
    Rpt.DataSource := Src;
    Rpt.ReportJSON := TReportSerializer.SaveToJSON(Model);
    Rpt.ExportToCSV(S, AOptions);
    SetLength(B, S.Size);
    if S.Size > 0 then
      Move(S.Memory^, B[0], S.Size);
    if Length(B) > 3 then
      Result := TEncoding.UTF8.GetString(B, 3, Length(B) - 3)
    else
      Result := '';
  finally
    S.Free;
    Model.Free;
    Rpt.Free;
  end;
end;

procedure TCSVExportTests.Test_Report_DefaultLeavesOutRepeatedBands;
begin
  Assert.AreEqual(
    'Title,'#13#10'ColA,ColB'#13#10'grp,'#13#10 +
    '1,n1'#13#10'2,n2'#13#10'3,n3'#13#10'4,n4'#13#10'5,n5'#13#10'6,n6'#13#10,
    GroupedReport(TReportCSVOptions.Defaults));
end;

procedure TCSVExportTests.Test_Report_CanKeepRepeatedBands;
var
  O: TReportCSVOptions;
  S: string;

  function Count(const ASub: string): Integer;
  begin
    Result := (Length(S) - Length(StringReplace(S, ASub, '', [rfReplaceAll])))
      div Length(ASub);
  end;

begin
  O := TReportCSVOptions.Defaults;
  O.IncludeRepeatedBands := True;
  S := GroupedReport(O);
  Assert.IsTrue(Count('PageHead') > 1, S);
  Assert.AreEqual(Count('PageHead'), Count('PageFoot'), S);
  Assert.IsTrue(Count('ColA') > 1, S);
end;

initialization
  TDUnitX.RegisterTestFixture(TCSVExportTests);

end.
