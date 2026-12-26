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
  SysUtils,
{$IFNDEF FPC}
  System.UITypes,
{$ENDIF}
  Generics.Collections,
  Graphics,
  Vittix.Report.Context,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Model;

type
  TStyleRow = record
    Name: string;
    FontColor: string;
    Background: string;
    BorderColor: string;
    Bold: string;    // '' (unchanged), 'On' or 'Off'
    Italic: string;
    FontSize: string; // '' (unchanged) or points
    Underline: string;
    StrikeOut: string;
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

{ rsfUnchanged -> ''; otherwise 'On' or 'Off'. }
function StyleFlagToText(AFlag: TReportStyleFlag): string;

{ '', 'On' or 'Off' (any case) -> the flag / True; anything else -> False. }
function TryStyleTextToFlag(const AText: string;
  out AFlag: TReportStyleFlag): Boolean;

{ The next value of a Bold / Italic cell: '' -> 'On' -> 'Off' -> ''. }
function NextStyleFlagText(const AText: string): string;

{ 0 -> ''; otherwise the number. }
function StyleSizeToText(ASize: Integer): string;

{ '' -> 0 / True; a whole number from 1 to 400 -> it / True; anything else ->
  False. }
function TryStyleTextToSize(const AText: string; out ASize: Integer): Boolean;

{ Validates the rows as a whole; AMessage names the first problem (1-based row
  number included). Completely blank rows are not rows and must be dropped by
  the caller. }
function ValidateStyleRows(const ARows: TStyleRows;
  out AMessage: string): Boolean;

function StyleRowsFromModel(AModel: TReportModel): TStyleRows;

{ Replaces the model's styles with the rows. Rows must be valid. A row whose
  Name differs from its OriginalName is a rename: every text object and style
  rule that used the old name is switched to the new one in the same call (in
  a single pass, so swapping two names works). Deleting a row is not a rename;
  references to it are left as they were. }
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

function StyleFlagToText(AFlag: TReportStyleFlag): string;
begin
  case AFlag of
    rsfOn:  Result := 'On';
    rsfOff: Result := 'Off';
  else
    Result := '';
  end;
end;

function TryStyleTextToFlag(const AText: string;
  out AFlag: TReportStyleFlag): Boolean;
var
  T: string;
begin
  AFlag := rsfUnchanged;
  T := Trim(AText);
  if SameText(T, 'On') then
    AFlag := rsfOn
  else if SameText(T, 'Off') then
    AFlag := rsfOff;
  Result := (T = '') or (AFlag <> rsfUnchanged);
end;

function NextStyleFlagText(const AText: string): string;
var
  F: TReportStyleFlag;
begin
  TryStyleTextToFlag(AText, F);
  if F = High(TReportStyleFlag) then
    F := Low(TReportStyleFlag)
  else
    F := Succ(F);
  Result := StyleFlagToText(F);
end;

function StyleSizeToText(ASize: Integer): string;
begin
  if ASize > 0 then
    Result := IntToStr(ASize)
  else
    Result := '';
end;

function TryStyleTextToSize(const AText: string; out ASize: Integer): Boolean;
var
  T: string;
begin
  ASize := 0;
  T := Trim(AText);
  if T = '' then
    Exit(True);
  Result := TryStrToInt(T, ASize) and (ASize >= 1) and (ASize <= 400);
  if not Result then
    ASize := 0;
end;

function ValidateStyleRows(const ARows: TStyleRows;
  out AMessage: string): Boolean;
