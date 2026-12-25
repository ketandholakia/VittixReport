unit Vittix.Report.Objects;

interface

uses
  System.UITypes, Classes,
  Types,
  SysUtils,
  System.NetEncoding,
  StrUtils,
  Generics.Collections,
  MaskUtils,
  Graphics,
  Controls,
{$IFDEF FPC}
  Vittix.Compat.Graphics,
{$ELSE}
  Vcl.Imaging.GIFImg,
  Vcl.Imaging.jpeg,
  Vcl.Imaging.pngimage,
{$ENDIF}
  DB,
  System.IOUtils,
  Vittix.Report.Context,
  Vittix.Report.Export.Commands,
  Vittix.Report.MemoExport;

{ ================= Base Object ================= }

type
  TReportObject = class;

  { DP-31 / M-13: the seam capture-capable objects use to emit export
    commands during an export-capturing rendering pass.  Implemented by
    TReportEngine; the per-object capture logic lives with each object class
    so it can share geometry/encoding with the canvas draw path. }
  IReportExportCaptureSink = interface
    ['{7B4C1E8A-2F3D-4A56-9C1B-6E5D2A9B3F10}']
    { Adds one command to the current export page. }
    procedure AddCommand(const ACommand: TReportExportCommand);
    { Page-space origin (band viewport offset) of the object being captured. }
    function GetCaptureOrigin: TPoint;
    { Registers a temp file the export document deletes on free. }
    procedure RegisterTempFile(const AFileName: string);
    { Rasterises AObject through its Draw and adds an image command. }
    procedure CaptureObjectAsImage(AObject: TReportObject;
      const AContext: TExpressionContext);
  end;

  TReportObject = class(TPersistent)
  private
    FBounds:      TRect;
    FSelected:    Boolean;
    FName:        string;
    FVisible:     Boolean;
    FPrintWhen:   string;
    FOnBeforePrint: string;
    FOnAfterPrint:  string;
    FAnchorRight: Boolean;
    FAnchorBottom:Boolean;
    FPageBreakBefore: Boolean;
    FPageBreakAfter: Boolean;
    FLocked:      Boolean;
  protected
    procedure DrawSelection(C: TCanvas);
  public
    constructor Create; virtual;

    procedure Draw(C: TCanvas; const Context: TExpressionContext); virtual;
    { DP-31 / M-13: emits this object's export-capture commands.  Called by
      the engine while capturing a rendering pass; the default emits nothing
      (objects without a per-primitive capture). }
    procedure CaptureExportCommands(const Context: TExpressionContext;
      const ASink: IReportExportCaptureSink); virtual;
    function  MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer; virtual;
    function Hit(X,Y: Integer): Boolean; virtual;

    procedure MoveBy(dx,dy: Integer);

    class function DisplayName: string; virtual;

    property Bounds:   TRect   read FBounds   write FBounds;
    property Selected: Boolean read FSelected write FSelected;
  published
    property Name:         string  read FName         write FName;
    property Visible:      Boolean read FVisible      write FVisible      default True;
    property PrintWhen:    string  read FPrintWhen    write FPrintWhen;
    property OnBeforePrint: string read FOnBeforePrint write FOnBeforePrint;
    property OnAfterPrint:  string read FOnAfterPrint  write FOnAfterPrint;
    property AnchorRight:  Boolean read FAnchorRight  write FAnchorRight  default False;
    property AnchorBottom: Boolean read FAnchorBottom write FAnchorBottom default False;
    property PageBreakBefore: Boolean read FPageBreakBefore write FPageBreakBefore default False;
    property PageBreakAfter:  Boolean read FPageBreakAfter  write FPageBreakAfter  default False;
    property Locked:       Boolean read FLocked       write FLocked       default False;
  end;

  TReportObjectClass = class of TReportObject;

  TReportObjectBeforePrintEvent = procedure(
    AObject: TReportObject;
    const Context: TExpressionContext;
    var ACanPrint: Boolean) of object;

  TReportObjectAfterPrintEvent = procedure(
    AObject: TReportObject;
    const Context: TExpressionContext) of object;

{ ================= Registry ================= }

procedure RegisterReportObject(AClass: TReportObjectClass);
function GetRegisteredReportObjects: TArray<TReportObjectClass>;
{ Phase 4G-1: SetReportNamedDataSets, SetReportObjectRenderHooks,
  and ClearReportObjectRenderHooks were the public mutators of the four
  removed render globals. They had no callers inside the repository and
  have been deleted. Named datasets and before/after object hooks are now
  reached exclusively through TExpressionContext.Hooks (IReportRenderHooks)
  which the engine populates on every render path. }
{ Phase 4G-1: pure predicate for an object printWhen evaluation.
  Exposed publicly only so the dedicated render-internals test fixture
  can drive it directly. The guard short-circuit for the in-flight
  AObject is read from Context.PrecheckedObjectForPrintWhen. }
function ShouldPrintObject(AObj: TReportObject;
  const Context: TExpressionContext): Boolean;

procedure DrawReportObjectWithHooks(
  AObject: TReportObject;
  C: TCanvas;
  const Context: TExpressionContext);

{ ================= Text Object ================= }

