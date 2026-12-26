unit Frm.StyleRules.Helpers;

{
  Frm.StyleRules.Helpers
  ======================
  Pure, UI-free logic behind the designer's "Style Rules" dialog (conditional
  formatting slice 3b): the row shape the grid edits, validation and warnings,
  moving rows, and the conversion to and from a text object's StyleRules.

  Colour cells use the same text as the Styles dialog ('' = not set, or
  #RRGGBB; see Frm.Styles.Helpers).
}

interface

uses
  SysUtils,
{$IFNDEF FPC}
  System.UITypes,
{$ENDIF}
  Graphics,
  Vittix.Report.Context,
  Vittix.Report.Expression.Mode,
  Vittix.Report.Expressions,
  Vittix.Report.Objects,
  Frm.Styles.Helpers;

type
  TRuleRow = record
    Condition: string;
    StyleName: string;
    FontColor: string;
    Background: string;
    BorderColor: string;
    Bold: string;    // '' (unchanged), 'On' or 'Off'
    Italic: string;
    FontSize: string; // '' (unchanged) or points
    Underline: string;
    StrikeOut: string;
  end;

  TRuleRows = TArray<TRuleRow>;

function RuleRowsFromRules(const ARules: TArray<TStyleRule>): TRuleRows;

{ Rows must be valid (see ValidateRuleRows). Conditions are trimmed. }
function RulesFromRuleRows(const ARows: TRuleRows): TArray<TStyleRule>;

{ Errors that block OK: an invalid colour, or a style name that is not defined
  in AStyles (case-insensitive). AMessage names the first problem (1-based row
  number included). }
function ValidateRuleRows(const ARows: TRuleRows;
  const AStyles: TArray<TReportStyleDef>; out AMessage: string): Boolean;

{ Problems that do not block OK but mean a rule can never apply: an empty
  condition, or (modern expression mode) a condition that does not parse.
  Returns True and fills AMessage when there is anything to warn about. }
function RuleRowWarnings(const ARows: TRuleRows; AMode: TReportExpressionMode;
  out AMessage: string): Boolean;

{ Moves row AIndex by ADelta (-1 up, +1 down). Returns the row's new index;
  an out-of-range move leaves the rows alone and returns AIndex. }
function MoveRuleRow(var ARows: TRuleRows; AIndex, ADelta: Integer): Integer;

{ '(none)', '1 rule', 'n rules' - the property panel's value text. }
function RulesSummary(const ARules: TArray<TStyleRule>): string;

implementation

function RuleRowsFromRules(const ARules: TArray<TStyleRule>): TRuleRows;
var
  I: Integer;
begin
  SetLength(Result, Length(ARules));
  for I := 0 to High(ARules) do
  begin
    Result[I].Condition := ARules[I].Condition;
    Result[I].StyleName := ARules[I].StyleName;
    Result[I].FontColor := ColorToStyleText(ARules[I].FontColor);
    Result[I].Background := ColorToStyleText(ARules[I].Background);
    Result[I].BorderColor := ColorToStyleText(ARules[I].BorderColor);
    Result[I].Bold := StyleFlagToText(ARules[I].Bold);
    Result[I].Italic := StyleFlagToText(ARules[I].Italic);
    Result[I].Underline := StyleFlagToText(ARules[I].Underline);
    Result[I].StrikeOut := StyleFlagToText(ARules[I].StrikeOut);
    Result[I].FontSize := StyleSizeToText(ARules[I].FontSize);
  end;
end;

function RulesFromRuleRows(const ARows: TRuleRows): TArray<TStyleRule>;
var
  I: Integer;
  C: TColor;

  function ColourOf(const AText: string): TColor;
  begin
    if TryStyleTextToColor(AText, C) then
      Result := C
    else
      Result := clNone;
  end;
begin
  SetLength(Result, Length(ARows));
  for I := 0 to High(ARows) do
  begin
    Result[I] := Default(TStyleRule);
    Result[I].Condition := Trim(ARows[I].Condition);
    Result[I].StyleName := Trim(ARows[I].StyleName);
    Result[I].FontColor := ColourOf(ARows[I].FontColor);
    Result[I].Background := ColourOf(ARows[I].Background);
    Result[I].BorderColor := ColourOf(ARows[I].BorderColor);
    TryStyleTextToFlag(ARows[I].Bold, Result[I].Bold);
    TryStyleTextToFlag(ARows[I].Italic, Result[I].Italic);
    TryStyleTextToFlag(ARows[I].Underline, Result[I].Underline);
    TryStyleTextToFlag(ARows[I].StrikeOut, Result[I].StrikeOut);
    TryStyleTextToSize(ARows[I].FontSize, Result[I].FontSize);
  end;
end;

function ValidateRuleRows(const ARows: TRuleRows;
  const AStyles: TArray<TReportStyleDef>; out AMessage: string): Boolean;
var
  I, J: Integer;
  Size: Integer;
  C: TColor;
  F: TReportStyleFlag;
  Found: Boolean;
begin
  AMessage := '';
  for I := 0 to High(ARows) do
  begin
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
    if Trim(ARows[I].StyleName) <> '' then
    begin
      Found := False;
      for J := 0 to High(AStyles) do
        if SameText(AStyles[J].Name, Trim(ARows[I].StyleName)) then
        begin
          Found := True;
          Break;
        end;
      if not Found then
      begin
        AMessage := Format('Row %d: the style "%s" is not defined (Report > Styles...).',
          [I + 1, Trim(ARows[I].StyleName)]);
        Exit(False);
      end;
    end;
  end;
  Result := True;
end;

function RuleRowWarnings(const ARows: TRuleRows; AMode: TReportExpressionMode;
  out AMessage: string): Boolean;
var
  I: Integer;
  Empty, Bad: string;
begin
  AMessage := '';
  Empty := '';
  Bad := '';
  for I := 0 to High(ARows) do
    if Trim(ARows[I].Condition) = '' then
      Empty := Empty + IntToStr(I + 1) + ', '
    else if not TReportExpression.Validate(Trim(ARows[I].Condition), AMode) then
      Bad := Bad + IntToStr(I + 1) + ', ';
  if Empty <> '' then
    AMessage := 'Row ' + Copy(Empty, 1, Length(Empty) - 2) +
      ': the condition is empty, so the rule never applies.';
  if Bad <> '' then
  begin
    if AMessage <> '' then
      AMessage := AMessage + sLineBreak;
    AMessage := AMessage + 'Row ' + Copy(Bad, 1, Length(Bad) - 2) +
      ': the condition does not parse, so the rule never applies.';
  end;
  Result := AMessage <> '';
end;

function MoveRuleRow(var ARows: TRuleRows; AIndex, ADelta: Integer): Integer;
var
  T: TRuleRow;
  N: Integer;
begin
  Result := AIndex;
  N := AIndex + ADelta;
  if (AIndex < 0) or (AIndex > High(ARows)) or (N < 0) or (N > High(ARows)) then
    Exit;
  T := ARows[AIndex];
  ARows[AIndex] := ARows[N];
  ARows[N] := T;
  Result := N;
end;

function RulesSummary(const ARules: TArray<TStyleRule>): string;
begin
  case Length(ARules) of
    0: Result := '(none)';
    1: Result := '1 rule';
  else
    Result := Format('%d rules', [Length(ARules)]);
  end;
end;

end.
