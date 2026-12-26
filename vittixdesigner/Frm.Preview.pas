unit Frm.Preview;

(*
  Frm.Preview - Print Preview Window
  =====================================
  Hosts TVittixReportPreview inside a modal dialog, using the light-chrome
  layout approved for the preview mockup:

    * Heading bar      "Print Preview: <report title> (Pages 1-n)"
    * Grouped toolbar  icon above caption, groups separated by rules:
                         Navigation  First / Prev / Next / Last / Go To...
                         Zoom        Zoom In / Zoom Out, - slider + , percent
                         Layout      Fit Width / Fit Page
                         Tools       Toggle Margins (margin-guide overlay)
                         Actions     Print (accented) / Save as... (PDF, HTML, Excel)
    * Status bar       segmented: Status / Page x of y / Zoom: n% / Close Preview

  The first page is fitted to the window as soon as the window is actually
  shown, and keeps following the window size until the user picks a zoom (any
  slider move, zoom in/out or Fit Width click). Fit Page stays sticky.

  Rendering: passes the report through TReportRenderer, which runs the
  engine against a nil dataset (design-time preview - no live data).
  For live data, call LoadReport(Report, DataSet) before ShowModal.

  Icons are read from the shared designer PNG resource
  (resources\vittix_png_icons.res, {$R}-included by Frm.Main.pas), so this
  unit deliberately emits no duplicate resource. If an icon is unavailable
  the button degrades to a caption-only button.

  The four page-navigation glyphs are drawn at runtime because the shared
  icon set has no first/prev/next/last page artwork.
*)

interface

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows,
{$ENDIF}
  SysUtils, Classes, Types,
  Vittix.Designer.IconLoader,
  Forms, Controls, StdCtrls, ComCtrls,
  ExtCtrls, Buttons, Dialogs, ImgList, Graphics, Menus,
{$IFDEF FPC}
  PrintersDlgs, Vittix.Compat.Controls,
{$ENDIF}
  DB,
  Vittix.Report.Engine,
  Vittix.Report.Interfaces,
  Vittix.Report.Export.Commands,
  Vittix.Report.Model,
  Vittix.Report.Renderer,
  Vittix.Report.Preview,
  Frm.Preview.Find,
  Frm.Preview.CopyText,
  Frm.Preview.Email;

type
  { Page-navigation glyphs drawn at runtime, because the shared designer icon
    set has no first/prev/next/last page artwork. }
  TVittixPreviewNavGlyph = (ngFirst, ngPrev, ngNext, ngLast, ngGoTo, ngMail);

  TfrmPreview = class(TForm)
    pnlHeader      : TPanel;
    pnlHeaderLine  : TPanel;
    lblDocTitle    : TLabel;
    pnlToolbar     : TPanel;
    pnlToolbarLine : TPanel;
    btnFirst       : TSpeedButton;
    btnPrev        : TSpeedButton;
    btnNext        : TSpeedButton;
    btnLast        : TSpeedButton;
    btnGoToPage    : TSpeedButton;
    lblGrpNav      : TLabel;
    sepNav         : TPanel;
    btnZoomIn      : TSpeedButton;
    btnZoomOut     : TSpeedButton;
    btnZoomStepOut : TButton;
    trkZoom        : TTrackBar;
    btnZoomStepIn  : TButton;
    lblZoom        : TLabel;
    lblGrpZoom     : TLabel;
    sepZoom        : TPanel;
    btnFitWidth    : TSpeedButton;
    btnFitPage     : TSpeedButton;
    lblGrpLayout   : TLabel;
    sepLayout      : TPanel;
    pnlMarginsSwitch : TPaintBox;
    lblGrpTools    : TLabel;
    sepTools       : TPanel;
    pnlPrintBtn    : TPanel;
    btnPrint       : TSpeedButton;
    btnSavePDF     : TSpeedButton;
    btnEmail       : TSpeedButton;
    lblGrpActions  : TLabel;
    pnlStatus      : TPanel;
    pnlStatusLine  : TPanel;
    lblStatusText  : TLabel;
    sepStatus1     : TPanel;
    lblPageInfo    : TLabel;
    sepStatus2     : TPanel;
    lblZoomInfo    : TLabel;
    sepStatus3     : TPanel;
    btnClosePreview: TButton;
    ilIcons        : TImageList;
    ilIconsLight   : TImageList;
    Preview        : TVittixReportPreview;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormResize(Sender: TObject);
    procedure btnFirstClick(Sender: TObject);
    procedure btnPrevClick(Sender: TObject);
    procedure btnNextClick(Sender: TObject);
    procedure btnLastClick(Sender: TObject);
    procedure btnGoToPageClick(Sender: TObject);
    procedure btnZoomInClick(Sender: TObject);
    procedure btnZoomOutClick(Sender: TObject);
    procedure btnZoomStepOutClick(Sender: TObject);
    procedure btnZoomStepInClick(Sender: TObject);
    procedure btnFitWidthClick(Sender: TObject);
    procedure btnFitPageClick(Sender: TObject);
    procedure trkZoomChange(Sender: TObject);
    procedure btnPrintClick(Sender: TObject);
    procedure btnSavePDFClick(Sender: TObject);
    procedure btnEmailClick(Sender: TObject);
    procedure btnClosePreviewClick(Sender: TObject);
    procedure PreviewPageChanged(Sender: TObject);
    procedure PreviewZoomChanged(Sender: TObject);
    procedure pnlMarginsSwitchClick(Sender: TObject);
    procedure pnlMarginsSwitchPaint(Sender: TObject);

  private
    FUpdatingZoom: Boolean;
    FAutoFit     : Boolean;
    FReport      : TReportModel;
    FDataSet     : TDataSet;
    FReportTitle : string;
    FExportDocument: TReportExportDocument;
    FLastExportDir : string;
    // Find bar (built in code; shown with Ctrl+F)
    FFindBar    : TPanel;
    FFindEdit   : TEdit;
    FFindCase   : TCheckBox;
    FFindCounter: TLabel;
    FMatches    : TFindMatches;
    FMatchIndex : Integer;
    FMatchTruncated: Boolean;
    FSearchedText: string;
    FSearchedCase: Boolean;
    // Thumbnail strip (built in code; toggled with F4)
    FThumbPanel : TPanel;
    FThumbList  : TListBox;
    FSyncingThumbs: Boolean;
    FPreviewMenu: TPopupMenu;

    procedure ApplyChrome;
    procedure ApplyPendingFit;
    procedure SetupIcons;
    procedure UpdateNav;
    procedure UpdateZoomUI;
    procedure UpdateDocTitle;
    procedure SetStatusText(const AText: string);
    procedure PaintMarginsSwitch;
    procedure BuildPreviewMenu;
    procedure CopyPageText;
    procedure CopyAllText;
    procedure CopyTextToClipboard(const AText, ADoneMessage: string);
    procedure CopyPageTextClick(Sender: TObject);
    procedure CopyAllTextClick(Sender: TObject);
    procedure BuildThumbStrip;
    procedure ToggleThumbStrip;
    procedure RefreshThumbStrip;
    procedure SyncThumbSelection;
    procedure ThumbDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
      State: TOwnerDrawState);
    procedure ThumbClick(Sender: TObject);
    procedure BuildFindBar;
    procedure ShowFindBar;
    procedure HideFindBar;
    procedure ClearFind;
    procedure RunFind;
    procedure GoToMatch(AIndex: Integer);
    function SendMail(const AFileName, ASubject: string): TPreviewMailResult;
    procedure FindStep(AForward: Boolean);
    procedure FindEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FindEditChange(Sender: TObject);
    procedure FindNextClick(Sender: TObject);
    procedure FindPrevClick(Sender: TObject);
    procedure FindCloseClick(Sender: TObject);
    // Close Preview is the form's Cancel button, so VCL turns Escape into a
    // click before OnKeyDown runs; intercept it while the find bar is open.
    procedure CMDialogKey(var Message: TCMDialogKey); message CM_DIALOGKEY;

    function  CreateNavGlyph(AKind: TVittixPreviewNavGlyph): Graphics.TBitmap;
    function  AddNavGlyph(AKind: TVittixPreviewNavGlyph): Integer;
    procedure RecolorMaskedIcon(ABitmap: Graphics.TBitmap; AColor: TColor);

  public
    // AParameters (optional): Name=Value runtime parameters for the render;
    // they win over the report's declared defaults.
    procedure LoadReport(AReport: TReportModel; ADataSet: TDataSet = nil;
      AParameters: TStrings = nil);
  end;