type
  { One conditional style rule of a text object. A colour of clNone means
    "leave the base / earlier colour alone". }
  TStyleRule = record
    Condition: string;
    StyleName: string;   // optional named style applied before the inline colours
    FontColor: TColor;
    Background: TColor;
    BorderColor: TColor;
    Bold: TReportStyleFlag;
    Italic: TReportStyleFlag;
    FontSize: Integer;   // points; 0 = unchanged
    Underline: TReportStyleFlag;
    StrikeOut: TReportStyleFlag;
  end;

  TReportTextObject = class(TReportObject)
  private
    FStyleRules:    TArray<TStyleRule>;
    FStyleName:     string;
    FText:          string;
    FDataField:     string;
    FExpression:    string;
    FHyperlink:     string;
    FFont:          TFont;
    FHAlign:        TAlignment;
    FVAlign:        TVerticalAlignment;
    FBackground:    TColor;
    FTransparent:   Boolean;
    FBorderColor:   TColor;
    FBorderWidth:   Integer;
    FBorderVisible: Boolean;
    FWordWrap:      Boolean;
    FAutoSize:      Boolean;
    FPaddingLeft:   Integer;
    FPaddingTop:    Integer;
    FPaddingRight:  Integer;
    FPaddingBottom: Integer;
    FFontColorCondition:   string;
    FFontColorOnTrue:      TColor;
    FBackgroundCondition:  string;
    FBackgroundOnTrue:     TColor;
    FBorderColorCondition: string;
    FBorderColorOnTrue:    TColor;
    function GetFont: TFont;
    procedure SetFont(const Value: TFont);
    { The font style and size after the named style and matching rules; the
      object's own when none of them sets it. Measuring, drawing and export
      must all use them, or bolded or enlarged text is cut off. }
    function ResolveFontStyle(const Context: TExpressionContext): TFontStyles;
    function ResolveFontSize(const Context: TExpressionContext): Integer;
  protected
    procedure ResolveConditionalStyle(
      const Context: TExpressionContext;
      out AFontColor: TColor;
      out ABackground: TColor;
      out ABorderColor: TColor);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    procedure CaptureExportCommands(const Context: TExpressionContext;
      const ASink: IReportExportCaptureSink); override;
  protected
    { DP-31: hook for rich-text runs - the memo override fills the text
      command's Runs before it is emitted. }
    procedure ExtendExportTextCommand(const Context: TExpressionContext;
      const ATextCmd: TReportExportTextCommand); virtual;
  public
    { Ordered conditional style rules (colours only). Not published: edited
      through a dedicated dialog, saved by the serializer only when used. }
    property StyleRules: TArray<TStyleRule> read FStyleRules write FStyleRules;
    function ResolveDisplayText(const Context: TExpressionContext): string;
    function ResolveHyperlink(const Context: TExpressionContext): string;
    procedure ResolveTextStyle(
      const Context: TExpressionContext;
      out AFontColor: TColor;
      out ABackground: TColor;
      out ABorderColor: TColor);
    function MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer; override;
    class function DisplayName: string; override;
  published
    property Text:          string             read FText          write FText;
    property DataField:     string             read FDataField     write FDataField;
    property Expression:    string             read FExpression    write FExpression;
    /// <summary>Optional link target: a URL, which may contain [Field] tokens (e.g. https://x/[Id]).
    /// The PDF export turns the object into a clickable link. Empty = none.</summary>
    property Hyperlink:     string             read FHyperlink     write FHyperlink;
    /// <summary>Optional report-level style (TReportModel.Styles) giving this
    /// object its baseline colours. Unknown or empty = none.</summary>
    property StyleName:     string             read FStyleName     write FStyleName;
    property Font:          TFont              read GetFont         write SetFont;
    property HAlign:        TAlignment         read FHAlign        write FHAlign         default taLeftJustify;
    property VAlign:        TVerticalAlignment read FVAlign        write FVAlign         default taVerticalCenter;
    property Background:    TColor             read FBackground    write FBackground;
    property Transparent:   Boolean            read FTransparent   write FTransparent    default True;
    property BorderVisible: Boolean            read FBorderVisible write FBorderVisible  default False;
    property BorderColor:   TColor             read FBorderColor   write FBorderColor;
    property BorderWidth:   Integer            read FBorderWidth   write FBorderWidth    default 1;
    property WordWrap:      Boolean            read FWordWrap      write FWordWrap       default False;
    property AutoSize:      Boolean            read FAutoSize      write FAutoSize       default False;
    property PaddingLeft:   Integer            read FPaddingLeft   write FPaddingLeft    default 2;
    property PaddingTop:    Integer            read FPaddingTop    write FPaddingTop     default 2;
    property PaddingRight:  Integer            read FPaddingRight  write FPaddingRight   default 2;
    property PaddingBottom: Integer            read FPaddingBottom write FPaddingBottom  default 2;
    property FontColorCondition: string read FFontColorCondition write FFontColorCondition;
    property FontColorOnTrue: TColor read FFontColorOnTrue write FFontColorOnTrue default clRed;
    property BackgroundCondition: string read FBackgroundCondition write FBackgroundCondition;
    property BackgroundOnTrue: TColor read FBackgroundOnTrue write FBackgroundOnTrue default clYellow;
    property BorderColorCondition: string read FBorderColorCondition write FBorderColorCondition;
    property BorderColorOnTrue: TColor read FBorderColorOnTrue write FBorderColorOnTrue default clRed;
  end;

{ ================= Label Object (static text) ================= }

  TReportLabelObject = class(TReportTextObject)
  public
    constructor Create; override;
    class function DisplayName: string; override;
  end;

{ ================= Field Object (data-bound) ================= }

  TReportFieldObject = class(TReportTextObject)
  private
    FDisplayFormat: string;
    FEditMask:      string;
  public
    constructor Create; override;
    class function DisplayName: string; override;
  published
    property DisplayFormat: string read FDisplayFormat write FDisplayFormat;
    property EditMask:      string read FEditMask      write FEditMask;
  end;

{ ================= Shape Object ================= }

type
  TReportShapeType = (stRectangle, stRoundRect, stEllipse, stLine, stDiagLine);

  TReportShapeObject = class(TReportObject)
  private
    FShapeType:    TReportShapeType;
    FPenColor:     TColor;
    FPenWidth:     Integer;
    FPenStyle:     TPenStyle;
    FBrushColor:   TColor;
    FBrushStyle:   TBrushStyle;
    FCornerRadius: Integer;
  public
    constructor Create; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    procedure CaptureExportCommands(const Context: TExpressionContext;
      const ASink: IReportExportCaptureSink); override;
    class function DisplayName: string; override;
  published
    property ShapeType:    TReportShapeType read FShapeType    write FShapeType    default stRectangle;
    property PenColor:     TColor           read FPenColor     write FPenColor;
    property PenWidth:     Integer          read FPenWidth     write FPenWidth     default 1;
    property PenStyle:     TPenStyle        read FPenStyle     write FPenStyle     default psSolid;
    property BrushColor:   TColor           read FBrushColor   write FBrushColor;
    property BrushStyle:   TBrushStyle      read FBrushStyle   write FBrushStyle   default bsSolid;
    property CornerRadius: Integer          read FCornerRadius write FCornerRadius default 12;
  end;

{ ================= Image Object ================= }

  TReportImageObject = class(TReportObject)
  private
    FPicture:        TPicture;
    FCachedImagePath: string;
    FCachedPicture:   TPicture;
    FCachedImageValid: Boolean;
    FCachedImageAttempted: Boolean;
    FStretch:        Boolean;
    FCenter:         Boolean;
    FProportional:   Boolean;
    FBorderVisible:  Boolean;
    FBorderColor:    TColor;
    FBorderWidth:    Integer;
    FDataField:      string;  // field holding a file path, base64 image or raw blob
    { True when the bound field is a binary blob column (ftBlob/ftGraphic/
      ftOraBlob); ABytes receives the raw encoded image bytes (empty for a
      null/blank field).  False when the source is not a blob column, so the
      caller keeps the file-path/base64 string handling. }
    function TryGetBlobFieldBytes(const Context: TExpressionContext;
      out ABytes: TBytes): Boolean;
    { Applies Stretch/Proportional/Center to the capture rect using the
      current Picture dimensions (shared by blob and embedded capture). }
    procedure ApplyCaptureGeometry(var R: TRect);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    procedure CaptureExportCommands(const Context: TExpressionContext;
      const ASink: IReportExportCaptureSink); override;
    function ResolveImageSource(const Context: TExpressionContext): string;
    procedure ResetImageCache;
    class function DisplayName: string; override;
    property Picture: TPicture read FPicture;
  published
    property Stretch:       Boolean read FStretch       write FStretch       default True;
    property Center:        Boolean read FCenter        write FCenter        default True;
    property Proportional:  Boolean read FProportional  write FProportional  default True;
    property BorderVisible: Boolean read FBorderVisible write FBorderVisible default False;
    property BorderColor:   TColor  read FBorderColor   write FBorderColor;
    property BorderWidth:   Integer read FBorderWidth   write FBorderWidth   default 1;
    property DataField:     string  read FDataField     write FDataField;
  end;

{ ================= Memo Object (multi-line, auto-height) ================= }

  TReportMemoObject = class(TReportTextObject)
  private
    FAutoHeight: Boolean;
    FMinHeight:  Integer;
    FAllowHTML:  Boolean;
  public
    constructor Create; override;
    class function DisplayName: string; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    procedure ExtendExportTextCommand(const Context: TExpressionContext;
      const ATextCmd: TReportExportTextCommand); override;
    function MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer; override;
  published
    property AutoHeight: Boolean read FAutoHeight write FAutoHeight default True;
    property MinHeight:  Integer read FMinHeight  write FMinHeight  default 20;
    property AllowHTML:  Boolean read FAllowHTML  write FAllowHTML  default False;
  end;

{ ================= Sub-report Object (nested report + own dataset) ========= }

  TReportSubReportObject = class(TReportObject)
  private
    FReportJSON:    string;
    FDataSetName:   string;
    FMasterField:   string;
    FDetailField:   string;
    FTransparent:   Boolean;
    FBackground:    TColor;
    FBorderVisible: Boolean;
    FBorderColor:   TColor;
    FBorderWidth:   Integer;
    { Phase B/C: streamed row loop for engine-driven continuation. The engine
      context carries the row-stream accessor; this method performs the
      per-row draw at page-space geometry and lets the engine decide the
      complete-row fit per row. Returns True when the engine accepted the
      stream (this draw owns the rows); False when streaming is unavailable
      (depth cap, unusable dataset) and the caller must use the legacy
      clipped loop. AMasterBand is typed TObject because TReportBand lives
      in the implementation uses of this unit. }
    function DrawStreamedRows(ACanvas: TCanvas; const Context: TExpressionContext;
      AMasterBand: TObject; ADS: TDataSet; const ABounds: TRect): Boolean;
  public
    constructor Create; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    function MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer; override;
    class function DisplayName: string; override;
  published
    property ReportJSON:  string  read FReportJSON  write FReportJSON;
    property DataSetName: string  read FDataSetName write FDataSetName;
    property MasterField: string  read FMasterField write FMasterField;
    property DetailField: string  read FDetailField write FDetailField;
    property Transparent: Boolean read FTransparent write FTransparent default True;
    property Background:  TColor  read FBackground  write FBackground  default clWhite;
    property BorderVisible: Boolean read FBorderVisible write FBorderVisible default True;
    property BorderColor: TColor read FBorderColor write FBorderColor default clSilver;
    property BorderWidth: Integer read FBorderWidth write FBorderWidth default 1;
  end;

{ ================= Line Object (separator / rule) ================= }

type
  TLineOrientation = (loHorizontal, loVertical);

  TReportLineObject = class(TReportObject)
  private
    FOrientation: TLineOrientation;
    FLineColor:   TColor;
    FLineWidth:   Integer;
    FLineStyle:   TPenStyle;
    FExtendToPageBottom: Boolean;
  public
    constructor Create; override;
    procedure Draw(C: TCanvas; const Context: TExpressionContext); override;
    procedure CaptureExportCommands(const Context: TExpressionContext;
      const ASink: IReportExportCaptureSink); override;
    class function DisplayName: string; override;
  published
    property Orientation: TLineOrientation read FOrientation write FOrientation default loHorizontal;
    property LineColor:   TColor           read FLineColor   write FLineColor;
    property LineWidth:   Integer          read FLineWidth   write FLineWidth   default 1;
    property LineStyle:   TPenStyle        read FLineStyle   write FLineStyle   default psSolid;
    property ExtendToPageBottom: Boolean   read FExtendToPageBottom write FExtendToPageBottom default False;
  end;

{ Phase B: shared subreport row-link matching. The engine-owned flat row
  stream applies the exact same link test the legacy subreport draw uses;
  exposed here (single definition) so the deferred-row flush re-emits rows
  with identical matching semantics. }
function SubReportRowMatchesLink(AMasterDS, ADetailDS: TDataSet;
  const AMasterField, ADetailField: string): Boolean;

implementation

uses
  Vittix.Report.Expressions, // Keep here
  Vittix.Report.Serializer,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Utils,
  Vittix.Report.TraversalDiagnostics,
{$IFDEF FPC}
  Windows, // Keep here
{$ELSE}
  Winapi.Windows, // Keep here
{$ENDIF}
{$IFDEF FPC}
  Vittix.Compat,
  Vittix.Compat.Windows,
{$ENDIF}
  Variants, // Keep here
  SyncObjs;

var
  GRegistry: TList<TReportObjectClass>;
  GRegistryCS: TCriticalSection;

{$IFDEF DEBUG}
procedure DebugLogDataFieldIssue(AObj: TReportObject; const ADataField, AReason: string;
  ADataSet: TDataSet);
begin
  if not Assigned(AObj) then
    Exit;
  Vittix.Report.Utils.DebugLogDataFieldIssue(AObj.ClassName, AObj.Name, ADataField, AReason, ADataSet);
end;
{$ENDIF}

procedure DrawReportObjectWithHooks(
  AObject: TReportObject;
  C: TCanvas;
  const Context: TExpressionContext);
var
  CanPrint: Boolean;
  // Phase 4G-1: per-render reentrancy guard. Mutated on a local copy
  // so the callers const Context is not modified.
  Ctx: TExpressionContext;
begin
  if not Assigned(AObject) then
    Exit;

  // Required execution order:
  // PrintWhen -> persisted/runtime before-hooks -> draw -> persisted/runtime after-hooks.
  // Evaluate PrintWhen first so object hooks are skipped when the object will not print.
  if not ShouldPrintObject(AObject, Context) then
    Exit;

  CanPrint := True;
  if Assigned(Context.Hooks) then
    Context.Hooks.InvokeBeforeObjectPrint(AObject, Context, CanPrint);
  if not CanPrint then
    Exit;

  Ctx := Context;
  Ctx.PrecheckedObjectForPrintWhen := AObject;
  try
    AObject.Draw(C, Ctx);
  finally
    Ctx.PrecheckedObjectForPrintWhen := nil;
  end;

  if Assigned(Context.Hooks) then
    Context.Hooks.InvokeAfterObjectPrint(AObject, Context);
end;

{ ================= DP-31 / M-13: export capture ================= }

procedure TReportObject.CaptureExportCommands(const Context: TExpressionContext;
  const ASink: IReportExportCaptureSink);
begin
  // Default: no export-capture representation.
end;

procedure TReportTextObject.CaptureExportCommands(const Context: TExpressionContext;
  const ASink: IReportExportCaptureSink);
var
  R, TextR: TRect;
  Origin: TPoint;
  TextCmd: TReportExportTextCommand;
  FillCmd: TReportExportFillRectangleCommand;
  RectCmd: TReportExportRectangleCommand;
  DrawFontColor, DrawBackground, DrawBorderColor: TColor;
begin
  if not Assigned(ASink) then
    Exit;

  Origin := ASink.GetCaptureOrigin;
  R := Bounds;
  OffsetRect(R, Origin.X, Origin.Y);
  ResolveTextStyle(Context, DrawFontColor, DrawBackground, DrawBorderColor);

  if not Transparent then
  begin
    FillCmd := TReportExportFillRectangleCommand.Create;
    FillCmd.Bounds := R;
    FillCmd.FillColor := DrawBackground;
    ASink.AddCommand(FillCmd);
  end;

  if BorderVisible then
  begin
    RectCmd := TReportExportRectangleCommand.Create;
    RectCmd.Bounds := R;
    RectCmd.BorderColor := DrawBorderColor;
    RectCmd.BorderWidth := BorderWidth;
    ASink.AddCommand(RectCmd);
  end;

  TextR := Rect(
    R.Left + PaddingLeft,
    R.Top + PaddingTop,
    R.Right - PaddingRight,
    R.Bottom - PaddingBottom);

  TextCmd := TReportExportTextCommand.Create;
  TextCmd.Bounds := TextR;
  TextCmd.Text := ResolveDisplayText(Context);
  TextCmd.FontName := Font.Name;
  TextCmd.FontSize := ResolveFontSize(Context);
  TextCmd.FontStyle := ResolveFontStyle(Context);
  TextCmd.FontColor := DrawFontColor;
  TextCmd.HAlign := HAlign;
  TextCmd.VAlign := VAlign;
  TextCmd.WordWrap := WordWrap;
  TextCmd.Hyperlink := ResolveHyperlink(Context);

  ExtendExportTextCommand(Context, TextCmd);

  ASink.AddCommand(TextCmd);
end;

procedure TReportTextObject.ExtendExportTextCommand(
  const Context: TExpressionContext; const ATextCmd: TReportExportTextCommand);
begin
  // Default: plain text - no rich runs.
end;

procedure TReportMemoObject.ExtendExportTextCommand(
  const Context: TExpressionContext; const ATextCmd: TReportExportTextCommand);
var
  Runs: TArray<Vittix.Report.MemoExport.TMemoRun>;
  I: Integer;
begin
  if not AllowHTML then
    Exit;

  Vittix.Report.MemoExport.ParseMemoRuns(ATextCmd.Text, ATextCmd.FontStyle,
    ATextCmd.FontColor, ATextCmd.FontName, ATextCmd.FontSize, True, Runs);
  SetLength(ATextCmd.Runs, Length(Runs));
  for I := 0 to High(Runs) do
  begin
    ATextCmd.Runs[I].Text := Runs[I].Text;
    ATextCmd.Runs[I].FontName := Runs[I].FontName;
    ATextCmd.Runs[I].FontSize := Runs[I].Size;
    ATextCmd.Runs[I].FontStyle := Runs[I].Style;
    ATextCmd.Runs[I].FontColor := Runs[I].Color;
    ATextCmd.Runs[I].IsBreak := Runs[I].IsBreak;
  end;
end;

procedure TReportShapeObject.CaptureExportCommands(const Context: TExpressionContext;
  const ASink: IReportExportCaptureSink);
var
  R: TRect;
  Origin: TPoint;
  FillCmd: TReportExportFillRectangleCommand;
  RectCmd: TReportExportRectangleCommand;
  LineCmd: TReportExportLineCommand;
  EllipseCmd: TReportExportEllipseCommand;
begin
  if not Assigned(ASink) then
    Exit;

  Origin := ASink.GetCaptureOrigin;
  R := Bounds;
  OffsetRect(R, Origin.X, Origin.Y);

  case ShapeType of
    stRectangle, stRoundRect:
    { stRoundRect reuses the rectangle representation: fill/border are
      preserved via the existing fill-rectangle/rectangle commands so the
      shape does not disappear from graphical exports. Corner rounding
      itself is not representable in the current command model. }
    begin
      if BrushStyle = bsSolid then
      begin
        FillCmd := TReportExportFillRectangleCommand.Create;
        FillCmd.Bounds := R;
        FillCmd.FillColor := BrushColor;
        ASink.AddCommand(FillCmd);
      end;

      if PenStyle <> psClear then
      begin
        RectCmd := TReportExportRectangleCommand.Create;
        RectCmd.Bounds := R;
        RectCmd.BorderColor := PenColor;
        RectCmd.BorderWidth := PenWidth;
        ASink.AddCommand(RectCmd);
      end;
    end;

    stLine, stDiagLine:
    begin
      if PenStyle <> psClear then
      begin
        LineCmd := TReportExportLineCommand.Create;
        LineCmd.Color := PenColor;
        LineCmd.Width := PenWidth;
        if ShapeType = stLine then
        begin
          LineCmd.X1 := R.Left;
          LineCmd.Y1 := (R.Top + R.Bottom) div 2;
          LineCmd.X2 := R.Right;
          LineCmd.Y2 := LineCmd.Y1;
        end
        else
        begin
          LineCmd.X1 := R.Left;
          LineCmd.Y1 := R.Top;
          LineCmd.X2 := R.Right;
          LineCmd.Y2 := R.Bottom;
        end;
        ASink.AddCommand(LineCmd);
      end;
    end;

    stEllipse:
    { Mirror the GDI Ellipse semantics: fill only when the brush is a solid
      fill, border only when the pen is visible. If neither is visible the
      shape renders nothing in preview either, so no command is emitted. }
    begin
      if (BrushStyle = bsSolid) or (PenStyle <> psClear) then
      begin
        EllipseCmd := TReportExportEllipseCommand.Create;
        EllipseCmd.Bounds := R;
        EllipseCmd.FillColor := BrushColor;
        EllipseCmd.HasFill := BrushStyle = bsSolid;
        EllipseCmd.BorderColor := PenColor;
        EllipseCmd.BorderWidth := PenWidth;
        EllipseCmd.HasBorder := PenStyle <> psClear;
        ASink.AddCommand(EllipseCmd);
      end;
    end;
  end;
end;

procedure TReportLineObject.CaptureExportCommands(const Context: TExpressionContext;
  const ASink: IReportExportCaptureSink);
var
  R: TRect;
  Origin: TPoint;
  CX, CY: Integer;
  LineCmd: TReportExportLineCommand;
begin
  if not Assigned(ASink) then
    Exit;

  R := Bounds;
  if ExtendToPageBottom and (Orientation = loVertical) and
     (Context.PageBottom > R.Top) then
    R.Bottom := Context.PageBottom;
  Origin := ASink.GetCaptureOrigin;
  OffsetRect(R, Origin.X, Origin.Y);
  CX := (R.Left + R.Right) div 2;
  CY := (R.Top + R.Bottom) div 2;

  LineCmd := TReportExportLineCommand.Create;
  LineCmd.Color := LineColor;
  LineCmd.Width := LineWidth;
  if Orientation = loHorizontal then
  begin
    LineCmd.X1 := R.Left;
    LineCmd.Y1 := CY;
    LineCmd.X2 := R.Right;
    LineCmd.Y2 := CY;
  end
  else
  begin
    LineCmd.X1 := CX;
    LineCmd.Y1 := R.Top;
    LineCmd.X2 := CX;
    LineCmd.Y2 := R.Bottom;
  end;
  ASink.AddCommand(LineCmd);
end;

{ File extension matching the encoded image format sniffed from the magic
  bytes (empty when the bytes are not a supported raster format). }
function ImageBytesFileExt(const ABytes: TBytes): string;
begin
  Result := '';
  if (Length(ABytes) >= 4) and (ABytes[0] = $89) and (ABytes[1] = $50) and
     (ABytes[2] = $4E) and (ABytes[3] = $47) then
    Result := '.png'
  else if (Length(ABytes) >= 3) and (ABytes[0] = $FF) and (ABytes[1] = $D8) and
          (ABytes[2] = $FF) then
    Result := '.jpg'
  else if (Length(ABytes) >= 4) and (ABytes[0] = Ord('G')) and
          (ABytes[1] = Ord('I')) and (ABytes[2] = Ord('F')) and
          (ABytes[3] = Ord('8')) then
    Result := '.gif'
  else if (Length(ABytes) >= 2) and (ABytes[0] = Ord('B')) and
          (ABytes[1] = Ord('M')) then
    Result := '.bmp';
end;

{ Cheap per-row cache key for blob-sourced images: length + FNV-1a over the
  bytes.  Distinct rows with equal content share the cache slot; different
  content (or a null row, which never consults the cache) cannot reuse it. }
function ImageBlobCacheKey(const ABytes: TBytes): string;
const
  FnvOffsetBasis = UInt64($CBF29CE484222325);
  FnvPrime       = UInt64($00000100000001B3);
var
  I: Integer;
  H: UInt64;
begin
  H := FnvOffsetBasis;
  for I := 0 to High(ABytes) do
    H := (H xor UInt64(ABytes[I])) * FnvPrime;
  Result := Format('blob:%d:%.16x', [Length(ABytes), H]);
end;

{ R-15: asks the engine's optional image-path policy whether a data-supplied
  value may be tried as a FILE, and which path to use. No policy (nil Hooks,
  hand-built contexts, designer canvases, hooks that do not implement
  IReportImagePathPolicy) = legacy behavior: allowed, unchanged. Must run
  before FileExists, which on a UNC path is itself the outbound request. }
function ImagePathAllowed(const Context: TExpressionContext;
  const APath: string; out AResolved: string): Boolean;
var
  Policy: IReportImagePathPolicy;
begin
  AResolved := APath;
  if Assigned(Context.Hooks) and
     Supports(Context.Hooks, IReportImagePathPolicy, Policy) then
    Result := Policy.TryResolveImagePath(APath, AResolved)
  else
    Result := True;
end;

procedure TReportImageObject.CaptureExportCommands(const Context: TExpressionContext;
  const ASink: IReportExportCaptureSink);
var
  R: TRect;
  Origin: TPoint;
  RectCmd: TReportExportRectangleCommand;
  ImageCmd: TReportExportImageCommand;
  ImageSource: string;
  Png: TPngImage;
  Bmp: Graphics.TBitmap;
  Ms: TMemoryStream;
  PW: Integer;
  PH: Integer;
  BW: Integer;
  BH: Integer;
  ScaleX: Double;
  ScaleY: Double;
  Scale: Double;
  BlobBytes: TBytes;
  BlobExt: string;
  ResolvedPath: string;
  Ext: string;
  IsVectorFormat: Boolean;
begin
  if not Assigned(ASink) then
    Exit;

  Origin := ASink.GetCaptureOrigin;
  R := Bounds;
  OffsetRect(R, Origin.X, Origin.Y);

  if BorderVisible then
  begin
    RectCmd := TReportExportRectangleCommand.Create;
    RectCmd.Bounds := R;
    RectCmd.BorderColor := BorderColor;
    RectCmd.BorderWidth := BorderWidth;
    ASink.AddCommand(RectCmd);
  end;

  if TryGetBlobFieldBytes(Context, BlobBytes) then
  begin
    // Binary blob source (Firebird BLOB SUB_TYPE 0 logos/photos): the bytes
    // travel on the command itself in their original encoded format, so
    // every exporter consumes exactly what a file-path image would (JPEG
    // stays /DCTDecode in the Vector PDF, PNG keeps its palette/alpha
    // handling) and no temp file is written.  A null/blank blob captures
    // nothing.
    if (Length(BlobBytes) > 0) and
       Assigned(Picture.Graphic) and not Picture.Graphic.Empty then
    begin
      BlobExt := ImageBytesFileExt(BlobBytes);
      if BlobExt <> '' then
      begin
        ApplyCaptureGeometry(R);

        ImageCmd := TReportExportImageCommand.Create;
        ImageCmd.Bounds := R;
        ImageCmd.Bytes := BlobBytes;
        if SameText(BlobExt, '.jpg') then
          ImageCmd.SourceFormat := 'jpeg'
        else
          ImageCmd.SourceFormat := Copy(BlobExt, 2, MaxInt);
        ImageCmd.Stretch := Stretch;
        ImageCmd.Center := Center;
        ImageCmd.Proportional := Proportional;
        ASink.AddCommand(ImageCmd);
      end;
    end;
    Exit;
  end;

  ImageSource := ResolveImageSource(Context);
  if ImageSource <> '' then
  begin
    // R-15: a refused path is treated exactly like a missing file.
    if ImagePathAllowed(Context, ImageSource, ResolvedPath) then
      ImageSource := ResolvedPath
    else
      ImageSource := '';
  end;
  if (ImageSource <> '') and FileExists(ImageSource) then
  begin
    Ext := LowerCase(ExtractFileExt(ImageSource));
    IsVectorFormat := (Ext = '.svg') or (Ext = '.emf') or (Ext = '.wmf');
    if IsVectorFormat or (Assigned(Picture.Graphic) and not Picture.Graphic.Empty) then
    begin
      if Stretch then
      begin
        if Proportional then
        begin
          if IsVectorFormat then
          begin
            PW := 100;
            PH := 100;
          end
          else
          begin
            PW := Picture.Width;
            PH := Picture.Height;
          end;

          BW := R.Width;
          BH := R.Height;
          if (PW > 0) and (PH > 0) and (BW > 0) and (BH > 0) then
          begin
            ScaleX := BW / PW;
            ScaleY := BH / PH;
            if ScaleX < ScaleY then Scale := ScaleX else Scale := ScaleY;
            R := Rect(R.Left, R.Top,
                      R.Left + Round(PW * Scale),
                      R.Top + Round(PH * Scale));
            if Center then
              OffsetRect(R, (BW - R.Width) div 2, (BH - R.Height) div 2);
          end;
        end;
      end
      else if Center then
      begin
        PW := Picture.Width;
        PH := Picture.Height;
        BW := R.Width;
        BH := R.Height;
        R := Rect(R.Left + (BW - PW) div 2,
                  R.Top + (BH - PH) div 2,
                  R.Left + (BW - PW) div 2 + PW,
                  R.Top + (BH - PH) div 2 + PH);
      end
      else
        R := Rect(R.Left, R.Top,
                  R.Left + Picture.Width,
                  R.Top + Picture.Height);

      ImageCmd := TReportExportImageCommand.Create;
      ImageCmd.Bounds := R;
      ImageCmd.Source := ImageSource;
      ImageCmd.Stretch := Stretch;
      ImageCmd.Center := Center;
      ImageCmd.Proportional := Proportional;
      ASink.AddCommand(ImageCmd);
    end;
  end
  else if Assigned(Picture.Graphic) and not Picture.Graphic.Empty then
  begin
    // Embedded design-time picture (no usable data-bound source): capture
    // the existing graphic as white-flattened PNG bytes carried on the
    // command itself, so it exports like file-path images without a
    // %TEMP% round trip.  The object's own graphic is not modified.
    if (Picture.Width > 0) and (Picture.Height > 0) then
    begin
      Bmp := Graphics.TBitmap.Create;
      Png := TPngImage.Create;
      Ms := TMemoryStream.Create;
      try
        Bmp.SetSize(Picture.Width, Picture.Height);
        Bmp.Canvas.Brush.Color := clWhite;
        Bmp.Canvas.FillRect(Rect(0, 0, Bmp.Width, Bmp.Height));
        Bmp.Canvas.Draw(0, 0, Picture.Graphic);
        Png.Assign(Bmp);
        Png.SaveToStream(Ms);

        ImageCmd := TReportExportImageCommand.Create;
        ImageCmd.Bounds := R;
        SetLength(ImageCmd.Bytes, Ms.Size);
        if Ms.Size > 0 then
          Move(Ms.Memory^, ImageCmd.Bytes[0], Ms.Size);
        ImageCmd.SourceFormat := 'png';
        ImageCmd.Stretch := Stretch;
        ImageCmd.Center := Center;
        ImageCmd.Proportional := Proportional;
        ASink.AddCommand(ImageCmd);
      finally
        Ms.Free;
        Png.Free;
        Bmp.Free;
      end;
    end;
  end;
end;

procedure EnsureRegistryInitialized;
begin
  if not Assigned(GRegistryCS) then
    GRegistryCS := TCriticalSection.Create;
  if not Assigned(GRegistry) then
    GRegistry := TList<TReportObjectClass>.Create;
end;

{ ================= Registry ================= }

procedure RegisterReportObject(AClass: TReportObjectClass);
begin
  EnsureRegistryInitialized;
  GRegistryCS.Enter;
  try
    if GRegistry.IndexOf(AClass) < 0 then
      GRegistry.Add(AClass);
  finally
    GRegistryCS.Leave;
  end;
end;

function GetRegisteredReportObjects: TArray<TReportObjectClass>;
begin
  EnsureRegistryInitialized;
  GRegistryCS.Enter;
  try
    Result := GRegistry.ToArray;
  finally
    GRegistryCS.Leave;
  end;
end;

{ ================= Base Object ================= }

constructor TReportObject.Create;
begin
  inherited;
  FBounds       := Rect(10, 10, 110, 40);
  FVisible      := True;
  FOnBeforePrint := '';
  FOnAfterPrint := '';
  FAnchorRight  := False;
  FAnchorBottom := False;
  FPageBreakBefore := False;
  FPageBreakAfter  := False;
  FLocked       := False;
end;
 
procedure TReportObject.Draw(C: TCanvas; const Context: TExpressionContext);
begin
  C.Brush.Style := bsClear;
  C.Rectangle(FBounds);

  if FSelected then
    DrawSelection(C);
end;

procedure TReportObject.DrawSelection(C: TCanvas);
const
  H = 4; // half handle size
var
  CX, CY: Integer;
begin
  if FLocked then
  begin
    C.Pen.Style := psDot;
    C.Pen.Color := clRed;
    C.Brush.Style := bsClear;
    C.Rectangle(FBounds);
    C.Pen.Style := psSolid;
    Exit;
  end;

  CX := (FBounds.Left + FBounds.Right)  div 2;
  CY := (FBounds.Top  + FBounds.Bottom) div 2;

  C.Pen.Color   := clBlack;
  C.Pen.Style   := psSolid;
  C.Pen.Width   := 1;
  C.Brush.Color := clWhite;
  C.Brush.Style := bsSolid;

  // 8 handles: corners + mid-edges
  C.Rectangle(FBounds.Left  - H, FBounds.Top    - H, FBounds.Left  + H, FBounds.Top    + H); // TL
  C.Rectangle(CX            - H, FBounds.Top    - H, CX            + H, FBounds.Top    + H); // TM
  C.Rectangle(FBounds.Right - H, FBounds.Top    - H, FBounds.Right + H, FBounds.Top    + H); // TR
  C.Rectangle(FBounds.Right - H, CY             - H, FBounds.Right + H, CY             + H); // MR
  C.Rectangle(FBounds.Right - H, FBounds.Bottom - H, FBounds.Right + H, FBounds.Bottom + H); // BR
  C.Rectangle(CX            - H, FBounds.Bottom - H, CX            + H, FBounds.Bottom + H); // BM
  C.Rectangle(FBounds.Left  - H, FBounds.Bottom - H, FBounds.Left  + H, FBounds.Bottom + H); // BL
  C.Rectangle(FBounds.Left  - H, CY             - H, FBounds.Left  + H, CY             + H); // ML

  // Focus rect around the whole object
  C.Pen.Style := psDot;
  C.Pen.Color := cl3DDkShadow;
  C.Brush.Style := bsClear;
  C.Rectangle(FBounds);
  C.Pen.Style := psSolid;
end;

function TReportObject.Hit(X,Y: Integer): Boolean;
begin
  Result := PtInRect(FBounds, Point(X,Y));
end;

procedure TReportObject.MoveBy(dx,dy: Integer);
begin
  OffsetRect(FBounds, dx, dy);
end;

class function TReportObject.DisplayName: string;
begin
  Result := ClassName;
end;

function TReportObject.MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer;
begin
  Result := FBounds.Bottom;  // default: static bounds
end;


constructor TReportTextObject.Create;
begin
  inherited;
  FFont           := TFont.Create;
  FFont.Name      := 'Tahoma';
  FFont.Size      := 10;
  FText           := 'Text';
  FHAlign         := taLeftJustify;
  FVAlign         := taVerticalCenter;
  FBackground     := clWhite;
  FTransparent    := True;
  FBorderColor    := clBlack;
  FBorderWidth    := 1;
  FBorderVisible  := False;
  FWordWrap       := False;
  FAutoSize       := False;
  FPaddingLeft    := 2;
  FPaddingTop     := 2;
  FPaddingRight   := 2;
  FPaddingBottom  := 2;
  FFontColorCondition   := '';
  FFontColorOnTrue      := clRed;
  FBackgroundCondition  := '';
  FBackgroundOnTrue     := clYellow;
  FBorderColorCondition := '';
  FBorderColorOnTrue    := clRed;
end;

function EvaluateConditionExpression(const Expr: string;
  const Context: TExpressionContext): Boolean;
var
  V: Variant;
begin
  if Trim(Expr) = '' then Exit(False);
  try
    V := TReportExpression.Evaluate(Expr, Context);
    Result := ConditionVariantToBool(V);
  except
    Result := False;
  end;
end;

function ShouldPrintObject(AObj: TReportObject;
  const Context: TExpressionContext): Boolean;
var
  PWResult: Variant;
begin
  Result := False;
  if not Assigned(AObj) then
    Exit;

  // Phase 4G-1: per-render reentrancy guard.
  if (Context.PrecheckedObjectForPrintWhen <> nil) and
     (AObj = TReportObject(Context.PrecheckedObjectForPrintWhen)) then
    Exit(True);

  if not AObj.Visible then
    Exit;

  if Trim(AObj.PrintWhen) = '' then
  begin
    Result := True;
    Exit;
  end;

  try
    PWResult := TReportExpression.Evaluate(AObj.PrintWhen, Context);
  except
    // Frozen fallback: an invalid PrintWhen prints nothing.  Observed via
    // diagnostics only; output is unchanged.
    TReportTraversalDiagnostics.ObjectPrintWhenException;
{$IFDEF DEBUG}
    OutputDebugString(PChar(Format(
      'VittixReport: object PrintWhen "%s" raised; the object is skipped (legacy silent fallback)',
      [AObj.PrintWhen])));
{$ENDIF}
    EmitReportDiagnostic(Context.Hooks, rdkObjectPrintWhenError, AObj.Name, AObj.PrintWhen);
    Exit(False);
  end;

  if VarIsNull(PWResult) or VarIsEmpty(PWResult) then
    Exit(False);

  Result := ConditionVariantToBool(PWResult);
end;

function FormatFieldDisplayValue(
  const AValue: Variant;
  const ADisplayFormat: string;
  const AEditMask: string): string; forward;

{ Applies a named style's colours that are set (clNone = leave alone). An
  unknown or empty name is ignored. }
procedure ApplyNamedStyle(const AStyles: TArray<TReportStyleDef>;
  const AName: string; var AFont, ABack, ABorder: TColor);
var
  S: TReportStyleDef;
begin
  if not FindReportStyle(AStyles, AName, S) then
    Exit;
  if S.FontColor <> clNone then AFont := S.FontColor;
  if S.Background <> clNone then ABack := S.Background;
  if S.BorderColor <> clNone then ABorder := S.BorderColor;
end;

procedure TReportTextObject.ResolveConditionalStyle(
  const Context: TExpressionContext;
  out AFontColor: TColor;
  out ABackground: TColor;
  out ABorderColor: TColor);
var
  I: Integer;
begin
  AFontColor := FFont.Color;
  ABackground := FBackground;
  ABorderColor := FBorderColor;

  // The object's named style is its baseline; the legacy single conditions
  // and the rules below refine it.
  ApplyNamedStyle(Context.Styles, FStyleName, AFontColor, ABackground, ABorderColor);

  if EvaluateConditionExpression(FFontColorCondition, Context) then
    AFontColor := FFontColorOnTrue;
  if EvaluateConditionExpression(FBackgroundCondition, Context) then
    ABackground := FBackgroundOnTrue;
  if EvaluateConditionExpression(FBorderColorCondition, Context) then
    ABorderColor := FBorderColorOnTrue;

  // Style rules refine the legacy result: every matching rule applies in
  // list order and a later rule overrides an earlier one for any colour both
  // set. clNone leaves a colour alone; an empty or invalid condition never
  // matches (EvaluateConditionExpression).
  for I := 0 to High(FStyleRules) do
    if EvaluateConditionExpression(FStyleRules[I].Condition, Context) then
    begin
      // The rule's named style first, then its own inline colours on top.
      ApplyNamedStyle(Context.Styles, FStyleRules[I].StyleName,
        AFontColor, ABackground, ABorderColor);
      if FStyleRules[I].FontColor <> clNone then
        AFontColor := FStyleRules[I].FontColor;
      if FStyleRules[I].Background <> clNone then
        ABackground := FStyleRules[I].Background;
      if FStyleRules[I].BorderColor <> clNone then
        ABorderColor := FStyleRules[I].BorderColor;
    end;
end;

function TReportTextObject.ResolveFontStyle(
  const Context: TExpressionContext): TFontStyles;
var
  I: Integer;
  Style: TReportStyleDef;

  procedure Apply(var AStyle: TFontStyles; AFlag: TReportStyleFlag;
    AItem: TFontStyle);
  begin
    case AFlag of
      rsfOn:  Include(AStyle, AItem);
      rsfOff: Exclude(AStyle, AItem);
    end;
  end;

begin
  Result := FFont.Style;
  if FindReportStyle(Context.Styles, FStyleName, Style) then
  begin
    Apply(Result, Style.Bold, fsBold);
    Apply(Result, Style.Italic, fsItalic);
    Apply(Result, Style.Underline, fsUnderline);
    Apply(Result, Style.StrikeOut, fsStrikeOut);
  end;

  for I := 0 to High(FStyleRules) do
  begin
    // An unknown or empty name gives Default(...): every flag unchanged.
    FindReportStyle(Context.Styles, FStyleRules[I].StyleName, Style);
    // Colour-only rules are not evaluated a second time here.
    if (Style.Bold = rsfUnchanged) and (Style.Italic = rsfUnchanged) and
       (Style.Underline = rsfUnchanged) and (Style.StrikeOut = rsfUnchanged) and
       (FStyleRules[I].Bold = rsfUnchanged) and
       (FStyleRules[I].Italic = rsfUnchanged) and
       (FStyleRules[I].Underline = rsfUnchanged) and
       (FStyleRules[I].StrikeOut = rsfUnchanged) then
      Continue;
    if not EvaluateConditionExpression(FStyleRules[I].Condition, Context) then
      Continue;
    Apply(Result, Style.Bold, fsBold);
    Apply(Result, Style.Italic, fsItalic);
    Apply(Result, FStyleRules[I].Bold, fsBold);
    Apply(Result, Style.Underline, fsUnderline);
    Apply(Result, Style.StrikeOut, fsStrikeOut);
    Apply(Result, FStyleRules[I].Italic, fsItalic);
    Apply(Result, FStyleRules[I].Underline, fsUnderline);
    Apply(Result, FStyleRules[I].StrikeOut, fsStrikeOut);
  end;
end;

// Same precedence as ResolveFontStyle; 0 leaves the size alone.
function TReportTextObject.ResolveFontSize(
  const Context: TExpressionContext): Integer;
var
  I: Integer;
  Style: TReportStyleDef;
begin
  Result := FFont.Size;
  if FindReportStyle(Context.Styles, FStyleName, Style) and
     (Style.FontSize > 0) then
    Result := Style.FontSize;

  for I := 0 to High(FStyleRules) do
  begin
    FindReportStyle(Context.Styles, FStyleRules[I].StyleName, Style);
    if (Style.FontSize <= 0) and (FStyleRules[I].FontSize <= 0) then
      Continue;
    if not EvaluateConditionExpression(FStyleRules[I].Condition, Context) then
      Continue;
    if Style.FontSize > 0 then
      Result := Style.FontSize;
    if FStyleRules[I].FontSize > 0 then
      Result := FStyleRules[I].FontSize;
  end;
end;

function TReportTextObject.ResolveHyperlink(
  const Context: TExpressionContext): string;
var
  Rest: string;
  P, Q: Integer;
begin
  Result := '';
  if FHyperlink = '' then
    Exit;
  if Pos('[', FHyperlink) = 0 then
    Exit(FHyperlink);
  // Template: each [Token] is replaced by its evaluated value; text outside
  // the brackets is kept as is. (The expression evaluator has no string
  // concatenation in legacy mode, so the link is not evaluated as a whole.)
  Rest := FHyperlink;
  try
    while Rest <> '' do
    begin
      P := Pos('[', Rest);
      if P = 0 then
      begin
        Result := Result + Rest;
        Break;
      end;
      Q := PosEx(']', Rest, P + 1);
      if Q = 0 then
      begin
        Result := Result + Rest;
        Break;
      end;
      Result := Result + Copy(Rest, 1, P - 1) + VarToStr(
        TReportExpression.Evaluate(Copy(Rest, P, Q - P + 1), Context));
      Rest := Copy(Rest, Q + 1, MaxInt);
    end;
  except
    Result := '';  // an unusable link target simply adds no link
  end;
end;

function TReportTextObject.ResolveDisplayText(
  const Context: TExpressionContext): string;
begin
  if FExpression <> '' then
    Result := VarToStr(TReportExpression.Evaluate(FExpression, Context))
  else if (FDataField <> '') and SourceActive(Context.DataSet, Context.UserDataSet) then
  begin
    if Self is TReportFieldObject then
      Result := FormatFieldDisplayValue(
        SafeSourceFieldValue(Context.DataSet, Context.UserDataSet, FDataField),
        TReportFieldObject(Self).FDisplayFormat,
        TReportFieldObject(Self).FEditMask)
    else
      Result := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField);
  end
  else if Pos('[', FText) > 0 then
    // FText contains embedded system/field tokens — evaluate them.
    Result := VarToStr(TReportExpression.Evaluate(FText, Context))
  else
    Result := FText;
