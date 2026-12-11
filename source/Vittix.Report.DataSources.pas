unit Vittix.Report.DataSources;

interface

uses
  System.SysUtils,
  Data.DB;

type
  EReportDataSourceError = class(Exception);

  IReportDataSource = interface
    ['{C9CDB1B8-0A09-4E53-98A9-3B8AA850BEA5}']
    procedure First;
    procedure Next;
    function EOF: Boolean;
    function Active: Boolean;
    function FieldExists(const AFieldName: string): Boolean;
    function FieldAsString(const AFieldName: string): string;
    function RecordCount: Integer;
  end;

  TCustomReportDataSource = class(TInterfacedObject, IReportDataSource)
  public
    procedure First; virtual; abstract;
    procedure Next; virtual; abstract;
    function EOF: Boolean; virtual; abstract;
    function Active: Boolean; virtual; abstract;
    function FieldExists(const AFieldName: string): Boolean; virtual; abstract;
    function FieldAsString(const AFieldName: string): string; virtual; abstract;
    function RecordCount: Integer; virtual; abstract;
  end;

  TDataSetReportDataSource = class(TCustomReportDataSource)
  private
    FDataSet: TDataSet;
  public
    constructor Create(ADataSet: TDataSet);
    procedure First; override;
    procedure Next; override;
    function EOF: Boolean; override;
    function Active: Boolean; override;
    function FieldExists(const AFieldName: string): Boolean; override;
    function FieldAsString(const AFieldName: string): string; override;
    function RecordCount: Integer; override;

    property DataSet: TDataSet read FDataSet;
  end;

  { Scaffolds: JSON, CSV and REST have no provider logic yet. They follow the
    same contract as an inactive TDataSetReportDataSource - Active=False,
    EOF=True, RecordCount=0, FieldExists=False, FieldAsString='', First/Next do
    nothing - so wiring one up yields an empty report instead of an exception.
    A real provider overrides all members. }
  TJsonReportDataSource = class(TCustomReportDataSource)
  public
    procedure First; override;
    procedure Next; override;
    function EOF: Boolean; override;
    function Active: Boolean; override;
    function FieldExists(const AFieldName: string): Boolean; override;
    function FieldAsString(const AFieldName: string): string; override;
    function RecordCount: Integer; override;
  end;

  TCsvReportDataSource = class(TCustomReportDataSource)
  public
    procedure First; override;
    procedure Next; override;
    function EOF: Boolean; override;
    function Active: Boolean; override;
    function FieldExists(const AFieldName: string): Boolean; override;
    function FieldAsString(const AFieldName: string): string; override;
    function RecordCount: Integer; override;
  end;

  TRestReportDataSource = class(TCustomReportDataSource)
  public
    procedure First; override;
    procedure Next; override;
    function EOF: Boolean; override;
    function Active: Boolean; override;
    function FieldExists(const AFieldName: string): Boolean; override;
    function FieldAsString(const AFieldName: string): string; override;
    function RecordCount: Integer; override;
  end;

implementation

constructor TDataSetReportDataSource.Create(ADataSet: TDataSet);
begin
  inherited Create;
  FDataSet := ADataSet;
end;

procedure TDataSetReportDataSource.First;
begin
  if Assigned(FDataSet) and FDataSet.Active then
    FDataSet.First;
end;

procedure TDataSetReportDataSource.Next;
begin
  if Assigned(FDataSet) and FDataSet.Active then
    FDataSet.Next;
end;

function TDataSetReportDataSource.EOF: Boolean;
begin
  Result := not Assigned(FDataSet) or not FDataSet.Active or FDataSet.Eof;
end;

function TDataSetReportDataSource.Active: Boolean;
begin
  Result := Assigned(FDataSet) and FDataSet.Active;
end;

function TDataSetReportDataSource.FieldExists(const AFieldName: string): Boolean;
begin
  Result := Assigned(FDataSet) and Assigned(FDataSet.FindField(AFieldName));
end;

function TDataSetReportDataSource.FieldAsString(const AFieldName: string): string;
var
  Field: TField;
begin
  Result := '';
  if not Assigned(FDataSet) or not FDataSet.Active then
    Exit;

  Field := FDataSet.FindField(AFieldName);
  if Assigned(Field) then
    Result := Field.AsString;
end;

function TDataSetReportDataSource.RecordCount: Integer;
begin
  if not Assigned(FDataSet) or not FDataSet.Active then
    Exit(0);
  try
    Result := FDataSet.RecordCount;
  except
    Result := 0;
  end;
end;

procedure TJsonReportDataSource.First;
begin
  // Scaffold: no provider, so there is nothing to move through.
end;

procedure TJsonReportDataSource.Next;
begin
  // Scaffold: no provider, so there is nothing to move through.
end;

function TJsonReportDataSource.EOF: Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := True;
end;

function TJsonReportDataSource.Active: Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := False;
end;

function TJsonReportDataSource.FieldExists(const AFieldName: string): Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := False;
end;

function TJsonReportDataSource.FieldAsString(const AFieldName: string): string;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := '';
end;

function TJsonReportDataSource.RecordCount: Integer;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := 0;
end;

procedure TCsvReportDataSource.First;
begin
  // Scaffold: no provider, so there is nothing to move through.
end;

procedure TCsvReportDataSource.Next;
begin
  // Scaffold: no provider, so there is nothing to move through.
end;

function TCsvReportDataSource.EOF: Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := True;
end;

function TCsvReportDataSource.Active: Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := False;
end;

function TCsvReportDataSource.FieldExists(const AFieldName: string): Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := False;
end;

function TCsvReportDataSource.FieldAsString(const AFieldName: string): string;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := '';
end;

function TCsvReportDataSource.RecordCount: Integer;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := 0;
end;

procedure TRestReportDataSource.First;
begin
  // Scaffold: no provider, so there is nothing to move through.
end;

procedure TRestReportDataSource.Next;
begin
  // Scaffold: no provider, so there is nothing to move through.
end;

function TRestReportDataSource.EOF: Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := True;
end;

function TRestReportDataSource.Active: Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := False;
end;

function TRestReportDataSource.FieldExists(const AFieldName: string): Boolean;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := False;
end;

function TRestReportDataSource.FieldAsString(const AFieldName: string): string;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := '';
end;

function TRestReportDataSource.RecordCount: Integer;
begin
  // Scaffold: no provider, so the source is inert (see TDataSetReportDataSource).
  Result := 0;
end;

end.
