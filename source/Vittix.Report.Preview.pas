unit Vittix.Report.Preview;

{
  Vittix.Report.Preview
  =====================
  TVittixReportPreview — a VCL control that displays rendered report pages.

  Lifetime safety
  ---------------
  The control takes ownership of its own page copies in LoadFromRenderer;
  after the call returns the renderer can be freed or reused without risk.

  Retention (DP-32 / M-18)
  ------------------------
  One VECTOR page (a metafile copy) per page; nothing rasterised.  The
  previous design materialised every page's bitmap during the load and kept
  a second raster copy beside it - for a 75-page report that is hundreds of
  megabytes of pure duplication.  Painting replays the metafile instead, so
  the retained footprint is the metafile data (see EstimateRetainedBytes).
}

interface

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows, Vittix.Compat.Messages,
{$ELSE}
  Winapi.Messages,
{$ENDIF}
  Classes,
  Types,
  SysUtils,
  Generics.Collections,
  Controls,
  Graphics,
{$IFDEF FPC}
  Vittix.Compat.Graphics,
{$ENDIF}
  Printers,
  Vittix.Report.PageSettings,
  Vittix.Report.PrintMapping,
  Vittix.Report.Renderer;

type
  /// <summary>A rectangle (page units, top-down) the preview paints over a page,
  /// for example a find-in-preview match.</summary>
  TPreviewHighlight = record
    PageIndex: Integer;
    Bounds: TRect;
  end;

  TVittixReportPreview = class(TCustomControl)
  private
    FMetafilePages: TObjectList<TMetafile>; // owned vector pages
    FPageIndex:  Integer;
    FZoomPercent: Integer;
    FOnPageChanged: TNotifyEvent;
    FOnZoomChanged: TNotifyEvent;
    FMargins: TReportMargins;
    FShowMarginOverlay: Boolean;
    FScrollX: Integer;
    FScrollY: Integer;
    FHighlights: TArray<TPreviewHighlight>;
    FHighlightCurrent: Integer;

    procedure SetPageIndex(const Value: Integer);
    function  GetHighlightCount: Integer;
    procedure SetZoomPercent(const Value: Integer);
    function  GetPageCount: Integer;
    procedure GetContentSize(out AWidth, AHeight: Integer);
    { DP-32: client metrics without forcing window creation - a control driven
      before it is parented (console hosts, tests) reports an empty viewport. }
    function  ViewClientWidth: Integer;
    function  ViewClientHeight: Integer;
    procedure SetScrollOffset(AX, AY: Integer);
    procedure UpdateScrollBars;
    function CurrentPageWidth: Integer;
    function CurrentPageHeight: Integer;
    procedure WMHScroll(var Message: TWMHScroll); message WM_HSCROLL;
    procedure WMVScroll(var Message: TWMVScroll); message WM_VSCROLL;
    procedure WMSize(var Message: TWMSize); message WM_SIZE;

  protected
    procedure CreateParams(var Params: TCreateParams); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure PaintHighlights(const APageRect: TRect; AScale: Double);
    procedure Paint; override;

  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    /// <summary>
    ///   Copies the vector pages from the renderer into this control's own
    ///   list (DP-32: metafiles only - no page is rasterised).  The renderer
    ///   can be freed after this call without affecting the preview.
    /// </summary>
    procedure LoadFromRenderer(ARenderer: TReportRenderer);

    /// <summary>Discards all copied pages and repaints blank.</summary>
    procedure Clear;

    /// <summary>
    ///   DP-32: the bytes the preview will retain for a loaded renderer - the
    ///   sum of the pages' metafile sizes.  LoadFromRenderer keeps the vector
    ///   form, so this is the accurate footprint for the large-report warning
    ///   (the old estimate assumed a full-page raster per page).
    /// </summary>
    class function EstimateRetainedBytes(ARenderer: TReportRenderer): Int64; static;

    procedure NextPage;
    procedure PrevPage;
    procedure FirstPage;
    procedure LastPage;

    { Aliases used by the preview form }
    procedure GoNext;   inline;
    procedure GoPrev;   inline;
    procedure GoFirst;  inline;
    procedure GoLast;   inline;

    procedure ZoomIn;
    procedure ZoomOut;
    procedure FitWidth;
    procedure FitPage;
    procedure Print; overload;
    procedure Print(const AOptions: TPrintJobOptions); overload;
    procedure SetMargins(const Value: TReportMargins);

    /// <summary>Replaces the highlights painted over pages. ACurrent is the
    /// index of the emphasised one (-1 = none).</summary>
    procedure SetHighlights(const AItems: TArray<TPreviewHighlight>;
      ACurrent: Integer = -1);
    procedure ClearHighlights;
    /// <summary>Scrolls the current page so the page-unit rectangle is visible.</summary>
    procedure ScrollToPageRect(const ABounds: TRect);
    /// <summary>Vertical scroll offset that reveals [ATop, ABottom] (view
    /// pixels from the content top) in a view AViewH high, changing AScrollY
    /// as little as possible.</summary>
    class function ScrollYToReveal(ATop, ABottom, AScrollY, AViewH: Integer): Integer; static;
    /// <summary>Paints page APageIndex, scaled to fit ADest (aspect kept,
    /// centred), on a white sheet with a thin border: no highlights or margin
    /// guides. Read-only; nothing is retained or cached. An invalid index
    /// paints nothing.</summary>
    procedure PaintPageThumbnail(ACanvas: TCanvas; const ADest: TRect;
      APageIndex: Integer);
    /// <summary>The largest rectangle of the page's aspect ratio that fits in
    /// ABox, centred. A page without a size gives an empty rectangle.</summary>
    class function FitRectInBox(APageW, APageH: Integer; const ABox: TRect): TRect; static;
    property HighlightCount: Integer read GetHighlightCount;
    property PageCount:   Integer read GetPageCount;
    property CurrentPage: Integer read FPageIndex;

  published
    property Align;
    property Color default clGray;
    property ZoomPercent: Integer
      read FZoomPercent write SetZoomPercent default 100;
    property PageIndex: Integer
      read FPageIndex write SetPageIndex;
{$IFDEF FPC} // a record cannot be published
  public
{$ENDIF}
    property Margins: TReportMargins
      read FMargins write SetMargins;
{$IFDEF FPC}
  published
{$ENDIF}
    property ShowMarginOverlay: Boolean
      read FShowMarginOverlay write FShowMarginOverlay default True;
    property OnPageChanged: TNotifyEvent
      read FOnPageChanged write FOnPageChanged;
    property OnZoomChanged: TNotifyEvent
      read FOnZoomChanged write FOnZoomChanged;
  end;

