unit Frm.ParameterDeclarations;

{
  Frm.ParameterDeclarations
  =========================
  "Report Parameters" dialog: edit the parameters a report declares (name, type,
  default, caption). The form is built in code and holds no report state; the
  caller loads rows in, reads rows out, and applies them through the designer's
  snapshot command so the change is undoable.

  Validation lives in Frm.ParameterDeclarations.Helpers (pure, unit-tested); the
  dialog only refuses to close while the rows are invalid.
}

interface

uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.Controls,
  Vcl.Dialogs,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Grids,
  Vcl.StdCtrls,
  Frm.ParameterDeclarations.Helpers;

type
  TfrmParameterDeclarations = class(TForm)
  private
    FGrid: TStringGrid;
    FHint: TLabel;
    FBtnAdd: TButton;
    FBtnRemove: TButton;
    FBtnOK: TButton;
    FBtnCancel: TButton;
    procedure AddClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure GridDblClick(Sender: TObject);
    procedure FormCloseQueryHandler(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    procedure LoadRows(const ARows: TParameterRows);
    function Rows: TParameterRows;
  end;

implementation

uses
  Vittix.Report.Model;

const
  COL_NAME = 0;
  COL_TYPE = 1;
  COL_DEFAULT = 2;
  COL_CAPTION = 3;
  COL_CHOICES = 4;

constructor TfrmParameterDeclarations.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := 'Report Parameters';
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  ClientWidth := 560;
  ClientHeight := 364;

  FHint := TLabel.Create(Self);
  FHint.Parent := Self;
  FHint.SetBounds(16, 12, 528, 48);
  FHint.AutoSize := False;
  FHint.WordWrap := True;
  FHint.Caption :=
    'Parameters this report uses as [Param.Name]. The default is used when the ' +
    'application does not supply a value. Double-click a Type cell to change it. Choices ' +
    'is an optional list of allowed values separated by semicolons (e.g. ' +
    'North; South); the preview then offers a drop-down.';

  FGrid := TStringGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.SetBounds(16, 68, 528, 224);
  FGrid.ColCount := 5;
  FGrid.RowCount := 2;
  FGrid.FixedRows := 1;
  FGrid.FixedCols := 0;
  FGrid.Options := FGrid.Options + [goEditing, goColSizing, goTabs] -
    [goRangeSelect];
  FGrid.DefaultRowHeight := 22;
  FGrid.ColWidths[COL_NAME] := 100;
  FGrid.ColWidths[COL_TYPE] := 66;
  FGrid.ColWidths[COL_DEFAULT] := 96;
  FGrid.ColWidths[COL_CAPTION] := 110;
  FGrid.ColWidths[COL_CHOICES] := 136;
  FGrid.Cells[COL_NAME, 0] := 'Name';
  FGrid.Cells[COL_TYPE, 0] := 'Type';
  FGrid.Cells[COL_DEFAULT, 0] := 'Default';
  FGrid.Cells[COL_CAPTION, 0] := 'Caption';
  FGrid.Cells[COL_CHOICES, 0] := 'Choices';
  FGrid.OnDblClick := GridDblClick;
  // The grid is created with row 0 current; a fixed header must never be the
  // editable cell, so start on the first data row.
  FGrid.Row := 1;
  FGrid.Col := COL_NAME;

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := Self;
  FBtnAdd.SetBounds(16, 304, 80, 28);
  FBtnAdd.Caption := '&Add';
  FBtnAdd.OnClick := AddClick;

  FBtnRemove := TButton.Create(Self);
  FBtnRemove.Parent := Self;
  FBtnRemove.SetBounds(104, 304, 80, 28);
  FBtnRemove.Caption := '&Remove';
  FBtnRemove.OnClick := RemoveClick;

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := Self;
  FBtnOK.SetBounds(376, 304, 80, 28);
  FBtnOK.Caption := 'OK';
  FBtnOK.Default := True;
  FBtnOK.ModalResult := mrOk;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := Self;
  FBtnCancel.SetBounds(464, 304, 80, 28);
  FBtnCancel.Caption := 'Cancel';
  FBtnCancel.Cancel := True;
  FBtnCancel.ModalResult := mrCancel;

  OnCloseQuery := FormCloseQueryHandler;
end;

procedure TfrmParameterDeclarations.LoadRows(const ARows: TParameterRows);
var
  I: Integer;
begin
  FGrid.RowCount := Length(ARows) + 1;
  for I := 0 to High(ARows) do
  begin
    FGrid.Cells[COL_NAME, I + 1] := ARows[I].Name;
    FGrid.Cells[COL_TYPE, I + 1] := ARows[I].TypeName;
    FGrid.Cells[COL_DEFAULT, I + 1] := ARows[I].DefaultValue;
    FGrid.Cells[COL_CAPTION, I + 1] := ARows[I].Caption;
    FGrid.Cells[COL_CHOICES, I + 1] := ARows[I].Choices;
  end;
  if FGrid.RowCount < 2 then
    FGrid.RowCount := 2; // keep one blank editable row; blank rows are skipped
end;

function TfrmParameterDeclarations.Rows: TParameterRows;
var
  I, N: Integer;
  R: TParameterRow;
begin
  Result := nil;
  N := 0;
  for I := 1 to FGrid.RowCount - 1 do
  begin
    R.Name := Trim(FGrid.Cells[COL_NAME, I]);
    R.TypeName := Trim(FGrid.Cells[COL_TYPE, I]);
    R.DefaultValue := FGrid.Cells[COL_DEFAULT, I];
    R.Caption := FGrid.Cells[COL_CAPTION, I];
    R.Choices := Trim(FGrid.Cells[COL_CHOICES, I]);
    // A completely blank row is just spare grid space, not a parameter.
    if (R.Name = '') and (R.DefaultValue = '') and (R.Caption = '') and
       (R.Choices = '') then
      Continue;
    if R.TypeName = '' then
      R.TypeName := ReportParameterTypeName(rptString);
    SetLength(Result, N + 1);
    Result[N] := R;
    Inc(N);
  end;
end;

procedure TfrmParameterDeclarations.AddClick(Sender: TObject);
begin
  FGrid.RowCount := FGrid.RowCount + 1;
  FGrid.Cells[COL_TYPE, FGrid.RowCount - 1] := ReportParameterTypeName(rptString);
  FGrid.Row := FGrid.RowCount - 1;
  FGrid.Col := COL_NAME;
  FGrid.SetFocus;
end;

procedure TfrmParameterDeclarations.RemoveClick(Sender: TObject);
var
  I: Integer;
begin
  if FGrid.Row < 1 then Exit;
  if FGrid.RowCount <= 2 then
  begin
    for I := 0 to FGrid.ColCount - 1 do
      FGrid.Cells[I, 1] := '';
    Exit;
  end;
  for I := FGrid.Row to FGrid.RowCount - 2 do
    FGrid.Rows[I].Assign(FGrid.Rows[I + 1]);
  FGrid.RowCount := FGrid.RowCount - 1;
end;

procedure TfrmParameterDeclarations.GridDblClick(Sender: TObject);
var
  T: TReportParameterType;
begin
  if (FGrid.Col <> COL_TYPE) or (FGrid.Row < 1) then Exit;
  if not TryParseReportParameterType(FGrid.Cells[COL_TYPE, FGrid.Row], T) then
    T := rptString
  else if T = High(TReportParameterType) then
    T := Low(TReportParameterType)
  else
    T := Succ(T);
  FGrid.Cells[COL_TYPE, FGrid.Row] := ReportParameterTypeName(T);
end;

procedure TfrmParameterDeclarations.FormCloseQueryHandler(Sender: TObject;
  var CanClose: Boolean);
var
  Msg: string;
begin
  if ModalResult <> mrOk then Exit;
  if not ValidateParameterRows(Rows, Msg) then
  begin
    MessageDlg(Msg, mtWarning, [mbOK], 0);
    CanClose := False;
    ModalResult := mrNone;
  end;
end;

end.
