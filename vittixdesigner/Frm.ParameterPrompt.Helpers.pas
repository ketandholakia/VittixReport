unit Frm.ParameterPrompt.Helpers;

{
  Frm.ParameterPrompt.Helpers
  ===========================
  Pure, UI-free logic behind the designer's "Report Parameters" prompt shown
  before Preview (parameters slice C): the rows the prompt edits, validation,
  and the conversion to the engine's Name=Value parameter list. No VCL, so it
  is covered by DUnitX.
}

interface

uses
  System.SysUtils,
  System.Classes,
  Vittix.Report.Model;

type
  TPromptRow = record
    Name: string;
    Caption: string;      // display text; the name when the declaration has none
    TypeName: string;
    Value: string;
    Choices: TArray<string>;   // empty = free entry
  end;

  TPromptRows = TArray<TPromptRow>;

{ One row per declaration with a name. The value is the remembered one when
  ARemembered has the name, otherwise the declared default. }
function BuildPromptRows(AModel: TReportModel;
  ARemembered: TStrings): TPromptRows;

{ Checks every value against its row's type (empty is allowed). On failure
  AMessage names the first problem and ABadRow is its 0-based index. }
function ValidatePromptRows(const ARows: TPromptRows;
  out AMessage: string; out ABadRow: Integer): Boolean;

{ Adds Name=Value for every row to AParameters, replacing an existing entry. }
procedure PromptRowsToParameters(const ARows: TPromptRows;
  AParameters: TStrings);

{ Stores every row's value in ARemembered for the next prompt. }
procedure RememberPromptRows(const ARows: TPromptRows; ARemembered: TStrings);

implementation

uses
  Frm.ParameterDeclarations.Helpers;

// TStrings.Values[Name] := '' would delete the entry; an empty value must stay
// present so it still counts as "supplied" (and beats a declared default).
function IsAChoice(const AChoices: TArray<string>;
  const AValue: string): Boolean;
var
  C: string;
begin
  for C in AChoices do
    if SameText(C, AValue) then Exit(True);
  Result := False;
end;

procedure SetNameValue(AList: TStrings; const AName, AValue: string);
var
  Idx: Integer;
begin
  Idx := AList.IndexOfName(AName);
  if Idx >= 0 then
    AList[Idx] := AName + '=' + AValue
  else
    AList.Add(AName + '=' + AValue);
end;

function BuildPromptRows(AModel: TReportModel;
  ARemembered: TStrings): TPromptRows;
var
  I, N: Integer;
  D: TReportParameterDecl;
begin
  Result := nil;
  if not Assigned(AModel) then Exit;
  N := 0;
  SetLength(Result, AModel.ParameterDeclarations.Count);
  for I := 0 to AModel.ParameterDeclarations.Count - 1 do
  begin
    D := AModel.ParameterDeclarations[I];
    if D.Name = '' then Continue;
    Result[N].Name := D.Name;
    if D.Caption <> '' then
      Result[N].Caption := D.Caption
    else
      Result[N].Caption := D.Name;
    Result[N].TypeName := ReportParameterTypeName(D.DataType);
    Result[N].Choices := D.Choices;
    if Assigned(ARemembered) and (ARemembered.IndexOfName(D.Name) >= 0) and
       ((Length(D.Choices) = 0) or
        IsAChoice(D.Choices, ARemembered.Values[D.Name])) then
      Result[N].Value := ARemembered.Values[D.Name]
    else
      Result[N].Value := D.DefaultValue;
    Inc(N);
  end;
  SetLength(Result, N);
end;

function ValidatePromptRows(const ARows: TPromptRows;
  out AMessage: string; out ABadRow: Integer): Boolean;
var
  I: Integer;
  T: TReportParameterType;
begin
  AMessage := '';
  ABadRow := -1;
  for I := 0 to High(ARows) do
    if TryParseReportParameterType(ARows[I].TypeName, T) and
       not DefaultMatchesType(T, ARows[I].Value) then
    begin
      ABadRow := I;
      AMessage := Format('"%s" is not a valid %s value for %s.',
        [ARows[I].Value, ARows[I].TypeName, ARows[I].Caption]);
      Exit(False);
    end;
  for I := 0 to High(ARows) do
    if (Length(ARows[I].Choices) > 0) and (ARows[I].Value <> '') and
       not IsAChoice(ARows[I].Choices, ARows[I].Value) then
    begin
      ABadRow := I;
      AMessage := Format('"%s" is not one of the allowed values for %s.',
        [ARows[I].Value, ARows[I].Caption]);
      Exit(False);
    end;
  Result := True;
end;

procedure PromptRowsToParameters(const ARows: TPromptRows;
  AParameters: TStrings);
var
  I: Integer;
begin
  if not Assigned(AParameters) then Exit;
  for I := 0 to High(ARows) do
    SetNameValue(AParameters, ARows[I].Name, ARows[I].Value);
end;

procedure RememberPromptRows(const ARows: TPromptRows; ARemembered: TStrings);
var
  I: Integer;
begin
  if not Assigned(ARemembered) then Exit;
  for I := 0 to High(ARows) do
    SetNameValue(ARemembered, ARows[I].Name, ARows[I].Value);
end;

end.
