unit Vittix.Report.Export.Commands;

interface

uses
  Classes,
  Generics.Collections,
  SysUtils,
  System.IOUtils,
  Types,
  Graphics
{$IFDEF FPC}
  , Vittix.Compat
{$ENDIF};

type
  TReportExportCommandKind = (
    eckText,
    eckLine,
    eckRectangle,
    eckFillRectangle,
    eckImage,
    eckEllipse
  );

  { Which kind of band produced a command. Set by the engine, so exporters
    can treat repeated page and column headers differently. }
  TReportExportBandRole = (ebrBody, ebrPageHeader, ebrColumnHeader,
    ebrPageFooter, ebrOverlay);

  TReportExportCommand = class
  private
    FKind: TReportExportCommandKind;
  protected
    constructor Create(AKind: TReportExportCommandKind);
  public
    property Kind: TReportExportCommandKind read FKind;
  public
    BandRole: TReportExportBandRole;
    { Column layout: the column the command was printed in, counted from 1,
      and how far right of the first column that is. Both 0 for content that
      spans the page, and in reports with one column. }
    ColumnIndex: Integer;
    ColumnOffset: Integer;
  end;

  TReportExportTextRun = record
    Text: string;
    FontName: string;
    FontSize: Integer;
    FontStyle: TFontStyles;
    FontColor: TColor;
    IsBreak: Boolean;
  end;

  TReportExportTextCommand = class(TReportExportCommand)
  public
    Bounds: TRect;
    Text: string;
    FontName: string;
    FontSize: Integer;
    FontStyle: TFontStyles;
    FontColor: TColor;
    HAlign: TAlignment;
    VAlign: TVerticalAlignment;
    WordWrap: Boolean;
    Runs: TArray<TReportExportTextRun>;
    /// <summary>Resolved link target; empty = no link. Only the vector PDF
    /// writer uses it.</summary>
    Hyperlink: string;
    constructor Create;
  end;

  TReportExportLineCommand = class(TReportExportCommand)
  public
    X1: Integer;
    Y1: Integer;
    X2: Integer;
    Y2: Integer;
    Color: TColor;
    Width: Integer;
    constructor Create;
  end;

  TReportExportRectangleCommand = class(TReportExportCommand)
  public
    Bounds: TRect;
    BorderColor: TColor;
    BorderWidth: Integer;
    constructor Create;
  end;

  TReportExportFillRectangleCommand = class(TReportExportCommand)
  public
    Bounds: TRect;
    FillColor: TColor;
    constructor Create;
  end;

  { Ellipse shape (stEllipse). A single command carries both fill and border
    state because a GDI Ellipse draws brush and pen together. HasFill is true
    only when the source brush is a solid fill; HasBorder is true only when
    the source pen is visible (non-clear). }
  TReportExportEllipseCommand = class(TReportExportCommand)
  public
    Bounds: TRect;
    BorderColor: TColor;
    BorderWidth: Integer;
    FillColor: TColor;
    HasFill: Boolean;
    HasBorder: Boolean;
    constructor Create;
  end;

  TReportExportImageCommand = class(TReportExportCommand)
  public
    Bounds: TRect;
    { File-path source (vector or raster).  When Length(Bytes) > 0, Bytes is
      the image itself and Source stays empty so no temp file is needed. }
    Source: string;
    { Raw encoded image bytes (PNG/JPEG/GIF/BMP, magic-byte sniffed).
      Exporters must prefer Bytes over Source; this keeps embedded and
      BLOB-sourced images out of %TEMP% entirely. }
    Bytes: TBytes;
    { Lower-case format hint for Bytes without the dot: 'png', 'jpeg',
      'gif', 'bmp'.  Empty = exporters sniff from the magic bytes. }
    SourceFormat: string;
    Stretch: Boolean;
    Center: Boolean;
    Proportional: Boolean;
    constructor Create;
  end;

  TReportExportPage = class
  private
    FCommands: TObjectList<TReportExportCommand>;
    FWidth: Integer;
    FHeight: Integer;
  public
    constructor Create(AWidth, AHeight: Integer);
    destructor Destroy; override;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property Commands: TObjectList<TReportExportCommand> read FCommands;
  end;

  { A navigation entry for the PDF outline (document bookmarks panel). Level is
    1-based (1 = top). PageIndex is zero-based; Y is the position on the page in
    the same top-down page units as the export commands. Exporters other than
    the vector PDF writer ignore bookmarks. }
  TReportExportBookmark = class
  public
    Title: string;
    Level: Integer;
    PageIndex: Integer;
    Y: Integer;
  end;

  TReportExportDocument = class
  private
    FPages: TObjectList<TReportExportPage>;
    FTempFiles: TStringList;
    FBookmarks: TObjectList<TReportExportBookmark>;
  public
    constructor Create;
    destructor Destroy; override;
    function AddPage(AWidth, AHeight: Integer): TReportExportPage;
    function AddBookmark(const ATitle: string; ALevel, APageIndex,
      AY: Integer): TReportExportBookmark;
    { Registers a temporary image file created during export-command capture.
      The document deletes any registered file that still exists when it is
      freed (exporters run before the document is freed at all call sites). }
    procedure AddTempFile(const APath: string);
    property Pages: TObjectList<TReportExportPage> read FPages;
    property Bookmarks: TObjectList<TReportExportBookmark> read FBookmarks;
  end;

  { Crash/failure-safe file output for the non-PDF exporters (R-14). The
    content is produced into a hidden sibling temp file; the destination is
    replaced only after AWrite returned successfully. On any exception the
    temp file is deleted and the previous destination (if any) is untouched.
    PDF keeps its own ReplaceFile/DACL-preserving path
    (TReportVectorPDFExporter.ExportDocumentAtomic). }
  TReportExportFileWriter = class
  public
    class procedure WriteAtomic(const AFileName: string;
      const AWrite: TProc<TStream>); static;
  end;