implementation

{$IFDEF FPC}
{$R *.lfm}
{$ELSE}
{$R *.dfm}
{$ENDIF}

uses
{$IFNDEF FPC}
  Winapi.Windows,
{$ENDIF}
{$IFNDEF FPC}
  System.UITypes,
{$ENDIF}
  Clipbrd,
  Printers,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.PrintMapping,
  Frm.Preview.ExportHelpers;


type
  { 24-bit DIB pixel, the layout the masked bitmap helpers work in. }
  TBgrIcon = packed record
    B, G, R: Byte;
  end;
  PBgrIcon = ^TBgrIcon;

const
  { Chrome palette (TColor is $00BBGGRR). }
  CHROME_BG      : TColor = $00F5F5F5;   // heading band
  CHROME_TOOLBAR : TColor = $00FAFAFA;   // toolbar band
  CHROME_STATUS  : TColor = $00F0F0F0;   // status bar
  CHROME_LINE    : TColor = $00E3E3E3;   // horizontal rules
  CHROME_SEP     : TColor = $00DCDCDC;   // status bar segment separators
  CHROME_DESK    : TColor = $00CDCDCD;   // surface around the page
  TEXT_MAIN      : TColor = $001A1A1A;
  TEXT_GROUP     : TColor = $008A8A8A;
  ACCENT_BLUE    : TColor = $00D0720B;   // RGB(11, 114, 208) - switch "on"
  ACCENT_GREEN   : TColor = $003A8E3F;   // RGB(63, 142, 58)  - Print button
  SWITCH_OFF     : TColor = $00C4C4C4;

  GLYPH_INK      : TColor = $001A1A1A;   // near-black ink for drawn glyphs

{ =========================================================================== }
{  Form lifecycle                                                              }
{ =========================================================================== }

procedure TfrmPreview.FormCreate(Sender: TObject);
begin
  FUpdatingZoom := False;
  FReport       := nil;
  FDataSet      := nil;
  FReportTitle  := '';
  FExportDocument := nil;
  FMatchIndex   := -1;
  BuildFindBar;
  BuildThumbStrip;
  BuildPreviewMenu;

  ApplyChrome;
  SetupIcons;

  Preview.Color         := CHROME_DESK;
  Preview.Hint          := 'Ctrl + mouse wheel to zoom';
  Preview.ShowHint      := True;
  Preview.OnPageChanged := PreviewPageChanged;
  Preview.OnZoomChanged := PreviewZoomChanged;
  FAutoFit              := True;

  UpdateNav;
  UpdateZoomUI;
  SetStatusText('Ready.');
  PaintMarginsSwitch;
end;

procedure TfrmPreview.FormDestroy(Sender: TObject);
begin
  // Release copied preview page bitmaps as early as possible.
  Preview.Clear;
  FreeAndNil(FExportDocument);
end;

procedure TfrmPreview.FormShow(Sender: TObject);
begin
  // LoadReport runs before the window is shown, so the fit computed there used
  // the design-time size. Re-apply it now that the real (maximised) size is in.
  ApplyPendingFit;
end;

procedure TfrmPreview.FormResize(Sender: TObject);
begin
  // Keep the page fitted while the initial fit is still in force, so the zoom
  // follows the window rather than sticking at the pre-show value.
  ApplyPendingFit;
end;

procedure TfrmPreview.ApplyPendingFit;
begin
  if FAutoFit and (Preview.PageCount > 0) then
    Preview.FitPage;
end;

procedure TfrmPreview.ApplyChrome;
begin
  Color := CHROME_BG;

  pnlHeader.Color      := CHROME_BG;
  pnlHeaderLine.Color  := CHROME_LINE;
  pnlToolbar.Color     := CHROME_TOOLBAR;
  pnlToolbarLine.Color := CHROME_LINE;
  pnlStatus.Color      := CHROME_STATUS;
  pnlStatusLine.Color  := CHROME_LINE;

  sepNav.Color    := CHROME_LINE;
  sepZoom.Color   := CHROME_LINE;
  sepLayout.Color := CHROME_LINE;
  sepTools.Color  := CHROME_LINE;
  sepStatus1.Color := CHROME_SEP;
  sepStatus2.Color := CHROME_SEP;
  sepStatus3.Color := CHROME_SEP;

  lblDocTitle.Font.Color   := TEXT_MAIN;
  lblStatusText.Font.Color := TEXT_MAIN;
  lblPageInfo.Font.Color   := TEXT_MAIN;
  lblZoomInfo.Font.Color   := TEXT_MAIN;
  lblZoom.Font.Color       := TEXT_MAIN;

  lblGrpNav.Font.Color     := TEXT_GROUP;
  lblGrpZoom.Font.Color    := TEXT_GROUP;
  lblGrpLayout.Font.Color  := TEXT_GROUP;
  lblGrpTools.Font.Color   := TEXT_GROUP;
  lblGrpActions.Font.Color := TEXT_GROUP;

  pnlMarginsSwitch.Cursor := crHandPoint;

  // TPanel.ParentBackground defaults to True when themes are active, which
  // would keep painting the toolbar strip and hide the white print glyph.
  pnlPrintBtn.ParentBackground := False;
  pnlPrintBtn.Color := ACCENT_GREEN;
  btnPrint.Font.Color := clWhite;

  btnZoomStepOut.Font.Height := -16;
  btnZoomStepIn.Font.Height  := -16;
end;

{ =========================================================================== }
{  Icons                                                                       }
{ =========================================================================== }

{ Paints every non-mask pixel with AColor, keeping the mask intact, so a dark
  glyph can be re-keyed for a coloured button. }
procedure TfrmPreview.RecolorMaskedIcon(ABitmap: Graphics.TBitmap;
  AColor: TColor);
var
  Px: PBgrIcon;
  X, Y: Integer;
  MaskR, MaskG, MaskB: Byte;
  R, G, B: Byte;
