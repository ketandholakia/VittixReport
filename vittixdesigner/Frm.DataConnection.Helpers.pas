unit Frm.DataConnection.Helpers;

{
  The designer's database connection, without its dialog: the read-only check
  on the query, the SQLite / Firebird connection, and switching the designer
  between that query and the sample data.
}

interface

uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  FireDAC.Comp.Client,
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

  { One open, read-only query. }
  TDesignerDbConnection = class(TComponent)
  private
    FConnection: TFDConnection;
    FQuery: TFDQuery;
  public
    { Opens the query; raises and stays closed when it cannot. }
    procedure Connect(const ASettings: TDesignerDbSettings;
      const APassword: string);
    function DataSet: TDataSet;
    property Connection: TFDConnection read FConnection;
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
  end;

{ True when ASQL is a single SELECT or WITH query. AMessage says why not. }
function IsReadOnlyQuery(const ASQL: string; out AMessage: string): Boolean;

implementation

function IsReadOnlyQuery(const ASQL: string; out AMessage: string): Boolean;
begin
  AMessage := '';
  Result := False;
end;

procedure TDesignerDbConnection.Connect(const ASettings: TDesignerDbSettings;
  const APassword: string);
begin
end;

function TDesignerDbConnection.DataSet: TDataSet;
begin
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
  FConnection.Free;
  inherited;
end;

procedure TDesignerDataHost.UseConnection(AConnection: TDesignerDbConnection);
begin
  AConnection.Free;
end;

procedure TDesignerDataHost.DropConnection(AFallback: TDataSet);
begin
end;

function TDesignerDataHost.Connected: Boolean;
begin
  Result := False;
end;

end.
