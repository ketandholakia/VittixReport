unit Frm.Styles;

{
  Frm.Styles
  ==========
  "Report Styles" dialog: edit the named styles a report defines (name plus
  font / background / border colour, bold and italic). The form is built in code and holds no
  report state; the caller loads rows in, reads rows out, and applies them
  through the designer's snapshot command so the change is undoable.

  A colour cell is empty (not set) or #RRGGBB. Double-click a colour cell to
  pick a colour, or a Bold / Italic cell to step through empty, On and Off;
  Clear Cell empties the current cell. Validation lives in
  Frm.Styles.Helpers (pure, unit-tested); the dialog only refuses to close
  while the rows are invalid.
}

interface

uses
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
  StdCtrls,
  Frm.Styles.Helpers;

type
  TfrmStyles = class(TForm)
  private
    FGrid: TStringGrid;
    FHint: TLabel;
    FBtnAdd: TButton;
    FBtnRemove: TButton;
    FBtnClear: TButton;
    FBtnOK: TButton;
    FBtnCancel: TButton;
    procedure AddClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure ClearClick(Sender: TObject);
    procedure GridDblClick(Sender: TObject);
    procedure GridDrawCell(Sender: TObject; ACol, ARow: Integer; Rect: TRect;
      State: TGridDrawState);
    procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure FormCloseQueryHandler(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    procedure LoadRows(const ARows: TStyleRows);
    function Rows: TStyleRows;
  end;

implementation

const
  COL_NAME = 0;
  COL_FONT = 1;
  COL_BACK = 2;
  COL_BORDER = 3;
  COL_BOLD = 4;
  COL_ITALIC = 5;
  COL_UNDERLINE = 6;
  COL_STRIKEOUT = 7;
  COL_SIZE = 8;
  COL_ORIG = 9; // hidden: the style's name when the dialog opened

constructor TfrmStyles.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := 'Report Styles';
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  ClientWidth := 842;
  ClientHeight := 364;

  FHint := TLabel.Create(Self);
  FHint.Parent := Self;
  FHint.SetBounds(16, 12, 810, 48);
  FHint.AutoSize := False;
  FHint.WordWrap := True;
  FHint.Caption :=
    'Named styles a text object can use through its StyleName, or a style ' +
    'rule can apply. Double-click a colour cell to pick a colour, or Bold, ' +
    'Italic, Underline or Strikeout to switch it; type the Size in points. ' +
    'An empty cell is left unchanged. Names are not case-sensitive.';

  FGrid := TStringGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.SetBounds(16, 68, 810, 224);
  FGrid.ColCount := 10;
  FGrid.RowCount := 2;
  FGrid.FixedRows := 1;
  FGrid.FixedCols := 0;
  FGrid.Options := FGrid.Options + [goEditing, goColSizing, goTabs] -
    [goRangeSelect];
  FGrid.DefaultRowHeight := 22;
  FGrid.DefaultDrawing := True;
  FGrid.ColWidths[COL_NAME] := 150;
  FGrid.ColWidths[COL_FONT] := 118;
  FGrid.ColWidths[COL_BACK] := 118;
  FGrid.ColWidths[COL_BORDER] := 118;
  FGrid.ColWidths[COL_BOLD] := 56;
  FGrid.ColWidths[COL_ITALIC] := 56;
  FGrid.ColWidths[COL_UNDERLINE] := 62;
  FGrid.ColWidths[COL_STRIKEOUT] := 62;
  FGrid.ColWidths[COL_SIZE] := 40;
{$IFDEF FPC}
  FGrid.ColWidths[COL_ORIG] := 0; // the LCL takes -1 as the default width
{$ELSE}
  FGrid.ColWidths[COL_ORIG] := -1; // hidden bookkeeping column
{$ENDIF}
  FGrid.Cells[COL_NAME, 0] := 'Name';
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
  FGrid.OnSelectCell := GridSelectCell;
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

  FBtnClear := TButton.Create(Self);
  FBtnClear.Parent := Self;
  FBtnClear.SetBounds(192, 304, 104, 28);
  FBtnClear.Caption := 'Clear &cell';
  FBtnClear.OnClick := ClearClick;

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := Self;
  FBtnOK.SetBounds(658, 304, 80, 28);
  FBtnOK.Caption := 'OK';
  FBtnOK.Default := True;
  FBtnOK.ModalResult := mrOk;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := Self;
  FBtnCancel.SetBounds(746, 304, 80, 28);
  FBtnCancel.Caption := 'Cancel';
  FBtnCancel.Cancel := True;
  FBtnCancel.ModalResult := mrCancel;

  OnCloseQuery := FormCloseQueryHandler;
end;

procedure TfrmStyles.LoadRows(const ARows: TStyleRows);
var
  I: Integer;
begin
  FGrid.RowCount := Length(ARows) + 1;
  for I := 0 to High(ARows) do
  begin
    FGrid.Cells[COL_NAME, I + 1] := ARows[I].Name;
    FGrid.Cells[COL_FONT, I + 1] := ARows[I].FontColor;
    FGrid.Cells[COL_BACK, I + 1] := ARows[I].Background;
    FGrid.Cells[COL_BORDER, I + 1] := ARows[I].BorderColor;
    FGrid.Cells[COL_BOLD, I + 1] := ARows[I].Bold;
    FGrid.Cells[COL_ITALIC, I + 1] := ARows[I].Italic;
    FGrid.Cells[COL_UNDERLINE, I + 1] := ARows[I].Underline;
    FGrid.Cells[COL_STRIKEOUT, I + 1] := ARows[I].StrikeOut;
    FGrid.Cells[COL_SIZE, I + 1] := ARows[I].FontSize;
    FGrid.Cells[COL_ORIG, I + 1] := ARows[I].OriginalName;
  end;
  if FGrid.RowCount < 2 then
    FGrid.RowCount := 2; // keep one blank editable row; blank rows are skipped
end;

function TfrmStyles.Rows: TStyleRows;
var
  I, N: Integer;
  R: TStyleRow;
begin
  Result := nil;
  N := 0;
  for I := 1 to FGrid.RowCount - 1 do
  begin
    R.Name := Trim(FGrid.Cells[COL_NAME, I]);
    R.FontColor := Trim(FGrid.Cells[COL_FONT, I]);
    R.Background := Trim(FGrid.Cells[COL_BACK, I]);
    R.BorderColor := Trim(FGrid.Cells[COL_BORDER, I]);
    R.Bold := Trim(FGrid.Cells[COL_BOLD, I]);
    R.Italic := Trim(FGrid.Cells[COL_ITALIC, I]);
    R.Underline := Trim(FGrid.Cells[COL_UNDERLINE, I]);
    R.StrikeOut := Trim(FGrid.Cells[COL_STRIKEOUT, I]);
    R.FontSize := Trim(FGrid.Cells[COL_SIZE, I]);
    R.OriginalName := FGrid.Cells[COL_ORIG, I];
    // A completely blank row is just spare grid space, not a style.
    if (R.Name = '') and (R.FontColor = '') and (R.Background = '') and
       (R.BorderColor = '') and (R.Bold = '') and (R.Italic = '') and
       (R.Underline = '') and (R.StrikeOut = '') and (R.FontSize = '') then
      Continue;
    SetLength(Result, N + 1);
    Result[N] := R;
    Inc(N);
  end;
end;

procedure TfrmStyles.AddClick(Sender: TObject);
begin
  FGrid.RowCount := FGrid.RowCount + 1;
  FGrid.Row := FGrid.RowCount - 1;
  FGrid.Col := COL_NAME;
  FGrid.SetFocus;
end;

procedure TfrmStyles.RemoveClick(Sender: TObject);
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

procedure TfrmStyles.ClearClick(Sender: TObject);
begin
  if (FGrid.Row >= 1) and (FGrid.Col > COL_NAME) then
    FGrid.Cells[FGrid.Col, FGrid.Row] := '';
end;

procedure TfrmStyles.GridDblClick(Sender: TObject);
var
  Dlg: TColorDialog;
  C: TColor;
begin
  if (FGrid.Row < 1) or (FGrid.Col = COL_NAME) then Exit;
  if FGrid.Col = COL_SIZE then Exit; // typed, not picked
  if FGrid.Col in [COL_BOLD, COL_ITALIC, COL_UNDERLINE, COL_STRIKEOUT] then
  begin
    FGrid.Cells[FGrid.Col, FGrid.Row] :=
      NextStyleFlagText(FGrid.Cells[FGrid.Col, FGrid.Row]);
    Exit;
  end;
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

procedure TfrmStyles.GridSelectCell(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
begin
  CanSelect := ACol <> COL_ORIG; // the bookkeeping column is never edited
end;

procedure TfrmStyles.GridDrawCell(Sender: TObject; ACol, ARow: Integer;
  Rect: TRect; State: TGridDrawState);
var
  C: TColor;
  Sw: TRect;
begin
  if (ARow < 1) or not (ACol in [COL_FONT, COL_BACK, COL_BORDER]) then Exit;
  // Default drawing has painted the text; add a small swatch at the right edge.
  if TryStyleTextToColor(FGrid.Cells[ACol, ARow], C) and (C <> clNone) then
  begin
    Sw := Types.Rect(Rect.Right - 22, Rect.Top + 3, Rect.Right - 4,
      Rect.Bottom - 3);
    FGrid.Canvas.Brush.Color := C;
    FGrid.Canvas.Pen.Color := clGray;
    FGrid.Canvas.Rectangle(Sw);
  end;
end;

procedure TfrmStyles.FormCloseQueryHandler(Sender: TObject;
  var CanClose: Boolean);
var
  Msg: string;
begin
  if ModalResult <> mrOk then Exit;
  if not ValidateStyleRows(Rows, Msg) then
  begin
    MessageDlg(Msg, mtWarning, [mbOK], 0);
    CanClose := False;
    ModalResult := mrNone;
  end;
end;

end.
