unit Vittix.Report.Toolbox;

interface

uses
  Classes, Types, System.UITypes,
  Controls,
  Graphics, ImgList,
  StdCtrls,
  Vittix.Report.Objects;

/// <summary>
///   Name of the icon (as stored in the designer PNG icon resource) that
///   represents AClass. Shared by the docked toolbox and by the vertical
///   object tool strip, so both resolve the same artwork.
/// </summary>
function ReportObjectIconName(AClass: TReportObjectClass): string;

type
  TVittixReportToolbox = class(TListBox)
  private
    FOnToolSelected: TNotifyEvent;
    FSelectedClass: TReportObjectClass;
    FToolImages: TCustomImageList;

    procedure ReloadTools;
    procedure UpdateSelection;
    function ToolImageNameForClass(AClass: TReportObjectClass): string;
    function ToolImageIndexForClass(AClass: TReportObjectClass): Integer;

  protected
    procedure Click; override;
    procedure DrawItem(Index: Integer; Rect: TRect; State: TOwnerDrawState); override;

  public
    constructor Create(AOwner: TComponent); override;

    procedure RefreshToolList;

    property SelectedObjectClass: TReportObjectClass
      read FSelectedClass;
  published
    property TabOrder;
    property ToolImages: TCustomImageList
      read FToolImages write FToolImages;
    property OnToolSelected: TNotifyEvent
      read FOnToolSelected write FOnToolSelected;
  end;

procedure Register;

implementation

uses
  Vittix.Report.Bands,
  Vittix.Report.Objects.Barcode,
  Vittix.Report.Objects.Chart,
  Vittix.Report.Objects.CrossTab,
  Vittix.Report.Objects.Table,
  Vittix.Report.Objects.Unknown;

{ ================= Constructor ================= }

constructor TVittixReportToolbox.Create(AOwner: TComponent);
begin
  inherited;

  Style := lbOwnerDrawFixed;
  ItemHeight := 26;
  Sorted := False;
  ShowHint := True;
  Hint := 'Select a report object tool, then click the designer canvas to insert it.';
end;

{ ================= Load Tools ================= }

procedure TVittixReportToolbox.ReloadTools;
var
  C: TReportObjectClass;
begin
  Items.BeginUpdate;
  try
    Items.Clear;

    for C in GetRegisteredReportObjects do
      Items.AddObject(C.DisplayName, TObject(C));

  finally
    Items.EndUpdate;
  end;

  if Items.Count > 0 then
    ItemIndex := 0;

  UpdateSelection;
end;

procedure TVittixReportToolbox.RefreshToolList;
begin
  ReloadTools;
end;

{ ================= Selection ================= }

procedure TVittixReportToolbox.UpdateSelection;
begin
  if ItemIndex >= 0 then
    FSelectedClass :=
      TReportObjectClass(Items.Objects[ItemIndex])
  else
    FSelectedClass := nil;
end;

procedure TVittixReportToolbox.Click;
begin
  inherited;
  UpdateSelection;
  
  if Assigned(FOnToolSelected) then
    FOnToolSelected(Self);
end;

function ReportObjectIconName(AClass: TReportObjectClass): string;
begin
  if not Assigned(AClass) then
    Exit('description');

  if AClass.InheritsFrom(TReportLabelObject) then
    Exit('label_object');
  if AClass.InheritsFrom(TReportFieldObject) then
    Exit('datafield_object');
  if AClass.InheritsFrom(TReportMemoObject) then
    Exit('memo_object');
  if AClass.InheritsFrom(TReportImageObject) then
    Exit('image_object');
  if AClass.InheritsFrom(TReportBarcodeObject) then
    Exit('barcode_object');
  if AClass.InheritsFrom(TReportShapeObject) then
    Exit('shapes_object');
  if AClass.InheritsFrom(TReportLineObject) then
    Exit('line_object');
  if AClass.InheritsFrom(TReportSubReportObject) then
    Exit('subreport_object');
  if AClass.InheritsFrom(TReportTableObject) then
    Exit('table_object');
  if AClass.InheritsFrom(TReportTextObject) then
    Exit('text_object');
  if AClass.InheritsFrom(TReportChartObject) then
    Exit('analytics');
  if AClass.InheritsFrom(TReportCrossTabObject) then
    Exit('table_chart');
  if AClass.InheritsFrom(TReportUnknownObject) then
    Exit('help');
  if AClass.InheritsFrom(TReportBand) then
    Exit('table_rows');

  Result := 'description';
end;

function TVittixReportToolbox.ToolImageNameForClass(AClass: TReportObjectClass): string;
begin
  Result := ReportObjectIconName(AClass);
end;

function TVittixReportToolbox.ToolImageIndexForClass(AClass: TReportObjectClass): Integer;
begin
  Result := -1;
  if not Assigned(FToolImages) then
    Exit;

{$IFNDEF FPC} // LCL image lists have no names, so tools show text only there
  Result := FToolImages.GetIndexByName(ToolImageNameForClass(AClass));
{$ENDIF}
end;

procedure TVittixReportToolbox.DrawItem(Index: Integer; Rect: TRect; State: TOwnerDrawState);
const
  ICON_MARGIN = 4;
  TEXT_MARGIN = 6;
var
  ToolClass: TReportObjectClass;
  IconIndex: Integer;
  IconSize: Integer;
  TextRect: TRect;
begin
  if (Index < 0) or (Index >= Items.Count) then
    Exit;

  if Index = ItemIndex then
  begin
    Canvas.Brush.Color := clHighlight;
    Canvas.Font.Color := clHighlightText;
  end
  else
  begin
    Canvas.Brush.Color := Color;
    Canvas.Font.Color := Font.Color;
  end;
  Canvas.FillRect(Rect);

  ToolClass := TReportObjectClass(Items.Objects[Index]);
  IconIndex := ToolImageIndexForClass(ToolClass);
  TextRect := Rect;

  if Assigned(FToolImages) and (IconIndex >= 0) then
  begin
    IconSize := FToolImages.Height;
    FToolImages.Draw(Canvas,
      Rect.Left + ICON_MARGIN,
      Rect.Top + ((Rect.Height - IconSize) div 2),
      IconIndex, Enabled);
    Inc(TextRect.Left, ICON_MARGIN + FToolImages.Width + TEXT_MARGIN);
  end
  else
    Inc(TextRect.Left, ICON_MARGIN);

  Canvas.TextRect(TextRect,
    TextRect.Left,
    TextRect.Top + ((TextRect.Height - Canvas.TextHeight(Items[Index])) div 2),
    Items[Index]);

  if Focused and (Index = ItemIndex) then
    Canvas.DrawFocusRect(Rect);
end;

{ ================= Register ================= }

procedure Register;
begin
  RegisterComponents('Vittix Reporting', [TVittixReportToolbox]);
end;

end.