procedure Register;

implementation

uses
{$IFNDEF FPC}
  Winapi.Windows,
{$ENDIF}
  Math;

{ ================= Constructor / Destructor ================= }

constructor TVittixReportPreview.Create(AOwner: TComponent);
begin
  inherited;
  DoubleBuffered := True;
  Color          := clGray;
  FZoomPercent   := 100;
  FMetafilePages := TObjectList<TMetafile>.Create(True); // owns vector pages
  FMargins       := TReportMargins.Default;
  FHighlightCurrent := -1;
  FShowMarginOverlay := True;
end;

destructor TVittixReportPreview.Destroy;
begin
  FMetafilePages.Free;
  inherited;
end;

procedure TVittixReportPreview.CreateParams(var Params: TCreateParams);
begin
  inherited;
  Params.Style := Params.Style or WS_HSCROLL or WS_VSCROLL;
end;

{ ================= LoadFromRenderer ================= }

procedure TVittixReportPreview.LoadFromRenderer(ARenderer: TReportRenderer);
var
  i:    Integer;
  MetaCopy: TMetafile;
begin
  FMetafilePages.Clear;
  FPageIndex := 0;

  if not Assigned(ARenderer) then
  begin
    SetScrollOffset(0, 0);
    UpdateScrollBars;
    if HandleAllocated then
      Invalidate;
    Exit;
  end;

  // DP-32 / M-18: keep the VECTOR pages only.  Touching the renderer's lazy
  // bitmap here would materialise a full-page raster per page (and a second
  // copy for the control); painting replays the metafile instead, so the
  // raster never has to exist at all.
  for i := 0 to ARenderer.Pages.Count - 1 do
  begin
    MetaCopy := TMetafile.Create;
    MetaCopy.Assign(ARenderer.Pages[i].Metafile);
    FMetafilePages.Add(MetaCopy);
  end;

  SetScrollOffset(0, 0);
  UpdateScrollBars;
  // DP-32: only repaint once the control owns a window - console hosts may
  // load pages before the control is parented (no handle yet).
  if HandleAllocated then
    Invalidate;
