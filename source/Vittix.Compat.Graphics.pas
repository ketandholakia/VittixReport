unit Vittix.Compat.Graphics;

{
  Free Pascal only: VCL graphic classes the LCL does not have.

  .vrt files name the class of an embedded picture, so TPngImage must exist
  under its Delphi name. TMetafile and TMetafileCanvas follow the VCL: copies
  share one GDI metafile, and a page is recorded by drawing on the canvas.
}

interface

uses
  Classes, SysUtils, Types, Windows, Graphics;

type
  TPngImage = class(TPortableNetworkGraphic);

  { A GDI metafile that every copy of a TMetafile shares. }
  TMetafileImage = class(TInterfacedObject)
  public
    Handle: HENHMETAFILE;
    { A WMF is written back as it was read; empty for an EMF. }
    WmfBytes: TBytes;
    { Size in 0.01 mm, and the units per inch of a WMF (0 for an EMF). }
    MMWidth, MMHeight, Inch: Integer;
    destructor Destroy; override;
  end;

  TMetafile = class(TGraphic)
  private
    FImageRef: IInterface;
    FImage: TMetafileImage; // the object behind FImageRef
    { Pixel size asked for before anything is recorded. }
    FNewWidth, FNewHeight: Integer;
    procedure NewImage;
    procedure LoadEmf(const ABytes: TBytes);
    procedure LoadWmf(const ABytes: TBytes);
    procedure LoadBytes(const ABytes: TBytes);
    function GetHandle: HENHMETAFILE;
    procedure SetHandle(AValue: HENHMETAFILE);
    procedure SetEnhanced(AValue: Boolean);
    function GetMMHeight: Integer;
    function GetMMWidth: Integer;
  protected
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
    function GetEmpty: Boolean; override;
    function GetHeight: Integer; override;
    function GetTransparent: Boolean; override;
    function GetWidth: Integer; override;
    procedure SetHeight(AValue: Integer); override;
    procedure SetTransparent(AValue: Boolean); override;
    procedure SetWidth(AValue: Integer); override;
  public
    procedure Assign(ASource: TPersistent); override;
    procedure Clear; override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
    class function GetFileExtensions: AnsiString; override;
    class function IsStreamFormatSupported(AStream: TStream): Boolean; override;
    { A WMF here is held as an EMF, so this has no effect. }
    property Enhanced: Boolean write SetEnhanced;
    { Takes ownership of the handle that is set. }
    property Handle: HENHMETAFILE read GetHandle write SetHandle;
    property MMWidth: Integer read GetMMWidth;
    property MMHeight: Integer read GetMMHeight;
  end;

  { Records into the metafile, which receives the result when this is freed. }
  TMetafileCanvas = class(TCanvas)
  private
    FMetafile: TMetafile;
    FPenHandle: HPEN;
  protected
    { The LCL makes a pen of width 1 one device pixel wide at every scale, a
      hairline on a printer. This makes the same pens as the VCL. }
    procedure CreatePen; override;
  public
    constructor Create(AMetafile: TMetafile; AReferenceDevice: HDC);
    destructor Destroy; override;
  end;

  { These two write back the bytes they were loaded from. The LCL re-encodes
    icons with uninitialized mask bytes, so every save would differ, and GIFs
    with their first frame only. }
  TStoredIcon = class(TIcon)
  private
    FBytes: TBytes;
  public
    procedure Assign(ASource: TPersistent); override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
  end;

  TStoredGif = class(TGIFImage)
  private
    FBytes: TBytes;
  public
    procedure Assign(ASource: TPersistent); override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
  end;

  TTextFormats = (tfBottom, tfCalcRect, tfCenter, tfEditControl, tfEndEllipsis,
    tfPathEllipsis, tfExpandTabs, tfExternalLeading, tfLeft, tfModifyString,
    tfNoClip, tfNoPrefix, tfRight, tfRtlReading, tfSingleLine, tfTop,
    tfVerticalCenter, tfWordBreak);
  TTextFormat = set of TTextFormats;

  TCanvasHelper = class helper for TCanvas
    { The VCL overload. tfModifyString is not supported. }
    procedure TextRect(var ARect: TRect; var AText: string;
      AFormat: TTextFormat); overload;
  end;