end;

procedure TReportTextObject.ResolveTextStyle(
  const Context: TExpressionContext;
  out AFontColor: TColor;
  out ABackground: TColor;
  out ABorderColor: TColor);
begin
  ResolveConditionalStyle(Context, AFontColor, ABackground, ABorderColor);
end;

function FormatFieldDisplayValue(
  const AValue: Variant;
  const ADisplayFormat: string;
  const AEditMask: string): string;
var
  ValueVarType: TVarType;
  NumericValue: Double;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    Exit('');

  Result := VarToStr(AValue);

  if ADisplayFormat <> '' then
  begin
    try
      // Normalize by-ref variants so date/datetime values are detected reliably.
      ValueVarType := VarType(AValue) and varTypeMask;

      if (ValueVarType = varDate) or
         ((ValueVarType <> varString) and (ValueVarType <> varUString) and
          (ValueVarType <> varBoolean) and
          not (ValueVarType in [varSmallint, varInteger, varSingle, varDouble,
            varCurrency, varShortInt, varByte, varWord, varLongWord,
            varInt64])) then
        // Date/time-carrying custom variants (such as FireDAC's SQLTimestamp)
        // must use date formatting as well as the standard varDate type.
        Result := FormatDateTime(ADisplayFormat, VarToDateTime(AValue))
      else
      begin
        // Guard numeric conversion before FormatFloat to keep failures non-fatal.
        NumericValue := VarAsType(AValue, varDouble);
        Result := FormatFloat(ADisplayFormat, NumericValue);
      end;
    except
      on Exception do
      begin
        try
          Result := SysUtils.Format(ADisplayFormat, [VarToStr(AValue)]);
        except
          Result := VarToStr(AValue);
        end;
      end;
    end;
  end;

  if (AEditMask <> '') and (Result <> '') then
  begin
    try
      Result := MaskUtils.FormatMaskText(AEditMask, Result);
    except
      // Keep unmasked text if mask format fails.
    end;
  end;
