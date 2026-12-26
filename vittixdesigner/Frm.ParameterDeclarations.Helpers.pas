unit Frm.ParameterDeclarations.Helpers;

{
  Frm.ParameterDeclarations.Helpers
  =================================
  Pure, UI-free logic behind the designer's "Report Parameters" dialog (print/
  parameters slice B): the row shape the grid edits, validation, and the
  conversion to and from the report model. No VCL, so it is covered by DUnitX.

  Values stay strings (see TReportModel.ParameterDeclarations); the declared
  type only validates the default and tells the prompt how to present it.
}

interface

uses
  SysUtils,
  Character,
{$IFDEF FPC}
  Vittix.Compat,
{$ENDIF}
  Vittix.Report.Model;

type
  TParameterRow = record
    Name: string;
    TypeName: string;
    DefaultValue: string;
    Caption: string;
    Choices: string;      // allowed values, '; '-separated; empty = free entry
  end;

  TParameterRows = TArray<TParameterRow>;

{ Splits 'A; B;; C' into [A, B, C]: trimmed, empty items dropped. }
function SplitChoices(const AText: string): TArray<string>;

{ Joins choices with '; '. }
function JoinChoices(const AChoices: TArray<string>): string;

{ True for a name usable as [Param.Name]: a letter or underscore, then letters,
  digits or underscores. }
function IsValidParameterName(const AName: string): Boolean;

{ Validates the rows as a whole. On failure AMessage names the first problem
  (1-based row number included) and the result is False. }
function ValidateParameterRows(const ARows: TParameterRows;
  out AMessage: string): Boolean;

{ True when AValue is empty or parses as AType (dates as yyyy-mm-dd). }
function DefaultMatchesType(AType: TReportParameterType;
  const AValue: string): Boolean;

function ParameterRowsFromModel(AModel: TReportModel): TParameterRows;

