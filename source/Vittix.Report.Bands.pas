unit Vittix.Report.Bands;

interface

uses
  SysUtils,
  Classes,
  Types,
  Graphics,
  Generics.Collections,
  Vittix.Report.Objects, // Keep here
  DB,
  Vittix.Report.PageSettings,
  Vittix.Report.Context;

type
  TReportBandType = (
    btReportTitle,    // 0 — Prints once at the top of the first page
    btPageHeader,     // 1 — Prints at the top of every page
    btMasterData,     // 2 — Prints once per data row
    btPageFooter,     // 3 — Prints at the bottom of every page
    btReportSummary,  // 4 — Prints once after all data
    btGroupHeader,    // 5 — Prints when the group field value changes (top)
    btGroupFooter,    // 6 — Prints when the group field value changes (bottom)
    // --- appended after v1; ordinals 7+ safe to add ---
    btColumnHeader,   // 7 — Below PageHeader; repeats after every group header
    btDetail,         // 8 — Detail rows; can bind to a secondary dataset
    btOverlay,         // 9 — Drawn last over the full page (watermark / stamp)
    btNoData,         // 10 - Prints once, after the page header, only when the data source has no rows
    btFirstPageHeader, // 11 - Replaces the page header on page 1 only
    btFirstPageFooter  // 12 - Replaces the page footer on page 1 only
  );

type
  { Which pages a page header/footer band serves: every page, or odd / even
    pages only. Other band types ignore it. }
  TPageVariant = (pvAll, pvOdd, pvEven);

type
  TReportBand = class(TReportObject)
  private
    FPageVariant:        TPageVariant;
    FBandType:           TReportBandType;
    FHeight:             Integer;
    FDataSetName:        string;
    FMasterField:        string;
    FDetailField:        string;
    FGroupLevel:         Integer;
    FGroupField:         string;
    FStartNewPage:       Boolean;
    FCanGrow:            Boolean;
    FCanShrink:          Boolean;
    FBackColor:          TColor;
    FColorEven:          TColor;
    FColorOdd:           TColor;
    FOverridePageSettings: Boolean;
    FPageSettings: TReportPageSettings;
    FBackColorTransparent: Boolean;
    FBackColorCondition: string;
    FOnBeforePrint:      string;
    FOnAfterPrint:       string;
    FBookmarkExpression: string;
    FChildren: TObjectList<TReportObject>;
  public
    constructor Create; override;
    destructor Destroy; override;

    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    property Children: TObjectList<TReportObject> read FChildren;

  published
    property BandType:  TReportBandType read FBandType  write FBandType;
    property Height:    Integer         read FHeight    write FHeight;
    property DataSetName: string        read FDataSetName write FDataSetName;
    property MasterField: string        read FMasterField write FMasterField;
    property DetailField: string        read FDetailField write FDetailField;
    property GroupField:  string        read FGroupField  write FGroupField;
    property GroupLevel:  Integer       read FGroupLevel  write FGroupLevel;
    property StartNewPage: Boolean      read FStartNewPage write FStartNewPage;
    property CanGrow:   Boolean         read FCanGrow   write FCanGrow   default False;
    property CanShrink: Boolean         read FCanShrink write FCanShrink default False;
    property BackColor: TColor          read FBackColor write FBackColor default clWhite;
    property ColorEven: TColor          read FColorEven write FColorEven default clNone;
    property ColorOdd:  TColor          read FColorOdd  write FColorOdd  default clNone;
    property PageVariant: TPageVariant  read FPageVariant write FPageVariant default pvAll;
    property OverridePageSettings: Boolean read FOverridePageSettings write FOverridePageSettings default False;
    property PageSettings: TReportPageSettings read FPageSettings;
    property BackColorTransparent: Boolean
                                        read FBackColorTransparent
                                        write FBackColorTransparent default True;
    property BackColorCondition: string read FBackColorCondition write FBackColorCondition;
    property OnBeforePrint: string read FOnBeforePrint write FOnBeforePrint;
    property OnAfterPrint:  string read FOnAfterPrint  write FOnAfterPrint;
    /// <summary>
    ///   Group header bands only: an expression (e.g. [Region]) evaluated each time
    ///   the band prints; a non-empty result becomes a PDF bookmark at the band
    ///   (nested by GroupLevel). Empty = no bookmark. Other band types ignore it.
    /// </summary>
    property BookmarkExpression: string
      read FBookmarkExpression write FBookmarkExpression;
  end;

implementation

uses
{$IFDEF FPC}
  Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
{$IFDEF FPC}
  Vittix.Compat.Windows,
{$ENDIF}
  Vittix.Report.Expressions,
  Vittix.Report.Utils;

constructor TReportBand.Create;
begin
  inherited Create;
  FHeight               := 40;
  FCanGrow              := False;
  FCanShrink            := False;
  FBackColor            := clWhite;
  FColorEven            := clNone;
  FColorOdd             := clNone;
  FPageVariant          := pvAll;
  FOverridePageSettings := False;
  FPageSettings         := TReportPageSettings.Create;
  FBackColorTransparent := True;
  FChildren := TObjectList<TReportObject>.Create(True);
end;

destructor TReportBand.Destroy;
begin
  FPageSettings.Free;
  FChildren.Free;
  inherited;
end;

procedure TReportBand.Draw(C: TCanvas; const Context: TExpressionContext);
var
  Obj:    TReportObject;
  BandR:  TRect;
  FillBackColor: Boolean;
  ConditionResult: Variant;
  ActualColor: TColor;
begin
  BandR := Rect(0, 0, Bounds.Right - Bounds.Left, FHeight);

  // Background fill
  FillBackColor := not FBackColorTransparent;
  ActualColor := FBackColor;
  
  if (Context.RowNumber > 0) then
  begin
    if (Context.RowNumber mod 2 = 0) and (FColorEven <> clNone) then
    begin
      FillBackColor := True;
      ActualColor := FColorEven;
    end
    else if (Context.RowNumber mod 2 = 1) and (FColorOdd <> clNone) then
    begin
      FillBackColor := True;
      ActualColor := FColorOdd;
    end;
  end;

  if FBackColorCondition <> '' then
  begin
    try
      ConditionResult := TReportExpression.Evaluate(FBackColorCondition, Context);
      FillBackColor := ConditionVariantToBool(ConditionResult);
    except
      FillBackColor := False;
    end;
  end;
  if FillBackColor then
  begin
    C.Brush.Color := ActualColor;
    C.Brush.Style := bsSolid;
    C.FillRect(BandR);
  end;

  // Draw children with DC offset so child Bounds are band-relative
  SaveDC(C.Handle);
  try
    for Obj in FChildren do
      if Obj.Visible then
        DrawReportObjectWithHooks(Obj, C, Context);
  finally
    RestoreDC(C.Handle, -1);
  end;
end;

initialization
  RegisterReportObject(TReportBand);

end.
