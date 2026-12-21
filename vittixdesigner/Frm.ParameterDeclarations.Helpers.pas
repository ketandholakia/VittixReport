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
  System.SysUtils,
  Vittix.Report.Model;

type
  TParameterRow = record
    Name: string;
    TypeName: string;
    DefaultValue: string;
    Caption: string;
  end;

  TParameterRows = TArray<TParameterRow>;

{ True for a name usable as [Param.Name]: a letter or underscore, then letters,
  digits or underscores. }
function IsValidParameterName(const AName: string): Boolean;

{ Validates the rows as a whole. On failure AMessage names the first problem
  (1-based row number included) and the result is False. }
function ValidateParameterRows(const ARows: TParameterRows;
  out AMessage: string): Boolean;

function ParameterRowsFromModel(AModel: TReportModel): TParameterRows;

{ Replaces the model's declarations with the rows. Rows must be valid. }
procedure ApplyParameterRowsToModel(const ARows: TParameterRows;
  AModel: TReportModel);

implementation

function IsValidParameterName(const AName: string): Boolean;
begin
  Result := False;
end;

function ValidateParameterRows(const ARows: TParameterRows;
  out AMessage: string): Boolean;
begin
  AMessage := '';
  Result := True;
end;

function ParameterRowsFromModel(AModel: TReportModel): TParameterRows;
begin
  Result := nil;
end;

procedure ApplyParameterRowsToModel(const ARows: TParameterRows;
  AModel: TReportModel);
begin
end;

end.