{ The class name Delphi uses for the same kind of picture. }
function DelphiGraphicClassName(AGraphic: TGraphic): string;

{ The class for a name stored in a report file; nil when unknown. }
function FindGraphicClass(const AName: string): TGraphicClass;

{ Detects the format from the content, for files with a wrong extension. }
procedure LoadPictureByContent(APicture: TPicture; const AFileName: string);

implementation

uses
  Vittix.Compat.Windows;

const
  TextFlags: array[TTextFormats] of Cardinal = (DT_BOTTOM, DT_CALCRECT,
    DT_CENTER, DT_EDITCONTROL, DT_END_ELLIPSIS, DT_PATH_ELLIPSIS, DT_EXPANDTABS,
    DT_EXTERNALLEADING, DT_LEFT, 0, DT_NOCLIP, DT_NOPREFIX, DT_RIGHT,
    DT_RTLREADING, DT_SINGLELINE, DT_TOP, DT_VCENTER, DT_WORDBREAK);
  EmfSignature = $464D4520; // ' EMF'
  WmfKey = $9AC6CDD7;       // placeable WMF
  WmfHeaderSize = 22;

type
  TWmfHeader = packed record
    Key: Cardinal;
    Handle: Word;
    Left, Top, Right, Bottom: SmallInt;
    Inch: Word;
    Reserved: Cardinal;
    CheckSum: Word;
  end;

function DelphiGraphicClassName(AGraphic: TGraphic): string;
begin
  if AGraphic is TPortableNetworkGraphic then
    Result := 'TPngImage'
  else if AGraphic is TJPEGImage then
    Result := 'TJPEGImage' // the LCL spells it TJpegImage
  else if AGraphic is TGIFImage then
    Result := 'TGIFImage'
  else if AGraphic is TIcon then
    Result := 'TIcon'
  else
    Result := string(AGraphic.ClassName);
end;

function FindGraphicClass(const AName: string): TGraphicClass;
const
  Classes: array[0..5] of TGraphicClass = (TPngImage, TJPEGImage, TStoredGif,
    Graphics.TBitmap, TMetafile, TStoredIcon);
  Names: array[0..5] of string = ('TPngImage', 'TJPEGImage', 'TGIFImage',
    'TBitmap', 'TMetafile', 'TIcon');
var
  I: Integer;
begin
  for I := 0 to High(Names) do
    if UnicodeSameText(AName, Names[I]) then
      Exit(Classes[I]);
  Result := nil;
end;

function ReadRest(AStream: TStream): TBytes;
begin
  SetLength(Result, AStream.Size - AStream.Position);
  if Length(Result) > 0 then
    AStream.ReadBuffer(Result[0], Length(Result));
end;

procedure LoadPictureByContent(APicture: TPicture; const AFileName: string);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    APicture.LoadFromStream(Stream);
  finally
    Stream.Free;
  end;
end;

{ TCanvasHelper }

procedure TCanvasHelper.TextRect(var ARect: TRect; var AText: string;
  AFormat: TTextFormat);
var
  F: TTextFormats;
  Flags: Cardinal;
begin
  Flags := 0;
  for F in AFormat do
    Flags := Flags or TextFlags[F];
  DrawText(Handle, PChar(AText), Length(AText), ARect, Flags);
end;

{ TStoredIcon }

procedure TStoredIcon.Assign(ASource: TPersistent);
begin
  inherited;
  if ASource is TStoredIcon then
    FBytes := TStoredIcon(ASource).FBytes
  else
    FBytes := nil;
end;

procedure TStoredIcon.LoadFromStream(AStream: TStream);
var
  Copied: TBytesStream;
begin
  FBytes := ReadRest(AStream);
  Copied := TBytesStream.Create(FBytes);
  try
    inherited LoadFromStream(Copied);
  finally
    Copied.Free;
  end;
end;

procedure TStoredIcon.SaveToStream(AStream: TStream);
begin
  if Length(FBytes) > 0 then
    AStream.WriteBuffer(FBytes[0], Length(FBytes))
  else
    inherited;
