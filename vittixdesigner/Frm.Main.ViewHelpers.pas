unit Frm.Main.ViewHelpers;

interface

uses
  System.SysUtils,
  Vcl.ComCtrls,
  Vittix.Report.DesignerControl,
  Vittix.Report.Objects;

procedure ConfigureViewToggleButtons(
  AGrid, ASnap, ARuler, AMargin: TToolButton);
procedure UpdateStatusBar(AStatusBar: TStatusBar;
  ADesigner: TVittixReportDesigner; AModified: Boolean;
  const ACurrentFile: string;
  AErrorCount: Integer = 0; AWarningCount: Integer = 0;
  AComponentEditor: Boolean = False);

{ The file Save writes to after a command-line load: the input when the
  designer was opened on it directly, none for the component editor (which
  passes an output file) or when the load failed. }
function CommandLineCurrentFile(const AInput, AOutput: string;
  ALoaded: Boolean): string;

{ The status bar's file panel. }
function StatusFileText(const ACurrentFile: string;
  AComponentEditor, AModified: Boolean): string;

{ "2 errors, 1 warning"; empty when there is neither. }
function ProblemCountText(AErrors, AWarnings: Integer): string;

{ The status bar's text for one selected object that is not a band. }
function SelectionStatusText(AObj: TReportObject): string;

implementation

uses
  System.StrUtils,
  Vittix.Report.Bands,
  Frm.Main.Helpers,
  Frm.Main.Structure;

procedure ConfigureViewToggleButtons(
  AGrid, ASnap, ARuler, AMargin: TToolButton);
begin
  if Assigned(AGrid) then
  begin
    AGrid.Hint := 'Show or hide the designer grid';
    AGrid.ShowHint := True;
  end;

  if Assigned(ASnap) then
  begin
    ASnap.Hint := 'Snap moved and resized objects to the designer grid';
    ASnap.ShowHint := True;
  end;

  if Assigned(ARuler) then
  begin
    ARuler.Hint := 'Show or hide page rulers around the designer surface';
    ARuler.ShowHint := True;
  end;

  if Assigned(AMargin) then
  begin
    AMargin.Hint := 'Show or hide page margin guides';
    AMargin.ShowHint := True;
  end;
end;

function SelectionStatusText(AObj: TReportObject): string;
begin
  Result := 'Selected: ' + StructureObjectCaption(AObj) +
    ' | X=' + IntToStr(AObj.Bounds.Left) +
    ' Y=' + IntToStr(AObj.Bounds.Top) +
    ' W=' + IntToStr(AObj.Bounds.Width) +
    ' H=' + IntToStr(AObj.Bounds.Height) +
    ' | Resize: drag handles (Shift = constrain)';
end;

function CommandLineCurrentFile(const AInput, AOutput: string;
  ALoaded: Boolean): string;
begin
  if ALoaded and (AOutput = '') then
    Result := AInput
  else
    Result := '';
end;

function StatusFileText(const ACurrentFile: string;
  AComponentEditor, AModified: Boolean): string;
begin
  if ACurrentFile <> '' then
    Result := ExtractFileName(ACurrentFile)
  else if AComponentEditor then
    Result := 'Component report'
  else
    Result := 'New report (not saved)';
  if AModified then
    Result := Result + ' *';
end;

function ProblemCountText(AErrors, AWarnings: Integer): string;

  function Counted(ACount: Integer; const AWord: string): string;
  begin
    if ACount = 0 then
      Exit('');
    Result := Format('%d %s', [ACount, AWord]);
    if ACount > 1 then
      Result := Result + 's';
  end;

begin
  Result := Counted(AErrors, 'error');
  if (Result <> '') and (AWarnings > 0) then
    Result := Result + ', ';
  Result := Result + Counted(AWarnings, 'warning');
end;

procedure UpdateStatusBar(AStatusBar: TStatusBar;
  ADesigner: TVittixReportDesigner; AModified: Boolean;
  const ACurrentFile: string;
  AErrorCount: Integer = 0; AWarningCount: Integer = 0;
  AComponentEditor: Boolean = False);
var
  SelCount: Integer;
  Obj: TReportObject;
  FileText: string;
  InfoText: string;
begin
  if not Assigned(AStatusBar) or not Assigned(ADesigner) then
    Exit;

  SelCount := ADesigner.SelectedCount;

  // A selected band is not counted in SelectedCount, only reported as the
  // primary selection.
  Obj := ADesigner.PrimarySelected;
  if (SelCount = 0) and not Assigned(Obj) then
    AStatusBar.Panels[0].Text := 'No selection'
  else if SelCount <= 1 then
  begin
    if Assigned(Obj) then
    begin
      if Obj is TReportBand then
        AStatusBar.Panels[0].Text :=
          'Selected band: ' + BandTypeName(TReportBand(Obj).BandType) +
          IfThen(TReportBand(Obj).Name <> '', ' (' + TReportBand(Obj).Name + ')') +
          ' | Height=' + IntToStr(TReportBand(Obj).Height) +
          ' | Resize: drag the band edge'
      else
        AStatusBar.Panels[0].Text := SelectionStatusText(Obj);
    end
    else
      AStatusBar.Panels[0].Text := '1 object selected';
  end
  else
    AStatusBar.Panels[0].Text :=
      IntToStr(SelCount) + ' objects selected | Resize: drag the union handles (Shift = constrain)';

  // File panel (index 2). Panel 1 is reserved for the property hint written by
  // UpdatePropertyPanelHintForRow, so the two must not share a panel.
  if AStatusBar.Panels.Count > 2 then
  begin
    FileText := StatusFileText(ACurrentFile, AComponentEditor, AModified);
    AStatusBar.Panels[2].Text := FileText;
  end;

  // Full path is available on hover (the file panel itself is too narrow).
  AStatusBar.Hint := ACurrentFile;
  AStatusBar.ShowHint := ACurrentFile <> '';

  if AStatusBar.Panels.Count > 3 then
  begin
    InfoText := 'Zoom: ' + IntToStr(ADesigner.Zoom) + '%';
    if ADesigner.ShowGrid then
      InfoText := InfoText + ' | Grid';
    if ADesigner.SnapToGrid then
      InfoText := InfoText + ' | Snap';
    if (AErrorCount > 0) or (AWarningCount > 0) then
      InfoText := InfoText + ' | ' + ProblemCountText(AErrorCount, AWarningCount);
    AStatusBar.Panels[3].Text := InfoText;
  end;
end;

end.