{ Replaces the model's declarations with the rows. Rows must be valid. }
procedure ApplyParameterRowsToModel(const ARows: TParameterRows;
  AModel: TReportModel);

implementation

function SplitChoices(const AText: string): TArray<string>;
var
  Part: string;
  T: string;
begin
  Result := nil;
  for Part in AText.Split([';']) do
  begin
    T := Trim(Part);
    if T = '' then Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := T;
  end;
end;

function JoinChoices(const AChoices: TArray<string>): string;
var
  C: string;
begin
  Result := '';
  for C in AChoices do
  begin
    if Result <> '' then Result := Result + '; ';
    Result := Result + C;
  end;
end;

function IsValidParameterName(const AName: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  Result := AName <> '';
  if not Result then Exit;
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if not (C.IsLetter or (C = '_') or ((I > 1) and C.IsDigit)) then
      Exit(False);
  end;
end;

{ Empty defaults are always allowed (the parameter then has no default). }
function DefaultMatchesType(AType: TReportParameterType;
  const AValue: string): Boolean;
var
  I: Integer;
  F: Double;
  D: TDateTime;
  FS: TFormatSettings;
begin
  if AValue = '' then Exit(True);
  case AType of
    rptInteger:
      Result := TryStrToInt(AValue, I);
    rptFloat:
      Result := TryStrToFloat(AValue, F, TFormatSettings.Invariant);
    rptDate:
      begin
        FS := TFormatSettings.Invariant;
        FS.ShortDateFormat := 'yyyy-mm-dd';
        FS.DateSeparator := '-';
        Result := (Length(AValue) = 10) and TryStrToDate(AValue, D, FS);
      end;
    rptBoolean:
      Result := SameText(AValue, 'true') or SameText(AValue, 'false');
  else
    Result := True; // rptString: anything goes
  end;
end;

function ValidateParameterRows(const ARows: TParameterRows;
  out AMessage: string): Boolean;
var
  I, J: Integer;
  T: TReportParameterType;
  Choices: TArray<string>;
  K: Integer;
  Found: Boolean;
begin
  AMessage := '';
  for I := 0 to High(ARows) do
  begin
    if not IsValidParameterName(ARows[I].Name) then
    begin
      AMessage := Format(
        'Row %d: "%s" is not a valid parameter name (letters, digits and ' +
        'underscore; must not start with a digit).', [I + 1, ARows[I].Name]);
      Exit(False);
    end;
    for J := 0 to I - 1 do
      if SameText(ARows[J].Name, ARows[I].Name) then
      begin
        AMessage := Format('Row %d: the parameter name "%s" is already used in row %d.',
          [I + 1, ARows[J].Name, J + 1]);
        Exit(False);
      end;
    if not TryParseReportParameterType(ARows[I].TypeName, T) then
    begin
      AMessage := Format('Row %d: "%s" is not a known type.',
        [I + 1, ARows[I].TypeName]);
      Exit(False);
    end;
    if not DefaultMatchesType(T, ARows[I].DefaultValue) then
    begin
      AMessage := Format(
        'Row %d: the default "%s" is not a valid %s value.',
        [I + 1, ARows[I].DefaultValue, ARows[I].TypeName]);
      Exit(False);
    end;
    Choices := SplitChoices(ARows[I].Choices);
    if Length(Choices) > 0 then
    begin
      if T = rptBoolean then
      begin
        AMessage := Format(
          'Row %d: a Boolean parameter cannot have a list of choices.', [I + 1]);
        Exit(False);
      end;
      for K := 0 to High(Choices) do
      begin
        if not DefaultMatchesType(T, Choices[K]) then
        begin
          AMessage := Format('Row %d: the choice "%s" is not a valid %s value.',
            [I + 1, Choices[K], ARows[I].TypeName]);
          Exit(False);
        end;
        for J := 0 to K - 1 do
          if SameText(Choices[J], Choices[K]) then
          begin
            AMessage := Format('Row %d: the choice "%s" appears more than once.',
              [I + 1, Choices[K]]);
            Exit(False);
          end;
      end;
      if ARows[I].DefaultValue <> '' then
      begin
        Found := False;
        for K := 0 to High(Choices) do
          if SameText(Choices[K], ARows[I].DefaultValue) then
            Found := True;
        if not Found then
        begin
          AMessage := Format(
            'Row %d: the default "%s" is not one of the choices.',
            [I + 1, ARows[I].DefaultValue]);
          Exit(False);
        end;
      end;
    end;
  end;
  Result := True;
end;

function ParameterRowsFromModel(AModel: TReportModel): TParameterRows;
var
  I: Integer;
  D: TReportParameterDecl;
begin
  Result := nil;
  if not Assigned(AModel) then Exit;
  SetLength(Result, AModel.ParameterDeclarations.Count);
  for I := 0 to AModel.ParameterDeclarations.Count - 1 do
  begin
    D := AModel.ParameterDeclarations[I];
    Result[I].Name := D.Name;
    Result[I].TypeName := ReportParameterTypeName(D.DataType);
    Result[I].DefaultValue := D.DefaultValue;
    Result[I].Caption := D.Caption;
    Result[I].Choices := JoinChoices(D.Choices);
  end;
end;

procedure ApplyParameterRowsToModel(const ARows: TParameterRows;
  AModel: TReportModel);
var
  I: Integer;
  D: TReportParameterDecl;
  T: TReportParameterType;
begin
  AModel.ParameterDeclarations.Clear;
  for I := 0 to High(ARows) do
  begin
    D := TReportParameterDecl.Create;
    D.Name := Trim(ARows[I].Name);
    if TryParseReportParameterType(ARows[I].TypeName, T) then
      D.DataType := T;
    D.DefaultValue := ARows[I].DefaultValue;
    D.Caption := ARows[I].Caption;
    D.Choices := SplitChoices(ARows[I].Choices);
    AModel.ParameterDeclarations.Add(D);
  end;
end;

end.