end;

procedure TVittixReportPreview.SetMargins(const Value: TReportMargins);
begin
  FMargins := Value;
  if HandleAllocated then
    Invalidate;
end;

{ ================= Clear ================= }

procedure TVittixReportPreview.Clear;
begin
  FMetafilePages.Clear;
  FHighlights := nil;
  FHighlightCurrent := -1;
  FPageIndex := 0;
  SetScrollOffset(0, 0);
  UpdateScrollBars;
  if HandleAllocated then
    Invalidate;
end;

{ DP-32 / M-18: accurate retained-footprint estimate for the load warning.
  The preview keeps one vector page per page (metafile copies); raster copies
  no longer exist, so the metafile byte size - via ENHMETAHEADER.nBytes - is
  what actually stays in memory. }
class function TVittixReportPreview.EstimateRetainedBytes(
  ARenderer: TReportRenderer): Int64;
var
  I: Integer;
  Hdr: ENHMETAHEADER;
begin
  Result := 0;
  if not Assigned(ARenderer) then
    Exit;
  for I := 0 to ARenderer.Pages.Count - 1 do
    if Assigned(ARenderer.Pages[I].Metafile) and
       (ARenderer.Pages[I].Metafile.Handle <> 0) and
       (GetEnhMetaFileHeader(HENHMETAFILE(ARenderer.Pages[I].Metafile.Handle),
          SizeOf(Hdr), @Hdr) > 0) then
      Inc(Result, Hdr.nBytes);
end;

{ ================= PageCount ================= }

function TVittixReportPreview.GetPageCount: Integer;
begin
  Result := FMetafilePages.Count;
end;

function TVittixReportPreview.CurrentPageWidth: Integer;
begin
  Result := 0;
  if (FPageIndex < 0) or (FPageIndex >= PageCount) then
    Exit;

  if FMetafilePages[FPageIndex].Width > 0 then
    Result := FMetafilePages[FPageIndex].Width;
end;

function TVittixReportPreview.CurrentPageHeight: Integer;
begin
  Result := 0;
  if (FPageIndex < 0) or (FPageIndex >= PageCount) then
    Exit;

  if FMetafilePages[FPageIndex].Height > 0 then
    Result := FMetafilePages[FPageIndex].Height;
end;

{ ================= Navigation ================= }

procedure TVittixReportPreview.FirstPage;
begin
  SetPageIndex(0);
end;

procedure TVittixReportPreview.LastPage;
begin
  SetPageIndex(PageCount - 1);
end;

procedure TVittixReportPreview.NextPage;
begin
  SetPageIndex(FPageIndex + 1);
end;

procedure TVittixReportPreview.PrevPage;
begin
  SetPageIndex(FPageIndex - 1);
end;

{ ================= Setters ================= }

procedure TVittixReportPreview.SetPageIndex(const Value: Integer);
begin
  if PageCount = 0 then Exit;
  FPageIndex := EnsureRange(Value, 0, PageCount - 1);
  SetScrollOffset(0, 0);
  UpdateScrollBars;
  if HandleAllocated then
    Invalidate;
  if Assigned(FOnPageChanged) then FOnPageChanged(Self);
end;

procedure TVittixReportPreview.SetZoomPercent(const Value: Integer);
var
  NewZoom: Integer;
begin
  NewZoom := EnsureRange(Value, 10, 400);
  if FZoomPercent = NewZoom then
    Exit;
  FZoomPercent := NewZoom;
  UpdateScrollBars;
  if HandleAllocated then
    Invalidate;
  if Assigned(FOnZoomChanged) then FOnZoomChanged(Self);