implementation

uses
{$IFDEF FPC}
  Windows, Vittix.Compat.Windows;
{$ELSE}
  Winapi.Windows;
{$ENDIF}

constructor TReportExportCommand.Create(AKind: TReportExportCommandKind);
begin
  inherited Create;
  FKind := AKind;
end;

constructor TReportExportTextCommand.Create;
begin
  inherited Create(eckText);
  FontName := 'Helvetica';
  FontSize := 10;
  FontStyle := [];
  FontColor := clBlack;
  HAlign := taLeftJustify;
  VAlign := taVerticalCenter;
  WordWrap := False;
end;

constructor TReportExportLineCommand.Create;
begin
  inherited Create(eckLine);
  Color := clBlack;
  Width := 1;
end;

constructor TReportExportRectangleCommand.Create;
begin
  inherited Create(eckRectangle);
  BorderColor := clBlack;
  BorderWidth := 1;
end;

constructor TReportExportFillRectangleCommand.Create;
begin
  inherited Create(eckFillRectangle);
  FillColor := clWhite;
end;

constructor TReportExportEllipseCommand.Create;
begin
  inherited Create(eckEllipse);
  BorderColor := clBlack;
  BorderWidth := 1;
  FillColor := clWhite;
  HasFill := False;
  HasBorder := True;
end;

constructor TReportExportImageCommand.Create;
begin
  inherited Create(eckImage);
  Stretch := True;
  Center := True;
  Proportional := True;
end;

constructor TReportExportPage.Create(AWidth, AHeight: Integer);
begin
  inherited Create;
  FWidth := AWidth;
  FHeight := AHeight;
  FCommands := TObjectList<TReportExportCommand>.Create(True);
end;

destructor TReportExportPage.Destroy;
begin
  FCommands.Free;
  inherited;
end;

constructor TReportExportDocument.Create;
begin
  inherited Create;
  FPages := TObjectList<TReportExportPage>.Create(True);
  FBookmarks := TObjectList<TReportExportBookmark>.Create(True);
end;

destructor TReportExportDocument.Destroy;
var
  F: string;
begin
  // Best-effort deletes: one locked temp file must not abort cleanup and
  // leak the owned lists below (nor escape Free with an exception).
  if Assigned(FTempFiles) then
    for F in FTempFiles do
    begin
      try
        if TFile.Exists(F) then
          TFile.Delete(F);
      except
        // Leave the file behind; the OS temp directory reclaims it.
      end;
    end;
  try
    FTempFiles.Free;
    FBookmarks.Free;
    FPages.Free;
  finally
    inherited Destroy;
  end;
end;

procedure TReportExportDocument.AddTempFile(const APath: string);
begin
  if not Assigned(FTempFiles) then
    FTempFiles := TStringList.Create;
  FTempFiles.Add(APath);
end;

function TReportExportDocument.AddBookmark(const ATitle: string; ALevel,
  APageIndex, AY: Integer): TReportExportBookmark;
begin
  Result := TReportExportBookmark.Create;
  Result.Title := ATitle;
  Result.Level := ALevel;
  Result.PageIndex := APageIndex;
  Result.Y := AY;
  FBookmarks.Add(Result);
end;

function TReportExportDocument.AddPage(AWidth, AHeight: Integer): TReportExportPage;
begin
  Result := TReportExportPage.Create(AWidth, AHeight);
  FPages.Add(Result);
end;

class procedure TReportExportFileWriter.WriteAtomic(const AFileName: string;
  const AWrite: TProc<TStream>);
var
  Dest, Temp: string;
  Fs: TFileStream;
begin
  if Trim(AFileName) = '' then
    raise EArgumentException.Create('AFileName is required');
  if not Assigned(AWrite) then
    raise EArgumentNilException.Create('AWrite');

  Dest := TPath.GetFullPath(AFileName);
  Temp := TPath.Combine(TPath.GetDirectoryName(Dest),
    '.' + TPath.GetFileName(Dest) + '.' + TGUID.NewGuid.ToString + '.tmp');

  // Raises (leaving nothing behind) if the directory is missing/unwritable.
  Fs := TFileStream.Create(Temp, Classes.fmCreate);
  try
    try
      AWrite(Fs);
    finally
      Fs.Free; // close the handle before the swap
    end;
    if TFile.Exists(Dest) then
    begin
      // No backup file; ReplaceFile keeps the destination's ACL/attributes.
      if not ReplaceFile(PChar(Dest), PChar(Temp), nil, 0, nil, nil) then
        RaiseLastOSError;
    end
    else
      TFile.Move(Temp, Dest);
  except
    try
      if TFile.Exists(Temp) then
        TFile.Delete(Temp);
    except
      // Best effort: never mask the original export error.
    end;
    raise;
  end;
end;

end.
