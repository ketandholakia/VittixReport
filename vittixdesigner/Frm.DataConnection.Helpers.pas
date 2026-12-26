unit Frm.DataConnection.Helpers;

{
  The designer's database connection, without its dialog: the read-only check
  on the query, the SQLite / Firebird connection, and switching the designer
  between that query and the sample data.
}

interface

uses
  Classes,
  SysUtils,
  DB,
{$IFDEF FPC}
  SQLDB,
  SQLite3Conn,
  SQLite3Dyn,
  IBConnection,
  IBase60Dyn,
{$ELSE}
  FireDAC.Stan.Intf,
  FireDAC.Stan.Def,
  FireDAC.Stan.Option,
  FireDAC.Stan.Async,
  FireDAC.Phys,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteDef,
  FireDAC.Stan.ExprFuncs,
  FireDAC.Phys.FB,
  FireDAC.Phys.FBDef,
  FireDAC.DApt,
  FireDAC.VCLUI.Wait,
  FireDAC.Comp.Client,
{$ENDIF}
  Vittix.Report.DesignerControl;

type
  EDesignerDbError = class(Exception);

  TDesignerDbKind = (dbSQLite, dbFirebird);

  { What the connection dialog asks for. The password is deliberately not
    here, so it can never be saved with the rest. }
  TDesignerDbSettings = record
    Kind: TDesignerDbKind;
    Database: string;
    SQL: string;
    Server: string;        // Firebird; empty = local
    UserName: string;      // Firebird
    ClientLibrary: string; // Firebird; empty = the default fbclient.dll
  end;

{$IFDEF FPC}
  TDesignerSqlConnection = TSQLConnection;
  TDesignerSqlQuery = TSQLQuery;
{$ELSE}
  TDesignerSqlConnection = TFDConnection;
  TDesignerSqlQuery = TFDQuery;
{$ENDIF}

  { One open, read-only query. }
  TDesignerDbConnection = class(TComponent)
  private
    FConnection: TDesignerSqlConnection;
    FQuery: TDesignerSqlQuery;
    procedure Disconnect;
    procedure OpenConnection(const ASettings: TDesignerDbSettings;
      const APassword: string);
    procedure OpenQuery(const ASQL: string);
  public
    { Opens the query; raises and stays closed when it cannot. }
    procedure Connect(const ASettings: TDesignerDbSettings;
      const APassword: string);
    function DataSet: TDataSet;
    property Connection: TDesignerSqlConnection read FConnection;
  end;

  { Points the designer's data source at a connection or back at other data,
    and owns the connection in use. }
  TDesignerDataHost = class
  private
    FDataSource: TDataSource;
    FDesigner: TVittixReportDesigner;
    FConnection: TDesignerDbConnection;
  public
    constructor Create(ADataSource: TDataSource;
      ADesigner: TVittixReportDesigner);
    destructor Destroy; override;
    { Takes ownership of AConnection and frees the previous one. }
    procedure UseConnection(AConnection: TDesignerDbConnection);
    { Repoints at AFallback (may be nil), then frees the connection. }
    procedure DropConnection(AFallback: TDataSet);
    function Connected: Boolean;
    { The query's fields when connected, else the designer's own list. }
    function FieldNames: TArray<string>;
  end;

{ True when ASQL is a single SELECT or WITH query. AMessage says why not. }
function IsReadOnlyQuery(const ASQL: string; out AMessage: string): Boolean;

implementation

uses
  Generics.Collections;

// The words and statement separators of ASQL, upper-cased, with comments,
// string literals and quoted identifiers removed.
function SqlTokens(const ASQL: string): TArray<string>;
var
  Tokens: TList<string>;
  I, Len, Start: Integer;
  Quote: Char;

  function Next: Char;
  begin
    if I < Len then
      Result := ASQL[I + 1]
    else
      Result := #0;
  end;