end;

procedure TVittixReportPreview.GetContentSize(out AWidth, AHeight: Integer);
var
  Scale: Double;
begin
  AWidth := ViewClientWidth;
  AHeight := ViewClientHeight;
  if (PageCount = 0) or (FPageIndex < 0) or (FPageIndex >= PageCount) then
    Exit;

  Scale := FZoomPercent / 100;
  AWidth := Max(ViewClientWidth, Round(CurrentPageWidth * Scale) + 20);
  AHeight := Max(ViewClientHeight, Round(CurrentPageHeight * Scale) + 20);
end;

function TVittixReportPreview.ViewClientWidth: Integer;
begin
  if HandleAllocated then
    Result := ClientWidth
  else
    Result := 0;
end;

function TVittixReportPreview.ViewClientHeight: Integer;
begin
  if HandleAllocated then
    Result := ClientHeight
  else
    Result := 0;
end;

procedure TVittixReportPreview.SetScrollOffset(AX, AY: Integer);
var
  ContentW, ContentH: Integer;
begin
  GetContentSize(ContentW, ContentH);
  AX := EnsureRange(AX, 0, Max(0, ContentW - ViewClientWidth));
  AY := EnsureRange(AY, 0, Max(0, ContentH - ViewClientHeight));
  if (FScrollX = AX) and (FScrollY = AY) then
    Exit;

  FScrollX := AX;
  FScrollY := AY;
  UpdateScrollBars;
  if HandleAllocated then
    Invalidate;
end;

procedure TVittixReportPreview.UpdateScrollBars;
var
  ContentW, ContentH: Integer;
  SI: TScrollInfo;
begin
  if not HandleAllocated then
    Exit;

  GetContentSize(ContentW, ContentH);
  FScrollX := EnsureRange(FScrollX, 0, Max(0, ContentW - ClientWidth));
  FScrollY := EnsureRange(FScrollY, 0, Max(0, ContentH - ClientHeight));

  ZeroMemory(@SI, SizeOf(SI));
  SI.cbSize := SizeOf(SI);
  SI.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
  SI.nMin := 0;

  SI.nMax := Max(0, ContentW - 1);
  SI.nPage := Max(1, ClientWidth);
  SI.nPos := FScrollX;
  SetScrollInfo(Handle, SB_HORZ, SI, True);
  ShowScrollBar(Handle, SB_HORZ, ContentW > ClientWidth);

  SI.nMax := Max(0, ContentH - 1);
  SI.nPage := Max(1, ClientHeight);
  SI.nPos := FScrollY;
  SetScrollInfo(Handle, SB_VERT, SI, True);
  ShowScrollBar(Handle, SB_VERT, ContentH > ClientHeight);
end;

procedure TVittixReportPreview.WMHScroll(var Message: TWMHScroll);
var
  SI: TScrollInfo;
  NewPos: Integer;
begin
  NewPos := FScrollX;
  case Message.ScrollCode of
    SB_LINELEFT: Dec(NewPos, 20);
    SB_LINERIGHT: Inc(NewPos, 20);
    SB_PAGELEFT: Dec(NewPos, ClientWidth);
    SB_PAGERIGHT: Inc(NewPos, ClientWidth);
    SB_THUMBPOSITION, SB_THUMBTRACK:
      begin
        ZeroMemory(@SI, SizeOf(SI));
        SI.cbSize := SizeOf(SI);
        SI.fMask := SIF_TRACKPOS;
        if GetScrollInfo(Handle, SB_HORZ, SI) then
          NewPos := SI.nTrackPos;
      end;
    SB_LEFT: NewPos := 0;
    SB_RIGHT: NewPos := MaxInt;
  end;
  SetScrollOffset(NewPos, FScrollY);
end;

procedure TVittixReportPreview.WMVScroll(var Message: TWMVScroll);
var
  SI: TScrollInfo;
  NewPos: Integer;
