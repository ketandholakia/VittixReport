unit Vittix.Report.Utils;

{
  Vittix.Report.Utils
  ===================
  Shared utility routines used across multiple VittixReport units.

  All functions here must be stateless, side-effect-free helpers.
  No framework-level types are defined here — only primitives and RTL types
  are in scope so this unit can be used by any other unit without introducing
  circular dependencies.
}

interface

uses
  DB,
  SysUtils,
  Variants,
  Graphics;

// ---------------------------------------------------------------------------
// Dataset helpers
// ---------------------------------------------------------------------------

/// <summary>
///   Returns True if <c>ADataSet</c> supports bookmarks by probing the
///   GetBookmark / FreeBookmark API.  Works with any TDataSet descendant
///   (TClientDataSet, TADODataSet, TFDQuery, etc.) unlike the unreliable
///   CanBookmark pseudo-property.
/// </summary>
function DataSetSupportsBookmarks(ADataSet: TDataSet): Boolean;

/// <summary>
///   True when the dataset is master-linked through a MasterSource property
///   (TClientDataSet / SQL datasets). Master-linked details re-range when
///   their parent scrolls, which streamed traversal must not suppress.
/// </summary>
function DataSetHasMasterSource(ADataSet: TDataSet): Boolean;

/// <summary>
///   Safe wrapper around TDataSet.RecordCount.
///   Some datasets (e.g. unidirectional cursors) raise an exception when
///   RecordCount is accessed; this function returns 0 in that case.
/// </summary>
function SafeRecordCount(ADataSet: TDataSet): Integer;

/// <summary>
///   Safely resolves a dataset field by name.
///   Returns False when dataset is nil/inactive, field name is blank, field is
///   missing, or the lookup raises an exception.
/// </summary>
function TryGetField(ADataSet: TDataSet; const AFieldName: string; out AField: TField): Boolean;

/// <summary>
///   Safe field-value accessor.
///   Returns Null when dataset/field is unavailable, field value is null, or any
///   access step raises an exception.
/// </summary>
function SafeFieldValue(ADataSet: TDataSet; const AFieldName: string): Variant;

/// <summary>
///   Safe field-string accessor.
///   Returns '' when dataset/field is unavailable, field value is null/empty,
///   or any access step raises an exception.
/// </summary>
function SafeFieldAsString(ADataSet: TDataSet; const AFieldName: string): string;

/// <summary>
///   Returns True when either a TVittixUserDataSet source or TDataSet source
///   is active. AUserDataSet is TObject to keep Context decoupled.
/// </summary>
function SourceActive(ADataSet: TDataSet; AUserDataSet: TObject): Boolean;

/// <summary>
///   Reads from TVittixUserDataSet.GetValue when present, otherwise TDataSet.
/// </summary>
function SafeSourceFieldValue(ADataSet: TDataSet; AUserDataSet: TObject;
  const AFieldName: string): Variant;

function SafeSourceFieldAsString(ADataSet: TDataSet; AUserDataSet: TObject;
  const AFieldName: string): string;

{$IFDEF DEBUG}
procedure DebugLogDataFieldIssue(const AObjClass, AObjName, ADataField, AReason: string;
  ADataSet: TDataSet);
{$ENDIF}

// ---------------------------------------------------------------------------
// Variant helpers
// ---------------------------------------------------------------------------

/// <summary>
///   Returns True if V is Null, Unassigned, or an empty string.
///   Named VarIsBlank to avoid conflict with System.Variants.VarIsEmpty.
/// </summary>
function VarIsBlank(const V: Variant): Boolean;

/// <summary>
///   Strict condition coercion for PrintWhen/conditional expressions.
///   Null/empty => False; numbers => zero=False/non-zero=True;
///   strings map: 0/false/no/n/off => False, 1/true/yes/y/on => True;
///   unknown non-empty strings => False.
/// </summary>
function ConditionVariantToBool(const V: Variant): Boolean;

/// <summary>
///   True when V holds a number: any integer, float or currency type, or a
///   decimal (FMTBcd custom variants from DECIMAL/NUMERIC fields, OLE
///   decimals).  Booleans, dates, strings and other custom variants such as
///   SQLTimeStamp are not numbers.
/// </summary>
function VarIsNumberValue(const V: Variant): Boolean;