begin
  Tokens := TList<string>.Create;
  try
    Len := Length(ASQL);
    I := 1;
    while I <= Len do
    begin
      if (ASQL[I] = '-') and (Next = '-') then
        while (I <= Len) and not CharInSet(ASQL[I], [#10, #13]) do
          Inc(I)
      else if (ASQL[I] = '/') and (Next = '*') then
      begin
        Inc(I, 2);
        while (I <= Len) and not ((ASQL[I] = '*') and (Next = '/')) do
          Inc(I);
        Inc(I, 2);
      end
      else if CharInSet(ASQL[I], ['''', '"', '`', '[']) then
      begin
        if ASQL[I] = '[' then
          Quote := ']'
        else
          Quote := ASQL[I];
        Inc(I);
        // A doubled quote simply starts the next literal.
        while (I <= Len) and (ASQL[I] <> Quote) do
          Inc(I);
        Inc(I);
        Tokens.Add('?');
      end
      else if CharInSet(ASQL[I], ['A'..'Z', 'a'..'z', '_']) then
      begin
        Start := I;
        while (I <= Len) and
              CharInSet(ASQL[I], ['A'..'Z', 'a'..'z', '_', '$', '0'..'9']) do
          Inc(I);
        Tokens.Add(UpperCase(Copy(ASQL, Start, I - Start)));
      end
      else
      begin
        if ASQL[I] > ' ' then
          Tokens.Add(ASQL[I]);
        Inc(I);
      end;
    end;
    Result := Tokens.ToArray;
  finally
    Tokens.Free;
  end;
end;

function IsReadOnlyQuery(const ASQL: string; out AMessage: string): Boolean;
var
  Tokens: TArray<string>;
  I: Integer;
  Ended: Boolean;
begin
  AMessage := '';
  Tokens := SqlTokens(ASQL);
  if Length(Tokens) = 0 then
    AMessage := 'Enter a query.'
  else if (Tokens[0] <> 'SELECT') and (Tokens[0] <> 'WITH') then
    AMessage := 'Only a SELECT query (or WITH ... SELECT) can be used.'
  else
  begin
    Ended := False;
    for I := 1 to High(Tokens) do
    begin
      if Tokens[I] = ';' then
        Ended := True
      else if Ended then
        AMessage := 'Enter one statement only.'
      // WITH can also lead into a statement that writes.
      else if (Tokens[0] = 'WITH') and
              ((Tokens[I] = 'INSERT') or (Tokens[I] = 'UPDATE') or
               (Tokens[I] = 'DELETE') or (Tokens[I] = 'MERGE') or
               ((Tokens[I] = 'REPLACE') and (I < High(Tokens)) and
                (Tokens[I + 1] = 'INTO'))) then
        AMessage := 'A query that changes data cannot be used.';
      if AMessage <> '' then
        Break;
    end;
  end;
  Result := AMessage = '';
end;

{$IFDEF FPC}
var
  // Loaded once and kept: every later connection uses the same library.
  FirebirdLoaded: Boolean;

procedure UseFirebirdClient(const ALibrary: string);
begin
  if FirebirdLoaded or (ALibrary = '') then
    Exit;
  InitialiseIBase60(UTF8Encode(ALibrary));
  FirebirdLoaded := True;
end;

procedure TDesignerDbConnection.OpenConnection(
  const ASettings: TDesignerDbSettings; const APassword: string);
var
  Sqlite: TSQLite3Connection;
  Firebird: TIBConnection;
begin
  case ASettings.Kind of
    dbSQLite:
      begin
        // Windows 10 and later include SQLite under this name.
        if not FileExists(ExtractFilePath(ParamStr(0)) + 'sqlite3.dll') then
          SQLiteDefaultLibrary := 'winsqlite3.dll';
        Sqlite := TSQLite3Connection.Create(Self);
        FConnection := Sqlite;
        Sqlite.OpenFlags := [sofReadOnly];
      end;
    dbFirebird:
      begin
        UseFirebirdClient(Trim(ASettings.ClientLibrary));
        Firebird := TIBConnection.Create(Self);
        FConnection := Firebird;
        Firebird.HostName := UTF8Encode(ASettings.Server);
        Firebird.UserName := UTF8Encode(ASettings.UserName);
        Firebird.Password := UTF8Encode(APassword);
      end;
  end;
  FConnection.LoginPrompt := False;
  FConnection.CharSet := 'UTF8';
  FConnection.DatabaseName := UTF8Encode(ASettings.Database);
  FConnection.Transaction := TSQLTransaction.Create(FConnection);
  if ASettings.Kind = dbFirebird then
    FConnection.Transaction.Params.Add('isc_tpb_read');
  FConnection.Connected := True;
end;

procedure TDesignerDbConnection.OpenQuery(const ASQL: string);
begin
  FQuery := TSQLQuery.Create(Self);
  FQuery.Database := FConnection;
  FQuery.Transaction := FConnection.Transaction;
  // The text is run as typed: no parameter substitution.
  FQuery.ParamCheck := False;
  FQuery.ParseSQL := False;
  FQuery.ReadOnly := True;
  FQuery.PacketRecords := -1;
  FQuery.SQL.Text := UTF8Encode(ASQL);
  FQuery.Open;
end;
{$ELSE}
var
  // FireDAC expects one driver link per driver, so it outlives the connections.
  FirebirdLink: TFDPhysFBDriverLink;

procedure UseFirebirdClient(const ALibrary: string);
begin
  if not Assigned(FirebirdLink) then
  begin
    if ALibrary = '' then
      Exit;
    FirebirdLink := TFDPhysFBDriverLink.Create(nil);
  end;
  if SameText(FirebirdLink.VendorLib, ALibrary) then
    Exit;
  FirebirdLink.Release;
  FirebirdLink.VendorLib := ALibrary;
end;

procedure TDesignerDbConnection.OpenConnection(
  const ASettings: TDesignerDbSettings; const APassword: string);
begin
  FConnection := TFDConnection.Create(Self);
  FConnection.LoginPrompt := False;
  FConnection.ResourceOptions.SilentMode := True;
  case ASettings.Kind of
    dbSQLite:
      begin
        FConnection.Params.Add('DriverID=SQLite');
        FConnection.Params.Add('Database=' + ASettings.Database);
        FConnection.Params.Add('OpenMode=ReadOnly');
        // Do not lock other programs out of the file.
        FConnection.Params.Add('LockingMode=Normal');
      end;
    dbFirebird:
      begin
        UseFirebirdClient(Trim(ASettings.ClientLibrary));
        FConnection.Params.Add('DriverID=FB');
        FConnection.Params.Add('Database=' + ASettings.Database);
        if Trim(ASettings.Server) <> '' then
        begin
          FConnection.Params.Add('Protocol=TCPIP');
          FConnection.Params.Add('Server=' + ASettings.Server);
        end;
        FConnection.Params.Add('User_Name=' + ASettings.UserName);
        FConnection.Params.Values['Password'] := APassword;
        FConnection.Params.Add('CharacterSet=UTF8');
        FConnection.TxOptions.ReadOnly := True;
      end;
  end;
  FConnection.UpdateOptions.ReadOnly := True;
  FConnection.Connected := True;
end;

procedure TDesignerDbConnection.OpenQuery(const ASQL: string);
begin
  FQuery := TFDQuery.Create(Self);
  FQuery.Connection := FConnection;
  // The text is run as typed: no macro or parameter substitution.
  FQuery.ResourceOptions.MacroCreate := False;
  FQuery.ResourceOptions.MacroExpand := False;
  FQuery.ResourceOptions.ParamCreate := False;
  FQuery.FetchOptions.Mode := fmAll;
  FQuery.SQL.Text := ASQL;
  FQuery.Open;
end;
{$ENDIF}

procedure TDesignerDbConnection.Disconnect;
begin
  FreeAndNil(FQuery);
  FreeAndNil(FConnection);
end;

procedure TDesignerDbConnection.Connect(const ASettings: TDesignerDbSettings;
  const APassword: string);
var
  Reason: string;
begin
  Disconnect;
  if not IsReadOnlyQuery(ASettings.SQL, Reason) then
    raise EDesignerDbError.Create(Reason);
  if Trim(ASettings.Database) = '' then
    raise EDesignerDbError.Create('Choose a database.');
  // Only SQLite is checked here: a Firebird path may be the server's.
  if (ASettings.Kind = dbSQLite) and not FileExists(ASettings.Database) then
    raise EDesignerDbError.CreateFmt('Database file not found: %s',
      [ASettings.Database]);

  try
    OpenConnection(ASettings, APassword);
    OpenQuery(ASettings.SQL);
  except
    Disconnect;
    raise;
  end;
end;

function TDesignerDbConnection.DataSet: TDataSet;
begin
  if Assigned(FQuery) and FQuery.Active then
    Result := FQuery
  else
    Result := nil;
end;

constructor TDesignerDataHost.Create(ADataSource: TDataSource;
  ADesigner: TVittixReportDesigner);
begin
  inherited Create;
  FDataSource := ADataSource;
  FDesigner := ADesigner;
end;

destructor TDesignerDataHost.Destroy;
begin
  DropConnection(nil);
  inherited;
end;

procedure TDesignerDataHost.UseConnection(AConnection: TDesignerDbConnection);
var
  Previous: TDesignerDbConnection;
begin
  Previous := FConnection;
  FConnection := AConnection;
  FDataSource.DataSet := AConnection.DataSet;
  FDesigner.DataSet := AConnection.DataSet;
  if Previous <> AConnection then
    Previous.Free;
end;

procedure TDesignerDataHost.DropConnection(AFallback: TDataSet);
begin
  if not Assigned(FConnection) then
    Exit;
  FDataSource.DataSet := AFallback;
  FDesigner.DataSet := AFallback;
  FreeAndNil(FConnection);
end;

function TDesignerDataHost.FieldNames: TArray<string>;
var
  I: Integer;
begin
  if not Assigned(FConnection) then
    Exit(FDesigner.GetFieldNames);
  SetLength(Result, FConnection.DataSet.FieldCount);
  for I := 0 to High(Result) do
    Result[I] := FConnection.DataSet.Fields[I].FieldName;
end;

function TDesignerDataHost.Connected: Boolean;
begin
  Result := Assigned(FConnection);
end;

{$IFNDEF FPC}
initialization

finalization
  FirebirdLink.Free;
{$ENDIF}

end.