begin
  NewPos := FScrollY;
  case Message.ScrollCode of
    SB_LINEUP: Dec(NewPos, 20);
    SB_LINEDOWN: Inc(NewPos, 20);
    SB_PAGEUP: Dec(NewPos, ClientHeight);
    SB_PAGEDOWN: Inc(NewPos, ClientHeight);
    SB_THUMBPOSITION, SB_THUMBTRACK:
      begin
        ZeroMemory(@SI, SizeOf(SI));
        SI.cbSize := SizeOf(SI);
        SI.fMask := SIF_TRACKPOS;
        if GetScrollInfo(Handle, SB_VERT, SI) then
          NewPos := SI.nTrackPos;
      end;
    SB_TOP: NewPos := 0;
    SB_BOTTOM: NewPos := MaxInt;
  end;
  SetScrollOffset(FScrollX, NewPos);
end;

procedure TVittixReportPreview.WMSize(var Message: TWMSize);
begin
  inherited;
  UpdateScrollBars;
end;

function TVittixReportPreview.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  if ssCtrl in Shift then
  begin
    if WheelDelta > 0 then
      ZoomIn
    else if WheelDelta < 0 then
      ZoomOut;
    Result := True;
  end
  else
  begin
    SetScrollOffset(FScrollX, FScrollY - WheelDelta div 3);
    Result := True;
  end;
end;

{ ================= Paint ================= }

procedure TVittixReportPreview.PaintHighlights(const APageRect: TRect;
  AScale: Double);
var
  I: Integer;
  HR: TRect;
  Bmp: Graphics.TBitmap;
  Blend: TBlendFunction;
begin
  if Length(FHighlights) = 0 then
    Exit;
  Blend.BlendOp := AC_SRC_OVER;
  Blend.BlendFlags := 0;
  Blend.SourceConstantAlpha := 110;
  Blend.AlphaFormat := 0;
  Bmp := Graphics.TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    for I := 0 to High(FHighlights) do
    begin
      if FHighlights[I].PageIndex <> FPageIndex then
        Continue;
      HR := Rect(
        APageRect.Left + Round(FHighlights[I].Bounds.Left * AScale),
        APageRect.Top + Round(FHighlights[I].Bounds.Top * AScale),
        APageRect.Left + Round(FHighlights[I].Bounds.Right * AScale),
        APageRect.Top + Round(FHighlights[I].Bounds.Bottom * AScale));
      if (HR.Right <= HR.Left) or (HR.Bottom <= HR.Top) then
        Continue;
      Bmp.SetSize(HR.Right - HR.Left, HR.Bottom - HR.Top);
      if I = FHighlightCurrent then
        Bmp.Canvas.Brush.Color := TColor($0050A0FF)   // orange: the current match
      else
        Bmp.Canvas.Brush.Color := TColor($0000E0FF);  // yellow: other matches
      Bmp.Canvas.FillRect(Rect(0, 0, Bmp.Width, Bmp.Height));
      {$IFDEF FPC}Vittix.Compat.Windows{$ELSE}Winapi.Windows{$ENDIF}.AlphaBlend(Canvas.Handle, HR.Left, HR.Top, Bmp.Width,
        Bmp.Height, Bmp.Canvas.Handle, 0, 0, Bmp.Width, Bmp.Height, Blend);
    end;
  finally
    Bmp.Free;
  end;
end;

procedure TVittixReportPreview.Paint;
var
  PageMeta: TMetafile;
  Scale:   Double;
  W, H:   Integer;
  R:      TRect;
  ContentR: TRect;
  ContentW, ContentH: Integer;
