unit Test.Vittix.Report.PortableCore;

{
  Units with no VCL or Windows dependency, which Delphi and Free Pascal both
  build. The same tests run under both compilers (tools/fpc/port_tests.py),
  so keep to plain language features here.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Context,
  Vittix.Report.PageSettings,
  Vittix.Report.LayoutPagination,
  Vittix.Report.Export.Grid,
  Vittix.Report.UserDataSet;

type
  [TestFixture]
  TPortableCoreTests = class
  private
    FRow: Integer;
    procedure RowFirst(Sender: TObject);
    procedure RowNext(Sender: TObject);
    procedure RowEof(Sender: TObject; var AEof: Boolean);
    procedure RowValue(Sender: TObject; const AFieldName: string;
      var AValue: Variant);
  public
    [Test] procedure Test_PageSettings_PaperAndOrientation;
    [Test] procedure Test_PageSettings_ColumnsShareTheContentWidth;
    [Test] procedure Test_PageSettings_AssignCopiesMargins;
    [Test] procedure Test_BandFitsOnPage_CountsTheLastPixel;
    [Test] procedure Test_Grid_PositionsWithinToleranceShareAColumn;
    [Test] procedure Test_FindReportStyle_IgnoresCaseAndTakesTheFirst;
    [Test] procedure Test_ParameterLists_KeepUnicodeText;
    [Test] procedure Test_UserDataSet_Events;
    [Test] procedure Test_UserDataSet_WrapsADataSet;
  end;

implementation

procedure TPortableCoreTests.RowFirst(Sender: TObject);
begin
  FRow := 1;
end;

procedure TPortableCoreTests.RowNext(Sender: TObject);
begin
  Inc(FRow);
end;

procedure TPortableCoreTests.RowEof(Sender: TObject; var AEof: Boolean);
begin
  AEof := FRow > 3;
end;

procedure TPortableCoreTests.RowValue(Sender: TObject; const AFieldName: string;
  var AValue: Variant);
begin
  if AFieldName = 'N' then
    AValue := FRow * 10;
end;

procedure TPortableCoreTests.Test_PageSettings_PaperAndOrientation;
var
  P: TReportPageSettings;
begin
  P := TReportPageSettings.Create;
  try
    Assert.AreEqual(793, P.PageWidth);
    Assert.AreEqual(1122, P.PageHeight);
    P.Orientation := orLandscape;
    Assert.AreEqual(1122, P.PageWidth);
    P.PaperSize := psCustom;
    P.CustomWidth := 300;
    P.CustomHeight := 500;
    Assert.AreEqual(500, P.PageWidth);
    Assert.AreEqual(300, P.PageHeight);
  finally
    P.Free;
  end;
end;

procedure TPortableCoreTests.Test_PageSettings_ColumnsShareTheContentWidth;
var
  P: TReportPageSettings;
begin
  P := TReportPageSettings.Create;
  try
    P.ColumnCount := 3;
    P.ColumnGap := 10;
    // 793 - 2 * 40 = 713; (713 - 2 * 10) div 3
    Assert.AreEqual(231, P.ColumnWidth);
  finally
    P.Free;
  end;
end;

procedure TPortableCoreTests.Test_PageSettings_AssignCopiesMargins;
var
  A, B: TReportPageSettings;
  M: TReportMargins;
begin
  A := TReportPageSettings.Create;
  B := TReportPageSettings.Create;
  try
    M := A.Margins;
    M.Left := 7;
    A.Margins := M;
    B.Assign(A);
    Assert.AreEqual(7, B.Margins.Left);
    Assert.AreEqual(40, B.Margins.Right);
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TPortableCoreTests.Test_BandFitsOnPage_CountsTheLastPixel;
begin
  Assert.IsTrue(BandFitsOnPage(900, 100, 1100, 40, 60));
  Assert.IsFalse(BandFitsOnPage(901, 100, 1100, 40, 60));
end;

procedure TPortableCoreTests.Test_Grid_PositionsWithinToleranceShareAColumn;
var
  Columns: TList<Integer>;
begin
  Columns := TList<Integer>.Create;
  try
    AddGridColumn(Columns, 100);
    AddGridColumn(Columns, 105);
    AddGridColumn(Columns, 50);
    Columns.Sort;
    Assert.AreEqual(2, Columns.Count);
    Assert.AreEqual(1, GridColumnOf(Columns, 48));
    Assert.AreEqual(2, GridColumnOf(Columns, 103));
    Assert.AreEqual(0, GridColumnOf(Columns, 75));
  finally
    Columns.Free;
  end;
end;

procedure TPortableCoreTests.Test_FindReportStyle_IgnoresCaseAndTakesTheFirst;
var
  Styles: TArray<TReportStyleDef>;
  Found: TReportStyleDef;
begin
  SetLength(Styles, 2);
  Styles[0].Name := 'Total';
  Styles[0].FontSize := 12;
  Styles[1].Name := 'TOTAL';
  Styles[1].FontSize := 20;
  Assert.IsTrue(FindReportStyle(Styles, 'total', Found));
  Assert.AreEqual(12, Found.FontSize);
  Assert.IsFalse(FindReportStyle(Styles, '', Found));
end;

procedure TPortableCoreTests.Test_ParameterLists_KeepUnicodeText;
var
  L: TStringList;
  S: string;
begin
  // "namaste" in Devanagari, then the euro sign.
  S := #$0928#$092E#$0938#$094D#$0924#$0947' '#$20AC;
  L := TStringList.Create;
  try
    L.Values['Greeting'] := S;
    Assert.IsTrue(L.Values['Greeting'] = S);
  finally
    L.Free;
  end;
end;

procedure TPortableCoreTests.Test_UserDataSet_Events;
var
  U: TVittixUserDataSet;
  Sum: Integer;
begin
  U := TVittixUserDataSet.Create(nil);
  try
    U.OnFirst := RowFirst;
    U.OnNext := RowNext;
    U.OnEof := RowEof;
    U.OnGetValue := RowValue;
    Sum := 0;
    U.First;
    while not U.Eof do
    begin
      Sum := Sum + Integer(U.GetValue('N'));
      U.Next;
    end;
    Assert.AreEqual(60, Sum);
    Assert.IsTrue(VarIsNull(U.GetValue('Unknown')));
  finally
    U.Free;
  end;
end;

procedure TPortableCoreTests.Test_UserDataSet_WrapsADataSet;
var
  U: TVittixUserDataSet;
  DS: TClientDataSet;
begin
  U := TVittixUserDataSet.Create(nil);
  DS := TClientDataSet.Create(nil);
  try
    DS.FieldDefs.Add('Name', ftString, 20);
    DS.CreateDataSet;
    DS.AppendRecord(['A']);
    DS.AppendRecord(['B']);
    U.DataSet := DS;
    Assert.IsTrue(U.Active);
    U.First;
    Assert.AreEqual('A', string(U.GetValue('Name')));
    U.Next;
    Assert.AreEqual('B', string(U.GetValue('Name')));
    U.Next;
    Assert.IsTrue(U.Eof);
    Assert.AreEqual(1, Length(U.GetFieldNames));
  finally
    DS.Free;
    U.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TPortableCoreTests);

end.