/// <summary>
///   FormatFloat for a variant accepted by VarIsNumberValue.  Decimals too
///   large for floating point keep all their digits.
/// </summary>
function FormatNumberVariant(const AFormat: string; const V: Variant): string;

// ---------------------------------------------------------------------------
// Image path policy (R-15)
// ---------------------------------------------------------------------------

/// <summary>
///   Pure (no file-system access) check of a data-supplied image path.
///   ABlockUnc rejects UNC and device-style paths (leading two path
///   separators, including \\?\ and \\.\). A non-empty ARoot confines the
///   path to that folder: relative paths resolve against ARoot, and the
///   normalized result must stay inside it ('..' escapes are rejected).
///   AResolved receives the normalized path when ARoot is set, otherwise
///   APath unchanged. With ARoot = '' and ABlockUnc = False every path is
///   allowed unchanged (legacy behavior). Fails closed on malformed paths.
/// </summary>
function ApplyImagePathPolicy(const APath, ARoot: string; ABlockUnc: Boolean;
  out AResolved: string): Boolean;

/// <summary>
///   BUG-005: the TDataSet behind a TVittixUserDataSet that merely WRAPS it
///   (DataSet assigned and none of OnFirst/OnNext/OnEof/OnGetValue assigned,
///   so reading the dataset directly is equivalent to going through the user
///   dataset). nil for any other object, including event-driven user datasets.
///   Does not check Active or IsUniDirectional: callers decide what they need.
/// </summary>
function WrappedUserDataSet(AUserDataSet: TObject): TDataSet;

// ---------------------------------------------------------------------------
// String helpers
// ---------------------------------------------------------------------------

/// <summary>
///   Returns S trimmed and with all internal consecutive whitespace
///   collapsed to a single space.
/// </summary>
function CollapseWhitespace(const S: string): string;

// ---------------------------------------------------------------------------
// DPI / font realization (DP-14)
// ---------------------------------------------------------------------------

/// <summary>
///   Reference resolution of the report geometry model: every page, band and
///   object coordinate is a pixel at this DPI (see Vittix.Report.PageSettings).
///   Report text must realize at the same DPI so that measurement - wrapping,
///   CanGrow heights, VectorPDF export - does not follow the display scale of
///   whichever process happens to render the report.
/// </summary>
const
  VITTIX_REFERENCE_DPI = 96;

/// <summary>
///   Makes AFont realize at the 96-dpi reference regardless of the DPI the
///   target canvas/display reports.  DP-14 / H-4: in a DPI-aware process the
///   canvas font falls back to the screen DPI (120/144 at 125%/150% scaling)
///   and realizes 10pt text at -17px per em instead of the -13px the 96-dpi
///   geometry model assumes - wrapping and CanGrow then drift with the
///   monitor.  Call right after assigning a report font to the canvas that
///   will measure or draw it; point size and style are preserved.
/// </summary>
procedure NormalizeFontToReferenceDPI(AFont: TFont);

/// <summary>
///   Use instead of RestoreDC on the DC of a TCanvas.  RestoreDC puts the
///   older font, pen and brush back into the DC, but the canvas believes its
///   own are still selected, and draws the next text or line with the older
///   ones unless a property changes in between.
/// </summary>
procedure RestoreCanvasDC(ACanvas: TCanvas; ASavedDC: Integer = -1);

implementation

uses
  FmtBcd,
  Classes,
  System.IOUtils,
  StrUtils,
  TypInfo,
  Vittix.Report.UserDataSet
{$IFDEF FPC}
  , Windows, Vittix.Compat.Windows, Vittix.Compat
{$ELSE}
  , Winapi.Windows
{$ENDIF};

{$IFDEF DEBUG}
const
  CDataFieldDiagMaxMessages = 200;

var
  GDataFieldDiagSeen: TStringList;
  GDataFieldDiagCount: Integer;

function DataSetStateText(ADataSet: TDataSet): string;
begin
  if not Assigned(ADataSet) then
    Exit('dataset nil');
  if not ADataSet.Active then
    Exit('dataset inactive');
  Result := 'dataset active';
