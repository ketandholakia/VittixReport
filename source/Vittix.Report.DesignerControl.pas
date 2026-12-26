unit Vittix.Report.DesignerControl;

(*
  Vittix.Report.DesignerControl  --  Full-featured report designer VCL control
  =============================================================================

  Features
  --------
  Band-aware page layout    Bands shown as labelled, colour-coded horizontal
                            zones stacked from the page top margin.
  Band resize               Drag the bottom separator of any band to change
                            its Height (undoable).
  Rulers                    Optional horizontal + vertical rulers (20 px).
  Page margins              Optional blue dotted guide lines.
  Grid + snap               Configurable dot-grid with snap-to-grid.
  Zoom                      Ctrl+MouseWheel or ZoomIn/ZoomOut/ZoomReset.
  Insert objects            BeginInsertObject -> click to place into the
                            active (last-clicked) band.
  Select / move / resize    Single-click, Ctrl+click multi-select, rubber-band.
                            Full 8-handle resize (all corners + edge midpoints).
  Alignment tools           AlignLeft/Right/Top/Bottom, SameWidth/Height,
                            DistributeH/V, CenterH/V.
  Z-order                   BringToFront / SendToBack (undoable).
  Keyboard shortcuts        Del=delete, Ctrl+A=select-all, Ctrl+C/V=copy/paste,
                            Ctrl+Z/Y=undo/redo, arrows=nudge, Esc=cancel insert.
  Undo/Redo                 Full history via TCommandManager.
  Events                    OnSelectionChanged, OnModified.
*)

interface

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows, Vittix.Compat.Messages,
{$ELSE}
  Winapi.Windows, Winapi.Messages,
{$ENDIF}
  Classes, Types, SysUtils, Math,
  Generics.Collections, Generics.Defaults,
  Controls, Graphics, Forms,
{$IFDEF FPC}
  Vittix.Compat.Graphics,
{$ENDIF}
  DB,
  Vittix.Report.Model, Vittix.Report.Objects, Vittix.Report.Bands,
  Vittix.Report.PageSettings, Vittix.Report.Context,
  Vittix.Report.Undo, Vittix.Report.Serializer, Clipbrd,
  Vittix.Report.CommandDispatcher,
  Vittix.Report.DesignerInteraction,
  Vittix.Report.LayoutHelpers,
  Vittix.Report.SelectionHelpers,
  Vittix.Report.DesignerInteractionController,
  Vittix.Report.LoadResult;

const
  RULER_W     = 20;   // ruler strip width/height (pixels)
  HANDLE_SZ   = 4;    // half-size of resize handle square
  MIN_OBJ_SZ  = 8;    // minimum object dimension (logical)
  MIN_BAND_H  = 10;   // minimum band height (logical)
  BAND_LBL_W  = 68;   // width of band label strip on page left (logical)
  BAND_HDR_H  = 14;   // band header height (logical)
  BAND_SEP_HT = 4;    // screen pixels - click zone for band-bottom separator
  MOVE_DRAG_THRESHOLD = 3; // screen pixels before a click becomes a drag

