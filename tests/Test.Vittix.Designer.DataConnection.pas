unit Test.Vittix.Designer.DataConnection;

{
  The designer's database connection: only read-only queries, SQLite and
  Firebird, settings saved without a password, and switching the designer
  between the query and other data.

  The Firebird case uses the same VITTIX_FB_* environment variables as
  Test.Vittix.Report.FirebirdIntegration and its own disposable database.
}

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Data.DB,
  Datasnap.DBClient,
  FireDAC.Comp.Client,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.FB,
  Vittix.Report.DesignerControl,
  DesignerPreferences,
  Frm.DataConnection.Helpers;

type
  [TestFixture]
  TDesignerDataConnectionTests = class
  private
    FDir: string;
    function NewSqliteDb: TDesignerDbSettings;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_ReadOnly_AcceptsQueries;
    [Test] procedure Test_ReadOnly_RejectsEverythingElse;
    [Test] procedure Test_Sqlite_ListsFieldsAndRows;
    [Test] procedure Test_Sqlite_ConnectionRefusesWrites;
    [Test] procedure Test_Sqlite_MissingFileRaisesAndCreatesNothing;
    [Test] procedure Test_Connect_RefusesAStatementThatWrites;
    [Test] procedure Test_Firebird_ReadsAndRefusesWrites;
    [Test] procedure Test_Settings_RoundTripWithoutAPassword;
    [Test] procedure Test_Host_SwitchesToTheQueryAndBack;
  end;

implementation

procedure TDesignerDataConnectionTests.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath,
    'vittix_designerdb_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FDir);
end;

procedure TDesignerDataConnectionTests.TearDown;
begin
  if TDirectory.Exists(FDir) then
    TDirectory.Delete(FDir, True);
end;

function TDesignerDataConnectionTests.NewSqliteDb: TDesignerDbSettings;
var
  Conn: TFDConnection;
begin
  Result := Default(TDesignerDbSettings);
  Result.Kind := dbSQLite;
  Result.Database := TPath.Combine(FDir, 'data.db');
  Result.SQL := 'select Name, Qty from Item order by Qty';
  Conn := TFDConnection.Create(nil);
  try
    Conn.Params.Add('DriverID=SQLite');
    Conn.Params.Add('Database=' + Result.Database);
    Conn.Connected := True;
    Conn.ExecSQL('create table Item (Name varchar(20), Qty integer)');
    Conn.ExecSQL('insert into Item values (''b'', 2)');
    Conn.ExecSQL('insert into Item values (''a'', 1)');
  finally
    Conn.Free;
  end;
end;

procedure TDesignerDataConnectionTests.Test_ReadOnly_AcceptsQueries;
const
  CQueries: array[0..6] of string = (
    'select 1',
    '  SELECT * from t;',
    '-- delete'#13#10'select * from t',
    '/* drop table t */ select * from t',
    'select '';delete from t'' as x from t',
    'with a as (select 1 as n) select * from a',
    'select "delete", replace(x, ''a'', ''b'') from t; -- done');
var
  S, Msg: string;
begin
  for S in CQueries do
    Assert.IsTrue(IsReadOnlyQuery(S, Msg), S + ' | ' + Msg);
end;

procedure TDesignerDataConnectionTests.Test_ReadOnly_RejectsEverythingElse;
const
  CStatements: array[0..9] of string = (
    '',
    '-- select',
    'delete from t',
    '-- select'#13#10'update t set a = 1',
    '/* select */ drop table t',
    'select 1; delete from t',
    'with a as (select 1) delete from t',
    'with a as (select 1) replace into t values (1)',
    'pragma journal_mode = off',
    'execute procedure p');
var
  S, Msg: string;
begin
  for S in CStatements do
  begin
    Assert.IsFalse(IsReadOnlyQuery(S, Msg), S);
    Assert.IsTrue(Msg <> '', 'a reason for: ' + S);
  end;
end;

procedure TDesignerDataConnectionTests.Test_Sqlite_ListsFieldsAndRows;
var
  C: TDesignerDbConnection;