end;

{ TStoredGif }

procedure TStoredGif.Assign(ASource: TPersistent);
begin
  inherited;
  if ASource is TStoredGif then
    FBytes := TStoredGif(ASource).FBytes
  else
    FBytes := nil;
end;

procedure TStoredGif.LoadFromStream(AStream: TStream);
var
  Copied: TBytesStream;
begin
  FBytes := ReadRest(AStream);
  Copied := TBytesStream.Create(FBytes);
  try
    inherited LoadFromStream(Copied);
  finally
    Copied.Free;
  end;
end;

procedure TStoredGif.SaveToStream(AStream: TStream);
begin
  if Length(FBytes) > 0 then
    AStream.WriteBuffer(FBytes[0], Length(FBytes))
  else
    inherited;
end;

{ TMetafileImage }

destructor TMetafileImage.Destroy;
begin
  if Handle <> 0 then
    DeleteEnhMetaFile(Handle);
  inherited;
end;

{ TMetafile }

procedure TMetafile.NewImage;
begin
  FImage := TMetafileImage.Create;
  FImageRef := FImage;
  FNewWidth := 0;
  FNewHeight := 0;
end;

procedure TMetafile.Clear;
begin
  FImage := nil;
  FImageRef := nil;
  FNewWidth := 0;
  FNewHeight := 0;
end;

procedure TMetafile.SetHandle(AValue: HENHMETAFILE);
var
  Header: TEnhMetaHeader;
begin
  if AValue = 0 then
    Clear
  else
  begin
    if GetEnhMetaFileHeader(AValue, SizeOf(Header), @Header) = 0 then
      raise EInvalidGraphic.Create('Metafile is not valid');
    NewImage;
    FImage.Handle := AValue;
    FImage.MMWidth := Header.rclFrame.Right - Header.rclFrame.Left;
    FImage.MMHeight := Header.rclFrame.Bottom - Header.rclFrame.Top;
  end;
  Changed(Self);
end;

procedure TMetafile.LoadEmf(const ABytes: TBytes);
var
  Size: Cardinal;
  NewHandle: HENHMETAFILE;
begin
  // Drop anything after the metafile itself, as Delphi does.
  Size := PEnhMetaHeader(@ABytes[0])^.nBytes;
  NewHandle := 0;
  if (Size >= SizeOf(TEnhMetaHeader)) and (Size <= Cardinal(Length(ABytes))) then
    NewHandle := SetEnhMetaFileBits(Size, ABytes[0]);
  if NewHandle = 0 then
    raise EInvalidGraphic.Create('Metafile is not valid');
  SetHandle(NewHandle);
end;

procedure TMetafile.LoadWmf(const ABytes: TBytes);
var
  Header: TWmfHeader;
  Picture: TMetaFilePict;
begin
  Move(ABytes[0], Header, SizeOf(Header));
  NewImage;
  FImage.WmfBytes := ABytes;
  FImage.Inch := Header.Inch;
  if FImage.Inch = 0 then
    FImage.Inch := 96;
  FImage.MMWidth := MulDiv(Header.Right - Header.Left, 2540, FImage.Inch);
  FImage.MMHeight := MulDiv(Header.Bottom - Header.Top, 2540, FImage.Inch);
  Picture.mm := MM_ANISOTROPIC;
  Picture.xExt := FImage.MMWidth;
  Picture.yExt := FImage.MMHeight;
  Picture.hMF := 0;
  FImage.Handle := SetWinMetaFileBits(Length(ABytes) - WmfHeaderSize,
    ABytes[WmfHeaderSize], 0, Picture);
  if FImage.Handle = 0 then
    raise EInvalidGraphic.Create('Metafile is not valid');
  Changed(Self);
end;

procedure TMetafile.LoadBytes(const ABytes: TBytes);
begin
  Clear;
  if Length(ABytes) = 0 then
    Changed(Self)
  else
    try
      if (Length(ABytes) >= SizeOf(TEnhMetaHeader)) and
         (PEnhMetaHeader(@ABytes[0])^.dSignature = EmfSignature) then
        LoadEmf(ABytes)
      else if (Length(ABytes) > WmfHeaderSize) and
              (PCardinal(@ABytes[0])^ = WmfKey) then
        LoadWmf(ABytes)
      else
        raise EInvalidGraphic.Create('Metafile is not valid');
    except
      Clear;
      raise;
    end;