var
  Size: Integer;
  I, J: Integer;
  C: TColor;
  F: TReportStyleFlag;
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
    if not TryStyleTextToFlag(ARows[I].Bold, F) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid Bold value (use On, Off or leave empty).',
        [I + 1, ARows[I].Bold]);
      Exit(False);
    end;
    if not TryStyleTextToFlag(ARows[I].Italic, F) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid Italic value (use On, Off or leave empty).',
        [I + 1, ARows[I].Italic]);
      Exit(False);
    end;
    if not TryStyleTextToFlag(ARows[I].Underline, F) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid Underline value (use On, Off or leave empty).',
        [I + 1, ARows[I].Underline]);
      Exit(False);
    end;
    if not TryStyleTextToFlag(ARows[I].StrikeOut, F) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid Strikeout value (use On, Off or leave empty).',
        [I + 1, ARows[I].StrikeOut]);
      Exit(False);
    end;
    if not TryStyleTextToSize(ARows[I].FontSize, Size) then
    begin
      AMessage := Format('Row %d: "%s" is not a valid font size (use 1 to 400 or leave empty).',
        [I + 1, ARows[I].FontSize]);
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
    Result[I].OriginalName := AModel.Styles[I].Name;
    Result[I].FontColor := ColorToStyleText(AModel.Styles[I].FontColor);
    Result[I].Background := ColorToStyleText(AModel.Styles[I].Background);
    Result[I].BorderColor := ColorToStyleText(AModel.Styles[I].BorderColor);
    Result[I].Bold := StyleFlagToText(AModel.Styles[I].Bold);
    Result[I].Italic := StyleFlagToText(AModel.Styles[I].Italic);
    Result[I].Underline := StyleFlagToText(AModel.Styles[I].Underline);
    Result[I].StrikeOut := StyleFlagToText(AModel.Styles[I].StrikeOut);
    Result[I].FontSize := StyleSizeToText(AModel.Styles[I].FontSize);
  end;
end;

{ Maps an old style name to its new one through the renamed rows; returns the
  name unchanged when no row renamed it. }
function RenamedStyleName(const ARows: TStyleRows; const AName: string): string;
var
  I: Integer;
begin
  Result := AName;
  if AName = '' then
    Exit;
  for I := 0 to High(ARows) do
    if (ARows[I].OriginalName <> '') and
       SameText(ARows[I].OriginalName, AName) then
    begin
      Result := Trim(ARows[I].Name);
      Exit;
    end;
end;

procedure RenameStyleReferences(const ARows: TStyleRows;
  const AObjects: TObjectList<TReportObject>);
var
  I, K: Integer;
  Obj: TReportObject;
  T: TReportTextObject;
  Rules: TArray<TStyleRule>;
begin
  for I := 0 to AObjects.Count - 1 do
  begin
    Obj := AObjects[I];
    if Obj is TReportBand then
      RenameStyleReferences(ARows, TReportBand(Obj).Children)
    else if Obj is TReportTextObject then
    begin
      T := TReportTextObject(Obj);
      T.StyleName := RenamedStyleName(ARows, T.StyleName);
      Rules := T.StyleRules;
      for K := 0 to High(Rules) do
        Rules[K].StyleName := RenamedStyleName(ARows, Rules[K].StyleName);
      if Length(Rules) > 0 then
        T.StyleRules := Rules;
    end;
  end;
end;

procedure ApplyStyleRowsToModel(const ARows: TStyleRows; AModel: TReportModel);
var
  I: Integer;
  S: TArray<TReportStyleDef>;
  C: TColor;
begin
  RenameStyleReferences(ARows, AModel.Objects);
  SetLength(S, Length(ARows));
  for I := 0 to High(ARows) do
  begin
    S[I] := Default(TReportStyleDef);
    S[I].Name := Trim(ARows[I].Name);
    if TryStyleTextToColor(ARows[I].FontColor, C) then S[I].FontColor := C else S[I].FontColor := clNone;
    if TryStyleTextToColor(ARows[I].Background, C) then S[I].Background := C else S[I].Background := clNone;
    if TryStyleTextToColor(ARows[I].BorderColor, C) then S[I].BorderColor := C else S[I].BorderColor := clNone;
    // Invalid text leaves the flag unchanged; validation refuses it first.
    TryStyleTextToFlag(ARows[I].Bold, S[I].Bold);
    TryStyleTextToFlag(ARows[I].Italic, S[I].Italic);
    TryStyleTextToFlag(ARows[I].Underline, S[I].Underline);
    TryStyleTextToFlag(ARows[I].StrikeOut, S[I].StrikeOut);
    TryStyleTextToSize(ARows[I].FontSize, S[I].FontSize);
  end;
  AModel.Styles := S;
end;

end.
