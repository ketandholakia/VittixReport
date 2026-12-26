program VittixDesigner;

{ The Lazarus build of the report designer. The forms and units are the ones in
  the folder above, which the Delphi project uses too. }

{$mode delphiunicode}

uses
  Interfaces, Forms, SysUtils,
  Frm.Main;

{$R *.res}
{$R ..\resources\vittix_app_icon.res}

begin
  Application.Scaled := False; // as in the Delphi designer
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Vittix Report Designer';
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
