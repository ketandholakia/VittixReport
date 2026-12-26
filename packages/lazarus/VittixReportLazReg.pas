unit VittixReportLazReg;

{
  Design-time registration for Lazarus: puts the components on the palette and
  opens reports in VittixDesigner.exe, the Delphi-built designer.

  Protocol: VittixDesigner.exe "<input.vrt>" "<output.vrt>". The designer
  writes the output file only when the user saves.
}

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Dialogs, ComponentEditors,
  Vittix.Report.Component;

type
  TVittixReportEditor = class(TComponentEditor)
  public
    procedure ExecuteVerb(Index: Integer); override;
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
  end;

procedure Register;

implementation

uses
  Process, LazFileUtils, FileUtil, PackageIntf,
  Vittix.Report.Model, Vittix.Report.Preview, Vittix.Report.Serializer,
  Vittix.Report.UserDataSet;

const
  DesignerName = 'VittixDesigner.exe';

{ Next to lazarus.exe, or built in this source tree. }
function FindDesigner: string;
var
  Package: TIDEPackage;
  Folder: string;
begin
  Result := ProgramDirectory + DesignerName;
  if FileExistsUTF8(Result) then
    Exit;
  Package := PackageEditingInterface.FindPackageWithName('VittixReportDesign');
  if Package <> nil then
  begin
    Folder := Package.DirectoryExpanded + '..\..\vittixdesigner\';
    Result := CleanAndExpandFilename(Folder + DesignerName);
    if FileExistsUTF8(Result) then
      Exit;
    Result := CleanAndExpandFilename(Folder + 'lazarus\' + DesignerName);
    if FileExistsUTF8(Result) then
      Exit;
    Result := CleanAndExpandFilename(Folder + 'Win32\Release\' + DesignerName);
    if FileExistsUTF8(Result) then
      Exit;
  end;
  Result := '';
end;

procedure WriteText(const AFileName: string; const AText: UnicodeString);
var
  Bytes: UTF8String;
  Stream: TFileStream;
begin
  Bytes := UTF8Encode(AText);
  Stream := TFileStream.Create(AFileName, fmCreate);
  try
    if Bytes <> '' then
      Stream.WriteBuffer(Bytes[1], Length(Bytes));
  finally
    Stream.Free;
  end;
end;

function ReadText(const AFileName: string): UnicodeString;
var
  Bytes: UTF8String;
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Bytes, Stream.Size);
    if Bytes <> '' then
      Stream.ReadBuffer(Bytes[1], Length(Bytes));
  finally
    Stream.Free;
  end;
  Result := UTF8Decode(Bytes);
  if (Result <> '') and (Result[1] = #$FEFF) then
    Delete(Result, 1, 1);
end;

{ Runs the designer and waits. The IDE keeps painting, but its windows are
  disabled: closing the form would free the report that is being edited. }
procedure RunDesigner(const AExe, AInput, AOutput: string);
var
  Designer: TProcess;
  Disabled: TList;
begin
  Disabled := nil;
  Designer := TProcess.Create(nil);
  try
    Designer.Executable := AExe;
    Designer.Parameters.Add(AInput);
    Designer.Parameters.Add(AOutput);
    Designer.Execute;
    Disabled := Screen.DisableForms(nil);
    while Designer.Running do
    begin
      Application.ProcessMessages;
      Sleep(50);
    end;
  finally
    Screen.EnableForms(Disabled);
    Designer.Free;
  end;
end;

function EmptyReport: UnicodeString;
var
  Model: TReportModel;
begin
  Model := TReportModel.Create;
  try
    Result := TReportSerializer.SaveToJSON(Model);
  finally
    Model.Free;
  end;
end;

procedure DesignReport(AEditor: TVittixReportEditor; AReport: TVittixReport);
var
  Exe, Input, Output: string;
  Before, After: UnicodeString;
begin
  Exe := FindDesigner;
  if Exe = '' then
  begin
    ShowMessage(DesignerName + ' was not found. Put it in the Lazarus folder.');
    Exit;
  end;
  Input := GetTempFileNameUTF8('', 'vrt');
  Output := Input + '.out.vrt';
  try
    Before := AReport.ReportJSON;
    if Before = '' then
      Before := EmptyReport;
    WriteText(Input, Before);
    RunDesigner(Exe, Input, Output);
    if FileExistsUTF8(Output) then
    begin
      After := ReadText(Output);
      if (After <> '') and (After <> Before) then
      begin
        AReport.ReportJSON := After;
        AEditor.Modified;
      end;
    end;
  finally
    DeleteFileUTF8(Input);
    DeleteFileUTF8(Output);
  end;
end;

{ TVittixReportEditor }

function TVittixReportEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TVittixReportEditor.GetVerb(Index: Integer): string;
begin
  case Index of
    0: Result := 'Design Report...';
    1: Result := 'Clear Report';
  else
    Result := '';
  end;
end;

procedure TVittixReportEditor.ExecuteVerb(Index: Integer);
var
  Report: TVittixReport;
begin
  Report := GetComponent as TVittixReport;
  case Index of
    0: DesignReport(Self, Report);
    1: if MessageDlg('Clear the report design? This cannot be undone.',
         mtConfirmation, [mbYes, mbNo], 0) = mrYes then
       begin
         Report.ReportJSON := '';
         Modified;
       end;
  end;
end;

procedure Register;
begin
  RegisterComponents('Vittix Reporting',
    [TVittixReport, TVittixUserDataSet, TVittixReportPreview]);
  RegisterComponentEditor(TVittixReport, TVittixReportEditor);
end;

end.