begin
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);

  if PageCount = 0 then Exit;
  if (FPageIndex < 0) or (FPageIndex >= PageCount) then Exit;

  // DP-32: the vector page is the only retained representation.
  PageMeta := FMetafilePages[FPageIndex];

  Scale := FZoomPercent / 100;
  W     := Round(CurrentPageWidth  * Scale);
  H     := Round(CurrentPageHeight * Scale);
  GetContentSize(ContentW, ContentH);

  R := Rect(
    ((ContentW - W) div 2) - FScrollX,
    10 - FScrollY,
    ((ContentW - W) div 2) - FScrollX + W,
    10 - FScrollY + H
  );

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clWhite;
  Canvas.Rectangle(R);
  if Assigned(PageMeta) and (PageMeta.Width > 0) and (PageMeta.Height > 0) then
    Canvas.StretchDraw(R, PageMeta);

  if FShowMarginOverlay then
  begin
    ContentR := Rect(
      R.Left + Round(FMargins.Left * Scale),
      R.Top + Round(FMargins.Top * Scale),
      R.Right - Round(FMargins.Right * Scale),
      R.Bottom - Round(FMargins.Bottom * Scale));
    if (ContentR.Right > ContentR.Left) and (ContentR.Bottom > ContentR.Top) then
    begin
      Canvas.Brush.Style := bsClear;
      Canvas.Pen.Color := $00D0A060;
      Canvas.Pen.Style := psSolid;
      Canvas.Rectangle(ContentR);
    end;
  end;

  PaintHighlights(R, Scale);

  Canvas.Pen.Color   := clSilver;
  Canvas.Brush.Style := bsClear;
  Canvas.Rectangle(R);
end;

procedure TVittixReportPreview.SetHighlights(const AItems: TArray<TPreviewHighlight>;
  ACurrent: Integer);
begin
  FHighlights := Copy(AItems);
  if (ACurrent >= 0) and (ACurrent < Length(FHighlights)) then
    FHighlightCurrent := ACurrent
  else
    FHighlightCurrent := -1;
  if HandleAllocated then
    Invalidate;
end;

procedure TVittixReportPreview.PaintPageThumbnail(ACanvas: TCanvas;
  const ADest: TRect; APageIndex: Integer);
var
  Meta: TMetafile;
  R: TRect;
  OldBrush: TColor;
  OldStyle: TBrushStyle;
  OldPen: TColor;
begin
  if (ACanvas = nil) or (APageIndex < 0) or (APageIndex >= PageCount) then
    Exit;
  Meta := FMetafilePages[APageIndex];
  if (Meta.Width <= 0) or (Meta.Height <= 0) then
    Exit;
  R := FitRectInBox(Meta.Width, Meta.Height, ADest);
  if R.IsEmpty then
    Exit;
  OldBrush := ACanvas.Brush.Color;
  OldStyle := ACanvas.Brush.Style;
  OldPen := ACanvas.Pen.Color;
  try
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := clWhite;
    ACanvas.FillRect(R);
    ACanvas.StretchDraw(R, Meta);
    ACanvas.Brush.Style := bsClear;
    ACanvas.Pen.Color := clSilver;
    ACanvas.Rectangle(R);
  finally
    ACanvas.Brush.Color := OldBrush;
    ACanvas.Brush.Style := OldStyle;
    ACanvas.Pen.Color := OldPen;
  end;
end;

class function TVittixReportPreview.FitRectInBox(APageW, APageH: Integer;
  const ABox: TRect): TRect;
var
  S: Double;
  W, H: Integer;
begin
  if (APageW <= 0) or (APageH <= 0) or ABox.IsEmpty then
    Exit(Rect(ABox.Left, ABox.Top, ABox.Left, ABox.Top));
  S := Min(ABox.Width / APageW, ABox.Height / APageH);
  W := Max(1, Round(APageW * S));
  H := Max(1, Round(APageH * S));
  Result.Left := ABox.Left + (ABox.Width - W) div 2;
  Result.Top := ABox.Top + (ABox.Height - H) div 2;
  Result.Right := Result.Left + W;
  Result.Bottom := Result.Top + H;
end;

procedure TVittixReportPreview.ClearHighlights;
begin
  FHighlights := nil;
  FHighlightCurrent := -1;
  if HandleAllocated then
    Invalidate;
end;

function TVittixReportPreview.GetHighlightCount: Integer;
begin
  Result := Length(FHighlights);
end;

class function TVittixReportPreview.ScrollYToReveal(ATop, ABottom, AScrollY,
  AViewH: Integer): Integer;
const
  MARGIN = 20;