begin
  C := TDesignerDbConnection.Create(nil);
  try
    C.Connect(NewSqliteDb, '');
    Assert.IsNotNull(C.DataSet);
    Assert.AreEqual('Name', C.DataSet.Fields[0].FieldName);
    Assert.AreEqual('Qty', C.DataSet.Fields[1].FieldName);
    Assert.AreEqual(2, C.DataSet.RecordCount);
    Assert.AreEqual('a', C.DataSet.Fields[0].AsString);
  finally
    C.Free;
  end;
end;

procedure TDesignerDataConnectionTests.Test_Sqlite_ConnectionRefusesWrites;
var
  C: TDesignerDbConnection;
begin
  C := TDesignerDbConnection.Create(nil);
  try
    C.Connect(NewSqliteDb, '');
    Assert.IsNotNull(C.Connection);
    Assert.WillRaiseAny(
      procedure
      begin
        C.Connection.ExecSQL('delete from Item');
      end);
  finally
    C.Free;
  end;
end;

procedure TDesignerDataConnectionTests.Test_Sqlite_MissingFileRaisesAndCreatesNothing;
var
  C: TDesignerDbConnection;
  S: TDesignerDbSettings;
begin
  S := Default(TDesignerDbSettings);
  S.Database := TPath.Combine(FDir, 'nothing.db');
  S.SQL := 'select 1';
  C := TDesignerDbConnection.Create(nil);
  try
    Assert.WillRaise(
      procedure
      begin
        C.Connect(S, '');
      end, EDesignerDbError);
    Assert.IsNull(C.DataSet);
    Assert.IsFalse(TFile.Exists(S.Database));
  finally
    C.Free;
  end;
end;

procedure TDesignerDataConnectionTests.Test_Connect_RefusesAStatementThatWrites;
var
  C: TDesignerDbConnection;
  S: TDesignerDbSettings;
begin
  S := NewSqliteDb;
  S.SQL := 'delete from Item';
  C := TDesignerDbConnection.Create(nil);
  try
    Assert.WillRaise(
      procedure
      begin
        C.Connect(S, '');
      end, EDesignerDbError);
    Assert.IsNull(C.DataSet);
    S.SQL := 'select Name from Item';
    C.Connect(S, '');
    Assert.AreEqual(2, C.DataSet.RecordCount, 'nothing was deleted');
  finally
    C.Free;
  end;
end;

procedure TDesignerDataConnectionTests.Test_Firebird_ReadsAndRefusesWrites;
var
  C, Second: TDesignerDbConnection;
  Setup: TFDConnection;
  S: TDesignerDbSettings;
  Password: string;
begin
  Assert.IsTrue((GetEnvironmentVariable('VITTIX_FB_DATABASE') <> '') and
    (GetEnvironmentVariable('VITTIX_FB_DISPOSABLE') = 'YES'),
    'Set the VITTIX_FB_* variables');
  S := Default(TDesignerDbSettings);
  S.Kind := dbFirebird;
  S.Database := GetEnvironmentVariable('VITTIX_FB_DATABASE') + '.designer';
  S.ClientLibrary := GetEnvironmentVariable('VITTIX_FB_CLIENT');
  S.UserName := GetEnvironmentVariable('VITTIX_FB_USER');
  if S.UserName = '' then
    S.UserName := 'SYSDBA';
  Password := GetEnvironmentVariable('VITTIX_FB_PASSWORD');
  if Password = '' then
    Password := 'masterkey';
  S.SQL := 'select NAME from ITEM';
  Assert.IsFalse(TFile.Exists(S.Database), 'the test database must be new');

  C := TDesignerDbConnection.Create(nil);
  try
    Setup := TFDConnection.Create(nil);
    try
      Setup.Params.Add('DriverID=FB');
      Setup.Params.Add('Database=' + S.Database);
      Setup.Params.Add('User_Name=' + S.UserName);
      Setup.Params.Add('Password=' + Password);
      Setup.Params.Add('CreateDatabase=Yes');
      Setup.Connected := True;
      Setup.ExecSQL('create table ITEM (NAME varchar(20))');
      Setup.ExecSQL('insert into ITEM values (''a'')');
    finally
      Setup.Free;
    end;
    C.Connect(S, Password);
    Assert.IsNotNull(C.DataSet);
    Assert.AreEqual('a', C.DataSet.Fields[0].AsString);
    // Changing the query opens a second connection before the first is freed.
    Second := TDesignerDbConnection.Create(nil);
    try
      Second.Connect(S, Password);
      Assert.AreEqual('a', Second.DataSet.Fields[0].AsString);
    finally
      Second.Free;
    end;
    Assert.WillRaiseAny(
      procedure
      begin
        C.Connection.ExecSQL('delete from ITEM');
      end);
  finally
    C.Free;
    if TFile.Exists(S.Database) then
      TFile.Delete(S.Database);
  end;