end;

procedure DebugLogDataFieldIssue(const AObjClass, AObjName, ADataField, AReason: string;
  ADataSet: TDataSet);
var
  Key: string;
  Msg: string;
begin
  if GDataFieldDiagCount >= CDataFieldDiagMaxMessages then
    Exit;

  if not Assigned(GDataFieldDiagSeen) then
  begin
    GDataFieldDiagSeen := TStringList.Create;
    GDataFieldDiagSeen.Sorted := True;
    GDataFieldDiagSeen.Duplicates := dupIgnore;
  end;

  Key := AObjClass + '|' + AObjName + '|' + ADataField + '|' + AReason;
  if GDataFieldDiagSeen.IndexOf(Key) >= 0 then
    Exit;

  GDataFieldDiagSeen.Add(Key);
  Inc(GDataFieldDiagCount);

  Msg := Format(
    '[VittixReport][DataField] %s "%s" DataField="%s": %s (%s); rendering fallback',
    [AObjClass, AObjName, ADataField, AReason, DataSetStateText(ADataSet)]);
  OutputDebugString(PChar(Msg));
end;
{$ENDIF}

// ---------------------------------------------------------------------------
// Dataset helpers
// ---------------------------------------------------------------------------

function DataSetHasMasterSource(ADataSet: TDataSet): Boolean;
var
  PropInfo: PPropInfo;
begin
  Result := False;
  if not Assigned(ADataSet) then
    Exit;
  PropInfo := GetPropInfo(ADataSet, 'MasterSource');
  Result := Assigned(PropInfo) and (GetObjectProp(ADataSet, PropInfo) is TDataSource);
end;

function DataSetSupportsBookmarks(ADataSet: TDataSet): Boolean;
var
  BM: TBookmark;
begin
  Result := False;
  if not Assigned(ADataSet) or not ADataSet.Active then
    Exit;

  BM := nil;
  try
    BM := ADataSet.GetBookmark;
    Result := Assigned(BM);
  except
    Result := False;
  end;

  if Result and Assigned(BM) then
  try
    ADataSet.FreeBookmark(BM);
  except
    // Ignore — we already know bookmarks are supported; just clean up best-effort
  end;
end;

function SafeRecordCount(ADataSet: TDataSet): Integer;
begin
  Result := 0;
  if not Assigned(ADataSet) or not ADataSet.Active then
    Exit;
  try
    Result := ADataSet.RecordCount;
  except
    Result := 0;
  end;
end;

function TryGetField(ADataSet: TDataSet; const AFieldName: string; out AField: TField): Boolean;
begin
  AField := nil;
  Result := False;

  if not Assigned(ADataSet) or not ADataSet.Active then
    Exit;
  if Trim(AFieldName) = '' then
    Exit;

  try
    AField := ADataSet.FindField(AFieldName);
    Result := Assigned(AField);
  except
    AField := nil;
    Result := False;
  end;
end;

function SafeFieldValue(ADataSet: TDataSet; const AFieldName: string): Variant;
var
  F: TField;
begin
  Result := Null;
  if not TryGetField(ADataSet, AFieldName, F) then
    Exit;

  try
    Result := F.Value;
    if VarIsNull(Result) or Variants.VarIsEmpty(Result) then
      Result := Null;
  except
    Result := Null;
  end;
end;

function SafeFieldAsString(ADataSet: TDataSet; const AFieldName: string): string;
var
  V: Variant;
begin
  Result := '';
  V := SafeFieldValue(ADataSet, AFieldName);
  if VarIsNull(V) or Variants.VarIsEmpty(V) then
    Exit;

  try
    Result := VarToStr(V);
  except
    Result := '';
  end;
end;

function SourceActive(ADataSet: TDataSet; AUserDataSet: TObject): Boolean;
begin
  if AUserDataSet is TVittixUserDataSet then
    Exit(TVittixUserDataSet(AUserDataSet).Active);

  Result := Assigned(ADataSet) and ADataSet.Active;
end;

function SafeSourceFieldValue(ADataSet: TDataSet; AUserDataSet: TObject;
  const AFieldName: string): Variant;