end;

destructor TReportTextObject.Destroy;
begin
  FFont.Free;
  inherited;
end;

function TReportTextObject.GetFont: TFont;
begin
  Result := FFont;
end;

{ DP-33 / M-12: assignment copies into the object's own font instance, the
  same pattern as TReportCrossTabObject.SetFont.  The previous direct field
  write leaked the old font instance, adopted the caller's TFont (so both
  the caller and the object would free it), and let later caller-side
  mutations change the report's rendering. }
procedure TReportTextObject.SetFont(const Value: TFont);
begin
  FFont.Assign(Value);
end;

procedure TReportTextObject.Draw(C: TCanvas; const Context: TExpressionContext);
var
  S:       string;
  R, TR:   TRect;
  Fmt:     UINT;
  TxtH:    Integer;
  DrawFontColor: TColor;
  DrawBackground: TColor;
  DrawBorderColor: TColor;
{$IFDEF DEBUG}
  Fld: TField;
  DiagStr: string;
  DiagVal: Variant;
{$ENDIF}
  X: Integer;
  Y: Integer;
  TW: Integer;
  TH: Integer;
begin
  if not ShouldPrintObject(Self, Context) then Exit;

  R := FBounds;
  ResolveConditionalStyle(Context, DrawFontColor, DrawBackground, DrawBorderColor);

  // Background
  if not FTransparent then
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := DrawBackground;
    C.FillRect(R);
  end
  else
    C.Brush.Style := bsClear;

  // Border
  if FBorderVisible then
  begin
    C.Pen.Color   := DrawBorderColor;
    C.Pen.Width   := FBorderWidth;
    C.Pen.Style   := psSolid;
    C.Brush.Style := bsClear;
    C.Rectangle(R);
  end;

  // Resolve text value
  if FExpression <> '' then
    S := VarToStr(TReportExpression.Evaluate(FExpression, Context))
  else if (FDataField <> '') and SourceActive(Context.DataSet, Context.UserDataSet) then
  begin
{$IFDEF DEBUG}
    if not Assigned(Context.UserDataSet) and not TryGetField(Context.DataSet, FDataField, Fld) then
      DebugLogDataFieldIssue(Self, FDataField, 'field missing', Context.DataSet);
    if Assigned(Fld) then
      try
        if Self is TReportFieldObject then
          DiagVal := Fld.Value
        else
          DiagStr := Fld.AsString;
      except
        DebugLogDataFieldIssue(Self, FDataField, 'field value conversion/read error', Context.DataSet);
      end;
{$ENDIF}
    if Self is TReportFieldObject then
      S := FormatFieldDisplayValue(
        SafeSourceFieldValue(Context.DataSet, Context.UserDataSet, FDataField),
        TReportFieldObject(Self).FDisplayFormat,
        TReportFieldObject(Self).FEditMask)
    else
      S := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField);
  end
{$IFDEF DEBUG}
  else if FDataField <> '' then
  begin
    if not Assigned(Context.DataSet) and not Assigned(Context.UserDataSet) then
      DebugLogDataFieldIssue(Self, FDataField, 'dataset nil', Context.DataSet)
    else if not SourceActive(Context.DataSet, Context.UserDataSet) then
      DebugLogDataFieldIssue(Self, FDataField, 'dataset inactive', Context.DataSet);
    S := FText;
  end
{$ENDIF}
  else if Pos('[', FText) > 0 then
    // FText contains embedded system/field tokens — evaluate them.
    S := VarToStr(TReportExpression.Evaluate(FText, Context))
  else
    S := FText;

  // Apply padding
  TR := Rect(R.Left  + FPaddingLeft,
             R.Top   + FPaddingTop,
             R.Right - FPaddingRight,
             R.Bottom- FPaddingBottom);

  // Horizontal alignment flag
  case FHAlign of
    taLeftJustify:  Fmt := DT_LEFT;
    taRightJustify: Fmt := DT_RIGHT;
    taCenter:       Fmt := DT_CENTER;
  else
    Fmt := DT_LEFT;
  end;
  // DP-17: '&' in data is a literal character, not a GDI prefix marker -
  // matching the single-line TextOut path and every other object type.
  Fmt := Fmt or DT_NOPREFIX;

  if FWordWrap then
    Fmt := Fmt or DT_WORDBREAK
  else
  begin
    // Vertical alignment only meaningful for single-line
    case FVAlign of
      taAlignTop:      Fmt := Fmt or DT_TOP;
      taAlignBottom:   Fmt := Fmt or DT_BOTTOM;
      taVerticalCenter:Fmt := Fmt or DT_VCENTER;
    else
      Fmt := Fmt or DT_VCENTER;
    end;
    Fmt := Fmt or DT_SINGLELINE;
  end;

  C.Font.Assign(FFont);
  NormalizeFontToReferenceDPI(C.Font);
  C.Font.Size := ResolveFontSize(Context);
  C.Font.Style := ResolveFontStyle(Context);
  C.Font.Color := DrawFontColor;
  C.Brush.Style := bsClear;

  // AutoSize: measure text and grow bounds downward
  if FAutoSize and FWordWrap then
  begin
    TxtH := DrawText(C.Handle, PChar(S), Length(S), TR, Fmt or DT_CALCRECT);
    if TxtH > 0 then
    begin
      R.Bottom := R.Top + TxtH + FPaddingTop + FPaddingBottom;
      TR := Rect(R.Left + FPaddingLeft, R.Top + FPaddingTop,
                 R.Right - FPaddingRight, R.Bottom - FPaddingBottom);
    end;
  end;

  if FWordWrap then
    DrawText(C.Handle, PChar(S), Length(S), TR, Fmt)
  else
  begin
    X := TR.Left;
    Y := TR.Top;
    TW := C.TextWidth(S);
    TH := C.TextHeight(S);

    case FHAlign of
      taRightJustify: X := TR.Right - TW;
      taCenter:       X := TR.Left + ((TR.Right - TR.Left - TW) div 2);
    end;

    case FVAlign of
      taAlignBottom:   Y := TR.Bottom - TH;
      taVerticalCenter:Y := TR.Top + ((TR.Bottom - TR.Top - TH) div 2);
    end;

    if X < TR.Left then X := TR.Left;
    if Y < TR.Top then Y := TR.Top;
    C.TextOut(X, Y, S);
  end;

  if FSelected then DrawSelection(C);
