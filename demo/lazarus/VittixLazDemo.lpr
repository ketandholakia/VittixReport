program VittixLazDemo;

{$mode objfpc}{$H+}

uses
  Interfaces, SysUtils, Forms, MainForm;

{$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Title := 'VittixReport Lazarus demo';
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TDemoForm, DemoForm);
  // "VittixLazDemo --check FOLDER" exports every report and ends.
  if (ParamCount = 2) and (ParamStr(1) = '--check') then
    ExitCode := DemoForm.ExportEverything(ParamStr(2))
  else
    Application.Run;
end.