type
TDesignerGridUnit = (guCentimeters, guInches, guPixels, guPoints);

  TResizeHandle = Vittix.Report.DesignerInteraction.TResizeHandle;

  TBandLayout = TDesignerBandLayout;

  /// <summary>
  ///   Raised by SetReportJSON when a report fails to load.  The failed
  ///   input JSON is preserved verbatim by GetReportJSON (see
  ///   FReportLoadFailed) so a host DFM/component save cannot silently
  ///   overwrite the original file with a serialization of the stale
  ///  model.  Additive: existing callers are unaffected.
  /// </summary>
  TReportLoadErrorEvent = procedure(Sender: TObject; const AMessage: string) of object;

  { Raised when the user clicks a band separator (a click, not a resize drag) to ask
    the host to insert a band after ABand. }
  TDesignerBandInsertEvent = procedure(Sender: TObject; ABand: TReportBand) of object;

  TVittixReportDesigner = class(TCustomControl, IDesignerSurface)
  private
    { Report }
    FReport    : TReportModel;
    FOwnsReport: Boolean;
    FReportLoadFailed: Boolean; // true when last SetReportJSON failed
    FDataSet   : TDataSet;
    FDataSource: TDataSource;
    FReportJSON: string;   // DFM-persisted report definition

    { Appearance }
    FShowGrid   : Boolean;
    FSnapToGrid : Boolean;
      FSmartGuides: Boolean;
  FLastMousePos: TPoint;
  FMouseDownPos: TPoint;
  FInsertHoverBand: TReportBand;
  FInsertHoverY: Integer;
  FOnBandInsertRequest: TDesignerBandInsertEvent;
    FGridSize   : Integer;
    FGridUnit   : TDesignerGridUnit;
    FShowRulers : Boolean;
    FShowMargins: Boolean;
    FPageColor   : TColor;
    FCanvasColor : TColor;
    FBandGap     : Integer;
    FZoom       : Integer;

    { Uniform-zoom content layer.  Report objects are rendered once at 1:1
      logical page coordinates into this metafile and then scaled uniformly
      (StretchDraw) into the designer canvas, so that object geometry AND
      content metrics (fonts, padding, pen widths, ...) scale together.
      Interactive chrome (selection, handles, guides, band headers) is drawn
      separately in screen space.  Rebuilt by UpdateContentMetafile. }
    FContentMeta: TMetafile;

    { Observation channel for tests and soak instrumentation (DP-35 / M-17):
      incremented on every successful content-layer build; a cached repaint
      leaves it unchanged. }
    FContentBuildCount: Integer;

    { Content-layer cache generation (DP-35 / M-17).  TouchContent bumps
      FContentGeneration on every change that can alter what the layer bakes
      (band layout, edits, dataset, drag frames); the cached layer is valid
      while FContentBuiltGeneration equals it. }
    FContentGeneration: Integer;
    FContentBuiltGeneration: Integer;

    { Layout (recomputed when report changes) }
    FBandLayouts  : TDesignerBandLayouts;
    FObjectBandMap: TDictionary<TReportObject, TReportBand>;

    { Selection }
    FSelected  : TList<TReportObject>;
    FActiveBand: TReportBand;   // band context for new inserts

    { Insertion }
    FInsertClass: TReportObjectClass;

    { Mode + drag state }
    FInteractionController: TDesignerInteractionController;

    { Undo/redo }
    FCommands: TCommandDispatcher;

    { Clipboard }
    // FClipboard: TReportObject;  -- Removed, using system clipboard now

    { Batch paint suppression }
    FUpdateCount: Integer;

    { Events }
    FOnSelectionChanged: TNotifyEvent;
    FOnModified        : TNotifyEvent;
    FOnDataSetChanged  : TNotifyEvent;
    FOnViewChanged     : TNotifyEvent;
    FOnReportLoadError : TReportLoadErrorEvent;

    { Internal helpers - coordinate transforms }
    function  Scale(V: Integer): Integer;    // logical -> screen  (apply zoom)
    function  UnScale(V: Integer): Integer;  // screen  -> logical (remove zoom)
    function  PageLeft: Integer;
    function  PageTop: Integer;
    function  PageWidth: Integer;
    function  PageHeight: Integer;

    function  ScreenToPage(const P: TPoint): TPoint;

    { Layout }
    procedure ComputeBandLayouts;
    function  BandLayoutIndex(ABand: TReportBand): Integer;
    function  BandOwnerOf(Obj: TReportObject): TReportBand;
    function  OwnerListOf(Obj: TReportObject): TObjectList<TReportObject>;
    function  IndexInOwner(Obj: TReportObject): Integer;

    { Hit testing }
    function  BandSepHitTest(ScreenPt: TPoint; out HitBand: TReportBand): Boolean;
    function  BandHeaderHitTest(ScreenPt: TPoint; out HitBand: TReportBand): Boolean;
    function  BandHitTest(ScreenPt: TPoint; out HitBand: TReportBand): Boolean;
    function  ObjectHitTest(ScreenPt: TPoint; out HitObj: TReportObject): Boolean;
    function  HandleHitTest(ScreenPt: TPoint; out H: TResizeHandle): Boolean;

    { Object screen rect }
    function  ObjScreenRect(Obj: TReportObject): TRect;

    { Snap }
    function  SnapV(V: Integer): Integer;

    { Selection helpers }
    procedure AddToSelection(Obj: TReportObject);
    procedure RemoveFromSelection(Obj: TReportObject);
    procedure DoSelectionChanged;
    procedure DoModified;
    procedure DoViewChanged;

    { Property setters }
    procedure PrepareDisplayDataSet;
    procedure TouchContent;
    procedure SetDataSet(const V: TDataSet);
    procedure SetDataSource(const V: TDataSource);
    function  GetReportJSON: string;
    procedure SetReportJSON(const V: string);
    procedure SetZoom(const V: Integer);
    procedure SetShowGrid(const V: Boolean);
    procedure SetShowRulers(const V: Boolean);
    procedure SetShowMargins(const V: Boolean);
    procedure SetPageColor(const V: TColor);
    procedure SetCanvasColor(const V: TColor);
    procedure SetBandGap(const V: Integer);
    function  GridStepPx: Integer;

    function  GetPrimarySelected: TReportObject;
    function  GetSelectedCount: Integer;
    function  GetCanUndo: Boolean;
    function  GetCanRedo: Boolean;
    function  GetNextUndoName: string;
    function  GetNextRedoName: string;

    { Cursor }
    procedure UpdateCursor(X, Y: Integer);
    function  CursorForHandle(H: TResizeHandle): TCursor;

    { Paint sub-routines }
    procedure DrawPageBackground;
    procedure DrawMarginGuides;
    procedure DrawColumnGuides;
    procedure DrawGrid;
    procedure DrawBandZones;
    procedure DrawBandContentLive(ACanvas: TCanvas; const APageRect: TRect; const BL: TBandLayout);
    procedure DrawBandObjectOutlines;
    procedure DrawBandSelectionRects;
    procedure DrawBandHeaders;
    procedure DrawSelectionHandles;
    procedure DrawRubberBand;
    procedure DrawSmartGuides;
    procedure DrawDragReadout;
    procedure DrawBandInsertAffordance;
    procedure DrawEmptyReportHint;
    function  BandSeparatorY(ABand: TReportBand): Integer;
    procedure SetInsertHover(ABand: TReportBand; AY: Integer);
    procedure DrawRulers;
    procedure DrawInsertHint;

    { Mouse wheel }
    procedure WMMouseWheel(var Msg: TWMMouseWheel); message WM_MOUSEWHEEL;

  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;

  
    { IDesignerSurface }
    function GetCursor: TCursor;
    procedure SetCursor(Value: TCursor);
    procedure InvalidateContent;
    function GetSelected: TList<TReportObject>;
    function GetBandLayouts: TDesignerBandLayouts;
    procedure SetActiveBand(ABand: TReportBand);
    function GetActiveBand: TReportBand;
    function GetInsertClass: TReportObjectClass;
    procedure SetInsertClass(AClass: TReportObjectClass);
    function GetPageLeft: Integer;
    function GetPageTop: Integer;
    function GetPageWidth: Integer;
    function GetPageHeight: Integer;
    function GetMarginLeft: Integer;
    function GetZoom: Integer;
    function GetPageSettings: TReportPageSettings;
    function GetObjectBandMap: TDictionary<TReportObject, TReportBand>;
    function GetSmartGuides: Boolean;
    function GetOwnerComponent: TComponent;
    function GetGridSize: Integer;

  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;
    procedure UpdateSurfaceExtent;

    { Renders every band child at 1:1 logical page coordinates into
      ContentMetafile.  Returns False when the layer could not be produced.
      Called automatically by Paint. }
    function  UpdateContentMetafile: Boolean;

    { Renders the 1:1 content layer uniformly scaled into APageRect on
      ACanvas (the designer's uniform-zoom transform).  Returns False when
      the caller should fall back to live screen-space drawing.  Exposed so
      hosted surfaces (and regression tests) can reproduce the designer's
      uniform-zoom rendering without a window handle. }
    function  RenderContentTo(ACanvas: TCanvas; const APageRect: TRect): Boolean;
    property  ContentMetafile: TMetafile read FContentMeta;

    { Number of successful content-layer builds so far; unchanged across
      cached repaints (DP-35 / M-17 observation channel). }
    property  ContentBuildCount: Integer read FContentBuildCount;

    { Fallback for the uniform content layer: draws every band's children
      directly onto ACanvas at the current zoom.  Exposed so hosted surfaces
      (and regression tests) can reproduce the designer's live path without
      a window handle (DP-35 / M-17). }
    function  RenderContentLiveTo(ACanvas: TCanvas; const APageRect: TRect): Boolean;

    { Report management }
    procedure LoadReport(AReport: TReportModel; TakeOwnership: Boolean = False;
      ClearUndoHistory: Boolean = True);
    procedure NewReport;

    { Insert }
    procedure BeginInsertObject(AClass: TReportObjectClass);
    function AddBand(ABandType: TReportBandType): TReportBand;

    { Selection }
    procedure SelectObject(AObj: TReportObject);
    procedure SelectAllObjects;
    procedure ClearSelection;

    { Editing }
    procedure DeleteSelected;
    procedure CopySelection;
    procedure PasteSelection;

    { Alignment (all undoable) }
    procedure AlignLeft;
    procedure AlignRight;
    procedure AlignTop;
    procedure AlignBottom;
    procedure SameWidth;
    procedure SameHeight;
    procedure CenterH;
    procedure CenterV;
    procedure DistributeH;
    procedure DistributeV;

    { Z-order }
    procedure BringToFront;
    procedure SendToBack;

    { Zoom }
    procedure ZoomIn;
    procedure ZoomOut;
    procedure ZoomReset;

    { Undo / Redo }
    function  GetCommands: TCommandDispatcher;
    procedure Undo;
    procedure Redo;
    { Batch update (suppress repaints) }
    procedure BeginUpdate;
    procedure EndUpdate;

    { Dataset helpers }
    function  GetFieldNames: TArray<string>;
    function  InsertFieldObject(const AFieldName: string): Boolean;
    function  InsertFieldObjectAt(const AFieldName: string; X, Y: Integer): Boolean;
    function  InsertTextObjectAt(const AText: string; X, Y: Integer): Boolean;

    { Rebuild internal band/object layout after external report mutations }
    procedure RebuildLayout;

    { Geometry: AObj's rectangle in this control's client coordinates (empty
      rectangle when the object is not part of the current layout). }
    function  ObjectClientRect(AObj: TReportObject): TRect;

    property Report          : TReportModel  read FReport;
    property PrimarySelected : TReportObject read GetPrimarySelected;
    property SelectedCount   : Integer       read GetSelectedCount;
    property CanUndo         : Boolean       read GetCanUndo;
    property CanRedo         : Boolean       read GetCanRedo;
    property NextUndoName    : string        read GetNextUndoName;
    property NextRedoName    : string        read GetNextRedoName;
    property Commands        : TCommandDispatcher read GetCommands;

  published
    property Align;
    property Color default $00E8E8E8;
    property TabOrder;

    property DataSet    : TDataSet   read FDataSet    write SetDataSet;
    property DataSource : TDataSource read FDataSource write SetDataSource;

    { Serialised report definition â€” persisted to the host form's DFM file.
      The component editor reads/writes this automatically when the IDE
      designer is opened and closed. }
    property ReportJSON : string     read GetReportJSON write SetReportJSON;
    property SmartGuides: Boolean read FSmartGuides write FSmartGuides default True;
    { Clicking a band separator asks the host to insert a band after that band. }
    property OnBandInsertRequest: TDesignerBandInsertEvent
      read FOnBandInsertRequest write FOnBandInsertRequest;
    property ShowGrid   : Boolean  read FShowGrid   write SetShowGrid   default True;
    property SnapToGrid : Boolean  read FSnapToGrid write FSnapToGrid   default True;
    property GridSize   : Integer  read FGridSize   write FGridSize     default 8;
    property GridUnit   : TDesignerGridUnit read FGridUnit write FGridUnit default guPixels;
    property ShowRulers : Boolean  read FShowRulers write SetShowRulers default True;
    property ShowMargins: Boolean  read FShowMargins write SetShowMargins default True;
    property PageColor  : TColor   read FPageColor   write SetPageColor   default clWhite;
    property CanvasColor: TColor   read FCanvasColor write SetCanvasColor default $00808080;
    property BandGap    : Integer  read FBandGap     write SetBandGap     default 4;
    property Zoom       : Integer  read FZoom       write SetZoom       default 100;

    property OnSelectionChanged: TNotifyEvent
      read FOnSelectionChanged write FOnSelectionChanged;
    property OnModified: TNotifyEvent
      read FOnModified write FOnModified;
    property OnDataSetChanged: TNotifyEvent
      read FOnDataSetChanged write FOnDataSetChanged;
    property OnViewChanged: TNotifyEvent
      read FOnViewChanged write FOnViewChanged;
    property OnReportLoadError: TReportLoadErrorEvent
      read FOnReportLoadError write FOnReportLoadError;
    property OnDblClick;
    property OnDragOver;
    property OnDragDrop;
  end;

procedure Register;


implementation

uses
  Vittix.Report.Utils;

const
  BAND_COLORS: array[TReportBandType] of TColor = (
    $00FFF0F0,  // btReportTitle   pale rose
    $00F0F0FF,  // btPageHeader    pale blue
    $00FFFFFF,  // btMasterData    white
    $00F0F0FF,  // btPageFooter    pale blue
    $00FFFFF0,  // btReportSummary pale yellow
    $00FFF8F0,  // btGroupHeader   pale peach
    $00F0FFF0,  // btGroupFooter   pale green
    $00E0F4FF,  // btColumnHeader  pale cyan
    $00FFFFFF,  // btDetail        white (same as MasterData)
    $00ECE8FF,   // btOverlay       pale lavender
    $00E8F0FF,   // btNoData        pale apricot
    $00F8F0E8,   // btFirstPageHeader pale sky
    $00F8F0E8    // btFirstPageFooter pale sky
  );

  BAND_LABEL_COLORS: array[TReportBandType] of TColor = (
    $00C08080,  // btReportTitle
    $00A0B0D0,  // btPageHeader
    $00909090,  // btMasterData
    $00A0B0D0,  // btPageFooter
    $00B0B068,  // btReportSummary
    $00D0A070,  // btGroupHeader
    $0080B080,  // btGroupFooter
    $00609898,  // btColumnHeader  teal
    $00909090,  // btDetail
    $007878A0,   // btOverlay       slate
    $006090C0,   // btNoData        amber
    $00C0A080,   // btFirstPageHeader
    $00C0A080    // btFirstPageFooter
  );

  BAND_LABELS: array[TReportBandType] of string = (
    'Title',         'Page Header',
    'Master Data',   'Page Footer',
    'Summary',       'Group Header',
    'Group Footer',  'Column Header',
    'Detail',        'Overlay',
    'No Data',
    'First Page Header', 'First Page Footer'
  );

  BAND_ORDER: array[TReportBandType] of Integer = (
    0,   // btReportTitle
    1,   // btPageHeader
    20,  // btMasterData
    50,  // btPageFooter
    60,  // btReportSummary
    10,  // btGroupHeader
    40,  // btGroupFooter
    2,   // btColumnHeader  â€” sorted just below PageHeader
    20,  // btDetail        â€” same sort order as MasterData
    70,   // btOverlay       â€” after everything
    25,  // btNoData        - after the master rows
    1,   // btFirstPageHeader - beside the page header
    50   // btFirstPageFooter - beside the page footer
  );

{ -- Register ---------------------------------------------------------------- }

procedure Register;
begin
  // RegisterComponents('VittixReport', [TVittixReportDesigner]);
end;

{ -- TVittixReportDesigner --------------------------------------------------- }

constructor TVittixReportDesigner.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FInteractionController := TDesignerInteractionController.Create(Self);
  ControlStyle := ControlStyle + [csOpaque, csDoubleClicks];
  DoubleBuffered := True;
  TabStop      := True;
  Width        := 640;
  Height       := 480;
  Color        := $00E8E8E8;

  FReport     := TReportModel.Create;
  FOwnsReport := True;

  FSelected         := TList<TReportObject>.Create;
  FObjectBandMap    := TDictionary<TReportObject, TReportBand>.Create;
  FCommands         := TCommandDispatcher.Create;

  FZoom        := 100;
  FShowGrid    := True;
  FSnapToGrid  := True;
  FSmartGuides := True;
  FGridSize    := 8;
  FGridUnit    := guPixels;
  FShowRulers  := True;
  FShowMargins := True;
  FPageColor   := clWhite;
  FCanvasColor := $00808080;
  FBandGap     := 4;
  FContentBuildCount := 0;
  FContentGeneration  := 0;
  FContentBuiltGeneration := -1;
  ComputeBandLayouts;
end;

destructor TVittixReportDesigner.Destroy;
begin
  FInteractionController.Free;
  FCommands.Free;
  FObjectBandMap.Free;
  FSelected.Free;
  FContentMeta.Free;
  if FOwnsReport then
    FReport.Free;
  inherited;
end;

{ -- Coordinate transforms -------------------------------------------------- }

function TVittixReportDesigner.Scale(V: Integer): Integer;
begin
  Result := MulDiv(V, FZoom, 100);
end;

function TVittixReportDesigner.UnScale(V: Integer): Integer;
begin
  if FZoom = 0 then Exit(V);
  Result := MulDiv(V, 100, FZoom);
end;

function TVittixReportDesigner.PageLeft: Integer;
var
  BaseLeft, AvailW: Integer;
begin
  if FShowRulers then BaseLeft := RULER_W else BaseLeft := 0;
  AvailW := ClientWidth - BaseLeft;
  if PageWidth < AvailW then
    Result := BaseLeft + (AvailW - PageWidth) div 2
  else
    Result := BaseLeft;
end;

function TVittixReportDesigner.PageTop: Integer;
var
  BaseTop, AvailH: Integer;
begin
  if FShowRulers then BaseTop := RULER_W else BaseTop := 0;
  AvailH := ClientHeight - BaseTop;
  if PageHeight < AvailH then
    Result := BaseTop + (AvailH - PageHeight) div 2
  else
    Result := BaseTop;
end;

function TVittixReportDesigner.PageWidth: Integer;
begin
  Result := Scale(FReport.PageSettings.PageWidth);
end;

function TVittixReportDesigner.PageHeight: Integer;
begin
  Result := Scale(FReport.PageSettings.PageHeight);
end;

function TVittixReportDesigner.ScreenToPage(const P: TPoint): TPoint;
begin
  Result := DesignerScreenToPage(P, PageLeft, PageTop, FReport.PageSettings.Margins.Left, FZoom);
end;

function TVittixReportDesigner.GridStepPx: Integer;
begin
  case FGridUnit of
    guCentimeters: Result := Round(FGridSize * 96 / 2.54);
    guInches:      Result := Round(FGridSize * 96);
    guPixels:      Result := FGridSize;
    guPoints:      Result := Round(FGridSize * 96 / 72);
  else
    Result := FGridSize;
  end;
  if Result < 1 then
    Result := 1;
end;

{ -- Layout ------------------------------------------------------------------ }

function CompareBandLayouts(const L, R: TDesignerBandLayout): Integer;
begin
  Result := BAND_ORDER[L.Band.BandType] - BAND_ORDER[R.Band.BandType];
  if Result = 0 then
    Result := L.Band.GroupLevel - R.Band.GroupLevel;
end;

procedure TVittixReportDesigner.ComputeBandLayouts;
begin
  TouchContent;
  FBandLayouts := BuildBandLayouts(
    FReport,
    nil,
    CompareBandLayouts,
    FReport.PageSettings.Margins.Top,
    FBandGap,
    FObjectBandMap);
end;

function TVittixReportDesigner.BandLayoutIndex(ABand: TReportBand): Integer;
var I: Integer;
begin
  Result := -1;
  for I := 0 to High(FBandLayouts) do
    if FBandLayouts[I].Band = ABand then
      Exit(I);
end;

function TVittixReportDesigner.BandOwnerOf(Obj: TReportObject): TReportBand;
begin
  if not FObjectBandMap.TryGetValue(Obj, Result) then
    Result := nil;
end;

function TVittixReportDesigner.OwnerListOf(Obj: TReportObject): TObjectList<TReportObject>;
var Band: TReportBand;
begin
  Band := BandOwnerOf(Obj);
  if Assigned(Band) then
    Result := Band.Children
  else
    Result := nil;
end;

function TVittixReportDesigner.IndexInOwner(Obj: TReportObject): Integer;
var
  List: TObjectList<TReportObject>;
begin
  List := OwnerListOf(Obj);
  if Assigned(List) then
    Result := List.IndexOf(Obj)
  else
    Result := -1;
end;

{ -- Object screen rect ----------------------------------------------------- }

function TVittixReportDesigner.ObjScreenRect(Obj: TReportObject): TRect;
begin
  Result := DesignerObjScreenRect(
    Obj, FBandLayouts, PageLeft, PageTop, FReport.PageSettings.Margins.Left, FZoom,
    FReport.PageSettings, BandOwnerOf, BandLayoutIndex);
end;

function TVittixReportDesigner.ObjectClientRect(AObj: TReportObject): TRect;
var
  Idx: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if not Assigned(AObj) or not Assigned(FReport) then
    Exit;

  if AObj is TReportBand then
  begin
    // Bands carry no object bounds; take their rectangle from the band layout
    // (band header strip plus the band body) so callers can reveal whole bands.
    Idx := BandLayoutIndex(TReportBand(AObj));
    if (Idx < 0) or (Idx > High(FBandLayouts)) then
      Exit;

    Result.Left := PageLeft;
    Result.Right := PageLeft + MulDiv(FReport.PageSettings.PageWidth, FZoom, 100);
    Result.Top := PageTop + MulDiv(FBandLayouts[Idx].Y, FZoom, 100);
    Result.Bottom := PageTop + MulDiv(FBandLayouts[Idx].Y +
      FBandLayouts[Idx].Height + BAND_HDR_H, FZoom, 100);
    Exit;
  end;

  try
    Result := ObjScreenRect(AObj);
  except
    // An object that is not in the current layout has no rectangle; callers
    // treat the empty rectangle as "nothing to scroll to".
    Result := Rect(0, 0, 0, 0);
  end;
end;

{ -- Hit testing ------------------------------------------------------------ }

function TVittixReportDesigner.BandSepHitTest(ScreenPt: TPoint;
  out HitBand: TReportBand): Boolean;
begin
  Result := DesignerBandSepHitTest(ScreenPt, FBandLayouts, PageTop, FZoom, HitBand);
end;

function TVittixReportDesigner.BandHitTest(ScreenPt: TPoint;
  out HitBand: TReportBand): Boolean;
var
  I: Integer;
  BL: TBandLayout;
  BandRect: TRect;
  PM: TReportMargins;
  PrintableW: Integer;
begin
  Result := False;
  HitBand := nil;
  PM := FReport.PageSettings.Margins;
  PrintableW := PageWidth - Scale(PM.Left) - Scale(PM.Right);
  if PrintableW < 0 then
    PrintableW := 0;

  for I := High(FBandLayouts) downto 0 do
  begin
    BL := FBandLayouts[I];
    BandRect := Rect(
      PageLeft + Scale(PM.Left),
      PageTop + Scale(BL.Y),
      PageLeft + Scale(PM.Left) + PrintableW,
      PageTop + Scale(BL.Y + BL.Height + BAND_HDR_H));
    if PtInRect(BandRect, ScreenPt) then
    begin
      HitBand := BL.Band;
      Exit(True);
    end;
  end;
end;

function TVittixReportDesigner.BandHeaderHitTest(ScreenPt: TPoint;
  out HitBand: TReportBand): Boolean;
var
  I: Integer;
  BL: TBandLayout;
  HeaderRect: TRect;
  PM: TReportMargins;
  PrintableW: Integer;
begin
  Result := False;
  HitBand := nil;
  PM := FReport.PageSettings.Margins;
  PrintableW := PageWidth - Scale(PM.Left) - Scale(PM.Right);
  if PrintableW < 0 then
    PrintableW := 0;

  for I := High(FBandLayouts) downto 0 do
  begin
    BL := FBandLayouts[I];
    HeaderRect := Rect(
      PageLeft + Scale(PM.Left),
      PageTop + Scale(BL.Y),
      PageLeft + Scale(PM.Left) + PrintableW,
      PageTop + Scale(BL.Y + BAND_HDR_H));
    if PtInRect(HeaderRect, ScreenPt) then
    begin
      HitBand := BL.Band;
      Exit(True);
    end;
  end;
end;

function TVittixReportDesigner.ObjectHitTest(ScreenPt: TPoint;
  out HitObj: TReportObject): Boolean;
begin
  Result := DesignerObjectHitTest(
    ScreenPt, FBandLayouts, PageLeft, PageTop, FReport.PageSettings.Margins.Left, FZoom,
    FReport.PageSettings, BandOwnerOf, BandLayoutIndex, HitObj);
end;

function TVittixReportDesigner.HandleHitTest(ScreenPt: TPoint;
  out H: TResizeHandle): Boolean;
begin
  Result := DesignerHandleHitTest(
    ScreenPt, FBandLayouts, PageLeft, PageTop, FReport.PageSettings.Margins.Left, FZoom,
    FReport.PageSettings, BandOwnerOf, BandLayoutIndex, FSelected, H);
end;

{ -- Snap ------------------------------------------------------------------- }

function TVittixReportDesigner.SnapV(V: Integer): Integer;
begin
  Result := DesignerSnapV(V, GridStepPx, FSnapToGrid);
end;

{ -- Selection -------------------------------------------------------------- }

procedure TVittixReportDesigner.AddToSelection(Obj: TReportObject);
begin
  if not FSelected.Contains(Obj) then
  begin
    FSelected.Add(Obj);
    DoSelectionChanged;
  end;
end;

procedure TVittixReportDesigner.RemoveFromSelection(Obj: TReportObject);
begin
  if FSelected.Remove(Obj) >= 0 then
    DoSelectionChanged;
end;

procedure TVittixReportDesigner.ClearSelection;
begin
  if FSelected.Count > 0 then
  begin
    FSelected.Clear;
    DoSelectionChanged;
  end;
end;

procedure TVittixReportDesigner.DoSelectionChanged;
begin
  Invalidate;
  if Assigned(FOnSelectionChanged) then
    FOnSelectionChanged(Self);
end;

procedure TVittixReportDesigner.DoModified;
begin
  TouchContent;
  if FUpdateCount = 0 then
    Invalidate;
  if Assigned(FOnModified) then
    FOnModified(Self);
end;

procedure TVittixReportDesigner.DoViewChanged;
begin
  if Assigned(FOnViewChanged) then
    FOnViewChanged(Self);
end;

{ -- Public interface ------------------------------------------------------- }

procedure TVittixReportDesigner.LoadReport(AReport: TReportModel;
  TakeOwnership: Boolean; ClearUndoHistory: Boolean);
begin
  FReportLoadFailed := False;
  if FOwnsReport then FReport.Free;
  FReport      := AReport;
  FOwnsReport  := TakeOwnership;
  FSelected.Clear;
  FActiveBand  := nil;
  if ClearUndoHistory then
    FCommands.Clear;
  FBandLayouts := nil;
  FObjectBandMap.Clear;
  PrepareDisplayDataSet;
  ComputeBandLayouts;
  UpdateSurfaceExtent;
  Invalidate;
  // Notify the host (designer EXE field panel) that the dataset may have changed.
  // This causes the "Dataset Fields" panel to refresh from the newly loaded report.
  if Assigned(FOnDataSetChanged) then
    FOnDataSetChanged(Self);
end;

procedure TVittixReportDesigner.NewReport;
var R: TReportModel;
begin
  R := TReportModel.Create;
  LoadReport(R, True);
end;

procedure TVittixReportDesigner.BeginInsertObject(AClass: TReportObjectClass);
begin
  FInsertClass := AClass;
  FInteractionController.Mode := dmInsert;
  Cursor       := crCross;
  ClearSelection;
end;

function TVittixReportDesigner.AddBand(ABandType: TReportBandType): TReportBand;
var
  Cmd: TInsertObjectCommand;
begin
  Result := TReportBand.Create;
  Result.BandType := ABandType;
  Result.Height := 40;
  Cmd := TInsertObjectCommand.Create(FReport.Objects, Result);
  Cmd.ActionName := 'Add Band';
  FCommands.DoCommand(Cmd);
  ComputeBandLayouts;
  SelectObject(Result);
  DoModified;
end;

procedure TVittixReportDesigner.SelectObject(AObj: TReportObject);
begin
  DesignerSelectObject(FSelected, FActiveBand, AObj, BandOwnerOf, FOnSelectionChanged, Self);
end;

procedure TVittixReportDesigner.SelectAllObjects;
begin
  DesignerSelectAllObjects(FSelected, FBandLayouts, FOnSelectionChanged, Self);
end;

procedure TVittixReportDesigner.DeleteSelected;
var
  Objs   : TArray<TReportObject>;
  Owners : TArray<TObjectList<TReportObject>>;
  Indices: TArray<Integer>;
  I      : Integer;
  Obj    : TReportObject;
  Cmd    : TDeleteObjectsCommand;
  BandCmd: TDeleteBandCommand;
  ActiveBand: TReportBand;
  BandIdx: Integer;
begin
  if FSelected.Count = 0 then
  begin
    ActiveBand := FActiveBand;
    if not Assigned(ActiveBand) then
      Exit;

    BandIdx := FReport.Objects.IndexOf(ActiveBand);
    if BandIdx < 0 then
      Exit;

    FSelected.Clear;
    FActiveBand := nil;
    BandCmd := TDeleteBandCommand.Create(FReport.Objects, ActiveBand, BandIdx);
    FCommands.DoCommand(BandCmd);
    ComputeBandLayouts;
    DoModified;
    Exit;
  end;
  SetLength(Objs,    FSelected.Count);
  SetLength(Owners,  FSelected.Count);
  SetLength(Indices, FSelected.Count);
  for I := 0 to FSelected.Count - 1 do
  begin
    Obj        := FSelected[I];
    Objs[I]    := Obj;
    Owners[I]  := OwnerListOf(Obj);
    Indices[I] := IndexInOwner(Obj);
  end;
  ClearSelection;
  Cmd := TDeleteObjectsCommand.Create(Objs, Owners, Indices);
  FCommands.DoCommand(Cmd);
  ComputeBandLayouts;
  DoModified;
end;

procedure TVittixReportDesigner.CopySelection;
var
  S: string;
begin
  if FSelected.Count = 0 then Exit;
  S := TReportSerializer.SerializeObjectListToJSON(FSelected.ToArray);
  Clipboard.AsText := S;
end;

procedure TVittixReportDesigner.PasteSelection;
var
  S: string;
  Objects: TArray<TReportObject>;
  Obj : TReportObject;
  Band: TReportBand;
  Cmd : TInsertObjectCommand;
  Macro: TMacroCommand;
  I: Integer;
begin
  if not Clipboard.HasFormat(CF_TEXT) then Exit;
  S := Clipboard.AsText;
  if S = '' then Exit;
  if not Assigned(FActiveBand) then Exit;
  
  Objects := TReportSerializer.DeserializeObjectListFromJSON(S);
  if Length(Objects) = 0 then Exit;
  
  Band := FActiveBand;
  
  if Length(Objects) = 1 then
  begin
    Obj := Objects[0];
    Obj.Bounds := Bounds(Obj.Bounds.Left + 8, Obj.Bounds.Top + 8,
                         Obj.Bounds.Width, Obj.Bounds.Height);
    Cmd := TInsertObjectCommand.Create(Band.Children, Obj);
    Cmd.ActionName := 'Paste Object';
    FCommands.DoCommand(Cmd);
    FObjectBandMap.AddOrSetValue(Obj, Band);
    ClearSelection;
    AddToSelection(Obj);
  end
  else
  begin
    Macro := TMacroCommand.Create;
    Macro.ActionName := 'Paste Objects';
    ClearSelection;
    for I := 0 to High(Objects) do
    begin
      Obj := Objects[I];
      Obj.Bounds := Bounds(Obj.Bounds.Left + 8, Obj.Bounds.Top + 8,
                           Obj.Bounds.Width, Obj.Bounds.Height);
      Cmd := TInsertObjectCommand.Create(Band.Children, Obj);
      Macro.Add(Cmd);
      FObjectBandMap.AddOrSetValue(Obj, Band);
      AddToSelection(Obj);
    end;
    FCommands.DoCommand(Macro);
  end;
  
  DoModified;
end;

{ -- Alignment -------------------------------------------------------------- }

procedure TVittixReportDesigner.AlignLeft;
begin
  DesignerAlignLeft(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.AlignRight;
begin
  DesignerAlignRight(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.AlignTop;
begin
  DesignerAlignTop(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.AlignBottom;
begin
  DesignerAlignBottom(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.SameWidth;
begin
  DesignerSameWidth(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.SameHeight;
begin
  DesignerSameHeight(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.CenterH;
begin
  DesignerCenterH(FSelected, FCommands, DoModified, PageWidth);
end;

procedure TVittixReportDesigner.CenterV;
begin
  DesignerCenterV(FSelected, FCommands, DoModified, BandOwnerOf);
end;

procedure TVittixReportDesigner.DistributeH;
begin
  DesignerDistributeH(FSelected, FCommands, DoModified);
end;

procedure TVittixReportDesigner.DistributeV;
begin
  DesignerDistributeV(FSelected, FCommands, DoModified);
end;

{ -- Z-order ---------------------------------------------------------------- }

procedure TVittixReportDesigner.BringToFront;
var
  Obj : TReportObject;
  List: TObjectList<TReportObject>;
  From: Integer;
  Cmd : TZOrderCommand;
begin
  if FSelected.Count = 0 then Exit;
  Obj  := FSelected[FSelected.Count - 1];
  List := OwnerListOf(Obj);
  if List = nil then Exit;
  From := List.IndexOf(Obj);
  if From < 0 then Exit;
  Cmd := TZOrderCommand.Create(List, Obj, From, List.Count - 1);
  Cmd.ActionName := 'Bring To Front';
  FCommands.DoCommand(Cmd);
  DoModified;
end;

procedure TVittixReportDesigner.SendToBack;
var
  Obj : TReportObject;
  List: TObjectList<TReportObject>;
  From: Integer;
  Cmd : TZOrderCommand;
begin
  if FSelected.Count = 0 then Exit;
  Obj  := FSelected[FSelected.Count - 1];
  List := OwnerListOf(Obj);
  if List = nil then Exit;
  From := List.IndexOf(Obj);
  if From < 0 then Exit;
  Cmd := TZOrderCommand.Create(List, Obj, From, 0);
  Cmd.ActionName := 'Send To Back';
  FCommands.DoCommand(Cmd);
  DoModified;
end;

{ -- Zoom ------------------------------------------------------------------- }

procedure TVittixReportDesigner.ZoomIn;   begin SetZoom(FZoom + 10); end;
procedure TVittixReportDesigner.ZoomOut;  begin SetZoom(FZoom - 10); end;
procedure TVittixReportDesigner.ZoomReset;begin SetZoom(100);        end;

{ -- Undo/Redo -------------------------------------------------------------- }

procedure TVittixReportDesigner.Undo;
begin
  FCommands.Undo;
  ComputeBandLayouts;
  DoModified;
end;

procedure TVittixReportDesigner.Redo;
begin
  FCommands.Redo;
  ComputeBandLayouts;
  DoModified;
end;

{ -- Batch update ----------------------------------------------------------- }

procedure TVittixReportDesigner.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TVittixReportDesigner.EndUpdate;
begin
  if FUpdateCount > 0 then
    Dec(FUpdateCount);
  if FUpdateCount = 0 then
    Invalidate;
end;

procedure TVittixReportDesigner.RebuildLayout;
begin
  ComputeBandLayouts;
  UpdateSurfaceExtent;
  Invalidate;
end;

{ -- Property accessors ----------------------------------------------------- }

function TVittixReportDesigner.GetPrimarySelected: TReportObject;
begin
  if FSelected.Count > 0 then
    Result := FSelected[FSelected.Count - 1]
  else if Assigned(FActiveBand) then
    Result := FActiveBand
  else
    Result := nil;
end;

function TVittixReportDesigner.GetSelectedCount: Integer;
begin
  Result := FSelected.Count;
end;

function TVittixReportDesigner.GetCanUndo: Boolean;
begin
  Result := FCommands.CanUndo;
end;

function TVittixReportDesigner.GetCanRedo: Boolean;
begin
  Result := FCommands.CanRedo;
end;

function TVittixReportDesigner.GetNextUndoName: string;
begin
  Result := FCommands.NextUndoName;
end;

function TVittixReportDesigner.GetNextRedoName: string;
begin
  Result := FCommands.NextRedoName;
end;

function TVittixReportDesigner.GetCommands: TCommandDispatcher;
begin
  Result := FCommands;
end;

procedure TVittixReportDesigner.TouchContent;
begin
  { DP-35 / M-17: mark the cached content layer stale.  Called from every
    path that can change what the layer bakes (band layout, edits, dataset,
    drag frames). }
  Inc(FContentGeneration);
end;

procedure TVittixReportDesigner.PrepareDisplayDataSet;
begin
  if not Assigned(FDataSet) or not FDataSet.Active then
    Exit;

  try
    if not FDataSet.IsEmpty and FDataSet.Eof then
      FDataSet.First;
  except
    // Keep designer painting non-fatal for datasets that do not support First
    // or raise while repositioning.
  end;
end;

procedure TVittixReportDesigner.SetDataSet(const V: TDataSet);
begin
  TouchContent;
  FDataSet := V;
  PrepareDisplayDataSet;
  if Assigned(FOnDataSetChanged) then
    FOnDataSetChanged(Self);
  Invalidate;
end;

procedure TVittixReportDesigner.SetDataSource(const V: TDataSource);
begin
  if FDataSource = V then Exit;

  // Stop watching the old DataSource
  if Assigned(FDataSource) then
    FDataSource.RemoveFreeNotification(Self);

  FDataSource := V;

  // Watch the new DataSource so we're notified if it's freed
  if Assigned(FDataSource) then
    FDataSource.FreeNotification(Self);

  // Sync FDataSet from the new source (nil is fine)
  if Assigned(FDataSource) then
    SetDataSet(FDataSource.DataSet)
  else
    SetDataSet(nil);
end;

procedure TVittixReportDesigner.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) then
  begin
    if AComponent = FDataSource then
    begin
      FDataSource := nil;
      SetDataSet(nil);
    end
    else if AComponent = FDataSet then
      SetDataSet(nil);
  end;
end;

function TVittixReportDesigner.GetReportJSON: string;
begin
  // If the last load failed, the live model does NOT represent the
  // requested report.  Always return the original input JSON verbatim so a
  // host DFM/component save cannot silently overwrite the original file with
  // a serialization of the stale model (forward-compat data-loss guard).
  if FReportLoadFailed then
    Result := FReportJSON
  else if Assigned(FReport) then
    Result := TReportSerializer.SaveToJSON(FReport)
  else
    Result := FReportJSON;
end;

procedure TVittixReportDesigner.SetReportJSON(const V: string);
var
  LoadResult: TReportLoadResult;
begin
  FReportJSON := V;
  FReportLoadFailed := False;
  if V = '' then
  begin
    NewReport;  // reset to blank
    Exit;
  end;

  // Transactional load: deserialize into temporary model first
  LoadResult := TReportSerializer.LoadFromJSONEx(V);
  try
    if LoadResult.Success then
    begin
      // Commit: replace the active model with the validated temporary model
      LoadReport(LoadResult.ExtractModel, True {take ownership});
      FReportLoadFailed := False;
    end
    else
    begin
      // Failure: keep the previously-loaded model intact and remember the
      // failure so GetReportJSON returns the original input (not a
      // serialization of the stale model).  Surface the error via event.
      FReportLoadFailed := True;
      if Assigned(FOnReportLoadError) then
        FOnReportLoadError(Self, LoadResult.Errors[0]);
    end;
  finally
    LoadResult.Free;
  end;
end;

function TVittixReportDesigner.GetFieldNames: TArray<string>;
var
  I: Integer;
begin
  Result := [];
  if Assigned(FReport) and (FReport.FieldNames.Count > 0) then
  begin
    // Standalone designer: no live DB â€” use field names embedded in the .vrt file
    SetLength(Result, FReport.FieldNames.Count);
    for I := 0 to FReport.FieldNames.Count - 1 do
      Result[I] := FReport.FieldNames[I];
  end
  else if Assigned(FDataSet) and FDataSet.Active and (FDataSet.FieldCount > 0) then
  begin
    // Fall back to the connected design-time/sample dataset when the report has no schema.
    SetLength(Result, FDataSet.FieldCount);
    for I := 0 to FDataSet.FieldCount - 1 do
      Result[I] := FDataSet.Fields[I].FieldName;
  end;
end;

function TVittixReportDesigner.InsertFieldObject(const AFieldName: string): Boolean;
begin
  Result := InsertFieldObjectAt(AFieldName, -1, -1);
end;

function TVittixReportDesigner.InsertFieldObjectAt(const AFieldName: string; X, Y: Integer): Boolean;
var
  TargetBand: TReportBand;
  NewObj    : TReportTextObject;
  Cmd       : TInsertObjectCommand;
  NextX, NextY: Integer;
  Obj       : TReportObject;
  PP        : TPoint;
  I         : Integer;
  BL        : TBandLayout;
  BandTop   : Integer;
begin
  Result := False;
  BandTop := 0;

  { If a drop point is provided, resolve target band from point first. }
  TargetBand := nil;
  if (X >= 0) and (Y >= 0) then
  begin
    PP := ScreenToPage(Point(X, Y));
    for I := 0 to High(FBandLayouts) do
    begin
      BL := FBandLayouts[I];
      if (PP.Y >= BL.Y) and (PP.Y < BL.Y + BL.Height) then
      begin
        TargetBand := BL.Band;
        BandTop := BL.Y;
        Break;
      end;
    end;
  end;

  { Fallback to active band (double-click behavior). }
  if not Assigned(TargetBand) then
    TargetBand := FActiveBand;
  if not Assigned(TargetBand) and (Length(FBandLayouts) > 0) then
    TargetBand := FBandLayouts[0].Band;   // final fallback: first band
  if not Assigned(TargetBand) then Exit;

  if BandTop = 0 then
    for I := 0 to High(FBandLayouts) do
      if FBandLayouts[I].Band = TargetBand then
      begin
        BandTop := FBandLayouts[I].Y;
        Break;
      end;

  if (X >= 0) and (Y >= 0) then
  begin
    { Drop at mouse location inside target band. }
    NextX := SnapV(PP.X);
    NextY := SnapV(PP.Y - BandTop);
    if NextY < 0 then NextY := 0;
  end
  else
  begin
    { Legacy behavior: stack below existing children. }
    NextY := 4;
    NextX := 4;
    for Obj in TargetBand.Children do
      if Obj.Bounds.Bottom + 2 > NextY then
        NextY := Obj.Bounds.Bottom + 2;
  end;

  NewObj           := TReportFieldObject.Create;
  NewObj.Bounds    := Bounds(SnapV(NextX), SnapV(NextY), 120, 20);
  NewObj.DataField := AFieldName;
  NewObj.Text      := '[' + AFieldName + ']';

  Cmd := TInsertObjectCommand.Create(TargetBand.Children, NewObj);
  Cmd.ActionName := 'Insert Field';
  FCommands.DoCommand(Cmd);
  FObjectBandMap.AddOrSetValue(NewObj, TargetBand);

  ClearSelection;
  AddToSelection(NewObj);
  FActiveBand := TargetBand;
  DoModified;
  Result := True;
end;

function TVittixReportDesigner.InsertTextObjectAt(const AText: string; X, Y: Integer): Boolean;
var
  TargetBand: TReportBand;
  NewObj    : TReportTextObject;
  Cmd       : TInsertObjectCommand;
  NextX, NextY: Integer;
  Obj       : TReportObject;
  PP        : TPoint;
  I         : Integer;
  BL        : TBandLayout;
  BandTop   : Integer;
begin
  Result := False;
  BandTop := 0;

  { If a drop point is provided, resolve target band from point first. }
  TargetBand := nil;
  if (X >= 0) and (Y >= 0) then
  begin
    PP := ScreenToPage(Point(X, Y));
    for I := 0 to High(FBandLayouts) do
    begin
      BL := FBandLayouts[I];
      if (PP.Y >= BL.Y) and (PP.Y < BL.Y + BL.Height) then
      begin
        TargetBand := BL.Band;
        BandTop := BL.Y;
        Break;
      end;
    end;
  end;

  { Fallback to active band }
  if not Assigned(TargetBand) then
    TargetBand := FActiveBand;
  if not Assigned(TargetBand) and (Length(FBandLayouts) > 0) then
    TargetBand := FBandLayouts[0].Band;
  if not Assigned(TargetBand) then Exit;

  if BandTop = 0 then
    for I := 0 to High(FBandLayouts) do
      if FBandLayouts[I].Band = TargetBand then
      begin
        BandTop := FBandLayouts[I].Y;
        Break;
      end;

  if (X >= 0) and (Y >= 0) then
  begin
    NextX := SnapV(PP.X);
    NextY := SnapV(PP.Y - BandTop);
    if NextY < 0 then NextY := 0;
  end
  else
  begin
    NextY := 4;
    NextX := 4;
    for Obj in TargetBand.Children do
      if Obj.Bounds.Bottom + 2 > NextY then
        NextY := Obj.Bounds.Bottom + 2;
  end;

  NewObj        := TReportTextObject.Create;
  NewObj.Bounds := Bounds(SnapV(NextX), SnapV(NextY), 120, 20);
  NewObj.Text   := AText;

  Cmd := TInsertObjectCommand.Create(TargetBand.Children, NewObj);
  Cmd.ActionName := 'Insert Variable';
  FCommands.DoCommand(Cmd);
  FObjectBandMap.AddOrSetValue(NewObj, TargetBand);

  ClearSelection;
  AddToSelection(NewObj);
  FActiveBand := TargetBand;
  DoModified;
  Result := True;
end;

procedure TVittixReportDesigner.SetZoom(const V: Integer);
var
  NewZoom: Integer;
begin
  NewZoom := Max(25, Min(400, V));
  if FZoom = NewZoom then
    Exit;
  FZoom := NewZoom;
  UpdateSurfaceExtent;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.SetShowGrid(const V: Boolean);
begin
  if FShowGrid = V then
    Exit;
  FShowGrid := V;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.SetShowRulers(const V: Boolean);
begin
  if FShowRulers = V then
    Exit;
  FShowRulers := V;
  UpdateSurfaceExtent;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.SetShowMargins(const V: Boolean);
begin
  if FShowMargins = V then
    Exit;
  FShowMargins := V;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.SetPageColor(const V: TColor);
begin
  if FPageColor = V then
    Exit;
  FPageColor := V;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.SetCanvasColor(const V: TColor);
begin
  if FCanvasColor = V then
    Exit;
  FCanvasColor := V;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.SetBandGap(const V: Integer);
var
  NewGap: Integer;
begin
  NewGap := Max(0, V);
  if FBandGap = NewGap then
    Exit;
  FBandGap := NewGap;
  ComputeBandLayouts;
  UpdateSurfaceExtent;
  Invalidate;
  DoViewChanged;
end;

procedure TVittixReportDesigner.UpdateSurfaceExtent;
var
  ReqW, ReqH, BaseLeft, BaseTop: Integer;
begin
  if FShowRulers then BaseLeft := RULER_W else BaseLeft := 0;
  if FShowRulers then BaseTop := RULER_W else BaseTop := 0;

  ReqW := BaseLeft + PageWidth;
  ReqH := BaseTop + PageHeight;

  if Assigned(Parent) then
  begin
    ReqW := Max(ReqW, Parent.ClientWidth);
    ReqH := Max(ReqH, Parent.ClientHeight);
  end;

  if (Width <> ReqW) or (Height <> ReqH) then
    SetBounds(Left, Top, ReqW, ReqH);
end;


{ -- Cursor helpers --------------------------------------------------------- }

function TVittixReportDesigner.CursorForHandle(H: TResizeHandle): TCursor;
begin
  case H of
    rhTopLeft, rhBottomRight: Result := crSizeNWSE;
    rhTopRight, rhBottomLeft: Result := crSizeNESW;
    rhTop,      rhBottom:     Result := crSizeNS;
    rhLeft,     rhRight:      Result := crSizeWE;
  else
    Result := crDefault;
  end;
end;

procedure TVittixReportDesigner.UpdateCursor(X, Y: Integer);
var
  H   : TResizeHandle;
  Band: TReportBand;
begin
  if FInteractionController.Mode = dmInsert then
  begin
    Cursor := crCross;
    SetInsertHover(nil, 0);
    Exit;
  end;

  Band := nil;
  if HandleHitTest(Point(X, Y), H) then
    Cursor := CursorForHandle(H)
  else if BandSepHitTest(Point(X, Y), Band) then
  begin
    // Same hot zone as the resize drag; a click without a drag inserts a band.
    Cursor := crSizeNS;
    SetInsertHover(Band, BandSeparatorY(Band));
    Exit;
  end
  else
    Cursor := crDefault;

  SetInsertHover(nil, 0);
end;

procedure TVittixReportDesigner.SetInsertHover(ABand: TReportBand; AY: Integer);
begin
  if (ABand = FInsertHoverBand) and (AY = FInsertHoverY) then
    Exit;

  FInsertHoverBand := ABand;
  FInsertHoverY := AY;
  Invalidate;
end;

function TVittixReportDesigner.BandSeparatorY(ABand: TReportBand): Integer;
var
  I: Integer;
begin
  Result := 0;
  if not Assigned(ABand) then
    Exit;

  for I := 0 to High(FBandLayouts) do
    if FBandLayouts[I].Band = ABand then
    begin
      Result := PageTop + MulDiv(
        FBandLayouts[I].Y + FBandLayouts[I].Height + BAND_HDR_H, FZoom, 100);
      Exit;
    end;
end;

{ -- Paint helpers ---------------------------------------------------------- }

procedure TVittixReportDesigner.DrawPageBackground;
var
  R: TRect;
  ContentR: TRect;
  PM: TReportMargins;
  MarginTopR, MarginBottomR, MarginLeftR, MarginRightR: TRect;
begin
  PM := FReport.PageSettings.Margins;

  { Shadow }
  R := Bounds(PageLeft + 4, PageTop + 4, PageWidth, PageHeight);
  Canvas.Brush.Color := $00A0A0A0;
  Canvas.Brush.Style := bsSolid;
  Canvas.FillRect(R);

  { Page }
  R := Bounds(PageLeft, PageTop, PageWidth, PageHeight);
  Canvas.Brush.Color := FPageColor;
  Canvas.FillRect(R);

  { Margin area outside printable content }
  Canvas.Brush.Color := FCanvasColor;

  MarginTopR := Rect(R.Left, R.Top, R.Right, R.Top + Scale(PM.Top));
  MarginBottomR := Rect(R.Left, R.Bottom - Scale(PM.Bottom), R.Right, R.Bottom);
  MarginLeftR := Rect(R.Left, R.Top + Scale(PM.Top), R.Left + Scale(PM.Left), R.Bottom - Scale(PM.Bottom));
  MarginRightR := Rect(R.Right - Scale(PM.Right), R.Top + Scale(PM.Top), R.Right, R.Bottom - Scale(PM.Bottom));

  if MarginTopR.Bottom > MarginTopR.Top then Canvas.FillRect(MarginTopR);
  if MarginBottomR.Bottom > MarginBottomR.Top then Canvas.FillRect(MarginBottomR);
  if MarginLeftR.Right > MarginLeftR.Left then Canvas.FillRect(MarginLeftR);
  if MarginRightR.Right > MarginRightR.Left then Canvas.FillRect(MarginRightR);

  { Printable content area }
  ContentR := Rect(
    PageLeft + Scale(PM.Left),
    PageTop + Scale(PM.Top),
    PageLeft + PageWidth - Scale(PM.Right),
    PageTop + PageHeight - Scale(PM.Bottom));
  if (ContentR.Right > ContentR.Left) and (ContentR.Bottom > ContentR.Top) then
  begin
    Canvas.Brush.Color := FPageColor;
    Canvas.FillRect(ContentR);

    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Color := $00D0A060;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 1;
    Canvas.Rectangle(ContentR);
  end;

  { Page border }
  Canvas.Pen.Color := $00808080;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Rectangle(R);
end;

procedure TVittixReportDesigner.DrawMarginGuides;
var
  PM: TReportMargins;
  PL, PT, PW, PH: Integer;
begin
  if not FShowMargins then Exit;
  PM := FReport.PageSettings.Margins;
  PL := PageLeft; PT := PageTop;
  PW := PageWidth; PH := PageHeight;

  Canvas.Pen.Style  := psDot;
  Canvas.Pen.Color  := $00FF8000;
  Canvas.Pen.Width  := 1;

  { Left margin }
  Canvas.MoveTo(PL + Scale(PM.Left), PT);
  Canvas.LineTo(PL + Scale(PM.Left), PT + PH);

  { Right margin }
  Canvas.MoveTo(PL + PW - Scale(PM.Right), PT);
  Canvas.LineTo(PL + PW - Scale(PM.Right), PT + PH);

  { Top margin }
  Canvas.MoveTo(PL, PT + Scale(PM.Top));
  Canvas.LineTo(PL + PW, PT + Scale(PM.Top));

  { Bottom margin }
  Canvas.MoveTo(PL, PT + PH - Scale(PM.Bottom));
  Canvas.LineTo(PL + PW, PT + PH - Scale(PM.Bottom));

  Canvas.Pen.Style := psSolid;
end;

{ Where the first column ends, in the bands that print inside a column:
  anything right of the line is clipped. }
procedure TVittixReportDesigner.DrawColumnGuides;
var
  PS: TReportPageSettings;
  BL: TBandLayout;
  X: Integer;
begin
  PS := FReport.PageSettings;
  if not FShowMargins or (PS.ColumnCount <= 1) or (PS.ColumnWidth < 1) then
    Exit;

  Canvas.Pen.Style := psDot;
  Canvas.Pen.Color := $00C040C0;
  Canvas.Pen.Width := 1;
  Canvas.Brush.Style := bsClear;

  X := PageLeft + Scale(PS.Margins.Left + PS.ColumnWidth);
  for BL in FBandLayouts do
    if BL.Band.BandType in [btMasterData, btDetail, btGroupHeader,
       btGroupFooter, btColumnHeader] then
    begin
      Canvas.MoveTo(X, PageTop + Scale(BL.Y + BAND_HDR_H));
      Canvas.LineTo(X, PageTop + Scale(BL.Y + BL.Height + BAND_HDR_H));
    end;

  Canvas.Pen.Style := psSolid;
  Canvas.Brush.Style := bsSolid;
end;

procedure TVittixReportDesigner.DrawGrid;
var
  X, Y: Integer;
  PL, PT, PW, PH: Integer;
  Step: Integer;
begin
  if not FShowGrid then Exit;
  Step := Scale(GridStepPx);
  if Step < 4 then Exit;   // too zoomed out to show dots

  PL := PageLeft; PT := PageTop;
  PW := PageWidth; PH := PageHeight;

  Canvas.Pen.Color := $00C8C8C8;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;

  Y := PT;
  while Y <= PT + PH do
  begin
    X := PL;
    while X <= PL + PW do
    begin
      Canvas.Pixels[X, Y] := $00C0C0C0;
      Inc(X, Step);
    end;
    Inc(Y, Step);
  end;
end;

procedure TVittixReportDesigner.DrawBandZones;
var
  I   : Integer;
  BL  : TBandLayout;
  BR  : TRect;
  SepY: Integer;
  PM: TReportMargins;
  PrintableW: Integer;
begin
  PM := FReport.PageSettings.Margins;
  PrintableW := PageWidth - Scale(PM.Left) - Scale(PM.Right);
  if PrintableW < 0 then
    PrintableW := 0;

  for I := 0 to High(FBandLayouts) do
  begin
    BL := FBandLayouts[I];

    { Band background }
    BR := Rect(
      PageLeft + Scale(PM.Left),
      PageTop + Scale(BL.Y),
      PageLeft + Scale(PM.Left) + PrintableW,
      PageTop + Scale(BL.Y + BL.Height + BAND_HDR_H)
    );
    Canvas.Brush.Color := BAND_COLORS[BL.Band.BandType];
    Canvas.Brush.Style := bsSolid;
    Canvas.FillRect(BR);

    { Separator line at bottom }
    SepY := PageTop + Scale(BL.Y + BL.Height + BAND_HDR_H);
    Canvas.Pen.Color := $00909090;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 1;
    Canvas.MoveTo(BR.Left, SepY);
    Canvas.LineTo(BR.Right, SepY);

    { Active band highlight }
    if BL.Band = FActiveBand then
    begin
      Canvas.Brush.Style := bsClear;
      Canvas.Pen.Color   := $00FF8000;
      Canvas.Pen.Width   := 2;
      Canvas.Rectangle(BR);
      Canvas.Pen.Width := 1;
    end;
  end;

  Canvas.Font.Style := [];
end;

{ -- Uniform-zoom content layer -------------------------------------------- }

function TVittixReportDesigner.UpdateContentMetafile: Boolean;
var
  MetaCanvas: TMetafileCanvas;
  I         : Integer;
  BL        : TBandLayout;
  Obj       : TReportObject;
  Ctx       : TExpressionContext;
  PM        : TReportMargins;
  PrintableW: Integer;
begin
  Result := False;

  { DP-35 / M-17: the layer only changes when the model does.  Repaints that
    are pure view changes (selection, hover, scroll, zoom, rubber band) reuse
    the cached metafile instead of re-recording every object. }
  if Assigned(FContentMeta) and (FContentBuiltGeneration = FContentGeneration) then
    Exit(True);

  { Rebuild the logical content layer from scratch.  Its size is the logical
    page, so it is zoom-independent and can be scaled by any zoom factor. }
  FreeAndNil(FContentMeta);
  FContentMeta := TMetafile.Create;
  FContentMeta.Enhanced := True;
  FContentMeta.Width    := FReport.PageSettings.PageWidth;
  FContentMeta.Height   := FReport.PageSettings.PageHeight;

  MetaCanvas := nil;
  try
    MetaCanvas := TMetafileCanvas.Create(FContentMeta, 0);

    PM := FReport.PageSettings.Margins;
    PrintableW := FReport.PageSettings.PageWidth - PM.Left - PM.Right;
    if PrintableW < 0 then
      PrintableW := 0;

    { Content is rendered in logical report coordinates.  A child's Bounds.Top
      is band-body relative, so each band's origin is (left margin, band Y +
      band header); PageBottom is likewise logical. }
    Ctx := Default(TExpressionContext);
    Ctx.DataSet := FDataSet;
    Ctx.PageNumber := 1;
    Ctx.TotalPages := 1;
    Ctx.ReportTitle := FReport.Title;
    Ctx.ReportDate := Now;
    Ctx.PageBottom := FReport.PageSettings.PageHeight - PM.Bottom;
    Ctx.Styles := FReport.Styles;

    for I := 0 to High(FBandLayouts) do
    begin
      BL := FBandLayouts[I];
      if BL.Band.Children.Count = 0 then
        Continue;

      SaveDC(MetaCanvas.Handle);
      try
        SetViewportOrgEx(MetaCanvas.Handle, PM.Left, BL.Y + BAND_HDR_H, nil);
        IntersectClipRect(MetaCanvas.Handle, 0, 0, PrintableW, BL.Height);
        for Obj in BL.Band.Children do
          Obj.Draw(MetaCanvas, Ctx);
      finally
        RestoreCanvasDC(MetaCanvas);
      end;
    end;
  except
    FreeAndNil(MetaCanvas);
    FreeAndNil(FContentMeta);
    Exit;
  end;

  MetaCanvas.Free;   // finalize the metafile

  Result := Assigned(FContentMeta) and (FContentMeta.Width > 0) and
    (FContentMeta.Height > 0);
  if Result then
  begin
    Inc(FContentBuildCount);
    FContentBuiltGeneration := FContentGeneration;
  end;
end;

function TVittixReportDesigner.RenderContentTo(ACanvas: TCanvas;
  const APageRect: TRect): Boolean;
begin
  Result := False;
  if not Assigned(ACanvas) then
    Exit;
  if (APageRect.Right <= APageRect.Left) or (APageRect.Bottom <= APageRect.Top) then
    Exit;

  if not UpdateContentMetafile then
    Exit;

  ACanvas.StretchDraw(APageRect, FContentMeta);
  Result := True;
end;

function TVittixReportDesigner.RenderContentLiveTo(ACanvas: TCanvas;
  const APageRect: TRect): Boolean;
var
  I: Integer;
begin
  Result := False;
  if not Assigned(ACanvas) then
    Exit;
  if (APageRect.Right <= APageRect.Left) or (APageRect.Bottom <= APageRect.Top) then
    Exit;

  { DP-35 / M-17: whole-page fallback - draw every band's children live.
    Used by Paint (and tests) when the uniform content layer cannot be
    produced. }
  for I := 0 to High(FBandLayouts) do
    DrawBandContentLive(ACanvas, APageRect, FBandLayouts[I]);
  Result := True;
end;

procedure TVittixReportDesigner.DrawBandContentLive(ACanvas: TCanvas;
  const APageRect: TRect; const BL: TBandLayout);
var
  Obj : TReportObject;
  Ctx : TExpressionContext;
  SavedDC: Integer;
begin
  if BL.Band.Children.Count = 0 then Exit;

  { Fallback path, used only when the uniform content layer cannot be
    produced: draw object content live in zoomed screen space.  The
    logical->screen transform lives on the DC (anisotropic mapping), so
    object geometry AND content metrics scale together, matching the primary
    metafile layer, and no model state is mutated during paint (DP-35). }
  SavedDC := SaveDC(ACanvas.Handle);
  try
    ACanvas.Brush.Style := bsClear;
    ACanvas.Pen.Style   := psSolid;
    ACanvas.Pen.Width   := 1;

    // Device-space clip to the band body (set under the caller's mapping).
    IntersectClipRect(
      ACanvas.Handle,
      APageRect.Left + Scale(FReport.PageSettings.Margins.Left),
      APageRect.Top + Scale(BL.Y + BAND_HDR_H),
      APageRect.Left + Scale(FReport.PageSettings.PageWidth - FReport.PageSettings.Margins.Right),
      APageRect.Top + Scale(BL.Y + BL.Height + BAND_HDR_H));

    // Logical report coordinates -> canvas: 100 logical units = FZoom device
    // pixels, with the band-body origin at (margin left, band top + header)
    // inside APageRect.
    SetMapMode(ACanvas.Handle, MM_ANISOTROPIC);
    SetWindowExtEx(ACanvas.Handle, 100, 100, nil);
    SetViewportExtEx(ACanvas.Handle, FZoom, FZoom, nil);
    SetViewportOrgEx(ACanvas.Handle,
      APageRect.Left + Scale(FReport.PageSettings.Margins.Left),
      APageRect.Top + Scale(BL.Y + BAND_HDR_H), nil);

    Ctx := Default(TExpressionContext);
    Ctx.DataSet := FDataSet;
    Ctx.PageNumber := 1;
    Ctx.TotalPages := 1;
    Ctx.ReportTitle := FReport.Title;
    Ctx.ReportDate := Now;
    Ctx.PageBottom := APageRect.Top + Scale(BL.Y + BL.Height + BAND_HDR_H);
    Ctx.Styles := FReport.Styles;

    for Obj in BL.Band.Children do
      Obj.Draw(ACanvas, Ctx);
  finally
    RestoreCanvasDC(ACanvas, SavedDC);
  end;
end;

procedure TVittixReportDesigner.DrawBandObjectOutlines;
var
  I  : Integer;
  BL : TBandLayout;
  Obj: TReportObject;
  OR_: TRect;
begin
  Canvas.Brush.Style := bsClear;
  Canvas.Pen.Style   := psSolid;
  Canvas.Pen.Width   := 1;
  Canvas.Pen.Color   := $00C0C0C0;
  for I := 0 to High(FBandLayouts) do
  begin
    BL := FBandLayouts[I];
    for Obj in BL.Band.Children do
      if not FSelected.Contains(Obj) then
      begin
        OR_ := ObjScreenRect(Obj);
        Canvas.Rectangle(OR_);
      end;
  end;
end;

procedure TVittixReportDesigner.DrawBandSelectionRects;
var
  I  : Integer;
  BL : TBandLayout;
  Obj: TReportObject;
  OR_: TRect;
begin
  if FSelected.Count = 0 then Exit;
  Canvas.Brush.Style := bsClear;
  Canvas.Pen.Style   := psSolid;
  Canvas.Pen.Width   := 1;
  Canvas.Pen.Color   := $000080FF;   // bright selection color
  for I := 0 to High(FBandLayouts) do
  begin
    BL := FBandLayouts[I];
    for Obj in BL.Band.Children do
      if FSelected.Contains(Obj) then
      begin
        OR_ := ObjScreenRect(Obj);
        Canvas.Rectangle(OR_);
      end;
  end;
end;

procedure TVittixReportDesigner.DrawBandHeaders;
var
  I   : Integer;
  BL  : TBandLayout;
  BR  : TRect;
  TextRect: TRect;
  PM  : TReportMargins;
  PrintableW: Integer;
  Txt: string;
begin
  PM := FReport.PageSettings.Margins;
  PrintableW := PageWidth - Scale(PM.Left) - Scale(PM.Right);
  if PrintableW < 0 then
    PrintableW := 0;

  Canvas.Brush.Style := bsSolid;
  Canvas.Font.Assign(Font);
  Canvas.Font.Name   := 'Segoe UI';
  Canvas.Font.Color  := clBlack;
  { Band header height is logical (BAND_HDR_H) and scales with zoom, so the
    label font must scale with it to keep header/body/object origins consistent. }
  Canvas.Font.Height := -Max(1, Scale(11));
  Canvas.Font.Style  := [fsBold];

  for I := 0 to High(FBandLayouts) do
  begin
    BL := FBandLayouts[I];
    BR := Rect(
      PageLeft + Scale(PM.Left),
      PageTop + Scale(BL.Y),
      PageLeft + Scale(PM.Left) + PrintableW,
      PageTop + Scale(BL.Y + BAND_HDR_H));

    Canvas.Brush.Color := $00E0E0E0;
    Canvas.FillRect(BR);
    Canvas.Brush.Style := bsClear;
    Txt := BAND_LABELS[BL.Band.BandType] + ': ' + BL.Band.Name;
    TextRect := Rect(BR.Left + 4, BR.Top, BR.Right - 18, BR.Bottom);
    DrawText(Canvas.Handle, PChar(Txt), Length(Txt), TextRect,
      DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS);
    Canvas.Pen.Color := $00808080;
    Canvas.MoveTo(BR.Left, BR.Bottom);
    Canvas.LineTo(BR.Right, BR.Bottom);
    Canvas.MoveTo(BR.Right - 12, BR.Top + 4);
    Canvas.LineTo(BR.Right - 4, BR.Top + 4);
    Canvas.MoveTo(BR.Right - 12, BR.Top + 7);
    Canvas.LineTo(BR.Right - 4, BR.Top + 7);
  end;

  Canvas.Font.Style := [];
end;

procedure TVittixReportDesigner.DrawSelectionHandles;
var
  Obj : TReportObject;
  SR  : TRect;
  UnionR: TRect;
  I   : Integer;
  CX, CY: Integer;

  procedure DrawHandle(X, Y: Integer; H: TResizeHandle);
  var HR: TRect;
  begin
    HR := Bounds(X - HANDLE_SZ, Y - HANDLE_SZ, HANDLE_SZ*2+1, HANDLE_SZ*2+1);
    Canvas.Brush.Color := clWhite;
    Canvas.Pen.Color   := $000060C0;
    Canvas.Rectangle(HR);
  end;

begin
  if FSelected.Count = 0 then Exit;

  if FSelected.Count = 1 then
    SR := ObjScreenRect(FSelected[0])
  else
  begin
    UnionR := ObjScreenRect(FSelected[0]);
    for I := 1 to FSelected.Count - 1 do
    begin
      Obj := FSelected[I];
      if Obj <> nil then
        UnionRect(UnionR, UnionR, ObjScreenRect(Obj));
    end;
    SR := UnionR;
  end;

  CX  := (SR.Left + SR.Right)  div 2;
  CY  := (SR.Top  + SR.Bottom) div 2;

  Canvas.Brush.Style := bsSolid;
  Canvas.Pen.Width   := 1;
  Canvas.Brush.Style := bsSolid;
  Canvas.Pen.Style   := psSolid;

  DrawHandle(SR.Left,   SR.Top,    rhTopLeft);
  DrawHandle(CX,        SR.Top,    rhTop);
  DrawHandle(SR.Right,  SR.Top,    rhTopRight);
  DrawHandle(SR.Left,   CY,        rhLeft);
  DrawHandle(SR.Right,  CY,        rhRight);
  DrawHandle(SR.Left,   SR.Bottom, rhBottomLeft);
  DrawHandle(CX,        SR.Bottom, rhBottom);
  DrawHandle(SR.Right,  SR.Bottom, rhBottomRight);
end;

procedure TVittixReportDesigner.DrawDragReadout;
const
  READOUT_BG   = $00E6F5FF;   // pale amber (BGR)
  READOUT_EDGE = $00909090;
  READOUT_PADX = 6;
  READOUT_PADY = 3;
var
  Obj: TReportObject;
  Band: TReportBand;
  Text: string;
  R: TRect;
  TW, TH, X, Y: Integer;
begin
  { Live size/position feedback while dragging or resizing; this is what makes
    grid and smart-guide snapping verifiable at a glance. }
  case FInteractionController.Mode of
    dmMove:
      begin
        Obj := PrimarySelected;
        if not Assigned(Obj) then
          Exit;
        Text := Format('X %d   Y %d', [Obj.Bounds.Left, Obj.Bounds.Top]);
      end;

    dmResize:
      begin
        Obj := PrimarySelected;
        if not Assigned(Obj) then
          Exit;
        Text := Format('%d x %d',
          [Obj.Bounds.Right - Obj.Bounds.Left,
           Obj.Bounds.Bottom - Obj.Bounds.Top]);
      end;

    dmBandResize:
      begin
        Band := FInteractionController.BandResizeBand;
        if not Assigned(Band) then
          Exit;
        Text := Format('H %d', [Band.Height]);
      end;
  else
    Exit;
  end;

  TW := Canvas.TextWidth(Text) + READOUT_PADX * 2;
  TH := Canvas.TextHeight(Text) + READOUT_PADY * 2;

  X := FLastMousePos.X + 18;
  Y := FLastMousePos.Y + 18;
  if X + TW > ClientWidth then
    X := FLastMousePos.X - TW - 8;
  if Y + TH > ClientHeight then
    Y := FLastMousePos.Y - TH - 8;
  if X < 0 then
    X := 0;
  if Y < 0 then
    Y := 0;

  R := Rect(X, Y, X + TW, Y + TH);

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := READOUT_BG;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := READOUT_EDGE;
  Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 6, 6);

  Canvas.Brush.Style := bsClear;
  Canvas.Font.Color := clBlack;
  Canvas.TextOut(R.Left + READOUT_PADX, R.Top + READOUT_PADY, Text);

  { Leave the canvas state as later painters expect it. }
  Canvas.Brush.Style := bsSolid;
  Canvas.Font.Color := clWindowText;
end;

procedure TVittixReportDesigner.DrawBandInsertAffordance;
const
  ACCENT = $00C06000;   // medium blue (BGR)
var
  Y, BadgeL, BadgeR: Integer;
  BadgeRect: TRect;
begin
  if not Assigned(FInsertHoverBand) or (FInsertHoverY <= 0) then
    Exit;
  if FInteractionController.Mode <> dmSelect then
    Exit;

  Y := FInsertHoverY;

  { Insertion line across the page. }
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 2;
  Canvas.Pen.Color := ACCENT;
  Canvas.MoveTo(PageLeft, Y);
  Canvas.LineTo(PageLeft + PageWidth, Y);

  { Badge; keep it on-screen when the page starts near the canvas edge. }
  BadgeL := PageLeft - 60;
  if BadgeL < 4 then
    BadgeL := PageLeft + PageWidth + 8;
  BadgeR := BadgeL + 54;
  BadgeRect := Rect(BadgeL, Y - 9, BadgeR, Y + 9);

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := ACCENT;
  Canvas.Pen.Color := ACCENT;
  Canvas.RoundRect(BadgeRect.Left, BadgeRect.Top, BadgeRect.Right,
    BadgeRect.Bottom, 8, 8);

  Canvas.Brush.Style := bsClear;
  Canvas.Font.Color := clWhite;
  Canvas.Font.Style := [fsBold];
  DrawText(Canvas.Handle, '+ Band', -1, BadgeRect,
    DT_SINGLELINE or DT_CENTER or DT_VCENTER);

  Canvas.Font.Style := [];
  Canvas.Font.Color := clWindowText;
  Canvas.Brush.Style := bsSolid;
  Canvas.Pen.Width := 1;
end;

procedure TVittixReportDesigner.DrawEmptyReportHint;
const
  HINT_LINES: array[0..3] of string = (
    'Empty report - get started:',
    '1.  Insert > Add Band   (a Report Title band is a good start)',
    '2.  Drag a field from the Dataset Fields list onto the band',
    '3.  Click Preview to see the rendered result');
  PAD_X = 16;
  PAD_Y = 10;
var
  I, BoxW, BoxH, LineH, BoxL, BoxT: Integer;
  R, LineR: TRect;
begin
  if not Assigned(FReport) then
    Exit;

  // Only guide when there is genuinely nothing to design yet.
  for I := 0 to FReport.Objects.Count - 1 do
    if FReport.Objects[I] is TReportBand then
      Exit;

  // Insert mode already explains itself (DrawInsertHint).
  if FInteractionController.Mode = dmInsert then
    Exit;

  LineH := Canvas.TextHeight('Ag') + 4;
  BoxW := 0;
  for I := Low(HINT_LINES) to High(HINT_LINES) do
    BoxW := Max(BoxW, Canvas.TextWidth(HINT_LINES[I]));
  BoxW := BoxW + PAD_X * 2;
  BoxH := LineH * Length(HINT_LINES) + PAD_Y * 2;

  BoxL := PageLeft + (PageWidth - BoxW) div 2;
  BoxT := PageTop + (PageHeight - BoxH) div 2;
  R := Rect(BoxL, BoxT, BoxL + BoxW, BoxT + BoxH);

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := $00F5F0E6;   // pale amber (BGR)
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := clGray;
  Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 10, 10);

  Canvas.Brush.Style := bsClear;
  for I := Low(HINT_LINES) to High(HINT_LINES) do
  begin
    LineR := Rect(R.Left + PAD_X, R.Top + PAD_Y + I * LineH,
      R.Right - PAD_X, R.Top + PAD_Y + (I + 1) * LineH);
    if I = 0 then
    begin
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Color := clWindowText;
    end
    else
    begin
      Canvas.Font.Style := [];
      Canvas.Font.Color := $00604000;   // dark blue (BGR)
    end;
    DrawText(Canvas.Handle, PChar(HINT_LINES[I]), -1, LineR,
      DT_SINGLELINE or DT_LEFT or DT_VCENTER);
  end;

  Canvas.Font.Style := [];
  Canvas.Font.Color := clWindowText;
  Canvas.Brush.Style := bsSolid;
end;

procedure TVittixReportDesigner.DrawSmartGuides;
var
  Guides: TArray<TSmartGuideLine>;
  I: Integer;
  Obj: TReportObject;
  TargetBand: TReportBand;
  TargetBandY: Integer;
  ContentLeft, P1X, P1Y, P2X, P2Y: Integer;
begin
  if not FSmartGuides then Exit;
  Guides := FInteractionController.ActiveGuides;
  if Length(Guides) = 0 then Exit;

  if FSelected.Count = 0 then Exit;
  Obj := PrimarySelected;
  if not Assigned(Obj) then Obj := FSelected.Last;
  if not Assigned(Obj) then Exit;

  if not FObjectBandMap.TryGetValue(Obj, TargetBand) then Exit;
  
  TargetBandY := -1;
  for I := 0 to High(FBandLayouts) do
    if FBandLayouts[I].Band = TargetBand then
    begin
      TargetBandY := FBandLayouts[I].Y;
      Break;
    end;
    
  if TargetBandY < 0 then Exit;

  Canvas.Pen.Color := clFuchsia; // Fuchsia
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;

  ContentLeft := PageLeft + Scale(FReport.PageSettings.Margins.Left);

  for I := 0 to High(Guides) do
  begin
    P1X := ContentLeft + Scale(Guides[I].P1.X);
    P1Y := PageTop + Scale(TargetBandY + BAND_HDR_H + Guides[I].P1.Y);
    
    P2X := ContentLeft + Scale(Guides[I].P2.X);
    P2Y := PageTop + Scale(TargetBandY + BAND_HDR_H + Guides[I].P2.Y);
    
    Canvas.MoveTo(P1X, P1Y);
    Canvas.LineTo(P2X, P2Y);
  end;
end;

procedure TVittixReportDesigner.DrawRubberBand;
var R: TRect;
begin
  if not FInteractionController.Rubbering then Exit;
  R := FInteractionController.RubberRect;
  Canvas.Brush.Style := bsClear;
  Canvas.Pen.Style   := psDot;
  Canvas.Pen.Color   := clBlack;
  Canvas.Pen.Width   := 1;
  Canvas.Rectangle(R);
  Canvas.Pen.Style   := psSolid;
end;

procedure TVittixReportDesigner.DrawRulers;
var
  I, TickY, TickX, LogPx: Integer;
  PL, PT: Integer;
begin
  if not FShowRulers then Exit;
  PL := PageLeft; PT := PageTop;

  { Ruler background }
  Canvas.Brush.Color := $00D0D0D0;
  Canvas.Brush.Style := bsSolid;
  Canvas.FillRect(Rect(0, 0, Width, RULER_W));
  Canvas.FillRect(Rect(0, 0, RULER_W, Height));

  { Corner square }
  Canvas.Brush.Color := $00B8B8B8;
  Canvas.FillRect(Rect(0, 0, RULER_W, RULER_W));

  Canvas.Pen.Color := $00909090;
  Canvas.Pen.Width := 1;

  { Horizontal ticks (every 10 logical px) }
  Canvas.Font.Size  := 6;
  Canvas.Font.Color := $00505050;
  Canvas.Font.Style := [];
  I := 0;
  while I <= FReport.PageSettings.PageWidth do
  begin
    TickX := PL + Scale(I);
    if (I mod 100) = 0 then
    begin
      Canvas.MoveTo(TickX, RULER_W - 10);
      Canvas.LineTo(TickX, RULER_W - 1);
      if I > 0 then
        Canvas.TextOut(TickX + 1, 1, IntToStr(I));
    end
    else if (I mod 50) = 0 then
    begin
      Canvas.MoveTo(TickX, RULER_W - 7);
      Canvas.LineTo(TickX, RULER_W - 1);
    end
    else if (I mod 10) = 0 then
    begin
      Canvas.MoveTo(TickX, RULER_W - 4);
      Canvas.LineTo(TickX, RULER_W - 1);
    end;
    Inc(I, 10);
  end;

  { Vertical ticks (every 10 logical px) }
  I := 0;
  while I <= FReport.PageSettings.PageHeight do
  begin
    TickY := PT + Scale(I);
    if (I mod 100) = 0 then
    begin
      Canvas.MoveTo(RULER_W - 10, TickY);
      Canvas.LineTo(RULER_W - 1,  TickY);
      if I > 0 then
        Canvas.TextOut(1, TickY + 1, IntToStr(I));
    end
    else if (I mod 50) = 0 then
    begin
      Canvas.MoveTo(RULER_W - 7, TickY);
      Canvas.LineTo(RULER_W - 1, TickY);
    end
    else if (I mod 10) = 0 then
    begin
      Canvas.MoveTo(RULER_W - 4, TickY);
      Canvas.LineTo(RULER_W - 1, TickY);
    end;
    Inc(I, 10);
  end;

  { Ruler border lines }
  Canvas.Pen.Color := $00808080;
  Canvas.MoveTo(0,       RULER_W - 1);
  Canvas.LineTo(Width,   RULER_W - 1);
  Canvas.MoveTo(RULER_W - 1, 0);
  Canvas.LineTo(RULER_W - 1, Height);
end;

procedure TVittixReportDesigner.DrawInsertHint;
var
  HintRect: TRect;
  HintText: string;
begin
  if (FInteractionController.Mode <> dmInsert) or not Assigned(FInsertClass) then
    Exit;

  if Length(FBandLayouts) = 0 then
    HintText := 'Insert mode: add a band first, then click inside the band to place ' + FInsertClass.DisplayName
  else
    HintText := 'Insert mode: click inside a band to place ' + FInsertClass.DisplayName + '  (Esc to cancel)';

  HintRect := Rect(PageLeft + 8, PageTop + 8, PageLeft + PageWidth - 8, PageTop + 30);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clInfoBk;
  Canvas.Pen.Color   := clGray;
  Canvas.Rectangle(HintRect);

  InflateRect(HintRect, -6, -3);
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Color  := clInfoText;
  Canvas.Font.Style  := [fsBold];
  DrawText(Canvas.Handle, PChar(HintText), -1, HintRect,
    DT_SINGLELINE or DT_LEFT or DT_VCENTER or DT_END_ELLIPSIS);
  Canvas.Font.Style := [];
end;

{ -- Paint ------------------------------------------------------------------ }

procedure TVittixReportDesigner.Paint;
var
  PageRect: TRect;
begin
  PrepareDisplayDataSet;

  { Background }
  Canvas.Brush.Color := Color;
  Canvas.Brush.Style := bsSolid;
  Canvas.FillRect(ClientRect);

  DrawPageBackground;
  DrawGrid;
  DrawMarginGuides;
  DrawBandZones;

  { Screen-space object outlines, drawn under the report content. }
  DrawBandObjectOutlines;

  { Report content: rendered 1:1 in logical report coordinates, then scaled
    uniformly by zoom so geometry AND content metrics scale together.  Falls
    back to live screen-space drawing if the layer cannot be produced. }
  PageRect := Bounds(PageLeft, PageTop, PageWidth, PageHeight);
  if not RenderContentTo(Canvas, PageRect) then
    RenderContentLiveTo(Canvas, PageRect);

  DrawColumnGuides;

  { Selection rectangles sit on top of the report content. }
  DrawBandSelectionRects;

  DrawBandHeaders;
  DrawSelectionHandles;
  DrawSmartGuides;
  DrawRubberBand;
  DrawInsertHint;
  DrawDragReadout;
  DrawBandInsertAffordance;
  DrawEmptyReportHint;
  DrawRulers;
end;

procedure TVittixReportDesigner.Resize;
begin
  inherited;
  Invalidate;
end;

{ -- Mouse ------------------------------------------------------------------ }

procedure TVittixReportDesigner.MouseDown(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  SetFocus;
  FMouseDownPos := Point(X, Y);
  FInteractionController.MouseDown(Button, Shift, X, Y);
end;

procedure TVittixReportDesigner.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  FLastMousePos := Point(X, Y);
  FInteractionController.MouseMove(Shift, X, Y);
end;

procedure TVittixReportDesigner.MouseUp(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  InsertAfter: TReportBand;
begin
  inherited;

  // A click (no drag) on a band separator asks the host to insert a band there;
  // dragging the same separator keeps resizing the band.
  InsertAfter := nil;
  if (Button = mbLeft) and (FInteractionController.Mode = dmBandResize) and
     (Abs(X - FMouseDownPos.X) <= 3) and (Abs(Y - FMouseDownPos.Y) <= 3) then
    InsertAfter := FInteractionController.BandResizeBand;

  FInteractionController.MouseUp(Button, Shift, X, Y);

  if Assigned(InsertAfter) and Assigned(FOnBandInsertRequest) then
    FOnBandInsertRequest(Self, InsertAfter);
end;

procedure TVittixReportDesigner.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TVittixReportDesigner.KeyDown(var Key: Word; Shift: TShiftState);
const
  NUDGE_NORMAL = 1;
  RESIZE_STEP  = 1;
  MIN_KEYBOARD_OBJ_SZ = 4;
var
  Step : Integer;
begin
  // Arrow-key behavior:
  // Ctrl+Arrow       = fine move (1 unit)
  // Ctrl+Shift+Arrow = coarse move (GridSize)
  // Shift+Arrow      = resize (1 unit)
  Step := NUDGE_NORMAL;
  if (ssCtrl in Shift) and (ssShift in Shift) then
    Step := GridStepPx;
  if (ssCtrl in Shift) and not (ssShift in Shift) then
    Step := NUDGE_NORMAL;

  case Key of
    VK_DELETE:
      if (FInteractionController.Mode = dmSelect) and (FSelected.Count > 0) then
      begin
        DeleteSelected;
        Key := 0;
      end;

    VK_LEFT:
    begin
      if (ssShift in Shift) and not (ssCtrl in Shift) then
        DesignerResizeSelected(FSelected, -RESIZE_STEP, 0, MIN_KEYBOARD_OBJ_SZ, FCommands, DoModified, Self)
      else
        DesignerNudgeSelected(FSelected, -Step, 0, FCommands, DoModified, Self);
      Key := 0;
    end;
    VK_RIGHT:
    begin
      if (ssShift in Shift) and not (ssCtrl in Shift) then
        DesignerResizeSelected(FSelected, RESIZE_STEP, 0, MIN_KEYBOARD_OBJ_SZ, FCommands, DoModified, Self)
      else
        DesignerNudgeSelected(FSelected, Step, 0, FCommands, DoModified, Self);
      Key := 0;
    end;
    VK_UP:
    begin
      if (ssShift in Shift) and not (ssCtrl in Shift) then
        DesignerResizeSelected(FSelected, 0, -RESIZE_STEP, MIN_KEYBOARD_OBJ_SZ, FCommands, DoModified, Self)
      else
        DesignerNudgeSelected(FSelected, 0, -Step, FCommands, DoModified, Self);
      Key := 0;
    end;
    VK_DOWN:
    begin
      if (ssShift in Shift) and not (ssCtrl in Shift) then
        DesignerResizeSelected(FSelected, 0, RESIZE_STEP, MIN_KEYBOARD_OBJ_SZ, FCommands, DoModified, Self)
      else
        DesignerNudgeSelected(FSelected, 0, Step, FCommands, DoModified, Self);
      Key := 0;
    end;
    VK_ESCAPE:
    begin
      if FInteractionController.Mode = dmInsert then
      begin
        FInteractionController.ActiveGuides := nil;
      FInteractionController.Mode := dmSelect;
        Cursor  := crDefault;
        FInsertClass := nil;
      end;
      Key := 0;
    end;

    Ord('A'):
      if ssCtrl in Shift then
      begin
        SelectAllObjects;
        Key := 0;
      end;

    Ord('Z'):
      if ssCtrl in Shift then
      begin
        Undo; Key := 0;
      end;

    Ord('Y'):
      if ssCtrl in Shift then
      begin
        Redo; Key := 0;
      end;

    Ord('C'):
      if ssCtrl in Shift then
      begin
        CopySelection; Key := 0;
      end;

    Ord('V'):
      if ssCtrl in Shift then
      begin
        PasteSelection; Key := 0;
      end;
  end;

  inherited;
end;

{ -- Mouse wheel (zoom) ----------------------------------------------------- }

procedure TVittixReportDesigner.WMMouseWheel(var Msg: TWMMouseWheel);
begin
  if ssCtrl in KeysToShiftState(Msg.Keys) then
  begin
    if Msg.WheelDelta > 0 then ZoomIn
    else                        ZoomOut;
    Msg.Result := 1;
  end
  else
    inherited;
end;


{ -- IDesignerSurface ------------------------------------------------------- }

function TVittixReportDesigner.GetCursor: TCursor;
begin
  Result := Cursor;
end;

procedure TVittixReportDesigner.SetCursor(Value: TCursor);
begin
  Cursor := Value;
end;

procedure TVittixReportDesigner.InvalidateContent;
begin
  { DP-35 / M-17: a drag frame that mutates object geometry marks the cached
    content layer stale, then repaints. }
  TouchContent;
  Invalidate;
end;

function TVittixReportDesigner.GetSelected: TList<TReportObject>;
begin
  Result := FSelected;
end;

function TVittixReportDesigner.GetBandLayouts: TDesignerBandLayouts;
begin
  Result := FBandLayouts;
end;

procedure TVittixReportDesigner.SetActiveBand(ABand: TReportBand);
begin
  FActiveBand := ABand;
end;

function TVittixReportDesigner.GetActiveBand: TReportBand;
begin
  Result := FActiveBand;
end;

function TVittixReportDesigner.GetInsertClass: TReportObjectClass;
begin
  Result := FInsertClass;
end;

procedure TVittixReportDesigner.SetInsertClass(AClass: TReportObjectClass);
begin
  FInsertClass := AClass;
end;

function TVittixReportDesigner.GetPageLeft: Integer;
begin
  Result := PageLeft;
end;

function TVittixReportDesigner.GetPageTop: Integer;
begin
  Result := PageTop;
end;

function TVittixReportDesigner.GetPageWidth: Integer;
begin
  Result := PageWidth;
end;

function TVittixReportDesigner.GetPageHeight: Integer;
begin
  Result := PageHeight;
end;

function TVittixReportDesigner.GetMarginLeft: Integer;
begin
  if Assigned(FReport) then
    Result := Scale(FReport.PageSettings.Margins.Left)
  else
    Result := 0;
end;

function TVittixReportDesigner.GetZoom: Integer;
begin
  Result := FZoom;
end;

function TVittixReportDesigner.GetPageSettings: TReportPageSettings;
begin
  if Assigned(FReport) then
    Result := FReport.PageSettings
  else
    Result := nil;
end;

function TVittixReportDesigner.GetObjectBandMap: TDictionary<TReportObject, TReportBand>;
begin
  Result := FObjectBandMap;
end;

function TVittixReportDesigner.GetSmartGuides: Boolean;
begin
  Result := FSmartGuides;
end;

function TVittixReportDesigner.GetOwnerComponent: TComponent;
begin
  Result := Self;
end;

function TVittixReportDesigner.GetGridSize: Integer;
begin
  Result := FGridSize;
end;



end.