begin
  Result := Null;
  if Trim(AFieldName) = '' then
    Exit;

  if AUserDataSet is TVittixUserDataSet then
  begin
    try
      Result := TVittixUserDataSet(AUserDataSet).GetValue(AFieldName);
      if VarIsNull(Result) or Variants.VarIsEmpty(Result) then
        Result := Null;
    except
      Result := Null;
    end;
    Exit;
  end;

  Result := SafeFieldValue(ADataSet, AFieldName);
end;

function SafeSourceFieldAsString(ADataSet: TDataSet; AUserDataSet: TObject;
  const AFieldName: string): string;
var
  V: Variant;
begin
  Result := '';
  V := SafeSourceFieldValue(ADataSet, AUserDataSet, AFieldName);
  if VarIsNull(V) or Variants.VarIsEmpty(V) then
    Exit;

  try
    Result := VarToStr(V);
  except
    Result := '';
  end;
end;

// ---------------------------------------------------------------------------
// Variant helpers
// ---------------------------------------------------------------------------

function VarIsBlank(const V: Variant): Boolean;
var
  VT: TVarType;
begin
  VT := VarType(V);
  Result := VarIsNull(V)
         or Variants.VarIsEmpty(V)
         or ((VT = varString) or (VT = varUString)) and (V = '');
end;

function VarIsNumberValue(const V: Variant): Boolean;
const
  CVarOleDecimal = $000E; // VT_DECIMAL; System.Variants has no constant
begin
  case VarType(V) and varTypeMask of
    varSmallint, varInteger, varSingle, varDouble, varCurrency,
    varShortInt, varByte, varWord, varLongWord, varInt64, varUInt64,
    CVarOleDecimal:
      Result := True;
  else
    Result := VarIsFMTBcd(V);
  end;
end;

function FormatNumberVariant(const AFormat: string; const V: Variant): string;
const
  // FormatBcd renders into an unchecked 256-character buffer.
  CMaxBcdFormatLength = 100;
var
  Bcd: TBcd;
  Number, ExactLimit: Extended;
begin
  if not VarIsFMTBcd(V) then
  begin
    Number := VarAsType(V, varDouble);
    Exit(FormatFloat(AFormat, Number));
  end;

  Bcd := VarToBcd(V);
  // Via the decimal text: on Win32 this keeps Extended precision, which a
  // cast to varDouble would lose.
  Number := StrToFloat(BcdToStr(Bcd, TFormatSettings.Invariant),
    TFormatSettings.Invariant);

  // Below this limit two decimals survive the float type (18 significant
  // digits for Extended, 15 where Extended is a Double, as on Win64).
  if SizeOf(Extended) > SizeOf(Double) then
    ExactLimit := 1E16
  else
    ExactLimit := 1E13;

  // FormatBcd is exact but is only the fallback for huge values: it breaks
  // scientific formats, prints -0.00 and rounds halves to even, unlike the
  // FormatFloat used for every other numeric field.
  if (Abs(Number) >= ExactLimit) and
     (Length(AFormat) <= CMaxBcdFormatLength) and
     (Pos('E+', UpperCase(AFormat)) = 0) and
     (Pos('E-', UpperCase(AFormat)) = 0) then
    Result := FormatBcd(AFormat, Bcd)
  else
    Result := FormatFloat(AFormat, Number);
end;

function ConditionVariantToBool(const V: Variant): Boolean;
var
  VT: TVarType;
  S: string;
  D: Double;
begin

  if VarIsNull(V) or Variants.VarIsEmpty(V) then
    Exit(False);

  try
    VT := VarType(V) and varTypeMask;

    if VT = varBoolean then
      Exit(Boolean(V));

    if VT in [varSmallint, varInteger, varSingle, varDouble, varCurrency,
              varShortInt, varByte, varWord, varLongWord, varInt64] then
    begin
      D := VarAsType(V, varDouble);
      Exit(D <> 0);
    end;

    S := Trim(LowerCase(VarToStr(V)));
    if S = '' then Exit(False);

    if (S = '0') or (S = 'false') or (S = 'no') or (S = 'n') or (S = 'off') then
      Exit(False);
    if (S = '1') or (S = 'true') or (S = 'yes') or (S = 'y') or (S = 'on') then
      Exit(True);

    if TryStrToFloat(S, D) then
      Exit(D <> 0);

    Result := False;
  except
    Result := False;
  end;
