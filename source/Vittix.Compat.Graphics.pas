unit Vittix.Compat.Graphics;

{
  Free Pascal only: VCL graphic classes the LCL does not have.

  .vrt files name the class of an embedded picture, so TPngImage must exist
  under its Delphi name. TMetafile keeps the file bytes it was loaded from and
  writes the same bytes back. Recording a metafile from a canvas is not
  supported yet; the engine needs it in Phase 3 of docs/lazarus-port-plan.md.
}

interface

uses
  Classes, SysUtils, Types, Windows, Graphics;

type
  TPngImage = class(TPortableNetworkGraphic);

  TMetafile = class(TGraphic)
  private
    FBytes: TBytes;
    FHandle: HENHMETAFILE;
    { Size in 0.01 mm, and the units per inch of a WMF (0 for an EMF). }
    FMMWidth, FMMHeight, FInch: Integer;
    procedure SetBytes(const ABytes: TBytes);
    procedure LoadEmf;
    procedure LoadWmf;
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
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    procedure Clear; override;
    procedure LoadFromStream(AStream: TStream); override;
    procedure SaveToStream(AStream: TStream); override;
    class function GetFileExtensions: AnsiString; override;
    class function IsStreamFormatSupported(AStream: TStream): Boolean; override;
    property Handle: HENHMETAFILE read FHandle;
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

{ TMetafile }

destructor TMetafile.Destroy;
begin
  if FHandle <> 0 then
    DeleteEnhMetaFile(FHandle);
  inherited;
end;

procedure TMetafile.Clear;
begin
  if FHandle <> 0 then
    DeleteEnhMetaFile(FHandle);
  FHandle := 0;
  FBytes := nil;
  FMMWidth := 0;
  FMMHeight := 0;
  FInch := 0;
end;

procedure TMetafile.LoadEmf;
var
  Header: TEnhMetaHeader;
begin
  // Drop anything after the metafile itself, as Delphi does.
  Header := PEnhMetaHeader(@FBytes[0])^;
  if (Header.nBytes < SizeOf(Header)) or
     (Header.nBytes > Cardinal(Length(FBytes))) then
    raise EInvalidGraphic.Create('Metafile is not valid');
  SetLength(FBytes, Header.nBytes);
  FHandle := SetEnhMetaFileBits(Length(FBytes), FBytes[0]);
  if FHandle = 0 then
    raise EInvalidGraphic.Create('Metafile is not valid');
  GetEnhMetaFileHeader(FHandle, SizeOf(Header), @Header);
  FMMWidth := Header.rclFrame.Right - Header.rclFrame.Left;
  FMMHeight := Header.rclFrame.Bottom - Header.rclFrame.Top;
end;

procedure TMetafile.LoadWmf;
var
  Header: TWmfHeader;
  Picture: TMetaFilePict;
  Inch: Integer;
begin
  Move(FBytes[0], Header, SizeOf(Header));
  Inch := Header.Inch;
  if Inch = 0 then
    Inch := 96;
  FInch := Inch;
  FMMWidth := MulDiv(Header.Right - Header.Left, 2540, Inch);
  FMMHeight := MulDiv(Header.Bottom - Header.Top, 2540, Inch);
  Picture.mm := MM_ANISOTROPIC;
  Picture.xExt := FMMWidth;
  Picture.yExt := FMMHeight;
  Picture.hMF := 0;
  FHandle := SetWinMetaFileBits(Length(FBytes) - WmfHeaderSize,
    FBytes[WmfHeaderSize], 0, Picture);
  if FHandle = 0 then
    raise EInvalidGraphic.Create('Metafile is not valid');
end;

procedure TMetafile.SetBytes(const ABytes: TBytes);
begin
  Clear;
  if Length(ABytes) > 0 then
  begin
    FBytes := ABytes;
    try
      if (Length(ABytes) >= SizeOf(TEnhMetaHeader)) and
         (PEnhMetaHeader(@ABytes[0])^.dSignature = EmfSignature) then
        LoadEmf
      else if (Length(ABytes) > WmfHeaderSize) and
              (PCardinal(@ABytes[0])^ = WmfKey) then
        LoadWmf
      else
        raise EInvalidGraphic.Create('Metafile is not valid');
    except
      Clear;
      raise;
    end;
  end;
  Changed(Self);
end;

procedure TMetafile.Assign(ASource: TPersistent);
begin
  if ASource = nil then
    SetBytes(nil)
  else if ASource is TMetafile then
    SetBytes(TMetafile(ASource).FBytes)
  else
    inherited Assign(ASource);
end;

procedure TMetafile.LoadFromStream(AStream: TStream);
begin
  SetBytes(ReadRest(AStream));
end;

procedure TMetafile.SaveToStream(AStream: TStream);
begin
  if Length(FBytes) > 0 then
    AStream.WriteBuffer(FBytes[0], Length(FBytes));
end;

procedure TMetafile.Draw(ACanvas: TCanvas; const ARect: TRect);
var
  R: TRect;
begin
  if FHandle = 0 then
    Exit;
  // GDI includes the right and bottom edges of a metafile's rectangle.
  R := Types.Rect(ARect.Left, ARect.Top, ARect.Right - 1, ARect.Bottom - 1);
  PlayEnhMetaFile(ACanvas.Handle, FHandle, R);
end;

function TMetafile.GetEmpty: Boolean;
begin
  Result := FHandle = 0;
end;

{ Not ScreenInfo: that holds 72 until the LCL application is initialized. }
function ScreenDPI: Integer;
var
  DC: HDC;
begin
  DC := GetDC(0);
  try
    Result := GetDeviceCaps(DC, LOGPIXELSY);
  finally
    ReleaseDC(0, DC);
  end;
end;

function PixelSize(AHandle: HENHMETAFILE; AMM, AInch: Integer;
  AVertical: Boolean): Integer;
var
  Header: TEnhMetaHeader;
begin
  if AHandle = 0 then
    Exit(0);
  if AInch <> 0 then
    Exit(MulDiv(AMM, ScreenDPI, 2540));
  GetEnhMetaFileHeader(AHandle, SizeOf(Header), @Header);
  if AVertical then
    Result := MulDiv(AMM, Header.szlDevice.cy, Header.szlMillimeters.cy * 100)
  else
    Result := MulDiv(AMM, Header.szlDevice.cx, Header.szlMillimeters.cx * 100);
end;

function TMetafile.GetWidth: Integer;
begin
  Result := PixelSize(FHandle, FMMWidth, FInch, False);
end;

function TMetafile.GetHeight: Integer;
begin
  Result := PixelSize(FHandle, FMMHeight, FInch, True);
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
  raise EInvalidGraphicOperation.Create('Metafile size is read-only');
end;

procedure TMetafile.SetHeight(AValue: Integer);
begin
  raise EInvalidGraphicOperation.Create('Metafile size is read-only');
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

initialization
  TPicture.RegisterFileFormat('emf', 'Enhanced Metafile', TMetafile);
  TPicture.RegisterFileFormat('wmf', 'Windows Metafile', TMetafile);

finalization
  TPicture.UnregisterGraphicClass(TMetafile);

end.
