unit Frm.StyleRules;

{
  Frm.StyleRules
  ==============
  "Style Rules" dialog: edit the ordered conditional style rules of one text
  object. Each rule has a condition, an optional named style, optional font /
  background / border colours and bold / italic; every rule whose condition is true applies in
  list order and a later rule overrides an earlier one.

  The form is built in code and holds no report state; the caller loads rows
  in, reads rows out and applies them through an undoable command. Validation
  and warnings live in Frm.StyleRules.Helpers (pure, unit-tested).

  Double-click: Condition opens the caller's expression editor, Style offers the
  defined styles, a colour cell opens the colour picker, Bold / Italic steps
  through empty, On and Off.
}

interface

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
  Classes,
  SysUtils,
  Types,
{$IFNDEF FPC}
  System.UITypes,
{$ENDIF}
  Controls,
  Dialogs,
  ExtCtrls,
  Forms,
  Graphics,
  Grids,
  Menus,
  StdCtrls,
  Vittix.Report.Context,
  Vittix.Report.Expression.Mode,
  Frm.Styles.Helpers,
  Frm.StyleRules.Helpers;

type
  { Opens the expression editor for a condition; returns False when cancelled. }
{$IFDEF FPC}
  TEditConditionFunc = function(const ACurrent: string;
    out ANew: string): Boolean of object;
{$ELSE}
  TEditConditionFunc = reference to function(const ACurrent: string;
    out ANew: string): Boolean;
{$ENDIF}

  TfrmStyleRules = class(TForm)
  private
    FGrid: TStringGrid;
    FHint: TLabel;
    FBtnAdd: TButton;
    FBtnRemove: TButton;
    FBtnUp: TButton;
    FBtnDown: TButton;
    FBtnClear: TButton;
    FBtnOK: TButton;
    FBtnCancel: TButton;
    FStyles: TArray<TReportStyleDef>;
    FMode: TReportExpressionMode;
    FEditCondition: TEditConditionFunc;
    procedure AddClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure DownClick(Sender: TObject);
    procedure ClearClick(Sender: TObject);
    procedure GridDblClick(Sender: TObject);
    procedure GridDrawCell(Sender: TObject; ACol, ARow: Integer; Rect: TRect;
      State: TGridDrawState);
    procedure StylePicked(Sender: TObject);
    procedure MoveCurrent(ADelta: Integer);
    procedure FormCloseQueryHandler(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    procedure Setup(const AStyles: TArray<TReportStyleDef>;
      AMode: TReportExpressionMode; const AEditCondition: TEditConditionFunc);
    procedure LoadRows(const ARows: TRuleRows);
    function Rows: TRuleRows;
  end;

implementation

const
  COL_COND = 0;
  COL_STYLE = 1;
  COL_FONT = 2;
  COL_BACK = 3;
  COL_BORDER = 4;
  COL_BOLD = 5;
  COL_ITALIC = 6;
  COL_UNDERLINE = 7;
  COL_STRIKEOUT = 8;
  COL_SIZE = 9;

constructor TfrmStyleRules.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := 'Style Rules';
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  ClientWidth := 906;
  ClientHeight := 372;
  FMode := emLegacy;

  FHint := TLabel.Create(Self);
  FHint.Parent := Self;
  FHint.SetBounds(16, 12, 874, 48);
  FHint.AutoSize := False;
  FHint.WordWrap := True;
  FHint.Caption :=
    'Rules apply top to bottom: every rule whose condition is true applies, ' +
    'and a later rule overrides an earlier one for anything both set. ' +
    'Double-click Condition to edit it, Style to pick a named style, a ' +
    'colour cell to pick a colour, or Bold, Italic, Underline or Strikeout ' +
    'to switch it; type the Size in points. An empty cell is left unchanged.';

  FGrid := TStringGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.SetBounds(16, 68, 874, 224);
  FGrid.ColCount := 10;
  FGrid.RowCount := 2;
  FGrid.FixedRows := 1;
  FGrid.FixedCols := 0;
  FGrid.Options := FGrid.Options + [goEditing, goColSizing, goTabs] -
    [goRangeSelect];
  FGrid.DefaultRowHeight := 22;
  FGrid.ColWidths[COL_COND] := 190;
  FGrid.ColWidths[COL_STYLE] := 100;
  FGrid.ColWidths[COL_FONT] := 96;
  FGrid.ColWidths[COL_BACK] := 96;
  FGrid.ColWidths[COL_BORDER] := 96;
  FGrid.ColWidths[COL_BOLD] := 56;
  FGrid.ColWidths[COL_ITALIC] := 56;
  FGrid.ColWidths[COL_UNDERLINE] := 62;
  FGrid.ColWidths[COL_STRIKEOUT] := 62;
  FGrid.ColWidths[COL_SIZE] := 40;
  FGrid.Cells[COL_COND, 0] := 'Condition';
  FGrid.Cells[COL_STYLE, 0] := 'Style';
  FGrid.Cells[COL_FONT, 0] := 'Font colour';
  FGrid.Cells[COL_BACK, 0] := 'Background';
  FGrid.Cells[COL_BORDER, 0] := 'Border colour';
  FGrid.Cells[COL_BOLD, 0] := 'Bold';
  FGrid.Cells[COL_ITALIC, 0] := 'Italic';
  FGrid.Cells[COL_UNDERLINE, 0] := 'Underline';
  FGrid.Cells[COL_STRIKEOUT, 0] := 'Strikeout';
  FGrid.Cells[COL_SIZE, 0] := 'Size';
  FGrid.OnDblClick := GridDblClick;
  FGrid.OnDrawCell := GridDrawCell;
  FGrid.Row := 1;
  FGrid.Col := COL_COND;

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := Self;
  FBtnAdd.SetBounds(16, 304, 72, 28);
  FBtnAdd.Caption := '&Add';
  FBtnAdd.OnClick := AddClick;

  FBtnRemove := TButton.Create(Self);
  FBtnRemove.Parent := Self;
  FBtnRemove.SetBounds(96, 304, 72, 28);
  FBtnRemove.Caption := '&Remove';
  FBtnRemove.OnClick := RemoveClick;

  FBtnUp := TButton.Create(Self);
  FBtnUp.Parent := Self;
  FBtnUp.SetBounds(176, 304, 72, 28);
  FBtnUp.Caption := 'Move &Up';
  FBtnUp.OnClick := UpClick;

  FBtnDown := TButton.Create(Self);
  FBtnDown.Parent := Self;
  FBtnDown.SetBounds(256, 304, 80, 28);
  FBtnDown.Caption := 'Move &Down';
  FBtnDown.OnClick := DownClick;

  FBtnClear := TButton.Create(Self);
  FBtnClear.Parent := Self;
  FBtnClear.SetBounds(344, 304, 96, 28);
  FBtnClear.Caption := 'Clear &cell';
  FBtnClear.OnClick := ClearClick;

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := Self;
  FBtnOK.SetBounds(722, 332, 80, 28);
  FBtnOK.Caption := 'OK';
  FBtnOK.Default := True;
  FBtnOK.ModalResult := mrOk;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := Self;
  FBtnCancel.SetBounds(810, 332, 80, 28);
  FBtnCancel.Caption := 'Cancel';
  FBtnCancel.Cancel := True;
  FBtnCancel.ModalResult := mrCancel;

  OnCloseQuery := FormCloseQueryHandler;
end;

procedure TfrmStyleRules.Setup(const AStyles: TArray<TReportStyleDef>;
  AMode: TReportExpressionMode; const AEditCondition: TEditConditionFunc);
begin
  FStyles := AStyles;
  FMode := AMode;
  FEditCondition := AEditCondition;
end;

procedure TfrmStyleRules.LoadRows(const ARows: TRuleRows);
var
  I: Integer;
begin
  FGrid.RowCount := Length(ARows) + 1;
  for I := 0 to High(ARows) do
  begin
    FGrid.Cells[COL_COND, I + 1] := ARows[I].Condition;
    FGrid.Cells[COL_STYLE, I + 1] := ARows[I].StyleName;
    FGrid.Cells[COL_FONT, I + 1] := ARows[I].FontColor;
    FGrid.Cells[COL_BACK, I + 1] := ARows[I].Background;
    FGrid.Cells[COL_BORDER, I + 1] := ARows[I].BorderColor;
    FGrid.Cells[COL_BOLD, I + 1] := ARows[I].Bold;
    FGrid.Cells[COL_ITALIC, I + 1] := ARows[I].Italic;
    FGrid.Cells[COL_UNDERLINE, I + 1] := ARows[I].Underline;
    FGrid.Cells[COL_STRIKEOUT, I + 1] := ARows[I].StrikeOut;
    FGrid.Cells[COL_SIZE, I + 1] := ARows[I].FontSize;
  end;
  if FGrid.RowCount < 2 then
    FGrid.RowCount := 2; // keep one blank editable row; blank rows are skipped
end;

function TfrmStyleRules.Rows: TRuleRows;
var
  I, N: Integer;
  R: TRuleRow;
begin
  Result := nil;
  N := 0;
  for I := 1 to FGrid.RowCount - 1 do
  begin
    R.Condition := Trim(FGrid.Cells[COL_COND, I]);
    R.StyleName := Trim(FGrid.Cells[COL_STYLE, I]);
    R.FontColor := Trim(FGrid.Cells[COL_FONT, I]);
    R.Background := Trim(FGrid.Cells[COL_BACK, I]);
    R.BorderColor := Trim(FGrid.Cells[COL_BORDER, I]);
    R.Bold := Trim(FGrid.Cells[COL_BOLD, I]);
    R.Italic := Trim(FGrid.Cells[COL_ITALIC, I]);
    R.Underline := Trim(FGrid.Cells[COL_UNDERLINE, I]);
    R.StrikeOut := Trim(FGrid.Cells[COL_STRIKEOUT, I]);
    R.FontSize := Trim(FGrid.Cells[COL_SIZE, I]);
    // A completely blank row is just spare grid space, not a rule.
    if (R.Condition = '') and (R.StyleName = '') and (R.FontColor = '') and
       (R.Background = '') and (R.BorderColor = '') and (R.Bold = '') and
       (R.Italic = '') and (R.Underline = '') and (R.StrikeOut = '') and
       (R.FontSize = '') then
      Continue;
    SetLength(Result, N + 1);
    Result[N] := R;
    Inc(N);
  end;
end;

procedure TfrmStyleRules.AddClick(Sender: TObject);
begin
  FGrid.RowCount := FGrid.RowCount + 1;
  FGrid.Row := FGrid.RowCount - 1;
  FGrid.Col := COL_COND;
  FGrid.SetFocus;
end;

procedure TfrmStyleRules.RemoveClick(Sender: TObject);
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

procedure TfrmStyleRules.MoveCurrent(ADelta: Integer);
var
  Tmp: TStringList;
  Target: Integer;
begin
  Target := FGrid.Row + ADelta;
  if (FGrid.Row < 1) or (Target < 1) or (Target > FGrid.RowCount - 1) then Exit;
  Tmp := TStringList.Create;
  try
    Tmp.Assign(FGrid.Rows[FGrid.Row]);
    FGrid.Rows[FGrid.Row].Assign(FGrid.Rows[Target]);
    FGrid.Rows[Target].Assign(Tmp);
  finally
    Tmp.Free;
  end;
  FGrid.Row := Target;
end;

procedure TfrmStyleRules.UpClick(Sender: TObject);
begin
  MoveCurrent(-1);
end;

procedure TfrmStyleRules.DownClick(Sender: TObject);
begin
  MoveCurrent(1);
end;

procedure TfrmStyleRules.ClearClick(Sender: TObject);
begin
  if (FGrid.Row >= 1) and (FGrid.Col > COL_COND) then
    FGrid.Cells[FGrid.Col, FGrid.Row] := '';
end;

procedure TfrmStyleRules.StylePicked(Sender: TObject);
begin
  if FGrid.Row < 1 then Exit;
  // Tag 0 is "(none)"; others index FStyles (1-based).
  if TMenuItem(Sender).Tag = 0 then
    FGrid.Cells[COL_STYLE, FGrid.Row] := ''
  else
    FGrid.Cells[COL_STYLE, FGrid.Row] := FStyles[TMenuItem(Sender).Tag - 1].Name;
end;

procedure TfrmStyleRules.GridDblClick(Sender: TObject);
var
  Dlg: TColorDialog;
  C: TColor;
  NewText: string;
  Menu: TPopupMenu;
  Item: TMenuItem;
  I: Integer;
  P: TPoint;
begin
  if FGrid.Row < 1 then Exit;
  case FGrid.Col of
    COL_COND:
      if Assigned(FEditCondition) and
         FEditCondition(FGrid.Cells[COL_COND, FGrid.Row], NewText) then
        FGrid.Cells[COL_COND, FGrid.Row] := NewText;
    COL_STYLE:
      begin
        Menu := TPopupMenu.Create(Self);
        try
          Item := TMenuItem.Create(Menu);
          Item.Caption := '(none)';
          Item.Tag := 0;
          Item.OnClick := StylePicked;
          Menu.Items.Add(Item);
          for I := 0 to High(FStyles) do
          begin
            Item := TMenuItem.Create(Menu);
            Item.Caption := FStyles[I].Name;
            Item.Tag := I + 1;
            Item.OnClick := StylePicked;
            Menu.Items.Add(Item);
          end;
          P := FGrid.ClientToScreen(Point(0, 0));
          GetCursorPos(P);
          Menu.Popup(P.X, P.Y);
          Application.ProcessMessages; // let the click handler run before Free
        finally
          Menu.Free;
        end;
      end;
    COL_SIZE: ; // typed, not picked
    COL_BOLD, COL_ITALIC, COL_UNDERLINE, COL_STRIKEOUT:
      FGrid.Cells[FGrid.Col, FGrid.Row] :=
        NextStyleFlagText(FGrid.Cells[FGrid.Col, FGrid.Row]);
  else
    Dlg := TColorDialog.Create(Self);
    try
      if TryStyleTextToColor(FGrid.Cells[FGrid.Col, FGrid.Row], C) and
         (C <> clNone) then
        Dlg.Color := C;
      if Dlg.Execute then
        FGrid.Cells[FGrid.Col, FGrid.Row] := ColorToStyleText(Dlg.Color);
    finally
      Dlg.Free;
    end;
  end;
end;

procedure TfrmStyleRules.GridDrawCell(Sender: TObject; ACol, ARow: Integer;
  Rect: TRect; State: TGridDrawState);
var
  C: TColor;
  Sw: TRect;
begin
  if (ARow < 1) or not (ACol in [COL_FONT, COL_BACK, COL_BORDER]) then Exit;
  if TryStyleTextToColor(FGrid.Cells[ACol, ARow], C) and (C <> clNone) then
  begin
    Sw := Types.Rect(Rect.Right - 22, Rect.Top + 3, Rect.Right - 4,
      Rect.Bottom - 3);
    FGrid.Canvas.Brush.Color := C;
    FGrid.Canvas.Pen.Color := clGray;
    FGrid.Canvas.Rectangle(Sw);
  end;
end;

procedure TfrmStyleRules.FormCloseQueryHandler(Sender: TObject;
  var CanClose: Boolean);
var
  Msg: string;
begin
  if ModalResult <> mrOk then Exit;
  if not ValidateRuleRows(Rows, FStyles, Msg) then
  begin
    MessageDlg(Msg, mtWarning, [mbOK], 0);
    CanClose := False;
    ModalResult := mrNone;
    Exit;
  end;
  // Warnings do not block OK, but a rule that can never apply is worth a word.
  if RuleRowWarnings(Rows, FMode, Msg) then
    if MessageDlg(Msg + sLineBreak + sLineBreak + 'Save anyway?', mtConfirmation,
         [mbYes, mbNo], 0) <> mrYes then
    begin
      CanClose := False;
      ModalResult := mrNone;
    end;
end;

end.