end;

class function TReportTextObject.DisplayName: string;
begin
  Result := 'Text';
end;

function TReportTextObject.MeasuredBottom(C: TCanvas;
  const Context: TExpressionContext): Integer;
var
  S: string;
  R: TRect;
  Fmt: UINT;
  TxtH: Integer;
begin
  Result := FBounds.Bottom;
  if not ShouldPrintObject(Self, Context) then Exit;
  if not (FAutoSize and FWordWrap) then Exit;
  if not Assigned(C) then Exit;

  if FExpression <> '' then
    S := VarToStr(TReportExpression.Evaluate(FExpression, Context))
  else if (FDataField <> '') and SourceActive(Context.DataSet, Context.UserDataSet) then
  begin
    if Self is TReportFieldObject then
      S := FormatFieldDisplayValue(
        SafeSourceFieldValue(Context.DataSet, Context.UserDataSet, FDataField),
        TReportFieldObject(Self).FDisplayFormat,
        TReportFieldObject(Self).FEditMask)
    else
      S := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField);
  end
  else
    S := FText;

  R := Rect(FBounds.Left + FPaddingLeft, FBounds.Top + FPaddingTop,
            FBounds.Right - FPaddingRight, FBounds.Bottom - FPaddingBottom);

  case FHAlign of
    taLeftJustify:  Fmt := DT_LEFT;
    taRightJustify: Fmt := DT_RIGHT;
    taCenter:       Fmt := DT_CENTER;
  else
    Fmt := DT_LEFT;
  end;
  Fmt := Fmt or DT_WORDBREAK or DT_NOPREFIX;

  C.Font.Assign(FFont);
  NormalizeFontToReferenceDPI(C.Font);
  C.Font.Size := ResolveFontSize(Context);
  C.Font.Style := ResolveFontStyle(Context);
  TxtH := DrawText(C.Handle, PChar(S), Length(S), R, Fmt or DT_CALCRECT);
  if TxtH > 0 then
    Result := FBounds.Top + TxtH + FPaddingTop + FPaddingBottom;
end;

{ ================= Label Object ================= }

constructor TReportLabelObject.Create;
begin
  inherited;
  FText        := 'Label';
  FFont.Style  := FFont.Style + [fsBold];
  FTransparent := True;
  FBounds      := Rect(10, 10, 150, 30);
end;

class function TReportLabelObject.DisplayName: string;
begin
  Result := 'Label';
end;

{ ================= Field Object ================= }

constructor TReportFieldObject.Create;
begin
  inherited;
  FText        := '[DataField]';
  FTransparent := True;
  FBorderVisible := True;
  FBorderColor := clSilver;
  FDisplayFormat := '';
  FEditMask      := '';
  FBounds      := Rect(10, 10, 150, 30);
end;

class function TReportFieldObject.DisplayName: string;
begin
  Result := 'Data Field';
end;

{ ================= Shape Object ================= }

constructor TReportShapeObject.Create;
begin
  inherited;
  FShapeType    := stRectangle;
  FPenColor     := clBlack;
  FPenWidth     := 1;
  FPenStyle     := psSolid;
  FBrushColor   := clWhite;
  FBrushStyle   := bsSolid;
  FCornerRadius := 12;
  FBounds       := Rect(10, 10, 110, 60);
end;

procedure TReportShapeObject.Draw(C: TCanvas; const Context: TExpressionContext);
begin
  if not ShouldPrintObject(Self, Context) then Exit;

  C.Pen.Color   := FPenColor;
  C.Pen.Width   := FPenWidth;
  C.Pen.Style   := FPenStyle;
  C.Brush.Color := FBrushColor;
  C.Brush.Style := FBrushStyle;

  case FShapeType of
    stRectangle: C.Rectangle(FBounds);
    stRoundRect: C.RoundRect(FBounds.Left, FBounds.Top,
                              FBounds.Right, FBounds.Bottom,
                              FCornerRadius, FCornerRadius);
    stEllipse:   C.Ellipse(FBounds);
    stLine:
    begin
      C.MoveTo(FBounds.Left,  (FBounds.Top + FBounds.Bottom) div 2);
      C.LineTo(FBounds.Right, (FBounds.Top + FBounds.Bottom) div 2);
    end;
    stDiagLine:
    begin
      C.MoveTo(FBounds.Left,  FBounds.Top);
      C.LineTo(FBounds.Right, FBounds.Bottom);
    end;
  end;

  if FSelected then DrawSelection(C);
end;

class function TReportShapeObject.DisplayName: string;
begin
  Result := 'Shape';
end;

{ ================= Image Object ================= }

constructor TReportImageObject.Create;
begin
  inherited;
  FPicture       := TPicture.Create;
  FCachedPicture := TPicture.Create;
  FCachedImagePath := '';
  FCachedImageValid := False;
  FCachedImageAttempted := False;
  FStretch       := True;
  FCenter        := True;
  FProportional  := True;
  FBorderVisible := False;
  FBorderColor   := clBlack;
  FBorderWidth   := 1;
  FBounds        := Rect(10, 10, 120, 90);
end;

destructor TReportImageObject.Destroy;
begin
  FCachedPicture.Free;
  FPicture.Free;
  inherited;
end;

procedure TReportImageObject.ResetImageCache;
begin
  // Drops only the per-row data-bound resolution cache. FPicture holds the
  // persistent design-time (PictureData) graphic - object state, not cache -
  // and must survive the per-pass reset (DP-12): the engine now reaches
  // band children too, and wiping FPicture there erased every embedded
  // picture before the render pass captured it.
  FCachedImagePath := '';
  FCachedImageValid := False;
  FCachedImageAttempted := False;
  FCachedPicture.Assign(nil);
end;

function TReportImageObject.ResolveImageSource(
  const Context: TExpressionContext): string;
begin
  Result := '';
  if FDataField = '' then
    Exit;

  Result := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField);
end;

function TReportImageObject.TryGetBlobFieldBytes(
  const Context: TExpressionContext; out ABytes: TBytes): Boolean;
var
  Fld: TField;
  Stream: TStream;
  Len: Integer;
begin
  ABytes := nil;
  Result := False;

  // Only TDataSet sources expose TBlobField columns (Firebird BLOB SUB_TYPE 0
  // through FireDAC etc.).  The UserDataSet callback contract has no binary
  // field type and keeps its string behavior.
  if (FDataField = '') or Assigned(Context.UserDataSet) then
    Exit;
  if not TryGetField(Context.DataSet, FDataField, Fld) then
    Exit;
  if not (Fld is TBlobField) or
     not (Fld.DataType in [ftBlob, ftGraphic, ftOraBlob]) then
    Exit;

  // Blob-image field: a null/blank value is reported as True with empty
  // bytes so the caller blanks the picture instead of falling through to
  // the string path.
  Result := True;
  if Fld.IsNull then
    Exit;

  try
    Stream := Context.DataSet.CreateBlobStream(Fld, bmRead);
    try
      Len := Stream.Size;
      if Len > 0 then
      begin
        SetLength(ABytes, Len);
        Stream.ReadBuffer(ABytes[0], Len);
      end;
    finally
      Stream.Free;
    end;
  except
    ABytes := nil; // unreadable blob behaves like a blank field
  end;
end;

procedure TReportImageObject.ApplyCaptureGeometry(var R: TRect);
var
  PW, PH, BW, BH: Integer;
  ScaleX, ScaleY, Scale: Double;
begin
  if Stretch then
  begin
    if Proportional then
    begin
      PW := Picture.Width;
      PH := Picture.Height;
      BW := R.Width;
      BH := R.Height;
      if (PW > 0) and (PH > 0) and (BW > 0) and (BH > 0) then
      begin
        ScaleX := BW / PW;
        ScaleY := BH / PH;
        if ScaleX < ScaleY then Scale := ScaleX else Scale := ScaleY;
        R := Rect(R.Left, R.Top,
                  R.Left + Round(PW * Scale),
                  R.Top + Round(PH * Scale));
        if Center then
          OffsetRect(R, (BW - R.Width) div 2, (BH - R.Height) div 2);
      end;
    end;
  end
  else if Center then
  begin
    PW := Picture.Width;
    PH := Picture.Height;
    BW := R.Width;
    BH := R.Height;
    R := Rect(R.Left + (BW - PW) div 2,
              R.Top + (BH - PH) div 2,
              R.Left + (BW - PW) div 2 + PW,
              R.Top + (BH - PH) div 2 + PH);
  end
  else
    R := Rect(R.Left, R.Top,
              R.Left + Picture.Width,
              R.Top + Picture.Height);
end;

function TryLoadPictureFromBytes(APicture: TPicture; const ABytes: TBytes): Boolean;
{
  Loads raw encoded image bytes into APicture.  The graphic format is
  detected from the magic bytes and loaded with the matching registered
  graphic class.  Best-effort: any failure leaves APicture empty and returns
  False (same contract as TryLoadPictureFromFile).
}
var
  Stream: TMemoryStream;
  G: TGraphic;