end;

procedure TDesignerDataConnectionTests.Test_Settings_RoundTripWithoutAPassword;
var
  Prefs: TDesignerPreferencesService;
  S, Got: TDesignerDbSettings;
  IniPath: string;
begin
  IniPath := TPath.Combine(FDir, 'designer.ini');
  S := Default(TDesignerDbSettings);
  S.Kind := dbFirebird;
  S.Database := 'D:\data\my shop.fdb';
  S.SQL := 'select *'#13#10'from "Items"'#13#10'where name = ''x''';
  S.Server := 'db.local';
  S.UserName := 'reader';
  S.ClientLibrary := 'C:\fb\fbclient.dll';
  Prefs := TDesignerPreferencesService.Create(IniPath);
  try
    Prefs.SaveDataConnection(S);
  finally
    Prefs.Free;
  end;
  Got := Default(TDesignerDbSettings);
  Prefs := TDesignerPreferencesService.Create(IniPath);
  try
    Prefs.LoadDataConnection(Got);
  finally
    Prefs.Free;
  end;
  Assert.IsTrue(Got.Kind = dbFirebird);
  Assert.AreEqual(S.Database, Got.Database);
  Assert.AreEqual(S.SQL, Got.SQL);
  Assert.AreEqual(S.Server, Got.Server);
  Assert.AreEqual(S.UserName, Got.UserName);
  Assert.AreEqual(S.ClientLibrary, Got.ClientLibrary);
  Assert.IsFalse(TFile.ReadAllText(IniPath).ToLower.Contains('password'));
end;

procedure TDesignerDataConnectionTests.Test_Host_SwitchesToTheQueryAndBack;
var
  Source: TDataSource;
  Designer: TVittixReportDesigner;
  Sample: TClientDataSet;
  Host: TDesignerDataHost;
  C: TDesignerDbConnection;
begin
  Source := TDataSource.Create(nil);
  Designer := TVittixReportDesigner.Create(nil);
  Sample := TClientDataSet.Create(nil);
  Host := TDesignerDataHost.Create(Source, Designer);
  try
    Sample.FieldDefs.Add('S', ftInteger);
    Sample.CreateDataSet;
    Source.DataSet := Sample;
    Designer.DataSet := Sample;

    C := TDesignerDbConnection.Create(nil);
    C.Connect(NewSqliteDb, '');
    Host.UseConnection(C);
    Assert.IsTrue(Host.Connected);
    Assert.IsTrue(Source.DataSet <> Sample);
    Assert.AreEqual('Name', Source.DataSet.Fields[0].FieldName);
    // The query's fields win over the names saved in the report.
    Designer.Report.FieldNames.Add('Saved');
    Assert.AreEqual('Name,Qty', string.Join(',', Host.FieldNames));
    Assert.IsTrue(Designer.DataSet = Source.DataSet);

    Host.DropConnection(Sample);
    Assert.IsFalse(Host.Connected);
    Assert.IsTrue(Source.DataSet = Sample);
    Assert.AreEqual('Saved', string.Join(',', Host.FieldNames));
    Assert.AreEqual(0, Designer.Report.FieldNames.IndexOf('Saved'), 'untouched');
    Assert.IsTrue(Designer.DataSet = Sample);
  finally
    Host.Free;
    Sample.Free;
    Designer.Free;
    Source.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TDesignerDataConnectionTests);

end.
