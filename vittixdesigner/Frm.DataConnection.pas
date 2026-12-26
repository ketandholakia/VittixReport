unit Frm.DataConnection;

{
  Report > Data Connection: asks for a SQLite or Firebird database and one
  query. The connecting itself is in Frm.DataConnection.Helpers.
}

interface

uses
  SysUtils,
  Classes,
  Controls,
  Forms,
  Dialogs,
  StdCtrls,
  Frm.DataConnection.Helpers;

type
  TfrmDataConnection = class(TForm)
    lblType: TLabel;
    cboType: TComboBox;
    lblDatabase: TLabel;
    edtDatabase: TEdit;
    btnBrowse: TButton;
    lblServer: TLabel;
    edtServer: TEdit;
    lblUser: TLabel;
    edtUser: TEdit;
    lblPassword: TLabel;
    edtPassword: TEdit;
    lblClient: TLabel;
    edtClient: TEdit;
    btnClient: TButton;
    lblSQL: TLabel;
    mmoSQL: TMemo;
    btnTest: TButton;
    btnOK: TButton;
    btnCancel: TButton;
    dlgOpen: TOpenDialog;
    procedure cboTypeChange(Sender: TObject);
    procedure btnBrowseClick(Sender: TObject);
    procedure btnClientClick(Sender: TObject);
    procedure btnTestClick(Sender: TObject);
    procedure btnOKClick(Sender: TObject);
  private
    FConnection: TDesignerDbConnection;
    function OpenConnection: TDesignerDbConnection;
  public
    destructor Destroy; override;
    procedure LoadSettings(const ASettings: TDesignerDbSettings;
      const APassword: string);
    function Settings: TDesignerDbSettings;
    function Password: string;
    { The connection opened by OK. The caller owns it from here on. }
    function TakeConnection: TDesignerDbConnection;
  end;

implementation

{$IFDEF FPC}
{$R *.lfm}
{$ELSE}
{$R *.dfm}
{$ENDIF}

destructor TfrmDataConnection.Destroy;
begin
  FConnection.Free;
  inherited;
end;

procedure TfrmDataConnection.LoadSettings(const ASettings: TDesignerDbSettings;
  const APassword: string);
begin
  cboType.ItemIndex := Ord(ASettings.Kind);
  edtDatabase.Text := ASettings.Database;
  edtServer.Text := ASettings.Server;
  edtUser.Text := ASettings.UserName;
  edtPassword.Text := APassword;
  edtClient.Text := ASettings.ClientLibrary;
  mmoSQL.Text := ASettings.SQL;
  cboTypeChange(nil);
end;

function TfrmDataConnection.Settings: TDesignerDbSettings;
begin
  Result := Default(TDesignerDbSettings);
  if cboType.ItemIndex = Ord(dbFirebird) then
    Result.Kind := dbFirebird;
  Result.Database := Trim(edtDatabase.Text);
  Result.Server := Trim(edtServer.Text);
  Result.UserName := Trim(edtUser.Text);
  Result.ClientLibrary := Trim(edtClient.Text);
  Result.SQL := mmoSQL.Text;
end;

function TfrmDataConnection.Password: string;
begin
  Result := edtPassword.Text;
end;

function TfrmDataConnection.TakeConnection: TDesignerDbConnection;
begin
  Result := FConnection;
  FConnection := nil;
end;

procedure TfrmDataConnection.cboTypeChange(Sender: TObject);
var
  Firebird: Boolean;
begin
  Firebird := cboType.ItemIndex = Ord(dbFirebird);
  lblServer.Enabled := Firebird;
  edtServer.Enabled := Firebird;
  lblUser.Enabled := Firebird;
  edtUser.Enabled := Firebird;
  lblPassword.Enabled := Firebird;
  edtPassword.Enabled := Firebird;
  lblClient.Enabled := Firebird;
  edtClient.Enabled := Firebird;
  btnClient.Enabled := Firebird;
end;

procedure TfrmDataConnection.btnBrowseClick(Sender: TObject);
begin
  if cboType.ItemIndex = Ord(dbFirebird) then
    dlgOpen.Filter := 'Firebird databases (*.fdb;*.gdb)|*.fdb;*.gdb|All files (*.*)|*.*'
  else
    dlgOpen.Filter := 'SQLite databases (*.db;*.sqlite;*.sqlite3)|*.db;*.sqlite;*.sqlite3|All files (*.*)|*.*';
  if dlgOpen.Execute then
    edtDatabase.Text := dlgOpen.FileName;
end;

procedure TfrmDataConnection.btnClientClick(Sender: TObject);
begin
  dlgOpen.Filter := 'Firebird client library (*.dll)|*.dll|All files (*.*)|*.*';
  if dlgOpen.Execute then
    edtClient.Text := dlgOpen.FileName;
end;

// nil, after telling the user why, when the query cannot be opened.
function TfrmDataConnection.OpenConnection: TDesignerDbConnection;
begin
  Result := TDesignerDbConnection.Create(nil);
  Screen.Cursor := crHourGlass;
  try
    try
      Result.Connect(Settings, Password);
    except
      on E: Exception do
      begin
        FreeAndNil(Result);
        Screen.Cursor := crDefault;
        MessageDlg(E.Message, mtError, [mbOK], 0);
      end;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TfrmDataConnection.btnTestClick(Sender: TObject);
var
  Connection: TDesignerDbConnection;
begin
  Connection := OpenConnection;
  if not Assigned(Connection) then
    Exit;
  try
    MessageDlg(Format('Connected. %d rows, %d fields.',
      [Connection.DataSet.RecordCount, Connection.DataSet.FieldCount]),
      mtInformation, [mbOK], 0);
  finally
    Connection.Free;
  end;
end;

procedure TfrmDataConnection.btnOKClick(Sender: TObject);
begin
  FreeAndNil(FConnection);
  FConnection := OpenConnection;
  if Assigned(FConnection) then
    ModalResult := mrOk;
end;

end.