end;

// ---------------------------------------------------------------------------
// String helpers
// ---------------------------------------------------------------------------

function CollapseWhitespace(const S: string): string;
var
  i: Integer;
  LastWasSpace: Boolean;
begin
  Result := '';
  LastWasSpace := False;

  for i := 1 to Length(S) do
  begin
    if S[i] <= ' ' then
    begin
      if not LastWasSpace and (Result <> '') then
        Result := Result + ' ';
      LastWasSpace := True;
    end
    else
    begin
      Result := Result + S[i];
      LastWasSpace := False;
    end;
  end;

  Result := Trim(Result);
end;

procedure NormalizeFontToReferenceDPI(AFont: TFont);
var
  PointSize: Integer;
begin
  if not Assigned(AFont) then
    Exit;
  if AFont.PixelsPerInch = VITTIX_REFERENCE_DPI then
    Exit;

  // PixelsPerInch is a realization choice, not document data: read the point
  // size under the current realization, pin the reference DPI, then re-derive
  // Height at the reference.  (Setting PixelsPerInch alone keeps the old
  // pixel Height and merely back-computes the Size.)
  PointSize := AFont.Size;
  AFont.PixelsPerInch := VITTIX_REFERENCE_DPI;
  AFont.Size := PointSize;
end;

procedure RestoreCanvasDC(ACanvas: TCanvas; ASavedDC: Integer);
begin
  RestoreDC(ACanvas.Handle, ASavedDC);
  ACanvas.Refresh; // selects its font, pen and brush again on next use
end;

function ApplyImagePathPolicy(const APath, ARoot: string; ABlockUnc: Boolean;
  out AResolved: string): Boolean;
const
  // Longest string that can still be a file path (extended-length limit).
  MaxPathChars = 32767;
var
  Root, Full: string;
begin
  AResolved := APath;
  Result := False;
  try
    // UNC / device-style paths: leading two separators (\\host, //host,
    // \\?\, \\.\). Decided on the text alone - the check must never touch
    // the file system, since FileExists on a UNC path is the outbound request.
    if ABlockUnc then
    begin
      Full := TrimLeft(APath);
      if (Length(Full) >= 2) and CharInSet(Full[1], ['\', '/']) and
         CharInSet(Full[2], ['\', '/']) then
        Exit;
    end;

    if ARoot = '' then
      Exit(True); // no confinement: legacy behavior

    // With a root, values that cannot be file paths (data: URIs, huge inline
    // base64) are refused as FILES; the caller then tries them as inline
    // images, which never touch the file system.
    if StartsText('data:', TrimLeft(APath)) or (Length(APath) > MaxPathChars) then
      Exit;

    Root := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARoot));
    if TPath.IsRelativePath(APath) then
      Full := TPath.GetFullPath(TPath.Combine(Root, APath))
    else
      Full := TPath.GetFullPath(APath);

    // Prefix test includes the trailing separator, so "C:\imgs2" is not
    // "inside" "C:\imgs"; the root folder itself is not a file inside it.
    if (Length(Full) > Length(Root)) and
       SameText(Copy(Full, 1, Length(Root)), Root) then
    begin
      AResolved := Full;
      Result := True;
    end;
  except
    // Malformed paths fail closed (an unusable path cannot be a safe one).
    AResolved := APath;
    Result := False;
  end;
end;

function WrappedUserDataSet(AUserDataSet: TObject): TDataSet;
var
  UDS: TVittixUserDataSet;
begin
  Result := nil;
  if not (AUserDataSet is TVittixUserDataSet) then
    Exit;
  UDS := TVittixUserDataSet(AUserDataSet);
  if Assigned(UDS.OnFirst) or Assigned(UDS.OnNext) or Assigned(UDS.OnEof) or
     Assigned(UDS.OnGetValue) then
    Exit;
  Result := UDS.DataSet;
end;

{$IFDEF DEBUG}
initialization

finalization
  GDataFieldDiagSeen.Free;
{$ENDIF}

end.