begin
  MaskR := GetRValue(IconMaskColor);
  MaskG := GetGValue(IconMaskColor);
  MaskB := GetBValue(IconMaskColor);
  R := GetRValue(AColor);
  G := GetGValue(AColor);
  B := GetBValue(AColor);
{$IFDEF FPC}
  ABitmap.BeginUpdate;
{$ENDIF}
  for Y := 0 to ABitmap.Height - 1 do
  begin
    Px := PBgrIcon(ABitmap.ScanLine[Y]);
    for X := 0 to ABitmap.Width - 1 do
    begin
      if (Px.R <> MaskR) or (Px.G <> MaskG) or (Px.B <> MaskB) then
      begin
        Px.R := R;
        Px.G := G;
        Px.B := B;
      end;
      Inc(Px);
    end;
  end;
{$IFDEF FPC}
  ABitmap.EndUpdate;
{$ENDIF}
end;

function TfrmPreview.CreateNavGlyph(AKind: TVittixPreviewNavGlyph): Graphics.TBitmap;
var
  Scratch: Graphics.TBitmap;
  C: TCanvas;
  Src, Dst: PBgrIcon;
  X, Y, Lum: Integer;
  InkR, InkG, InkB: Byte;
  MaskR, MaskG, MaskB: Byte;
begin
  // Draw onto a scratch bitmap, then transfer into a 24bpp bitmap that uses the
  // mask colour for the paper. That is the same shape the PNG icons are loaded
  // in, and the only form TImageList.AddMasked keys on reliably.
  Scratch := Graphics.TBitmap.Create;
  try
    Scratch.PixelFormat := pf24bit;
    Scratch.SetSize(24, 24);
    C := Scratch.Canvas;
    C.Brush.Color := clWhite;
    C.Brush.Style := bsSolid;
    C.FillRect(Rect(0, 0, 24, 24));
    C.Pen.Color  := clBlack;
    C.Pen.Width  := 2;
    C.Brush.Color := clBlack;

    // Outline chevrons: the mockup uses line art, not filled media arrows.
    C.Brush.Style := bsClear;
  case AKind of
    ngFirst:
      begin
        C.MoveTo(5, 6);
        C.LineTo(5, 18);
        C.Polyline([Point(16, 6), Point(8, 12), Point(16, 18)]);
      end;
    ngPrev:
      C.Polyline([Point(17, 6), Point(9, 12), Point(17, 18)]);
    ngNext:
      C.Polyline([Point(7, 6), Point(15, 12), Point(7, 18)]);
    ngLast:
      begin
        C.Polyline([Point(8, 6), Point(16, 12), Point(8, 18)]);
        C.MoveTo(19, 6);
        C.LineTo(19, 18);
      end;
    ngGoTo:
      begin
        C.Rectangle(5, 3, 16, 21);
        C.MoveTo(9, 13);
        C.LineTo(19, 13);
        C.Polyline([Point(15, 9), Point(19, 13), Point(15, 17)]);
      end;
    ngMail:
      begin
        C.Rectangle(3, 5, 22, 19);
        C.Polyline([Point(4, 6), Point(12, 13), Point(20, 6)]);
      end;
    end;

    InkR  := GetRValue(GLYPH_INK);
    InkG  := GetGValue(GLYPH_INK);
    InkB  := GetBValue(GLYPH_INK);
    MaskR := GetRValue(IconMaskColor);
    MaskG := GetGValue(IconMaskColor);
    MaskB := GetBValue(IconMaskColor);

    Result := Graphics.TBitmap.Create;
    Result.PixelFormat := pf24bit;
    Result.SetSize(24, 24);
{$IFDEF FPC}
    Scratch.BeginUpdate;
    Result.BeginUpdate;
{$ENDIF}
    for Y := 0 to 23 do
    begin
      Src := PBgrIcon(Scratch.ScanLine[Y]);
      Dst := PBgrIcon(Result.ScanLine[Y]);
      for X := 0 to 23 do
      begin
        Lum := (Src.R + Src.G + Src.B) div 3;
        if Lum < 128 then
        begin
          Dst.R := InkR;
          Dst.G := InkG;
          Dst.B := InkB;
        end
        else
        begin
          Dst.R := MaskR;
          Dst.G := MaskG;
          Dst.B := MaskB;
        end;
        Inc(Src);
        Inc(Dst);
      end;
    end;
{$IFDEF FPC}
    Result.EndUpdate;
    Scratch.EndUpdate;
{$ENDIF}
  finally
    Scratch.Free;
  end;
end;

function TfrmPreview.AddNavGlyph(AKind: TVittixPreviewNavGlyph): Integer;
var
  Bmp: Graphics.TBitmap;
begin
  Bmp := CreateNavGlyph(AKind);
  try
    Result := AddMaskedBitmap(ilIcons, Bmp);
  finally
    Bmp.Free;
  end;
end;

procedure TfrmPreview.SetupIcons;
var
  Idx: Integer;
  Btn: TSpeedButton;
  Bmp: Graphics.TBitmap;
begin
  // 24bpp + colour-keyed masks, deliberately not cd32Bit:
  //  * AddMasked only honours the colour key below 32bpp, and
  //  * TCustomImageList.DoDraw sends disabled images on a cd32Bit list through
  //    an ILS_SATURATE path that ignores the mask, which paints a black box
  //    behind every disabled button (the navigation buttons on a one page
  //    report are disabled, so this shows up immediately).
  ilIcons.Width        := 24;
  ilIcons.Height       := 24;
{$IFNDEF FPC}
  ilIcons.ColorDepth   := cd24Bit;
  ilIcons.DrawingStyle := dsTransparent;
{$ENDIF}
  ilIcons.Clear;

  ilIconsLight.Width        := 24;
  ilIconsLight.Height       := 24;
{$IFNDEF FPC}
  ilIconsLight.ColorDepth   := cd24Bit;
  ilIconsLight.DrawingStyle := dsTransparent;
{$ENDIF}
  ilIconsLight.Clear;

  // Point the toolbar buttons at the lists built below.
  for Btn in [btnFirst, btnPrev, btnNext, btnLast, btnGoToPage,
              btnZoomIn, btnZoomOut, btnFitWidth, btnFitPage, btnSavePDF,
              btnEmail] do
    Btn.Images := ilIcons;
  btnPrint.Images := ilIconsLight;

  // Navigation - drawn glyphs (no matching artwork in the shared set).
  Idx := AddNavGlyph(ngFirst);
  btnFirst.ImageIndex := Idx;
  Idx := AddNavGlyph(ngPrev);
  btnPrev.ImageIndex := Idx;
  Idx := AddNavGlyph(ngNext);
  btnNext.ImageIndex := Idx;
  Idx := AddNavGlyph(ngLast);
  btnLast.ImageIndex := Idx;
  Idx := AddNavGlyph(ngGoTo);
  btnGoToPage.ImageIndex := Idx;

  // Zoom / layout / actions - shared designer PNG icons. AddIcon loads them
  // through a colour-keyed mask, which is what keeps their background
  // transparent (see Vittix.Designer.IconLoader).
  Idx := AddIcon(ilIcons, 'zoom_in');
  btnZoomIn.ImageIndex := Idx;
  Idx := AddIcon(ilIcons, 'zoom_out');
  btnZoomOut.ImageIndex := Idx;
  Idx := AddIcon(ilIcons, 'zoom_fit_width');
  btnFitWidth.ImageIndex := Idx;
  Idx := AddIcon(ilIcons, 'zoom_fit_to_page');
  btnFitPage.ImageIndex := Idx;
  Idx := AddIcon(ilIcons, 'picture_as_pdf');
  btnSavePDF.ImageIndex := Idx;
  Idx := AddNavGlyph(ngMail);
  btnEmail.ImageIndex := Idx;
  // Re-keyed white so the glyph reads on the accented green button.
  Bmp := LoadIconBitmap('print');
  if Bmp <> nil then
  try
    RecolorMaskedIcon(Bmp, clWhite);
    btnPrint.ImageIndex := AddMaskedBitmap(ilIconsLight, Bmp);
  finally
    Bmp.Free;
  end;
{$IFDEF FPC}
  // The faded copy follows each icon in the list.
  for Btn in [btnFirst, btnPrev, btnNext, btnLast, btnGoToPage,
              btnZoomIn, btnZoomOut, btnFitWidth, btnFitPage, btnSavePDF,
              btnEmail, btnPrint] do
    Btn.DisabledImageIndex := Btn.ImageIndex + 1;
{$ENDIF}
end;

