unit Fpc.TestSupport;

{ Free Pascal stand-ins for the Delphi classes and calls that only the shared
  tests use. }

interface

uses
  Windows, SysUtils, Classes, DB, BufDataset, SQLDB, SQLite3Conn, SQLite3Dyn, FmtBcd, Variants, Zipper, Vittix.Compat.XML;

type
  { In-memory dataset with the TClientDataSet calls the tests need. }
  TClientDataSet = class(TBufDataset)
  public
    procedure EmptyDataSet;
  end;

  { Creates the SQLite databases the tests read. }
  TFDConnection = class(TComponent)
  private
    FSql: TSQLite3Connection;
    FParams: TStringList;
    procedure SetConnected(AValue: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ExecSQL(const ASql: string);
    property Params: TStringList read FParams;
    property Connected: Boolean write SetConnected;
  end;

  TSqlConnectionHelper = class helper for TSQLConnection
    procedure ExecSQL(const ASql: string);
  end;

  TZipMode = (zmClosed, zmRead);

  { Reads zip packages. (Vittix.Compat.Zip has the writing part.) }
  TZipFile = class
  private
    FNames: TStringList;
    FParts: array of TBytes;
    procedure NewStream(Sender: TObject; var AStream: TStream;
      AItem: TFullZipFileEntry);
    procedure StreamDone(Sender: TObject; var AStream: TStream;
      AItem: TFullZipFileEntry);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Open(const AFileName: string; AMode: TZipMode);
    procedure Close;
    function IndexOf(const AName: string): Integer;
    procedure Read(const AName: string; out ABytes: TBytes);
  end;

  THashMD5 = class
  public
    class function GetHashString(const AText: string): string; static;
    class function GetHashStringFromFile(const AFileName: string): string; static;
  end;

  { MD5 here too: the tests only compare two results with each other. }
  THashSHA2 = class(THashMD5);

  TMatch = record
    Groups: array of record
      Value: string;
    end;
  end;

  TRegEx = class
  public
    class function Matches(const AText, APattern: string): TArray<TMatch>; static;
  end;

  TStopwatch = record
  private
    FStart, FStop: QWord;
    function GetElapsedMilliseconds: Int64;
  public
    class function StartNew: TStopwatch; static;
    procedure Stop;
    property ElapsedMilliseconds: Int64 read GetElapsedMilliseconds;
  end;

{ The RTL versions of these return 8-bit strings. }
function JoinStrings(const ASeparator: string; AStrings: TStrings): string;
function FindFiles(const AFolder: string; const AMask: string = '*'): TArray<string>;
function SplitString(const AText, ADelimiters: string): TArray<string>;

function FileByteCount(const AFileName: string): Int64;

procedure SetFolderTime(const AFolder: string; ATime: TDateTime);

{ varUString for every kind of string; FPC makes other kinds than Delphi. }
function DelphiVarType(const AValue: Variant): Integer;

{ FPC's version finds 0.5 and 0.50 different. }
function BcdCompare(const ALeft, ARight: TBcd): Integer;

procedure ZDecompress(const AData: TBytes; out ABytes: TBytes);

{ Raises on malformed XML. }
function ParseXMLText(const AXml: string): IXMLDocument;

function SetNamedSecurityInfo(AName: PWideChar; AType: Integer; AInfo: DWORD;
  AOwner, AGroup: PSID; ADacl, ASacl: PACL): DWORD; stdcall;
  external 'advapi32' name 'SetNamedSecurityInfoW';
function GetSecurityDescriptorDacl(ADescriptor: PSECURITY_DESCRIPTOR;
  var APresent: LongBool; var ADacl: PACL; var ADefaulted: LongBool): LongBool;
  stdcall; external 'advapi32' name 'GetSecurityDescriptorDacl';

implementation

uses
  md5, RegExpr, ZStream;

{ TFDConnection }

constructor TFDConnection.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FParams := TStringList.Create;
  SQLiteDefaultLibrary := 'winsqlite3.dll';
  FSql := TSQLite3Connection.Create(Self);
  FSql.Transaction := TSQLTransaction.Create(Self);
end;

destructor TFDConnection.Destroy;
begin
  FParams.Free;
  inherited Destroy;
end;

procedure TFDConnection.SetConnected(AValue: Boolean);
begin
  FSql.DatabaseName := FParams.Values['Database'];
  FSql.Connected := AValue;
end;

procedure TFDConnection.ExecSQL(const ASql: string);
begin
  FSql.ExecuteDirect(UTF8Encode(ASql));
  FSql.Transaction.Commit;
end;

procedure TSqlConnectionHelper.ExecSQL(const ASql: string);
begin
  ExecuteDirect(UTF8Encode(ASql));
end;

procedure SetFolderTime(const AFolder: string; ATime: TDateTime);
var
  Folder: THandle;
  Local: TSystemTime;
  LocalFile, Written: TFileTime;
begin
  DateTimeToSystemTime(ATime, Local);
  SystemTimeToFileTime(Local, LocalFile);
  LocalFileTimeToFileTime(LocalFile, Written);
  Folder := CreateFileW(PWideChar(AFolder), GENERIC_WRITE, FILE_SHARE_READ, nil,
    OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0);
  if Folder = INVALID_HANDLE_VALUE then
    RaiseLastOSError;
  try
    SetFileTime(Folder, nil, nil, @Written);
  finally
    CloseHandle(Folder);
  end;
end;

{ TClientDataSet }

procedure TClientDataSet.EmptyDataSet;
begin
  First;
  while not IsEmpty do
    Delete;
end;

function DelphiVarType(const AValue: Variant): Integer;
begin
  Result := VarType(AValue);
  if (Result = varOleStr) or (Result = varString) then
    Result := varUString;
end;

function BcdCompare(const ALeft, ARight: TBcd): Integer;
begin
  Result := FmtBcd.BcdCompare(StrToBcd(BcdToStr(ALeft)), StrToBcd(BcdToStr(ARight)));
end;

procedure ZDecompress(const AData: TBytes; out ABytes: TBytes);
var
  Source: TBytesStream;
  Unpacker: TDecompressionStream;
  Count, Got: Integer;
begin
  Source := TBytesStream.Create(AData);
  Unpacker := TDecompressionStream.Create(Source);
  try
    Count := 0;
    repeat
      SetLength(ABytes, Count + 65536);
      Got := Unpacker.Read(ABytes[Count], 65536);
      Inc(Count, Got);
    until Got = 0;
    SetLength(ABytes, Count);
  finally
    Unpacker.Free;
    Source.Free;
  end;
end;

function JoinStrings(const ASeparator: string; AStrings: TStrings): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to AStrings.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ASeparator;
    Result := Result + AStrings[I];
  end;
end;

function FindFiles(const AFolder, AMask: string): TArray<string>;
var
  Found: TUnicodeSearchRec;
begin
  Result := nil;
  if FindFirst(IncludeTrailingPathDelimiter(AFolder) + AMask, faAnyFile and not faDirectory, Found) = 0 then
  try
    repeat
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := IncludeTrailingPathDelimiter(AFolder) + Found.Name;
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

function SplitString(const AText, ADelimiters: string): TArray<string>;
var
  C: Char;
begin
  Result := nil;
  SetLength(Result, 1);
  for C in AText do
    if Pos(C, ADelimiters) > 0 then
      SetLength(Result, Length(Result) + 1)
    else
      Result[High(Result)] := Result[High(Result)] + C;
end;

function FileByteCount(const AFileName: string): Int64;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    Result := Stream.Size;
  finally
    Stream.Free;
  end;
end;

function ParseXMLText(const AXml: string): IXMLDocument;
var
  FileName: string;
  Stream: TFileStream;
  Bytes: TBytes;
begin
  FileName := GetTempFileName;
  Bytes := TEncoding.UTF8.GetBytes(AXml);
  Stream := TFileStream.Create(FileName, Classes.fmCreate);
  try
    Stream.WriteBuffer(Pointer(Bytes)^, Length(Bytes));
  finally
    Stream.Free;
  end;
  try
    Result := LoadXMLDocument(FileName);
  finally
    SysUtils.DeleteFile(FileName);
  end;
end;

{ TRegEx }

class function TRegEx.Matches(const AText, APattern: string): TArray<TMatch>;
var
  Expr: TRegExpr;
  N, I: Integer;
begin
  Result := nil;
  Expr := TRegExpr.Create(APattern);
  try
    if Expr.Exec(AText) then
      repeat
        N := Length(Result);
        SetLength(Result, N + 1);
        SetLength(Result[N].Groups, Expr.SubExprMatchCount + 1);
        for I := 0 to Expr.SubExprMatchCount do
          Result[N].Groups[I].Value := Expr.Match[I];
      until not Expr.ExecNext;
  finally
    Expr.Free;
  end;
end;

{ TStopwatch }

class function TStopwatch.StartNew: TStopwatch;
begin
  Result.FStop := 0;
  Result.FStart := GetTickCount64;
end;

procedure TStopwatch.Stop;
begin
  FStop := GetTickCount64;
end;

function TStopwatch.GetElapsedMilliseconds: Int64;
begin
  if FStop = 0 then
    Result := GetTickCount64 - FStart
  else
    Result := FStop - FStart;
end;

{ TZipFile }

constructor TZipFile.Create;
begin
  inherited;
  FNames := TStringList.Create;
end;

destructor TZipFile.Destroy;
begin
  FNames.Free;
  inherited;
end;

procedure TZipFile.NewStream(Sender: TObject; var AStream: TStream;
  AItem: TFullZipFileEntry);
begin
  AStream := TBytesStream.Create;
end;

procedure TZipFile.StreamDone(Sender: TObject; var AStream: TStream;
  AItem: TFullZipFileEntry);
begin
  SetLength(FParts, FNames.Count + 1);
  FParts[FNames.Count] := Copy(TBytesStream(AStream).Bytes, 0, AStream.Size);
  FNames.Add(AItem.ArchiveFileName);
  FreeAndNil(AStream);
end;

procedure TZipFile.Open(const AFileName: string; AMode: TZipMode);
var
  Unzipper: TUnZipper;
begin
  Close;
  Unzipper := TUnZipper.Create;
  try
    Unzipper.FileName := AFileName;
    Unzipper.OnCreateStream := NewStream;
    Unzipper.OnDoneStream := StreamDone;
    Unzipper.UnZipAllFiles;
  finally
    Unzipper.Free;
  end;
end;

procedure TZipFile.Close;
begin
  FNames.Clear;
  FParts := nil;
end;

function TZipFile.IndexOf(const AName: string): Integer;
begin
  Result := FNames.IndexOf(AName);
end;

procedure TZipFile.Read(const AName: string; out ABytes: TBytes);
begin
  if IndexOf(AName) < 0 then
    raise Exception.Create('Not in the package: ' + AName);
  ABytes := FParts[IndexOf(AName)];
end;

{ THashMD5 }

class function THashMD5.GetHashString(const AText: string): string;
var
  Bytes: TBytes;
begin
  Bytes := TEncoding.UTF8.GetBytes(AText);
  Result := MD5Print(MD5Buffer(Pointer(Bytes)^, Length(Bytes)));
end;

class function THashMD5.GetHashStringFromFile(const AFileName: string): string;
begin
  Result := MD5Print(MD5File(AFileName));
end;

end.