end;

procedure TMetafile.Assign(ASource: TPersistent);
begin
  if ASource = nil then
  begin
    Clear;
    Changed(Self);
  end
  else if ASource is TMetafile then
  begin
    FImageRef := TMetafile(ASource).FImageRef;
    FImage := TMetafile(ASource).FImage;
    FNewWidth := TMetafile(ASource).FNewWidth;
    FNewHeight := TMetafile(ASource).FNewHeight;
    Changed(Self);
  end
  else
    inherited Assign(ASource);
end;

procedure TMetafile.LoadFromStream(AStream: TStream);
begin
  LoadBytes(ReadRest(AStream));
end;

procedure TMetafile.SaveToStream(AStream: TStream);
var
  Bytes: TBytes;
begin
  if Handle = 0 then
    Exit;
  Bytes := FImage.WmfBytes;
  if Length(Bytes) = 0 then
  begin
    SetLength(Bytes, GetEnhMetaFileBits(Handle, 0, nil));
    if (Length(Bytes) = 0) or
       (GetEnhMetaFileBits(Handle, Length(Bytes), @Bytes[0]) = 0) then
      RaiseLastOSError;
  end;
  AStream.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure TMetafile.Draw(ACanvas: TCanvas; const ARect: TRect);
var
  R: TRect;
begin
  if Handle = 0 then
    Exit;
  // GDI includes the right and bottom edges of a metafile's rectangle.
  R := Types.Rect(ARect.Left, ARect.Top, ARect.Right - 1, ARect.Bottom - 1);
  PlayEnhMetaFile(ACanvas.Handle, Handle, R);
end;

function TMetafile.GetHandle: HENHMETAFILE;
begin
  if FImage = nil then
    Result := 0
  else
    Result := FImage.Handle;
end;

procedure TMetafile.SetEnhanced(AValue: Boolean);
begin
  // Always enhanced.
end;

function TMetafile.GetMMWidth: Integer;
begin
  if FImage = nil then
    Result := 0
  else
    Result := FImage.MMWidth;
end;

function TMetafile.GetMMHeight: Integer;
begin
  if FImage = nil then
    Result := 0
  else
    Result := FImage.MMHeight;
end;

function TMetafile.GetEmpty: Boolean;
begin
  Result := Handle = 0;
end;

{ Not ScreenInfo: that holds 72 until the LCL application is initialized. }
function ScreenDPI(AIndex: Integer): Integer;
var
  DC: HDC;
begin
  DC := GetDC(0);
  try
    Result := GetDeviceCaps(DC, AIndex);
  finally
    ReleaseDC(0, DC);
  end;
end;

function TMetafile.GetWidth: Integer;
var
  Header: TEnhMetaHeader;
begin
  if Handle = 0 then
    Exit(FNewWidth);
  if FImage.Inch <> 0 then
    Exit(MulDiv(MMWidth, ScreenDPI(LOGPIXELSY), 2540));
  GetEnhMetaFileHeader(Handle, SizeOf(Header), @Header);
  Result := MulDiv(MMWidth, Header.szlDevice.cx, Header.szlMillimeters.cx * 100);
end;

function TMetafile.GetHeight: Integer;
var
  Header: TEnhMetaHeader;
begin
  if Handle = 0 then
    Exit(FNewHeight);
  if FImage.Inch <> 0 then
    Exit(MulDiv(MMHeight, ScreenDPI(LOGPIXELSY), 2540));
  GetEnhMetaFileHeader(Handle, SizeOf(Header), @Header);
  Result := MulDiv(MMHeight, Header.szlDevice.cy, Header.szlMillimeters.cy * 100);
end;

function TMetafile.GetTransparent: Boolean;
begin
  Result := True;
end;

procedure TMetafile.SetTransparent(AValue: Boolean);
begin
  // A metafile is always transparent.
end;