begin
  Result := False;
  if not Assigned(APicture) then
    Exit;
  if Length(ABytes) < 8 then
    Exit;

  // Format sniff from magic bytes; EMF/WMF are not supported inline.
  if (ABytes[0] = $89) and (ABytes[1] = $50) and
     (ABytes[2] = $4E) and (ABytes[3] = $47) then
    G := TPngImage.Create
  else if (ABytes[0] = $FF) and (ABytes[1] = $D8) and (ABytes[2] = $FF) then
    G := TJPEGImage.Create
  else if (ABytes[0] = Ord('G')) and (ABytes[1] = Ord('I')) and
          (ABytes[2] = Ord('F')) and (ABytes[3] = Ord('8')) then
    G := TGIFImage.Create
  else if (ABytes[0] = Ord('B')) and (ABytes[1] = Ord('M')) then
    G := Graphics.TBitmap.Create
  else
    Exit;
  try
    try
      Stream := TMemoryStream.Create;
      try
        Stream.WriteBuffer(ABytes[0], Length(ABytes));
        Stream.Position := 0;
        G.LoadFromStream(Stream);
        APicture.Assign(G);
        Result := Assigned(APicture.Graphic) and (not APicture.Graphic.Empty);
      finally
        Stream.Free;
      end;
    except
      APicture.Assign(nil);
      Result := False;
    end;
  finally
    G.Free;
  end;
end;

function TryLoadPictureFromBase64(APicture: TPicture; const AText: string): Boolean;
{
  Loads an inline base64 image value (the documented DataField alternative
  to a file path) into APicture.  Accepts either a full data-URI
  ("data:image/png;base64,....") or a bare base64 string; the graphic format
  is detected from the decoded magic bytes and loaded with the matching
  registered graphic class.  Best-effort: any failure leaves APicture empty
  and returns False (same contract as TryLoadPictureFromFile).
}
const
  Base64Chars = ['A'..'Z', 'a'..'z', '0'..'9', '+', '/', '='];
var
  Payload: string;
  Bytes: TBytes;
  I: Integer;