begin
  Result := AScrollY;
  if (ATop >= AScrollY) and (ABottom <= AScrollY + AViewH) then
    Exit;
  if (ATop < AScrollY) or ((ABottom - ATop) + MARGIN >= AViewH) then
    Result := ATop - MARGIN
  else
    Result := ABottom - AViewH + MARGIN;
  if Result < 0 then
    Result := 0;
end;

procedure TVittixReportPreview.ScrollToPageRect(const ABounds: TRect);
var
  Scale: Double;
  NewY: Integer;
begin
  if (PageCount = 0) or not HandleAllocated then
    Exit;
  Scale := FZoomPercent / 100;
  // Page content starts 10px below the top of the scrollable area (see Paint).
  NewY := ScrollYToReveal(10 + Round(ABounds.Top * Scale),
    10 + Round(ABounds.Bottom * Scale), FScrollY, ViewClientHeight);
  SetScrollOffset(FScrollX, NewY);
end;

{ ================= Navigation aliases ================= }

procedure TVittixReportPreview.GoFirst;  begin FirstPage; end;
procedure TVittixReportPreview.GoLast;   begin LastPage;  end;
procedure TVittixReportPreview.GoNext;   begin NextPage;  end;
procedure TVittixReportPreview.GoPrev;   begin PrevPage;  end;

{ ================= Zoom helpers ================= }

procedure TVittixReportPreview.ZoomIn;
begin
  SetZoomPercent(FZoomPercent + 10);
end;

procedure TVittixReportPreview.ZoomOut;
begin
  SetZoomPercent(FZoomPercent - 10);
end;

procedure TVittixReportPreview.FitWidth;
begin
  if (PageCount = 0) or (ViewClientWidth <= 0) then Exit;
  if CurrentPageWidth <= 0 then Exit;
  SetZoomPercent(((ViewClientWidth - 20) * 100) div CurrentPageWidth);
end;

procedure TVittixReportPreview.FitPage;
var
  ScaleW, ScaleH: Integer;
begin
  if (PageCount = 0) or (ViewClientWidth <= 0) or (ViewClientHeight <= 0) then Exit;

  if (CurrentPageWidth <= 0) or (CurrentPageHeight <= 0) then Exit;

  ScaleW := ((ViewClientWidth - 20) * 100) div CurrentPageWidth;
  ScaleH := ((ViewClientHeight - 20) * 100) div CurrentPageHeight;

  if ScaleW < ScaleH then
    SetZoomPercent(ScaleW)
  else
    SetZoomPercent(ScaleH);
end;

{ ================= Print ================= }

procedure TVittixReportPreview.Print;
begin
  Print(DefaultPrintJobOptions);
end;

procedure TVittixReportPreview.Print(const AOptions: TPrintJobOptions);
var
  n:     Integer;
  Pages: TArray<Integer>;
  Meta:  TMetafile;
  R:     TRect;
  State: TPrintJobDeviceState;
begin
  if PageCount = 0 then Exit;
  Pages := ResolvePrintPages(FMetafilePages.Count, AOptions);
  if Length(Pages) = 0 then Exit;
  State := ApplyPrintJobOptions(AOptions);
  try
  Printer.BeginDoc;
  try
    for n := 0 to High(Pages) do
    begin
      Meta := FMetafilePages[Pages[n]];
      // Shared mapping (GAP-005/P3). Full stretch keeps the previous geometry
      // exactly; the page dimensions are used only if the mode ever changes.
      if Assigned(Meta) and (Meta.Width > 0) and (Meta.Height > 0) then
      begin
        R := CalculatePrintDestRect(Meta.Width, Meta.Height,
          Printer.PageWidth, Printer.PageHeight, prsFullStretch);
        Printer.Canvas.StretchDraw(R, Meta);
      end;
      if n < High(Pages) then
        Printer.NewPage;
    end;
    Printer.EndDoc;
  except
    Printer.Abort;
    raise;
  end;
  finally
    RestorePrintJobOptions(State);
  end;
end;

{ ================= Register ================= }

procedure Register;
begin
  RegisterComponents('Vittix Reporting', [TVittixReportPreview]);
end;

end.