procedure TMetafile.SetWidth(AValue: Integer);
begin
  if Handle <> 0 then
    raise EInvalidGraphicOperation.Create('A recorded metafile has a fixed size');
  FNewWidth := AValue;
end;

procedure TMetafile.SetHeight(AValue: Integer);
begin
  if Handle <> 0 then
    raise EInvalidGraphicOperation.Create('A recorded metafile has a fixed size');
  FNewHeight := AValue;
end;

class function TMetafile.GetFileExtensions: AnsiString;
begin
  Result := 'emf;wmf';
end;

class function TMetafile.IsStreamFormatSupported(AStream: TStream): Boolean;
var
  Start: Int64;
  Header: TEnhMetaHeader;
  Count: Integer;
begin
  Start := AStream.Position;
  try
    FillChar(Header, SizeOf(Header), 0);
    Count := AStream.Read(Header, SizeOf(Header));
    Result := ((Count = SizeOf(Header)) and (Header.dSignature = EmfSignature))
      or ((Count >= WmfHeaderSize) and (PCardinal(@Header)^ = WmfKey));
  finally
    AStream.Position := Start;
  end;
end;

{ TMetafileCanvas }

constructor TMetafileCanvas.Create(AMetafile: TMetafile; AReferenceDevice: HDC);
var
  RefDC, DC: HDC;
  Frame: TRect;

  function FrameSize(AMM, APixels, ASizeIndex, AResIndex: Integer): Integer;
  begin
    Result := AMM;
    if Result = 0 then
      Result := GetDeviceCaps(RefDC, ASizeIndex) * 100;
    if (AMM = 0) and (APixels <> 0) then
      Result := MulDiv(APixels, Result, GetDeviceCaps(RefDC, AResIndex));
  end;

begin
  inherited Create;
  FMetafile := AMetafile;
  RefDC := AReferenceDevice;
  if RefDC = 0 then
    RefDC := GetDC(0);
  try
    Frame := Types.Rect(0, 0,
      FrameSize(AMetafile.MMWidth, AMetafile.Width, HORZSIZE, HORZRES),
      FrameSize(AMetafile.MMHeight, AMetafile.Height, VERTSIZE, VERTRES));
    DC := CreateEnhMetaFileW(RefDC, nil, @Frame, nil);
    if DC = 0 then
      RaiseLastOSError;
    Handle := DC;
  finally
    if AReferenceDevice = 0 then
      ReleaseDC(0, RefDC);
  end;
end;

procedure TMetafileCanvas.CreatePen;
const
  Styles: array[TPenStyle] of Integer = (PS_SOLID, PS_DASH, PS_DOT, PS_DASHDOT,
    PS_DASHDOTDOT, PS_INSIDEFRAME, PS_SOLID, PS_NULL);
var
  NewPen: HPEN;
begin
  inherited CreatePen; // also sets the position and the drawing mode
  NewPen := Windows.CreatePen(Styles[Pen.Style], Pen.Width, ColorToRGB(Pen.Color));
  if NewPen = 0 then
    RaiseLastOSError;
  SelectObject(Handle, NewPen);
  if FPenHandle <> 0 then
    DeleteObject(FPenHandle);
  FPenHandle := NewPen;
end;

destructor TMetafileCanvas.Destroy;
var
  DC: HDC;
begin
  if HandleAllocated then
  begin
    DC := Handle;
    Handle := 0; // deselects the font, pen and brush first
    FMetafile.Handle := CloseEnhMetaFile(DC);
  end;
  if FPenHandle <> 0 then
    DeleteObject(FPenHandle);
  inherited;
end;

initialization
  // Programs without an initialized Application (services, console tools) would
  // otherwise get fonts sized for 72 DPI.
  ScreenInfo.PixelsPerInchX := ScreenDPI(LOGPIXELSX);
  ScreenInfo.PixelsPerInchY := ScreenDPI(LOGPIXELSY);
  TPicture.RegisterFileFormat('emf', 'Enhanced Metafile', TMetafile);
  TPicture.RegisterFileFormat('wmf', 'Windows Metafile', TMetafile);

finalization
  TPicture.UnregisterGraphicClass(TMetafile);

end.