begin
  Result := False;
  if not Assigned(APicture) then
    Exit;

  // Fixed-width DB string fields are commonly space-padded and base64
  // encoders commonly wrap lines; strip all whitespace up front so padded
  // and wrapped values still decode.
  Payload := '';
  for I := 1 to Length(AText) do
    if not CharInSet(AText[I], [#32, #9, #13, #10]) then
      Payload := Payload + AText[I];
  if StartsText('data:', Payload) then
  begin
    // data-URI: everything after the (case-insensitive) "base64," marker.
    I := Pos('base64,', LowerCase(Payload));
    if I > 0 then
      Payload := Copy(Payload, I + Length('base64,'), MaxInt)
    else
      Payload := '';
  end
  else
  begin
    // Bare base64: require a plausible alphabet before attempting decode.
    if (Length(Payload) < 8) then
      Payload := '';
    for I := 1 to Length(Payload) do
      if not CharInSet(Payload[I], Base64Chars) then
      begin
        Payload := '';
        Break;
      end;
  end;
  if Payload = '' then
    Exit;

  try
    Bytes := TNetEncoding.Base64.DecodeStringToBytes(Payload);
  except
    Exit;
  end;

  Result := TryLoadPictureFromBytes(APicture, Bytes);
end;

function TryLoadPictureFromFile(APicture: TPicture; const AFileName: string): Boolean;
var
  Ext: string;
  Meta: TMetafile;
{$IFNDEF FPC}
  Wic: TWICImage;
{$ENDIF}
begin
  Result := False;
  if not Assigned(APicture) then
    Exit;

  Ext := LowerCase(ExtractFileExt(AFileName));
  if (Ext = '.emf') or (Ext = '.wmf') then
  begin
    Meta := TMetafile.Create;
    try
      try
        Meta.LoadFromFile(AFileName);
        if not Meta.Empty then
        begin
          APicture.Assign(Meta);
          Result := Assigned(APicture.Graphic) and (not APicture.Graphic.Empty);
        end;
      except
        APicture.Assign(nil);
        Result := False;
      end;
    finally
      Meta.Free;
    end;
    Exit;
  end;

  try
    APicture.LoadFromFile(AFileName);
    Result := Assigned(APicture.Graphic) and (not APicture.Graphic.Empty);
    if Result then
      Exit;
  except
    APicture.Assign(nil);
  end;

{$IFDEF FPC}
  // The LCL detects formats itself; it has no WIC.
  try
    LoadPictureByContent(APicture, AFileName);
    Result := Assigned(APicture.Graphic) and (not APicture.Graphic.Empty);
  except
    APicture.Assign(nil);
    Result := False;
  end;
{$ELSE}
  Wic := TWICImage.Create;
  try
    try
      Wic.LoadFromFile(AFileName);
      if not Wic.Empty then
      begin
        APicture.Assign(Wic);
        Result := Assigned(APicture.Graphic) and (not APicture.Graphic.Empty);
      end;
    except
      APicture.Assign(nil);
      Result := False;
    end;
  finally
    Wic.Free;
  end;
{$ENDIF}
end;

procedure TReportImageObject.Draw(C: TCanvas; const Context: TExpressionContext);
var
  R:              TRect;
  PW, PH, BW, BH: Integer;
  ScaleX, ScaleY, Scale: Double;
  PathOrBase64:   string;
  ResolvedPath:   string;
  BlobBytes:      TBytes;
{$IFDEF DEBUG}
  Fld: TField;
  DiagStr: string;
{$ENDIF}
begin
  if not ShouldPrintObject(Self, Context) then Exit;

  R := FBounds;

  // Try loading from DataField at runtime
  if FDataField <> '' then
  begin
{$IFDEF DEBUG}
    if not Assigned(Context.DataSet) and not Assigned(Context.UserDataSet) then
      DebugLogDataFieldIssue(Self, FDataField, 'dataset nil', Context.DataSet)
    else if not SourceActive(Context.DataSet, Context.UserDataSet) then
      DebugLogDataFieldIssue(Self, FDataField, 'dataset inactive', Context.DataSet)
    else if not Assigned(Context.UserDataSet) and not TryGetField(Context.DataSet, FDataField, Fld) then
      DebugLogDataFieldIssue(Self, FDataField, 'field missing', Context.DataSet);
    if Assigned(Fld) then
      try
        DiagStr := Fld.AsString;
      except
        DebugLogDataFieldIssue(Self, FDataField, 'field value conversion/read error', Context.DataSet);
      end;
{$ENDIF}
    FPicture.Assign(nil); // avoid stale image reuse when field is blank/missing/null

    if TryGetBlobFieldBytes(Context, BlobBytes) then
    begin
      // Binary blob source (ftBlob/ftGraphic/ftOraBlob): the bytes are the
      // encoded image.  Cache key is the byte content, not a string value.
      if Length(BlobBytes) > 0 then
      begin
        PathOrBase64 := ImageBlobCacheKey(BlobBytes);
        if (FCachedImageAttempted) and SameText(PathOrBase64, FCachedImagePath) then
        begin
          if FCachedImageValid then
            FPicture.Assign(FCachedPicture);
          // Cached invalid blob stays empty.
        end
        else
        begin
          FCachedImagePath := PathOrBase64;
          FCachedImageAttempted := True;
          FCachedImageValid := False;
          FCachedPicture.Assign(nil);

          try
            FCachedImageValid := TryLoadPictureFromBytes(FCachedPicture, BlobBytes);
            if FCachedImageValid then
              FPicture.Assign(FCachedPicture);
          except
            // silently ignore invalid image data
            FCachedImageValid := False;
            FCachedPicture.Assign(nil);
          end;
        end;
      end
      else
      begin
        // Null/blank blob: keep empty and do not reuse prior row image.
      end;
    end
    else
    begin
      PathOrBase64 := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, FDataField);

      if PathOrBase64 = '' then
      begin
        // Blank/missing/null field: keep empty and do not reuse prior row image.
      end
      else if (FCachedImageAttempted) and SameText(PathOrBase64, FCachedImagePath) then
      begin
        if FCachedImageValid then
          FPicture.Assign(FCachedPicture);
        // Cached invalid path stays empty.
      end
      else
      begin
        FCachedImagePath := PathOrBase64;
        FCachedImageAttempted := True;
        FCachedImageValid := False;
        FCachedPicture.Assign(nil);

        // R-15: the policy decides whether the value may be tried as a file
        // (before FileExists); a refused value falls through to the inline
        // base64 attempt, which cannot load anything from a path.
        if ImagePathAllowed(Context, PathOrBase64, ResolvedPath) and
           FileExists(ResolvedPath) then
        begin
          try
            FCachedImageValid := TryLoadPictureFromFile(FCachedPicture, ResolvedPath);
            if FCachedImageValid then
              FPicture.Assign(FCachedPicture);
          except
            // silently ignore invalid image data/path
            FCachedImageValid := False;
            FCachedPicture.Assign(nil);
          end;
        end
        else
        begin
          // Documented alternative source: inline base64 image value
          // (data-URI or bare base64).  Same cache semantics as file paths.
          try
            FCachedImageValid := TryLoadPictureFromBase64(FCachedPicture, PathOrBase64);
            if FCachedImageValid then
              FPicture.Assign(FCachedPicture);
          except
            FCachedImageValid := False;
            FCachedPicture.Assign(nil);
          end;
        end;
      end;
    end;
  end;

  // Border
  if FBorderVisible then
  begin
    C.Pen.Color   := FBorderColor;
    C.Pen.Width   := FBorderWidth;
    C.Pen.Style   := psSolid;
    C.Brush.Style := bsClear;
    C.Rectangle(R);
  end
  else
  begin
    C.Pen.Color   := clSilver;
    C.Pen.Style   := psDot;
    C.Brush.Style := bsClear;
    C.Rectangle(R);
    C.Pen.Style   := psSolid;
  end;

  if not Assigned(FPicture.Graphic) or FPicture.Graphic.Empty then
  begin
    C.Font.Color := clGray;
    C.Brush.Style := bsClear;
    C.TextOut(FBounds.Left + 4, FBounds.Top + 4, '[Image]');
  end
  else
  begin
    PW := FPicture.Width;
    PH := FPicture.Height;
    BW := R.Width;
    BH := R.Height;
    if FStretch then
    begin
      if FProportional and (PW > 0) and (PH > 0) then
      begin
        ScaleX := BW / PW;
        ScaleY := BH / PH;
        if ScaleX < ScaleY then Scale := ScaleX else Scale := ScaleY;
        R := Rect(R.Left, R.Top,
                  R.Left + Round(PW * Scale),
                  R.Top  + Round(PH * Scale));
        if FCenter then
          OffsetRect(R, (BW - R.Width) div 2, (BH - R.Height) div 2);
      end;
      C.StretchDraw(R, FPicture.Graphic);
    end
    else if FCenter then
      C.Draw(FBounds.Left + (BW - PW) div 2,
             FBounds.Top  + (BH - PH) div 2, FPicture.Graphic)
    else
      C.Draw(FBounds.Left, FBounds.Top, FPicture.Graphic);
  end;

  if FSelected then DrawSelection(C);
end;

class function TReportImageObject.DisplayName: string;
begin
  Result := 'Image';
end;

{ ================= Memo Object ================= }

type
  TMemoRun = record
    Text: string;
    Style: TFontStyles;
    Color: TColor;
    FontName: string;
    Size: Integer;
    IsBreak: Boolean;
  end;

  TMemoSeg = record
    Text: string;
    Style: TFontStyles;
    Color: TColor;
    FontName: string;
    Size: Integer;
    Width: Integer;
  end;

  TMemoLine = record
    Segments: TArray<TMemoSeg>;
    Width: Integer;
    Height: Integer;
  end;

  function ResolveMemoText(AMemo: TReportMemoObject;
  const Context: TExpressionContext): string;
{$IFDEF DEBUG}
var
  Fld: TField;
  DiagStr: string;
{$ENDIF}
begin
  if AMemo.FExpression <> '' then
    Result := VarToStr(TReportExpression.Evaluate(AMemo.FExpression, Context))
  else if (AMemo.FDataField <> '') and SourceActive(Context.DataSet, Context.UserDataSet) then
  begin
{$IFDEF DEBUG}
    if not Assigned(Context.UserDataSet) and not TryGetField(Context.DataSet, AMemo.FDataField, Fld) then
      DebugLogDataFieldIssue(AMemo, AMemo.FDataField, 'field missing', Context.DataSet);
    if Assigned(Fld) then
      try
        DiagStr := Fld.AsString;
      except
        DebugLogDataFieldIssue(AMemo, AMemo.FDataField, 'field value conversion/read error', Context.DataSet);
      end;
{$ENDIF}
    Result := SafeSourceFieldAsString(Context.DataSet, Context.UserDataSet, AMemo.FDataField)
  end
{$IFDEF DEBUG}
  else if AMemo.FDataField <> '' then
  begin
    if not Assigned(Context.DataSet) and not Assigned(Context.UserDataSet) then
      DebugLogDataFieldIssue(AMemo, AMemo.FDataField, 'dataset nil', Context.DataSet)
    else if not SourceActive(Context.DataSet, Context.UserDataSet) then
      DebugLogDataFieldIssue(AMemo, AMemo.FDataField, 'dataset inactive', Context.DataSet);
    Result := AMemo.FText;
  end
{$ENDIF}
  else
    Result := AMemo.FText;
  end;

  function StyledTextWidth(C: TCanvas; BaseFont: TFont; const S: string;
  const Style: TFontStyles; const FontName: string; Size: Integer): Integer;
begin
  if S = '' then Exit(0);
  C.Font.Assign(BaseFont);
  NormalizeFontToReferenceDPI(C.Font);
  C.Font.Style := Style;
  if FontName <> '' then C.Font.Name := FontName;
  if Size > 0 then C.Font.Size := Size;
  Result := C.TextWidth(S);
end;

function StyledTextHeight(C: TCanvas; BaseFont: TFont;
  const Style: TFontStyles; const FontName: string; Size: Integer): Integer;
begin
  C.Font.Assign(BaseFont);
  NormalizeFontToReferenceDPI(C.Font);
  C.Font.Style := Style;
  if FontName <> '' then C.Font.Name := FontName;
  if Size > 0 then C.Font.Size := Size;
  Result := C.TextHeight('Hg');
end;

procedure AddLineSegment(var Line: TMemoLine; C: TCanvas; BaseFont: TFont;
  const S: string; const Style: TFontStyles; Color: TColor; const FontName: string; Size: Integer);
var
  L: Integer;
  W: Integer;
  H: Integer;
begin
  if S = '' then Exit;

  W := StyledTextWidth(C, BaseFont, S, Style, FontName, Size);
  H := StyledTextHeight(C, BaseFont, Style, FontName, Size);

  L := Length(Line.Segments);
  if (L > 0) and (Line.Segments[L - 1].Style = Style) and (Line.Segments[L - 1].Color = Color) and (SameText(Line.Segments[L - 1].FontName, FontName)) and (Line.Segments[L - 1].Size = Size) then
  begin
    Line.Segments[L - 1].Text := Line.Segments[L - 1].Text + S;
    Line.Segments[L - 1].Width := Line.Segments[L - 1].Width + W;
  end
  else
  begin
    SetLength(Line.Segments, L + 1);
    Line.Segments[L].Text := S;
    Line.Segments[L].Style := Style;
    // Store the run styling: without these, zero-initialized records drew
    // every segment black in the base font, discarding HTML <font> runs and
    // the memo's own font color (DP-10). Draw checks '<> clNone' / '<> ""' /
    // '> 0' on exactly these fields.
    Line.Segments[L].Color := Color;
    Line.Segments[L].FontName := FontName;
    Line.Segments[L].Size := Size;
    Line.Segments[L].Width := W;
  end;

  Inc(Line.Width, W);
  if H > Line.Height then
    Line.Height := H;
end;

procedure PushLine(var Lines: TArray<TMemoLine>; var Line: TMemoLine;
  DefaultHeight: Integer; ForceEmpty: Boolean);
var
  L: Integer;
begin
  if (Length(Line.Segments) = 0) and (not ForceEmpty) then Exit;
  if Line.Height <= 0 then
    Line.Height := DefaultHeight;
  L := Length(Lines);
  SetLength(Lines, L + 1);
  Lines[L] := Line;
  Line.Segments := nil;
  Line.Width := 0;
  Line.Height := DefaultHeight;
end;

procedure BuildMemoLines(C: TCanvas; BaseFont: TFont; BaseColor: TColor; const Text: string;
  MaxWidth: Integer; WordWrap: Boolean; AllowHTML: Boolean; out Lines: TArray<TMemoLine>;
  out TotalHeight: Integer);
var
  Runs: TArray<Vittix.Report.MemoExport.TMemoRun>;
  Run: Vittix.Report.MemoExport.TMemoRun;
  Line: TMemoLine;
  I, J: Integer;
  Token: string;
  IsSpace: Boolean;
  DefaultH: Integer;
  Ch: Char;
  TokenW: Integer;
  CharText: string;
  CharW: Integer;
begin
  SetLength(Lines, 0);
  TotalHeight := 0;

  Vittix.Report.MemoExport.ParseMemoRuns(Text, BaseFont.Style, BaseColor, BaseFont.Name, BaseFont.Size, AllowHTML, Runs);

  DefaultH := StyledTextHeight(C, BaseFont, BaseFont.Style, BaseFont.Name, BaseFont.Size);
  if DefaultH <= 0 then DefaultH := 14;
  if MaxWidth <= 0 then MaxWidth := 1;

  Line.Segments := nil;
  Line.Width := 0;
  Line.Height := DefaultH;

  for Run in Runs do
  begin
    if Run.IsBreak then
    begin
      PushLine(Lines, Line, DefaultH, True);
      Continue;
    end;

    I := 1;
    while I <= Length(Run.Text) do
    begin
      IsSpace := (Run.Text[I] = ' ') or (Run.Text[I] = #9);
      J := I;
      while (J <= Length(Run.Text))
            and (((Run.Text[J] = ' ') or (Run.Text[J] = #9)) = IsSpace) do
        Inc(J);
      Token := Copy(Run.Text, I, J - I);

      if not WordWrap then
      begin
        AddLineSegment(Line, C, BaseFont, Token, Run.Style, Run.Color, Run.FontName, Run.Size);
      end
      else
      begin
        if IsSpace and (Line.Width = 0) then
        begin
          I := J;
          Continue;
        end;

        TokenW := StyledTextWidth(C, BaseFont, Token, Run.Style, Run.FontName, Run.Size);

        if (Line.Width + TokenW <= MaxWidth) or (Line.Width = 0) then
          AddLineSegment(Line, C, BaseFont, Token, Run.Style, Run.Color, Run.FontName, Run.Size)
        else if IsSpace then
          PushLine(Lines, Line, DefaultH, False)
        else if TokenW <= MaxWidth then
        begin
          PushLine(Lines, Line, DefaultH, False);
          AddLineSegment(Line, C, BaseFont, Token, Run.Style, Run.Color, Run.FontName, Run.Size);
        end
        else
        begin
          for Ch in Token do
          begin
            CharText := string(Ch);
            CharW := StyledTextWidth(C, BaseFont, CharText, Run.Style, Run.FontName, Run.Size);
            if (Line.Width > 0) and (Line.Width + CharW > MaxWidth) then
              PushLine(Lines, Line, DefaultH, False);
            AddLineSegment(Line, C, BaseFont, CharText, Run.Style, Run.Color, Run.FontName, Run.Size);
          end;
        end;
      end;

      I := J;
    end;
  end;

  PushLine(Lines, Line, DefaultH, False);
  for I := 0 to High(Lines) do
    Inc(TotalHeight, Lines[I].Height);
end;

constructor TReportMemoObject.Create;
begin
  inherited;
  FText          := 'Memo';
  FWordWrap      := True;
  FBorderVisible := True;
  FAutoHeight    := True;
  FMinHeight     := 20;
  FBounds        := Rect(10, 10, 200, 80);
end;

class function TReportMemoObject.DisplayName: string;
begin
  Result := 'Memo';
end;

procedure TReportMemoObject.Draw(C: TCanvas; const Context: TExpressionContext);
var
  S: string;
  R, TR: TRect;
  Lines: TArray<TMemoLine>;
  TotalH: Integer;
  Y, X: Integer;
  I, J: Integer;
  MaxWidth: Integer;
  DrawFontColor: TColor;
  DrawBackground: TColor;
  DrawBorderColor: TColor;
  BaseFont: TFont;
begin
  if not ShouldPrintObject(Self, Context) then Exit;

  R := FBounds;
  ResolveConditionalStyle(Context, DrawFontColor, DrawBackground, DrawBorderColor);

  if not FTransparent then
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := DrawBackground;
    C.FillRect(R);
  end
  else
    C.Brush.Style := bsClear;

  if FBorderVisible then
  begin
    C.Pen.Color   := DrawBorderColor;
    C.Pen.Width   := FBorderWidth;
    C.Pen.Style   := psSolid;
    C.Brush.Style := bsClear;
    C.Rectangle(R);
  end;

  S := ResolveMemoText(Self, Context);

  TR := Rect(R.Left  + FPaddingLeft,
             R.Top   + FPaddingTop,
             R.Right - FPaddingRight,
             R.Bottom- FPaddingBottom);
  MaxWidth := TR.Right - TR.Left;
  if MaxWidth <= 0 then
  begin
    if FSelected then DrawSelection(C);
    Exit;
  end;

  BaseFont := TFont.Create;
  try
    BaseFont.Assign(FFont);
    BaseFont.Size := ResolveFontSize(Context);
    BaseFont.Style := ResolveFontStyle(Context);
    BuildMemoLines(C, BaseFont, DrawFontColor, S, MaxWidth, FWordWrap, FAllowHTML, Lines, TotalH);
  finally
    BaseFont.Free;
  end;

  Y := TR.Top;
  if not FWordWrap then
    case FVAlign of
      taAlignBottom:    Y := TR.Bottom - TotalH;
      taVerticalCenter: Y := TR.Top + ((TR.Bottom - TR.Top - TotalH) div 2);
    end;

  if Y < TR.Top then Y := TR.Top;

  SaveDC(C.Handle);
  try
    IntersectClipRect(C.Handle, TR.Left, TR.Top, TR.Right, TR.Bottom);

    for I := 0 to High(Lines) do
    begin
      case FHAlign of
        taRightJustify: X := TR.Right - Lines[I].Width;
        taCenter:       X := TR.Left + ((MaxWidth - Lines[I].Width) div 2);
      else
        X := TR.Left;
      end;
      if X < TR.Left then X := TR.Left;

      for J := 0 to High(Lines[I].Segments) do
      begin
        C.Font.Assign(FFont);
        NormalizeFontToReferenceDPI(C.Font);
        C.Font.Style := Lines[I].Segments[J].Style;
        if Lines[I].Segments[J].Color <> clNone then
          C.Font.Color := Lines[I].Segments[J].Color
        else
          C.Font.Color := DrawFontColor;
        if Lines[I].Segments[J].FontName <> '' then
          C.Font.Name := Lines[I].Segments[J].FontName;
        if Lines[I].Segments[J].Size > 0 then
          C.Font.Size := Lines[I].Segments[J].Size;
        C.Brush.Style := bsClear;
        C.TextOut(X, Y, Lines[I].Segments[J].Text);
        Inc(X, Lines[I].Segments[J].Width);
      end;

      Inc(Y, Lines[I].Height);
      if Y >= TR.Bottom then Break;
    end;
  finally
    RestoreDC(C.Handle, -1);
  end;

  if FSelected then DrawSelection(C);
end;

function TReportMemoObject.MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer;
var
  S: string;
  Lines: TArray<TMemoLine>;
  TotalH: Integer;
  MaxWidth: Integer;
  Needed: Integer;
  BaseFont: TFont;
begin
  Result := FBounds.Bottom;
  if not ShouldPrintObject(Self, Context) then Exit;
  if not FAutoHeight then Exit;
  if not Assigned(C) then Exit;

  S := ResolveMemoText(Self, Context);

  if S = '' then
  begin
    if FMinHeight > 0 then
      Result := FBounds.Top + FMinHeight;
    Exit;
  end;

  MaxWidth := (FBounds.Right - FBounds.Left) - FPaddingLeft - FPaddingRight;
  if MaxWidth <= 0 then
  begin
    if FMinHeight > 0 then
      Result := FBounds.Top + FMinHeight;
    Exit;
  end;

  BaseFont := TFont.Create;
  try
    BaseFont.Assign(FFont);
    BaseFont.Size := ResolveFontSize(Context);
    BaseFont.Style := ResolveFontStyle(Context);
    BuildMemoLines(C, BaseFont, FFont.Color, S, MaxWidth, FWordWrap, FAllowHTML, Lines, TotalH);
  finally
    BaseFont.Free;
  end;

  if TotalH > 0 then
  begin
    Needed := TotalH + FPaddingTop + FPaddingBottom;
    if Needed < FMinHeight then Needed := FMinHeight;
    Result  := FBounds.Top + Needed;
  end
  else if FMinHeight > 0 then
    Result := FBounds.Top + FMinHeight;
end;

{ ================= Sub-report Object ================= }

function ResolveSubReportDataSet(Obj: TReportSubReportObject;
  const Context: TExpressionContext): TDataSet;
begin
  Result := Context.DataSet;
  if Trim(Obj.FDataSetName) = '' then
    Exit;

  Result := nil;
  if Assigned(Context.Hooks) then
    Result := Context.Hooks.GetNamedDataSet(Obj.FDataSetName);
end;

function FindSubReportMasterBand(AModel: TReportModel): TReportBand;
var
  Obj: TReportObject;
begin
  Result := nil;
  if not Assigned(AModel) then Exit;

  for Obj in AModel.Objects do
    if (Obj is TReportBand) and (TReportBand(Obj).BandType = btMasterData) then
      Exit(TReportBand(Obj));

  for Obj in AModel.Objects do
    if (Obj is TReportBand) and (TReportBand(Obj).BandType = btDetail) then
      Exit(TReportBand(Obj));
end;

constructor TReportSubReportObject.Create;
begin
  inherited;
  FReportJSON    := '';
  FDataSetName   := '';
  FMasterField   := '';
  FDetailField   := '';
  FTransparent   := True;
  FBackground    := clWhite;
  FBorderVisible := True;
  FBorderColor   := clSilver;
  FBorderWidth   := 1;
  FBounds        := Rect(10, 10, 260, 110);
end;

class function TReportSubReportObject.DisplayName: string;
begin
  Result := 'SubReport';
end;

function SubReportRowMatchesLink(AMasterDS, ADetailDS: TDataSet;
  const AMasterField, ADetailField: string): Boolean;
begin
  if not Assigned(AMasterDS) or not AMasterDS.Active then Exit(True);
  if (AMasterField = '') or (ADetailField = '') then Exit(True);
  if not Assigned(AMasterDS.FindField(AMasterField)) then Exit(True);
  if not Assigned(ADetailDS.FindField(ADetailField)) then Exit(True);

  Result := VarSameValue(
    AMasterDS.FieldByName(AMasterField).Value,
    ADetailDS.FieldByName(ADetailField).Value);
end;

procedure TReportSubReportObject.Draw(C: TCanvas; const Context: TExpressionContext);
var
  R: TRect;
  Model: TReportModel;
  MasterBand: TReportBand;
  DS: TDataSet;
  SaveBM: TBookmark;
  HasSaveBM: Boolean;
  DrawY: Integer;
  ControlsDisabledByUs: Boolean;
  SubCtx: TExpressionContext;
begin
  if not ShouldPrintObject(Self, Context) then Exit;
  // Phase B: streamed contexts run in both passes (the engine draws bands in
  // the count pass too; export capture is render-gated), so count/render
  // parity is preserved. Non-streamed contexts keep the legacy shortcut.
  if Context.IsCountingPass and (Context.RowStream = nil) then Exit;

  R := FBounds;
  if not FTransparent then
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := FBackground;
    C.FillRect(R);
  end;

  if Trim(FReportJSON) = '' then
  begin
    if FBorderVisible then
    begin
      C.Pen.Color := FBorderColor;
      C.Pen.Width := FBorderWidth;
      C.Brush.Style := bsClear;
      C.Rectangle(R);
    end;
    if FSelected then DrawSelection(C);
    Exit;
  end;

  Model := nil;
  try
    if Assigned(Context.Hooks) then
      Model := TReportModel(Context.Hooks.GetSubReportModel(Self, FReportJSON))
    else
    try
      TReportTraversalDiagnostics.SubReportParseAttempted;
      Model := TReportSerializer.LoadFromJSON(FReportJSON);
    except
      Exit;
    end;
    if not Assigned(Model) then Exit;
    MasterBand := FindSubReportMasterBand(Model);
    if not Assigned(MasterBand) then Exit;

    DS := ResolveSubReportDataSet(Self, Context);
    if not Assigned(DS) or not DS.Active then Exit;

    { Phase B/C: engine-driven streaming. When the render context carries the
      engine's stream accessor, the row loop is delegated: the engine owns the
      complete-row fit decision per row and the deferred remainder is
      re-emitted at atomic row boundaries after this draw returns. If the
      engine refuses the stream (nested-depth cap or unusable dataset), the
      legacy self-contained clipped loop below runs unchanged.
      Designer/planner-less contexts (RowStream = nil) also keep the legacy
      loop. }
    if Context.RowStream <> nil then
      if DrawStreamedRows(C, Context, MasterBand, DS, R) then
      begin
        if FBorderVisible then
        begin
          C.Pen.Color := FBorderColor;
          C.Pen.Width := FBorderWidth;
          C.Brush.Style := bsClear;
          C.Rectangle(R);
        end;
        if FSelected then DrawSelection(C);
        Exit;
      end;

    SaveBM := nil;
    HasSaveBM := False;
    if DataSetSupportsBookmarks(DS) then
    begin
      SaveBM := DS.GetBookmark;
      HasSaveBM := True;
    end;

    DrawY := R.Top + 2;
    SaveDC(C.Handle);
    try
      IntersectClipRect(C.Handle, R.Left, R.Top, R.Right, R.Bottom);
      ControlsDisabledByUs := not DS.ControlsDisabled;
      if ControlsDisabledByUs then
        DS.DisableControls;
      try
        TReportTraversalDiagnostics.SubReportTraversalStarted;
        DS.First;
        while (not DS.Eof) and (DrawY < R.Bottom) do
        begin
          TReportTraversalDiagnostics.SubReportRowVisited;
          if SubReportRowMatchesLink(Context.DataSet, DS, FMasterField, FDetailField) then
          begin
            SubCtx := Context;
            SubCtx.DataSet := DS;
            SaveDC(C.Handle);
            try
              SetViewportOrgEx(C.Handle, R.Left + 2, DrawY, nil);
              MasterBand.Draw(C, SubCtx);
            finally
              RestoreDC(C.Handle, -1);
            end;
            Inc(DrawY, MasterBand.Height);
          end;
          DS.Next;
        end;
      finally
        if ControlsDisabledByUs then
          DS.EnableControls;
      end;
    finally
      RestoreDC(C.Handle, -1);
      if HasSaveBM and (SaveBM <> nil) and DS.BookmarkValid(SaveBM) then
        DS.GotoBookmark(SaveBM);
      if HasSaveBM and (SaveBM <> nil) then
        DS.FreeBookmark(SaveBM);
    end;
  finally
    if not Assigned(Context.Hooks) then
      Model.Free;
  end;

  if FBorderVisible then
  begin
    C.Pen.Color := FBorderColor;
    C.Pen.Width := FBorderWidth;
    C.Brush.Style := bsClear;
    C.Rectangle(R);
  end;

  if FSelected then DrawSelection(C);
end;

{ Phase B/C: streamed row loop for engine-driven continuation. The engine
  context carries IReportSubReportRowStream; geometry is taken from the band
  viewport origin (the caller sets it to the page-space origin of the row /
  band), which is how the subreport reports AnchorX/AnchorY without any new
  public API. Each approved row is painted at (viewport.X + Bounds.Left + 2,
  session.RowTop) with SetViewportOrgEx, which replaces the origin (verified):
  the legacy loop's band-local coordinates are replaced by correct page-space
  coordinates. The legacy bounds cap is intentionally dropped for streamed
  rows - page-space decisions belong to the engine (PrepareRow) and the
  flushed remainder is clipped by the engine to page content. The row context
  keeps RowStream set, so a nested subreport inside a row continues too
  (Phase C); the engine bounds nesting depth. }
function TReportSubReportObject.DrawStreamedRows(ACanvas: TCanvas;
  const Context: TExpressionContext; AMasterBand: TObject; ADS: TDataSet;
  const ABounds: TRect): Boolean;
var
  Org: TPoint;
  RowX: Integer;
  SubCtx: TExpressionContext;
  MasterBand: TReportBand;
  Session: IReportNestedRowStream;
  SuppressEvents: Boolean;
begin
  Result := False;
  if not Assigned(AMasterBand) or not Assigned(ADS) then Exit;
  if not Assigned(Context.RowStream) then Exit;

  MasterBand := TReportBand(AMasterBand);
  GetViewportOrgEx(ACanvas.Handle, Org);
  Session := Context.RowStream.BeginRowStream(Context, AMasterBand, ADS,
    FMasterField, FDetailField, Org.X, Org.Y, ABounds.Left, ABounds.Top,
    ABounds.Bottom - ABounds.Top, ABounds.Right, MasterBand.Height);
  if Session = nil then Exit;   // engine refused: caller uses the legacy loop
  Result := True;

  RowX := Org.X + ABounds.Left + 2;
  // Master-linked details re-range when their parent scrolls; suppressing
  // dataset events with DisableControls during this loop freezes that view
  // on a stale subset and silently drops the nested rows of every following
  // parent row (NestedRows data loss). Only unlinked datasets may suspend
  // visual event dispatch here.
  SuppressEvents := not DataSetHasMasterSource(ADS);
  try
    if SuppressEvents then
      ADS.DisableControls;
    try
      TReportTraversalDiagnostics.SubReportTraversalStarted;
      ADS.First;
      while not ADS.Eof do
      begin
        TReportTraversalDiagnostics.SubReportRowVisited;
        if SubReportRowMatchesLink(Context.DataSet, ADS, FMasterField, FDetailField) then
        begin
          // Atomic-row fit decision, owned by the engine/planner:
          // True  = row approved for immediate draw on the current page.
          // False = row stays pending; the engine flush re-emits it (and the
          //         remaining rows) on continuation pages. No row is ever
          //         drawn partially and no decision is duplicated here.
          if not Session.PrepareRow(MasterBand.Height) then
            Break;
          // Row-level context. RowStream is inherited so a nested subreport
          // skips/draws its own stream (Phase C); RowStreaming is cleared
          // because measurement markers only apply to engine measurement.
          SubCtx := Context;
          SubCtx.DataSet := ADS;
          SubCtx.RowStreaming := False;
          SaveDC(ACanvas.Handle);
          try
            SetViewportOrgEx(ACanvas.Handle, RowX, Session.RowTop, nil);
            MasterBand.Draw(ACanvas, SubCtx);
          finally
            RestoreDC(ACanvas.Handle, -1);
          end;
        end;
        ADS.Next;
      end;
    finally
      if SuppressEvents then
        ADS.EnableControls;
    end;
  finally
    // Restores the logical-stream dataset position and marks the session
    // finished; pending rows stay on the engine stack for the band-boundary
    // flush. Idempotent on the engine side.
    Session.EndStream;
  end;
end;

function TReportSubReportObject.MeasuredBottom(C: TCanvas; const Context: TExpressionContext): Integer;
var
  Model: TReportModel;
  MasterBand: TReportBand;
  DS: TDataSet;
  SaveBM: TBookmark;
  HasSaveBM: Boolean;
  RowCount: Integer;
  NeededH: Integer;
  ControlsDisabledByUs: Boolean;
  PrimaryException: Exception;
  CleanupException: Exception;
begin
  Result := FBounds.Bottom;
  // Phase B: engine measurement contexts carry the streaming marker — the
  // natural reserve is the declared bounds only (page allocation reflects the
  // rows that actually fit; the engine stream owns the rest). Direct public /
  // designer callers (no marker) keep the full stacked measurement.
  if Context.RowStreaming then Exit;
  if not ShouldPrintObject(Self, Context) then Exit;
  if Trim(FReportJSON) = '' then Exit;

  Model := nil;
  try
    if Assigned(Context.Hooks) then
      Model := TReportModel(Context.Hooks.GetSubReportModel(Self, FReportJSON))
    else
    try
      TReportTraversalDiagnostics.SubReportParseAttempted;
      Model := TReportSerializer.LoadFromJSON(FReportJSON);
    except
      Exit;
    end;
    if not Assigned(Model) then Exit;
    MasterBand := FindSubReportMasterBand(Model);
    if not Assigned(MasterBand) then Exit;

    DS := ResolveSubReportDataSet(Self, Context);
    if not Assigned(DS) or not DS.Active then Exit;

    SaveBM := nil;
    HasSaveBM := False;
    if DataSetSupportsBookmarks(DS) then
    begin
      SaveBM := DS.GetBookmark;
      HasSaveBM := True;
    end;

    RowCount := 0;
    ControlsDisabledByUs := False;
    PrimaryException := nil;
    CleanupException := nil;
    try
      try
        ControlsDisabledByUs := not DS.ControlsDisabled;
        if ControlsDisabledByUs then
          DS.DisableControls;
        TReportTraversalDiagnostics.SubReportTraversalStarted;
        DS.First;
        while not DS.Eof do
        begin
          TReportTraversalDiagnostics.SubReportRowVisited;
          if SubReportRowMatchesLink(Context.DataSet, DS, FMasterField, FDetailField) then
            Inc(RowCount);
          DS.Next;
        end;
      except
        PrimaryException := Exception(AcquireExceptionObject);
      end;
    finally
      try
        try
          if HasSaveBM and (SaveBM <> nil) then
          begin
            try
              if DS.BookmarkValid(SaveBM) then
                DS.GotoBookmark(SaveBM);
            finally
              DS.FreeBookmark(SaveBM);
            end;
          end;
        except
          CleanupException := Exception(AcquireExceptionObject);
        end;
      finally
        if ControlsDisabledByUs then
      begin
          try
            DS.EnableControls;
          except
            if not Assigned(CleanupException) then
              CleanupException := Exception(AcquireExceptionObject)
            else
              ReleaseExceptionObject;
          end;
        end;
      end;

      if Assigned(PrimaryException) then
      begin
        if Assigned(CleanupException) then
          CleanupException.Free;
        raise PrimaryException;
      end;
      if Assigned(CleanupException) then
        raise CleanupException;
    end;

    NeededH := 4 + (RowCount * MasterBand.Height);
    if NeededH < (FBounds.Bottom - FBounds.Top) then
      NeededH := (FBounds.Bottom - FBounds.Top);
    Result := FBounds.Top + NeededH;
  finally
    if not Assigned(Context.Hooks) then
      Model.Free;
  end;
end;

{ ================= Line Object ================= }

constructor TReportLineObject.Create;
begin
  inherited;
  FOrientation := loHorizontal;
  FLineColor   := clBlack;
  FLineWidth   := 1;
  FLineStyle   := psSolid;
  FExtendToPageBottom := False;
  FBounds      := Rect(10, 10, 200, 12);  // thin horizontal rule
end;

procedure TReportLineObject.Draw(C: TCanvas; const Context: TExpressionContext);
var
  R: TRect;
  CX, CY: Integer;
begin
  if not ShouldPrintObject(Self, Context) then Exit;
  R  := FBounds;
  if FExtendToPageBottom and (FOrientation = loVertical) and
     (Context.PageBottom > R.Top) then
    R.Bottom := Context.PageBottom;
  CX := (R.Left + R.Right)  div 2;
  CY := (R.Top  + R.Bottom) div 2;

  C.Pen.Color  := FLineColor;
  C.Pen.Width  := FLineWidth;
  C.Pen.Style  := FLineStyle;
  C.Brush.Style := bsClear;

  if FOrientation = loHorizontal then
  begin
    C.MoveTo(R.Left,  CY);
    C.LineTo(R.Right, CY);
  end
  else
  begin
    C.MoveTo(CX, R.Top);
    C.LineTo(CX, R.Bottom);
  end;

  if FSelected then DrawSelection(C);
end;

class function TReportLineObject.DisplayName: string;
begin
  Result := 'Line';
end;

{ ================= Init ================= }

initialization
  EnsureRegistryInitialized;
  RegisterReportObject(TReportTextObject);
  RegisterReportObject(TReportLabelObject);
  RegisterReportObject(TReportFieldObject);
  RegisterReportObject(TReportShapeObject);
  RegisterReportObject(TReportImageObject);
  RegisterReportObject(TReportMemoObject);
  RegisterReportObject(TReportSubReportObject);
  RegisterReportObject(TReportLineObject);

finalization
  if Assigned(GRegistryCS) then
  begin
    GRegistryCS.Enter;
    try
      FreeAndNil(GRegistry);
    finally
      GRegistryCS.Leave;
      FreeAndNil(GRegistryCS);
    end;
  end
  else
    FreeAndNil(GRegistry);

end.
