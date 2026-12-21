unit Frm.ParameterPrompt;

{
  Frm.ParameterPrompt
  ===================
  Dialog shown before the designer's Preview when the report declares
  parameters (parameters slice C): one row per declared parameter, prefilled
  with the value last used this session or else the declared default. OK
  validates every value against its type; the result is the engine's
  Name=Value list. Built in code; the row logic is in
  Frm.ParameterPrompt.Helpers (pure, unit-tested).
}

interface

uses
  System.Classes,
  Vittix.Report.Model;

{ Shows the prompt for AModel's declared parameters. On OK fills AParameters
  (replacing same-named entries) and returns True; Cancel returns False. }
function PromptForParameters(AModel: TReportModel;
  AParameters: TStrings): Boolean;

implementation

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Controls,
  Vcl.Dialogs,
  Vcl.Forms,
  Vcl.StdCtrls,
  Frm.ParameterPrompt.Helpers;

type
  TfrmParameterPrompt = class(TForm)
  private
    FRows: TPromptRows;
    FEdits: TArray<TControl>;
    FScroll: TScrollBox;
    FBtnOK: TButton;
    FBtnCancel: TButton;
    function ReadRows: TPromptRows;
    procedure FormCloseQueryHandler(Sender: TObject; var CanClose: Boolean);
  public
    constructor CreateWithRows(AOwner: TComponent; const ARows: TPromptRows);
    function Rows: TPromptRows;
  end;

var
  GRemembered: TStringList;   // values used earlier this session, by name

const
  ROW_H = 30;
  MAX_VISIBLE_ROWS = 10;

constructor TfrmParameterPrompt.CreateWithRows(AOwner: TComponent;
  const ARows: TPromptRows);
var
  I, Visible: Integer;
  Lbl: TLabel;
  Edit: TEdit;
  Check: TCheckBox;
  Combo: TComboBox;
  C: string;
begin
  inherited CreateNew(AOwner);
  FRows := ARows;
  Caption := 'Report Parameters';
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  ClientWidth := 440;
  Visible := Length(ARows);
  if Visible > MAX_VISIBLE_ROWS then
    Visible := MAX_VISIBLE_ROWS;
  ClientHeight := 16 + Visible * ROW_H + 16 + 28 + 16;

  FScroll := TScrollBox.Create(Self);
  FScroll.Parent := Self;
  FScroll.SetBounds(8, 8, 424, 16 + Visible * ROW_H - 8);
  FScroll.BorderStyle := bsNone;
  FScroll.VertScrollBar.Smooth := True;

  SetLength(FEdits, Length(ARows));
  for I := 0 to High(ARows) do
  begin
    Lbl := TLabel.Create(Self);
    Lbl.Parent := FScroll;
    Lbl.SetBounds(8, 6 + I * ROW_H + 4, 170, 18);
    Lbl.AutoSize := False;
    Lbl.Caption := ARows[I].Caption;
    Lbl.ShowHint := True;
    Lbl.Hint := ARows[I].Name + ' (' + ARows[I].TypeName + ')';

    if SameText(ARows[I].TypeName, 'Boolean') then
    begin
      Check := TCheckBox.Create(Self);
      Check.Parent := FScroll;
      Check.SetBounds(188, 6 + I * ROW_H + 2, 200, 22);
      Check.Caption := '';
      Check.Checked := SameText(ARows[I].Value, 'true');
      FEdits[I] := Check;
    end
    else if Length(ARows[I].Choices) > 0 then
    begin
      Combo := TComboBox.Create(Self);
      Combo.Parent := FScroll;
      Combo.SetBounds(188, 6 + I * ROW_H, 210, 22);
      Combo.Style := csDropDownList;
      for C in ARows[I].Choices do
        Combo.Items.Add(C);
      Combo.ItemIndex := Combo.Items.IndexOf(ARows[I].Value);
      if (Combo.ItemIndex < 0) and (Combo.Items.Count > 0) and
         (ARows[I].Value = '') then
        Combo.ItemIndex := 0;
      FEdits[I] := Combo;
    end
    else
    begin
      Edit := TEdit.Create(Self);
      Edit.Parent := FScroll;
      Edit.SetBounds(188, 6 + I * ROW_H, 210, 22);
      Edit.Text := ARows[I].Value;
      if SameText(ARows[I].TypeName, 'Date') then
        Edit.TextHint := 'yyyy-mm-dd';
      FEdits[I] := Edit;
    end;
  end;

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := Self;
  FBtnOK.SetBounds(ClientWidth - 184, ClientHeight - 44, 80, 28);
  FBtnOK.Caption := 'OK';
  FBtnOK.Default := True;
  FBtnOK.ModalResult := mrOk;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := Self;
  FBtnCancel.SetBounds(ClientWidth - 96, ClientHeight - 44, 80, 28);
  FBtnCancel.Caption := 'Cancel';
  FBtnCancel.Cancel := True;
  FBtnCancel.ModalResult := mrCancel;

  OnCloseQuery := FormCloseQueryHandler;
  if Length(FEdits) > 0 then
    ActiveControl := TWinControl(FEdits[0]);
end;

function TfrmParameterPrompt.ReadRows: TPromptRows;
var
  I: Integer;
begin
  Result := Copy(FRows);
  for I := 0 to High(Result) do
    if FEdits[I] is TCheckBox then
    begin
      if TCheckBox(FEdits[I]).Checked then
        Result[I].Value := 'true'
      else
        Result[I].Value := 'false';
    end
    else if FEdits[I] is TComboBox then
    begin
      if TComboBox(FEdits[I]).ItemIndex >= 0 then
        Result[I].Value := TComboBox(FEdits[I]).Items[TComboBox(FEdits[I]).ItemIndex]
      else
        Result[I].Value := '';
    end
    else
      Result[I].Value := Trim(TEdit(FEdits[I]).Text);
end;

function TfrmParameterPrompt.Rows: TPromptRows;
begin
  Result := ReadRows;
end;

procedure TfrmParameterPrompt.FormCloseQueryHandler(Sender: TObject;
  var CanClose: Boolean);
var
  Msg: string;
  Bad: Integer;
begin
  if ModalResult <> mrOk then Exit;
  if not ValidatePromptRows(ReadRows, Msg, Bad) then
  begin
    CanClose := False;
    MessageDlg(Msg, mtWarning, [mbOK], 0);
    if (Bad >= 0) and (FEdits[Bad] is TWinControl) then
      TWinControl(FEdits[Bad]).SetFocus;
  end;
end;

function PromptForParameters(AModel: TReportModel;
  AParameters: TStrings): Boolean;
var
  Frm: TfrmParameterPrompt;
  R: TPromptRows;
begin
  Result := False;
  R := BuildPromptRows(AModel, GRemembered);
  if Length(R) = 0 then
    Exit(True);   // nothing to ask: not a cancel
  Frm := TfrmParameterPrompt.CreateWithRows(Application, R);
  try
    if Frm.ShowModal = mrOk then
    begin
      R := Frm.Rows;
      RememberPromptRows(R, GRemembered);
      PromptRowsToParameters(R, AParameters);
      Result := True;
    end;
  finally
    Frm.Free;
  end;
end;

initialization
  GRemembered := TStringList.Create;

finalization
  GRemembered.Free;

end.
