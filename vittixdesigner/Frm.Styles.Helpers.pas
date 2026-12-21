unit Frm.Styles.Helpers;

{
  Frm.Styles.Helpers
  ==================
  Pure, UI-free logic behind the designer's "Report Styles" dialog (conditional
  formatting slice 3a): the row shape the grid edits, colour text conversion,
  validation, and the conversion to and from the report model. No dialogs, so
  it is covered by DUnitX.

  A colour cell holds '' (not set, clNone) or '#RRGGBB'. A Delphi colour name
  such as clRed is also accepted when typed.
}

interface

uses
  System.SysUtils,
  System.UITypes,
  Vcl.Graphics,
  Vittix.Report.Context,
  Vittix.Report.Model;

type
  TStyleRow = record
    Name: string;
    FontColor: string;
    Background: string;
    BorderColor: string;
    { Name the style had when the dialog opened ('' for a new row). When it
      differs from Name the row was renamed. }
    OriginalName: string;
  end;

  TStyleRows = TArray<TStyleRow>;

{ clNone -> ''; any other colour -> '#RRGGBB' (system colours resolved). }
function ColorToStyleText(AColor: TColor): string;

{ '' (or blanks) -> clNone / True; '#RRGGBB' or a Delphi colour name -> the
  colour / True; anything else -> False. }
function TryStyleTextToColor(const AText: string; out AColor: TColor): Boolean;

{ Validates the rows as a whole; AMessage names the first problem (1-based row
  number included). Completely blank rows are not rows and must be dropped by
  the caller. }
function ValidateStyleRows(const ARows: TStyleRows;
  out AMessage: string): Boolean;

function StyleRowsFromModel(AModel: TReportModel): TStyleRows;

{ Replaces the model's styles with the rows. Rows must be valid. }
procedure ApplyStyleRowsToModel(const ARows: TStyleRows; AModel: TReportModel);

implementation

function ColorToStyleText(AColor: TColor): string;
var
  RGB: Integer;
begin
  if AColor = clNone then
    Exit('');
  RGB := ColorToRGB(AColor) and $FFFFFF;
  Result := Format('#%.2X%.2X%.2X', [RGB and $FF, (RGB shr 8) and $FF,
    (RGB shr 16) and $FF]);
end;

function TryStyleTextToColor(const AText: string; out AColor: TColor): Boolean;
var
  T: string;
  V: Integer;
  I: Integer;
begin
  AColor := clNone;
  T := Trim(AText);
  if T = '' then
    Exit(True);
  if T[1] = '#' then
  begin
    if Length(T) <> 7 then
      Exit(False);
    for I := 2 to 7 do
      if not CharInSet(T[I], ['0'..'9', 'A'..'F', 'a'..'f']) then
        Exit(False);
    V := StrToInt('$' + Copy(T, 2, 6));
    // text is RRGGBB, TColor is BGR
    AColor := TColor(((V and $FF) shl 16) or (V and $FF00) or ((V shr 16) and $FF));
    Exit(True);
  end;
  if IdentToColor(T, V) then
  begin
    AColor := TColor(V);
    Exit(True);
  end;
  Result := False;
end;

function ValidateStyleRows(const ARows: TStyleRows;
  out AMessage: string): Boolean;
var
  I, J: Integer;
  C: TColor;
begin
  AMessage := '';
  for I := 0 to High(ARows) do
  begin
    if Trim(ARows[I].Name) = '' then
    begin
      AMessage := Format('Row %d: the style needs a name.', [I + 1]);
      Exit(False);
    end;
    for J := 0 to I - 1 do
      if SameText(Trim(ARows[J].Name), Trim(ARows[I].Name)) then
      begin
        AMessage := Format('Row %d: the name "%s" is already used by row %d.',
          [I + 1, Trim(ARows[I].Name), J + 1]);
        Exit(False);
      end;
    if not TryStyleTextToColor(ARows[I].FontColor, C) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid font colour (use #RRGGBB or leave empty).',
        [I + 1, ARows[I].FontColor]);
      Exit(False);
    end;
    if not TryStyleTextToColor(ARows[I].Background, C) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid background colour (use #RRGGBB or leave empty).',
        [I + 1, ARows[I].Background]);
      Exit(False);
    end;
    if not TryStyleTextToColor(ARows[I].BorderColor, C) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid border colour (use #RRGGBB or leave empty).',
        [I + 1, ARows[I].BorderColor]);
      Exit(False);
    end;
  end;
  Result := True;
end;

function StyleRowsFromModel(AModel: TReportModel): TStyleRows;
var
  I: Integer;
begin
  Result := nil;
  if not Assigned(AModel) then
    Exit;
  SetLength(Result, Length(AModel.Styles));
  for I := 0 to High(Result) do
  begin
    Result[I].Name := AModel.Styles[I].Name;
    Result[I].FontColor := ColorToStyleText(AModel.Styles[I].FontColor);
    Result[I].Background := ColorToStyleText(AModel.Styles[I].Background);
    Result[I].BorderColor := ColorToStyleText(AModel.Styles[I].BorderColor);
  end;
end;

procedure ApplyStyleRowsToModel(const ARows: TStyleRows; AModel: TReportModel);
var
  I: Integer;
  S: TArray<TReportStyleDef>;
  C: TColor;
begin
  SetLength(S, Length(ARows));
  for I := 0 to High(ARows) do
  begin
    S[I] := Default(TReportStyleDef);
    S[I].Name := Trim(ARows[I].Name);
    if TryStyleTextToColor(ARows[I].FontColor, C) then S[I].FontColor := C else S[I].FontColor := clNone;
    if TryStyleTextToColor(ARows[I].Background, C) then S[I].Background := C else S[I].Background := clNone;
    if TryStyleTextToColor(ARows[I].BorderColor, C) then S[I].BorderColor := C else S[I].BorderColor := clNone;
  end;
  AModel.Styles := S;
end;

end.
