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

function BuildPromptRows(AModel: TReportModel;
  ARemembered: TStrings): TPromptRows;
begin
  Result := nil;
end;

function ValidatePromptRows(const ARows: TPromptRows;
  out AMessage: string; out ABadRow: Integer): Boolean;
begin
  AMessage := '';
  ABadRow := -1;
  Result := True;
end;

procedure PromptRowsToParameters(const ARows: TPromptRows;
  AParameters: TStrings);
begin
end;

procedure RememberPromptRows(const ARows: TPromptRows; ARemembered: TStrings);
begin
end;

end.