{ =========================================================================== }
{  Load / navigation / zoom                                                    }
{ =========================================================================== }

type
  { Lightweight progress/cancel dialog for long-running preview renders.
    Stays hidden for the first 250 ms so fast reports never flash a dialog. }
  TPreviewProgressUI = class(TInterfacedObject, IReportProgress)
  private
    FForm: TForm;
    FLabel: TLabel;
    FBar: TProgressBar;
    FCancelBtn: TButton;
    FTotal: Integer;
    FCancelled: Boolean;
    FStartMs: UInt64;
    FLastPumpMs: UInt64;
    procedure EnsureDialog;
    procedure CancelClick(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure CloseDialog;
    procedure SetTotal(const Total: Integer);
    procedure Advance(const Current: Integer);
    function IsCancelled: Boolean;
  end;

constructor TPreviewProgressUI.Create;
begin
  inherited Create;
  FStartMs := GetTickCount64;
  FLastPumpMs := FStartMs;
end;

destructor TPreviewProgressUI.Destroy;
begin
  CloseDialog;
  inherited;
end;

procedure TPreviewProgressUI.CloseDialog;
begin
  FreeAndNil(FForm);
  FLabel := nil;
  FBar := nil;
  FCancelBtn := nil;
end;

procedure TPreviewProgressUI.CancelClick(Sender: TObject);
begin
  FCancelled := True;
  if Assigned(FCancelBtn) then
    FCancelBtn.Enabled := False;
  if Assigned(FLabel) then
    FLabel.Caption := 'Cancelling preview...';
end;

procedure TPreviewProgressUI.EnsureDialog;
begin
  if Assigned(FForm) then
    Exit;

  FForm := TForm.Create(nil);
  FForm.BorderStyle := bsDialog;
  FForm.BorderIcons := [];
  FForm.Position := poScreenCenter;
  FForm.Width := 340;
  FForm.Height := 130;
  FForm.Caption := 'Preparing Preview';

  FLabel := TLabel.Create(FForm);
  FLabel.Parent := FForm;
  FLabel.Left := 16;
  FLabel.Top := 14;
  FLabel.Width := 300;
  FLabel.Caption := 'Preparing report pages...';

  FBar := TProgressBar.Create(FForm);
  FBar.Parent := FForm;
  FBar.Left := 16;
  FBar.Top := 38;
  FBar.Width := 300;
  FBar.Height := 18;
  if FTotal > 0 then
  begin
    FBar.Style := pbstNormal;
    FBar.Max := FTotal;
  end
  else
    FBar.Style := pbstMarquee;

  FCancelBtn := TButton.Create(FForm);
  FCancelBtn.Parent := FForm;
  FCancelBtn.Caption := 'Cancel';
  FCancelBtn.Width := 80;
  FCancelBtn.Height := 26;
  FCancelBtn.Left := (FForm.ClientWidth - FCancelBtn.Width) div 2;
  FCancelBtn.Top := 66;
  FCancelBtn.Cancel := True;
  FCancelBtn.OnClick := CancelClick;

  FForm.Show;
  FForm.Update;
end;

procedure TPreviewProgressUI.SetTotal(const Total: Integer);
begin
  FTotal := Total;
  if Assigned(FBar) then
  begin
    if FTotal > 0 then
    begin
      FBar.Style := pbstNormal;
      FBar.Max := FTotal;
    end
    else
      FBar.Style := pbstMarquee;
  end;
end;

procedure TPreviewProgressUI.Advance(const Current: Integer);
var
  NowMs: UInt64;
begin
  NowMs := GetTickCount64;
  if (NowMs - FStartMs) < 250 then
    Exit;

  EnsureDialog;
  if FTotal > 0 then
  begin
    FBar.Position := Current;
    FLabel.Caption := Format('Preparing report... (%d / %d)', [Current, FTotal]);
  end
  else
    FLabel.Caption := Format('Preparing report... (row %d)', [Current]);

  if (NowMs - FLastPumpMs) >= 50 then
  begin
    FLastPumpMs := NowMs;
    Application.ProcessMessages;
  end;
end;

function TPreviewProgressUI.IsCancelled: Boolean;
begin
  Result := FCancelled;
end;

procedure TfrmPreview.LoadReport(AReport: TReportModel; ADataSet: TDataSet;
  AParameters: TStrings);
var
  Rend: TReportRenderer;
  Engine: TReportEngine;
  ProgressUI: TPreviewProgressUI;
  ProgressIntf: IReportProgress;
  const
    PreviewWarnThresholdMB = 300;
  var
    PageCount: Integer;
    EstimatedBytes: Int64;
    EstimatedMB: Int64;
  StartMs: UInt64;
  ElapsedMs: UInt64;
begin
  FReport := AReport;
  FDataSet := ADataSet;
  ClearFind;
  if Assigned(FThumbList) then
    FThumbList.Items.Clear;
  FreeAndNil(FExportDocument);
  if Assigned(AReport) then
    FReportTitle := AReport.Title
  else
    FReportTitle := '';

  // Free previously copied pages before building a new preview set.
  // This keeps memory/GDI pressure lower if rendering fails or is retried.
  Preview.Clear;

  Screen.Cursor := crHourGlass;
  StartMs := GetTickCount64;
  ProgressUI := TPreviewProgressUI.Create;
  ProgressIntf := ProgressUI;
  try
    Rend := TReportRenderer.Create;
    try
      FExportDocument := TReportExportDocument.Create;
      Rend.ExportDocument := FExportDocument;
      Engine := TReportEngine.Create(AReport, ADataSet, nil, ProgressIntf);
      try
        if Assigned(AParameters) then
          Engine.Parameters.Assign(AParameters);
        Engine.ExportDocument := FExportDocument;
        Engine.Prepare;
        if not ProgressIntf.IsCancelled then
          Rend.Render(Engine, AReport.PageSettings.PageWidth, AReport.PageSettings.PageHeight);
      finally
        Engine.Free;
      end;
      ProgressUI.CloseDialog;
      if ProgressIntf.IsCancelled then
      begin
        Preview.Clear;
        FreeAndNil(FExportDocument);
        UpdateNav;
        SetStatusText('Preview rendering cancelled.');
        Exit;
      end;
      PageCount := Rend.Pages.Count;
      Preview.Margins := AReport.PageSettings.Margins;
      if PageCount > 0 then
      begin
        // DP-32 / M-18: count what the preview actually retains - the vector
        // (metafile) footprint - instead of assuming a raster per page.
        EstimatedBytes := TVittixReportPreview.EstimateRetainedBytes(Rend);
        if EstimatedBytes > 0 then
        begin
          EstimatedMB := EstimatedBytes div (1024 * 1024);
          if EstimatedMB > PreviewWarnThresholdMB then
          begin
            if MessageDlg(
              Format('Preview may retain approximately %d MB of page data for %d pages.' + sLineBreak +
                     'Continue loading preview?', [EstimatedMB, PageCount]),
              mtWarning, [mbYes, mbNo], 0) <> mrYes then
            begin
              Preview.Clear;
              FreeAndNil(FExportDocument);
              UpdateNav;
              SetStatusText('Preview loading cancelled.');
              Exit;
            end;
          end;
        end;
      end;

      Preview.LoadFromRenderer(Rend);
    finally
      Rend.Free;
    end;
  finally
    Screen.Cursor := crDefault;
  end;

  // Fit the page to the window. The window is not shown yet, so FAutoFit keeps
  // this re-applied in FormShow / on resize until the user picks a zoom.
  FAutoFit := True;
  Preview.FitPage;

  // The status bar mirrors the mockup, which reports the render time, so this
  // is measured in release builds too (a single GetTickCount64 pair).
  ElapsedMs := GetTickCount64 - StartMs;
  RefreshThumbStrip;
  UpdateNav;
  UpdateZoomUI;
  SetStatusText(Format('Ready. (Rendering time: %d ms)', [ElapsedMs]));
  OutputDebugString(PChar(Format('VittixDesigner Preview: %d page(s) rendered in %d ms',
    [Preview.PageCount, ElapsedMs])));
end;

procedure TfrmPreview.UpdateNav;
begin
  btnFirst.Enabled := Preview.CurrentPage > 0;
  btnPrev.Enabled  := Preview.CurrentPage > 0;
  btnNext.Enabled  := (Preview.PageCount > 0) and (Preview.CurrentPage < Preview.PageCount - 1);
  btnLast.Enabled  := (Preview.PageCount > 0) and (Preview.CurrentPage < Preview.PageCount - 1);

  if Preview.PageCount > 0 then
    lblPageInfo.Caption := Format('Page %d of %d', [Preview.CurrentPage + 1, Preview.PageCount])
  else
    lblPageInfo.Caption := 'No pages';

  UpdateDocTitle;
end;

procedure TfrmPreview.UpdateDocTitle;
var
  Title: string;
begin
  Title := Trim(FReportTitle);
  if Title = '' then
    Title := 'Report';

  if Preview.PageCount > 0 then
    lblDocTitle.Caption := Format('Print Preview: %s (Pages 1-%d)', [Title, Preview.PageCount])
  else
    lblDocTitle.Caption := Format('Print Preview: %s (No pages)', [Title]);
end;

procedure TfrmPreview.SetStatusText(const AText: string);
begin
  lblStatusText.Caption := 'Status: ' + AText;
end;

procedure TfrmPreview.UpdateZoomUI;
begin
  lblZoom.Caption     := Format('%d %%', [Preview.ZoomPercent]);
  lblZoomInfo.Caption := Format('Zoom: %d%%', [Preview.ZoomPercent]);

  // Prevent the TrackBar's OnChange from firing back into SetZoomPercent
  // while we are programmatically setting its position.
  FUpdatingZoom := True;
  try
    if Preview.ZoomPercent < trkZoom.Min then
      trkZoom.Position := trkZoom.Min
    else if Preview.ZoomPercent > trkZoom.Max then
      trkZoom.Position := trkZoom.Max
    else
      trkZoom.Position := Preview.ZoomPercent;
  finally
    FUpdatingZoom := False;
  end;
end;

procedure TfrmPreview.PreviewPageChanged(Sender: TObject);
begin
  SyncThumbSelection;
  UpdateNav;
end;

procedure TfrmPreview.PreviewZoomChanged(Sender: TObject);
begin
  UpdateZoomUI;
end;

{ =========================================================================== }
{  Commands                                                                    }
{ =========================================================================== }

procedure TfrmPreview.btnFirstClick(Sender: TObject);
begin
  Preview.GoFirst;
end;

procedure TfrmPreview.btnPrevClick(Sender: TObject);
begin
  Preview.GoPrev;
end;

procedure TfrmPreview.btnNextClick(Sender: TObject);
begin
  Preview.GoNext;
end;

procedure TfrmPreview.btnLastClick(Sender: TObject);
begin
  Preview.GoLast;
end;

procedure TfrmPreview.btnGoToPageClick(Sender: TObject);
var
  S: string;
  PageNo: Integer;
begin
  if Preview.PageCount = 0 then
    Exit;

  S := IntToStr(Preview.CurrentPage + 1);
  if not InputQuery('Go To Page', 'Page number:', S) then
    Exit;
  if not TryStrToInt(Trim(S), PageNo) then
    Exit;
  if (PageNo < 1) or (PageNo > Preview.PageCount) then
  begin
    SetStatusText(Format('Page %d is out of range (1-%d).', [PageNo, Preview.PageCount]));
    Exit;
  end;

  Preview.PageIndex := PageNo - 1;
  UpdateNav;
end;

procedure TfrmPreview.btnZoomInClick(Sender: TObject);
begin
  FAutoFit := False;
  Preview.ZoomIn;
  UpdateZoomUI;
  UpdateNav;
end;

procedure TfrmPreview.btnZoomOutClick(Sender: TObject);
begin
  FAutoFit := False;
  Preview.ZoomOut;
  UpdateZoomUI;
  UpdateNav;
end;

procedure TfrmPreview.btnZoomStepOutClick(Sender: TObject);
begin
  FAutoFit := False;
  if Preview.ZoomPercent > trkZoom.Min then
    Preview.ZoomPercent := Preview.ZoomPercent - 5;
  UpdateZoomUI;
end;

procedure TfrmPreview.btnZoomStepInClick(Sender: TObject);
begin
  FAutoFit := False;
  if Preview.ZoomPercent < trkZoom.Max then
    Preview.ZoomPercent := Preview.ZoomPercent + 5;
  UpdateZoomUI;
end;

procedure TfrmPreview.btnFitWidthClick(Sender: TObject);
begin
  // One-shot: a manual fit choice cancels the automatic fit-page.
  FAutoFit := False;
  Preview.FitWidth;
  UpdateZoomUI;
  UpdateNav;
end;

procedure TfrmPreview.btnFitPageClick(Sender: TObject);
begin
  // Sticky: keeps the whole page in view while the window is resized.
  FAutoFit := True;
  Preview.FitPage;
  UpdateZoomUI;
  UpdateNav;
end;

procedure TfrmPreview.trkZoomChange(Sender: TObject);
begin
  if FUpdatingZoom then
    Exit;
  FAutoFit := False;
  Preview.ZoomPercent := trkZoom.Position;
end;

procedure TfrmPreview.btnPrintClick(Sender: TObject);
var
  Dlg:  TPrintDialog;
  Opts: TPrintJobOptions;
begin
  try
    Dlg := TPrintDialog.Create(Self);
    try
      // Page range, copies and collate (print job options, slice 1). The
      // dialog also lets the user pick the printer.
      Dlg.Options := [poPageNums, poWarning];
      Dlg.MinPage := 1;
      Dlg.MaxPage := Preview.PageCount;
      Dlg.FromPage := 1;
      Dlg.ToPage := Preview.PageCount;
      Dlg.Copies := 1;
      if not Dlg.Execute then Exit;

      Opts := DefaultPrintJobOptions;
      if Dlg.PrintRange = prPageNums then
      begin
        Opts.FromPage := Dlg.FromPage;
        Opts.ToPage := Dlg.ToPage;
      end;
      Opts.Copies := Dlg.Copies;
      Opts.Collate := Dlg.Collate;
      // Carry the printer picked in the dialog explicitly, so the job does not
      // depend on the global printer still being the same when it starts.
      if (Printer.PrinterIndex >= 0) and (Printer.PrinterIndex < Printer.Printers.Count) then
        Opts.PrinterName := Printer.Printers[Printer.PrinterIndex];
    finally
      Dlg.Free;
    end;
    Preview.Print(Opts);
  except
    on E: Exception do
      MessageDlg('Print error: ' + E.Message, mtError, [mbOK], 0);
  end;
end;

function TfrmPreview.SendMail(const AFileName,
  ASubject: string): TPreviewMailResult;
begin
  Screen.Cursor := crDefault;
  Result := SendByMapi(Handle, AFileName, ASubject);
end;

procedure TfrmPreview.btnEmailClick(Sender: TObject);
var
  FileName: string;
begin
  if not Assigned(FExportDocument) or (FExportDocument.Pages.Count = 0) then
  begin
    SetStatusText('Nothing to email.');
    Exit;
  end;

  Screen.Cursor := crHourGlass;
  try
    try
      case EmailPreviewDocument(FExportDocument, FReportTitle, PreviewMailFolder,
        SendMail, FileName) of
        pmrHandedOver: SetStatusText('Passed to your mail program.');
        pmrCancelled:  SetStatusText('Email cancelled.');
      else
        MessageDlg('No mail program took the message.' + sLineBreak +
          'The PDF is here, so you can attach it yourself:' + sLineBreak +
          FileName, mtInformation, [mbOK], 0);
      end;
    except
      on E: Exception do
        MessageDlg('Email error: ' + E.Message, mtError, [mbOK], 0);
    end;
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TfrmPreview.btnSavePDFClick(Sender: TObject);
var
  Dlg: TSaveDialog;
begin
  if not Assigned(FExportDocument) or (FExportDocument.Pages.Count = 0) then
  begin
    SetStatusText('Nothing to export.');
    Exit;
  end;

  Dlg := TSaveDialog.Create(nil);
  try
    Dlg.Filter      := PreviewExportFileFilter;
    Dlg.FilterIndex := 1;   // PDF stays the default
    Dlg.DefaultExt  := PreviewExportDefaultExt(pefPdf);
    Dlg.Title       := 'Save Report As';
    Dlg.Options    := [ofOverwritePrompt, ofPathMustExist, ofEnableSizing];
    if (FLastExportDir <> '') and DirectoryExists(FLastExportDir) then
      Dlg.InitialDir := FLastExportDir;
    Dlg.FileName   := SafePdfBaseName(FReportTitle) + '.pdf';
    if not Dlg.Execute then
      Exit;

    Screen.Cursor := crHourGlass;
    try
      // Reuse the export document captured by LoadReport; do not rerun the
      // engine just to save the file.  The file extension picks the format
      // (PDF, HTML, Excel, CSV or text); the selected filter is the fallback.
      ExportPreviewDocument(FExportDocument, Dlg.FileName,
        PreviewExportFormatFor(Dlg.FileName, Dlg.FilterIndex));
      FLastExportDir := ExtractFileDir(Dlg.FileName);
      SetStatusText('Saved ' + Dlg.FileName);
    except
      on E: Exception do
        MessageDlg('Save error: ' + E.Message, mtError, [mbOK], 0);
    end;
  finally
    Screen.Cursor := crDefault;
    Dlg.Free;
  end;
end;

procedure TfrmPreview.btnClosePreviewClick(Sender: TObject);
begin
  Close;
end;

procedure TfrmPreview.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  case Key of
    VK_ESCAPE:
      begin
        Key := 0;
        if Assigned(FFindBar) and FFindBar.Visible then
          HideFindBar
        else
          Close;
      end;
    Ord('F'):
      if ssCtrl in Shift then
      begin
        Key := 0;
        ShowFindBar;
      end;
    Ord('C'):
      if (ssCtrl in Shift) and not (ActiveControl is TCustomEdit) then
      begin
        Key := 0;
        if ssShift in Shift then
          CopyAllText
        else
          CopyPageText;
      end;
    VK_F4:
      begin
        Key := 0;
        ToggleThumbStrip;
      end;
    VK_F3:
      begin
        Key := 0;
        if Length(FMatches) > 0 then
          FindStep(not (ssShift in Shift))
        else
          ShowFindBar;
      end;
    VK_HOME:
      begin
        Key := 0;
        Preview.GoFirst;
      end;
    VK_END:
      begin
        Key := 0;
        Preview.GoLast;
      end;
    VK_PRIOR:
      begin
        Key := 0;
        Preview.GoPrev;
      end;
    VK_NEXT:
      begin
        Key := 0;
        Preview.GoNext;
      end;
    VK_ADD, VK_OEM_PLUS:
      if ssCtrl in Shift then
      begin
        Key := 0;
        Preview.ZoomIn;
        UpdateZoomUI;
      end;
    VK_SUBTRACT, VK_OEM_MINUS:
      if ssCtrl in Shift then
      begin
        Key := 0;
        Preview.ZoomOut;
        UpdateZoomUI;
      end;
    Ord('0'), VK_NUMPAD0:
      if ssCtrl in Shift then
      begin
        Key := 0;
        FAutoFit := True;
        Preview.FitPage;
        UpdateZoomUI;
      end;
  end;
end;

{ =========================================================================== }
{  Find in preview                                                             }
{ =========================================================================== }

type
  TControlCracker = class(TControl);

procedure TfrmPreview.BuildPreviewMenu;

  procedure AddItem(const ACaption: string; AShortCut: TShortCut;
    AHandler: TNotifyEvent);
  var
    MI: TMenuItem;
  begin
    MI := TMenuItem.Create(FPreviewMenu);
    MI.Caption := ACaption;
    MI.ShortCut := AShortCut;
    MI.OnClick := AHandler;
    FPreviewMenu.Items.Add(MI);
  end;

begin
  FPreviewMenu := TPopupMenu.Create(Self);
  AddItem('Copy page text', ShortCut(Ord('C'), [ssCtrl]), CopyPageTextClick);
  AddItem('Copy all text', ShortCut(Ord('C'), [ssCtrl, ssShift]), CopyAllTextClick);
  AddItem('Email as PDF...', 0, btnEmailClick);
  // PopupMenu is protected on the runtime control; a cracker keeps this
  // slice designer-only (no public API change on TVittixReportPreview).
  TControlCracker(Preview).PopupMenu := FPreviewMenu;
end;

procedure TfrmPreview.CopyTextToClipboard(const AText, ADoneMessage: string);
begin
  try
    Clipboard.AsText := AText;
    SetStatusText(ADoneMessage);
  except
    on E: Exception do
      // The clipboard can be locked by another process; not worth a dialog.
      SetStatusText('Could not copy to the clipboard: ' + E.Message);
  end;
end;

procedure TfrmPreview.CopyPageText;
var
  Txt: string;
begin
  if (FExportDocument = nil) or (Preview.CurrentPage < 0) or
     (Preview.CurrentPage >= FExportDocument.Pages.Count) then
    Exit;
  Txt := PageToPlainText(FExportDocument.Pages[Preview.CurrentPage]);
  if Txt = '' then
  begin
    SetStatusText(Format('Page %d has no text to copy.', [Preview.CurrentPage + 1]));
    Exit;
  end;
  CopyTextToClipboard(Txt, Format('Copied the text of page %d (%d lines).',
    [Preview.CurrentPage + 1, CountTextLines(Txt)]));
end;

procedure TfrmPreview.CopyAllText;
var
  Txt: string;
  TooLarge: Boolean;
begin
  if FExportDocument = nil then
    Exit;
  Txt := DocumentToPlainText(FExportDocument, COPY_TEXT_MAX_CHARS, TooLarge);
  if TooLarge then
  begin
    SetStatusText('The report has too much text to copy at once; copy page by page.');
    Exit;
  end;
  if Txt = '' then
  begin
    SetStatusText('There is no text to copy.');
    Exit;
  end;
  CopyTextToClipboard(Txt, Format('Copied all text (%d pages, %d lines).',
    [FExportDocument.Pages.Count, CountTextLines(Txt)]));
end;

procedure TfrmPreview.CopyPageTextClick(Sender: TObject);
begin
  CopyPageText;
end;

procedure TfrmPreview.CopyAllTextClick(Sender: TObject);
begin
  CopyAllText;
end;

procedure TfrmPreview.BuildThumbStrip;
begin
  FThumbPanel := TPanel.Create(Self);
  FThumbPanel.Parent := Self;
  FThumbPanel.Align := alLeft;
  FThumbPanel.Width := MulDiv(150, PixelsPerInch, 96);
  FThumbPanel.BevelOuter := bvNone;
  FThumbPanel.ParentBackground := False;
  FThumbPanel.Color := CHROME_DESK;
  FThumbPanel.Visible := False;

  FThumbList := TListBox.Create(Self);
  FThumbList.Parent := FThumbPanel;
  FThumbList.Align := alClient;
  FThumbList.BorderStyle := bsNone;
  FThumbList.Color := CHROME_DESK;
  FThumbList.Style := lbOwnerDrawFixed;
  FThumbList.ItemHeight := MulDiv(190, PixelsPerInch, 96);
  FThumbList.OnDrawItem := ThumbDrawItem;
  FThumbList.OnClick := ThumbClick;
end;

procedure TfrmPreview.ToggleThumbStrip;
begin
  FThumbPanel.Visible := not FThumbPanel.Visible;
  if FThumbPanel.Visible then
  begin
    RefreshThumbStrip;
    SyncThumbSelection;
  end;
  ApplyPendingFit;
end;

procedure TfrmPreview.RefreshThumbStrip;
var
  I: Integer;
begin
  // Rows are cheap strings; the pages themselves are painted on demand.
  FThumbList.Items.BeginUpdate;
  try
    FThumbList.Items.Clear;
    for I := 1 to Preview.PageCount do
      FThumbList.Items.Add(IntToStr(I));
  finally
    FThumbList.Items.EndUpdate;
  end;
  SyncThumbSelection;
end;

procedure TfrmPreview.SyncThumbSelection;
begin
  if (FThumbList = nil) or FSyncingThumbs then
    Exit;
  FSyncingThumbs := True;
  try
    if (Preview.PageCount > 0) and (Preview.CurrentPage < FThumbList.Items.Count) then
      FThumbList.ItemIndex := Preview.CurrentPage
    else
      FThumbList.ItemIndex := -1;
  finally
    FSyncingThumbs := False;
  end;
end;

procedure TfrmPreview.ThumbDrawItem(Control: TWinControl; Index: Integer;
  Rect: TRect; State: TOwnerDrawState);
var
  Cv: TCanvas;
  Box, NumR: TRect;
  Pad, NumH: Integer;
  Selected: Boolean;
begin
  Cv := FThumbList.Canvas;
  Selected := odSelected in State;
  Cv.Brush.Color := CHROME_DESK;
  Cv.FillRect(Rect);
  if (Index < 0) or (Index >= Preview.PageCount) then
    Exit;
  Pad := MulDiv(8, PixelsPerInch, 96);
  NumH := MulDiv(20, PixelsPerInch, 96);
  Box := Types.Rect(Rect.Left + Pad, Rect.Top + Pad,
    Rect.Right - Pad, Rect.Bottom - NumH);
  Preview.PaintPageThumbnail(Cv, Box, Index);
  if Selected then
  begin
    Cv.Brush.Style := bsClear;
    Cv.Pen.Color := clHighlight;
    Cv.Pen.Width := 2;
    Cv.Rectangle(Box.Left - 3, Box.Top - 3, Box.Right + 3, Box.Bottom + 3);
    Cv.Pen.Width := 1;
  end;
  NumR := Types.Rect(Rect.Left, Rect.Bottom - NumH, Rect.Right, Rect.Bottom);
  Cv.Brush.Style := bsClear;
  Cv.Font.Color := clWindowText;
  if Selected then
    Cv.Font.Style := [fsBold]
  else
    Cv.Font.Style := [];
  DrawText(Cv.Handle, PChar(IntToStr(Index + 1)), -1, NumR,
    DT_CENTER or DT_VCENTER or DT_SINGLELINE);
end;

procedure TfrmPreview.ThumbClick(Sender: TObject);
begin
  if FSyncingThumbs or (FThumbList.ItemIndex < 0) then
    Exit;
  if FThumbList.ItemIndex <> Preview.CurrentPage then
    Preview.PageIndex := FThumbList.ItemIndex;
end;

procedure TfrmPreview.BuildFindBar;

  function AddButton(const ACaption: string; ALeft, AWidth: Integer;
    AHandler: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := FFindBar;
    Result.SetBounds(ALeft, 5, AWidth, 24);
    Result.Caption := ACaption;
    Result.OnClick := AHandler;
    Result.TabStop := True;
  end;

var
  Lbl: TLabel;
begin
  FFindBar := TPanel.Create(Self);
  FFindBar.Parent := Self;
  FFindBar.Align := alTop;
  FFindBar.Height := 34;
  FFindBar.BevelOuter := bvNone;
  FFindBar.ParentBackground := False;
  FFindBar.Color := clBtnFace;
  FFindBar.Visible := False;
  FFindBar.Top := pnlToolbar.Top + pnlToolbar.Height;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FFindBar;
  Lbl.SetBounds(14, 9, 30, 17);
  Lbl.Caption := 'Find';

  FFindEdit := TEdit.Create(Self);
  FFindEdit.Parent := FFindBar;
  FFindEdit.SetBounds(48, 5, 240, 24);
  FFindEdit.OnKeyDown := FindEditKeyDown;
  FFindEdit.OnChange := FindEditChange;
  FFindEdit.TextHint := 'Text to find (Enter = next)';

  AddButton('Previous', 296, 70, FindPrevClick);
  AddButton('Next', 370, 56, FindNextClick);

  FFindCase := TCheckBox.Create(Self);
  FFindCase.Parent := FFindBar;
  FFindCase.SetBounds(438, 8, 100, 19);
  FFindCase.Caption := 'Match case';
  FFindCase.OnClick := FindEditChange;

  FFindCounter := TLabel.Create(Self);
  FFindCounter.Parent := FFindBar;
  FFindCounter.SetBounds(548, 9, 150, 17);
  FFindCounter.Caption := '';

  AddButton('Close', 706, 56, FindCloseClick);
end;

procedure TfrmPreview.ShowFindBar;
begin
  if not FFindBar.Visible then
  begin
    FFindBar.Visible := True;
    ApplyPendingFit;
  end;
  FFindEdit.SetFocus;
  FFindEdit.SelectAll;
end;

procedure TfrmPreview.HideFindBar;
begin
  ClearFind;
  FFindBar.Visible := False;
  ApplyPendingFit;
end;

procedure TfrmPreview.ClearFind;
begin
  FMatches := nil;
  FMatchIndex := -1;
  FMatchTruncated := False;
  FSearchedText := '';
  if Assigned(Preview) then
    Preview.ClearHighlights;
  if Assigned(FFindCounter) then
    FFindCounter.Caption := '';
end;

procedure TfrmPreview.RunFind;
var
  H: TArray<TPreviewHighlight>;
  I: Integer;
begin
  FSearchedText := FFindEdit.Text;
  FSearchedCase := FFindCase.Checked;
  FMatches := FindInDocument(FExportDocument, FSearchedText, FSearchedCase,
    FIND_MAX_MATCHES, FMatchTruncated);
  SetLength(H, Length(FMatches));
  for I := 0 to High(FMatches) do
  begin
    H[I].PageIndex := FMatches[I].PageIndex;
    H[I].Bounds := FMatches[I].Bounds;
  end;
  Preview.SetHighlights(H, -1);
  FMatchIndex := -1;
end;

procedure TfrmPreview.GoToMatch(AIndex: Integer);
var
  H: TArray<TPreviewHighlight>;
  I: Integer;
begin
  FMatchIndex := AIndex;
  FFindCounter.Caption := FindCounterText(FMatchIndex, Length(FMatches),
    FMatchTruncated);
  if (AIndex < 0) or (AIndex >= Length(FMatches)) then
  begin
    Preview.ClearHighlights;
    Exit;
  end;
  SetLength(H, Length(FMatches));
  for I := 0 to High(FMatches) do
  begin
    H[I].PageIndex := FMatches[I].PageIndex;
    H[I].Bounds := FMatches[I].Bounds;
  end;
  Preview.SetHighlights(H, AIndex);
  if Preview.CurrentPage <> FMatches[AIndex].PageIndex then
    Preview.PageIndex := FMatches[AIndex].PageIndex;
  Preview.ScrollToPageRect(FMatches[AIndex].Bounds);
end;

procedure TfrmPreview.FindStep(AForward: Boolean);
begin
  if (FFindEdit.Text <> FSearchedText) or (FFindCase.Checked <> FSearchedCase) or
     (FSearchedText = '') then
    RunFind;
  if Length(FMatches) = 0 then
  begin
    FFindCounter.Caption := FindCounterText(-1, 0, False);
    Exit;
  end;
  GoToMatch(StepMatchIndex(FMatchIndex, Length(FMatches), AForward));
end;

procedure TfrmPreview.FindEditKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    FindStep(not (ssShift in Shift));
  end;
end;

procedure TfrmPreview.FindEditChange(Sender: TObject);
begin
  // Results belong to the text that was searched; drop them until the next search.
  if (FFindEdit.Text <> FSearchedText) or (FFindCase.Checked <> FSearchedCase) then
    ClearFind;
end;

procedure TfrmPreview.FindNextClick(Sender: TObject);
begin
  FindStep(True);
end;

procedure TfrmPreview.FindPrevClick(Sender: TObject);
begin
  FindStep(False);
end;

procedure TfrmPreview.FindCloseClick(Sender: TObject);
begin
  HideFindBar;
end;

procedure TfrmPreview.CMDialogKey(var Message: TCMDialogKey);
begin
  if (Message.CharCode = VK_ESCAPE) and Assigned(FFindBar) and
     FFindBar.Visible then
  begin
    HideFindBar;
    Message.Result := 1;
    Exit;
  end;
  inherited;
end;

{ =========================================================================== }
{  Margin-guide switch (drawn, since VCL has no toggle-switch control)         }
{ =========================================================================== }

procedure TfrmPreview.pnlMarginsSwitchClick(Sender: TObject);
begin
  Preview.ShowMarginOverlay := not Preview.ShowMarginOverlay;
  PaintMarginsSwitch;
end;

procedure TfrmPreview.PaintMarginsSwitch;
var
  C   : TCanvas;
  R   : TRect;
  Fill: TColor;
  KnobSize, KnobL, KnobT: Integer;
begin
  C := pnlMarginsSwitch.Canvas;
  R := pnlMarginsSwitch.ClientRect;
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then
    Exit;

  // TPaintBox does not paint a background of its own.
  C.Brush.Style := bsSolid;
  C.Brush.Color := CHROME_TOOLBAR;
  C.FillRect(R);

  if Preview.ShowMarginOverlay then
    Fill := ACCENT_BLUE
  else
    Fill := SWITCH_OFF;

  // Pill
  C.Brush.Style := bsSolid;
  C.Brush.Color := Fill;
  C.Pen.Color   := Fill;
  C.RoundRect(R.Left, R.Top, R.Right, R.Bottom,
    R.Bottom - R.Top, R.Bottom - R.Top);

  // Knob
  KnobSize := (R.Bottom - R.Top) - 6;
  KnobT    := R.Top + 3;
  if Preview.ShowMarginOverlay then
    KnobL := R.Right - 3 - KnobSize
  else
    KnobL := R.Left + 3;

  C.Brush.Color := clWhite;
  C.Pen.Color   := clWhite;
  C.Ellipse(KnobL, KnobT, KnobL + KnobSize, KnobT + KnobSize);
end;

procedure TfrmPreview.pnlMarginsSwitchPaint(Sender: TObject);
begin
  PaintMarginsSwitch;
end;

end.
