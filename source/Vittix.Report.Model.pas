unit Vittix.Report.Model;

{
  Vittix.Report.Model
  ===================
  TReportModel is the central value object of the VittixReport framework.
  It owns:
    * A flat list of TReportObject instances (bands + top-level layout objects).
      TReportBand items in this list each own their children separately.
    * A TReportPageSettings describing paper size, margins, orientation.
    * A Title string shown by the engine as report header metadata.
    * A FieldNames TStringList -- dataset column names embedded in the .vrt
      file so the standalone designer can populate its "Dataset Fields" panel
      without a live database connection.
    * A Variables TStringList -- design-time named constants stored in the .vrt
      file, resolved as [VarName] tokens in expressions.

  Design constraints
  ------------------
  * This unit must NOT reference Engine, Renderer, Designer, or Serializer so
    it stays at the bottom of the dependency graph.
  * Clear resets all objects but preserves PageSettings and FieldNames.
  * Assign performs a shallow structural copy; for a deep clone use
    TReportSerializer.CloneReport (serialise -> deserialise round-trip).
}

interface

uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vittix.Report.Context,
  Vittix.Report.Objects,
  Vittix.Report.PageSettings;

type
  { Declared type of a report parameter (slice A: informational for the
    designer/prompt; runtime values stay strings). }
  TReportParameterType = (rptString, rptInteger, rptFloat, rptDate, rptBoolean);

  { A parameter the report says it uses. Persisted in the .vrt file under
    "ParameterDeclarations"; absent in older files. }
  TReportParameterDecl = class
  private
    FName: string;
    FDataType: TReportParameterType;
    FDefaultValue: string;
    FCaption: string;
    FChoices: TArray<string>;
  public
    property Name: string read FName write FName;
    property DataType: TReportParameterType read FDataType write FDataType;
    property DefaultValue: string read FDefaultValue write FDefaultValue;
    property Caption: string read FCaption write FCaption;
    /// <summary>Fixed list of allowed values (designer prompt shows a drop-down).
    /// Empty = free entry. Persisted as "Choices" only when non-empty.</summary>
    property Choices: TArray<string> read FChoices write FChoices;
  end;

  TReportModel = class(TPersistent)
  private
    FObjects:      TObjectList<TReportObject>;
    FPageSettings: TReportPageSettings;
    FFieldNames:   TStringList;
    FDataSetNames: TStringList;
    FVariables:    TStringList;              // design-time named constants
    FParameterDeclarations: TObjectList<TReportParameterDecl>;
    FStyles: TArray<TReportStyleDef>;
    FTitle:        string;
    FAuthor:       string;
    FDescription:  string;
    /// <summary>
    ///   Report-level expression language selector (Phase 4B-2B).
    ///   0 (default) = legacy semantics; 1 = modern language.
    ///   Deliberately kept as an Integer so this unit stays at the bottom
    ///   of the dependency graph (no reference to the expression engine).
    /// </summary>
    FExpressionLanguageVersion: Integer;
  public
    constructor Create;
    destructor  Destroy; override;

    /// <summary>
    ///   Removes all objects from the list.
    ///   PageSettings, FieldNames, Variables and metadata (Title/Author/Description)
    ///   are intentionally preserved.
    /// </summary>
    procedure Clear;

    /// <summary>
    ///   Flat list of top-level report objects (primarily TReportBand items).
    ///   The list owns its elements -- do not free items manually.
    /// </summary>
    property Objects: TObjectList<TReportObject> read FObjects;

    /// <summary>
    ///   Page geometry: paper size, orientation, margins.
    ///   Created in the constructor; never nil.
    /// </summary>
    property PageSettings: TReportPageSettings read FPageSettings;

    /// <summary>
    ///   Dataset column names persisted inside the .vrt JSON file.
    ///   Populated by the demo app before launching the designer so the
    ///   standalone designer EXE can show fields without a live connection.
    /// </summary>
    property FieldNames: TStringList read FFieldNames;

    /// <summary>
    ///   Known dataset aliases embedded in the .vrt file so the standalone
    ///   designer can offer them in dataset-selection UI.
    /// </summary>
    property DataSetNames: TStringList read FDataSetNames;

    /// <summary>
    ///   Design-time named constants stored in the .vrt file.
    ///   Values are referenced in text expressions as [VarName].
    ///   Example: Variables.Values['CompanyName'] := 'Acme Ltd';
    ///   Usage in a text object expression: [CompanyName]
    /// </summary>
    property Variables: TStringList read FVariables;

    /// <summary>
    ///   Runtime parameters this report declares (name, type, default, caption).
    ///   Empty for reports that predate declarations.
    /// </summary>
    property ParameterDeclarations: TObjectList<TReportParameterDecl>
      read FParameterDeclarations;
    /// <summary>Named, reusable text styles (colours). Referenced by name from
    /// text objects (StyleName) and style rules. Empty by default.</summary>
    property Styles: TArray<TReportStyleDef> read FStyles write FStyles;
    function FindStyle(const AName: string; out AStyle: TReportStyleDef): Boolean;

    /// <summary>
    ///   Adds each declared default to AParameters unless the host already
    ///   supplied that name (case-insensitive). Host values always win.
    /// </summary>
    procedure ApplyParameterDefaults(AParameters: TStrings);

    /// <summary>
    ///   Expression language version for this report (Phase 4B-2B).
    ///   0 (default) = LEGACY semantics - existing reports stay unchanged.
    ///   1           = MODERN language opt-in.
    ///   Unsupported values are rejected by the serializer on load.
    ///   This is NOT the .vrt file format version (see the serialized
    ///   'Version' key); the two concepts are independent.
    /// </summary>
    property ExpressionLanguageVersion: Integer
      read FExpressionLanguageVersion write FExpressionLanguageVersion;

  published
    { Metadata -- persisted to/from the .vrt JSON file }
    property Title:       string read FTitle       write FTitle;
    property Author:      string read FAuthor      write FAuthor;
    property Description: string read FDescription write FDescription;
  end;


// Persisted/display names of the parameter types ('String', 'Integer', ...).
function ReportParameterTypeName(AType: TReportParameterType): string;
function TryParseReportParameterType(const AName: string;
  out AType: TReportParameterType): Boolean;

implementation

function TReportModel.FindStyle(const AName: string;
  out AStyle: TReportStyleDef): Boolean;
begin
  AStyle := Default(TReportStyleDef);
  Result := False;
end;

const
  ParameterTypeNames: array[TReportParameterType] of string =
    ('String', 'Integer', 'Float', 'Date', 'Boolean');

function ReportParameterTypeName(AType: TReportParameterType): string;
begin
  Result := ParameterTypeNames[AType];
end;

function TryParseReportParameterType(const AName: string;
  out AType: TReportParameterType): Boolean;
var
  T: TReportParameterType;
begin
  Result := False;
  AType := rptString;
  for T := Low(TReportParameterType) to High(TReportParameterType) do
    if SameText(ParameterTypeNames[T], AName) then
    begin
      AType := T;
      Exit(True);
    end;
end;

{ ================= Constructor / Destructor ================= }

constructor TReportModel.Create;
begin
  inherited;
  FObjects      := TObjectList<TReportObject>.Create(True); // owns items
  FPageSettings := TReportPageSettings.Create;
  FFieldNames   := TStringList.Create;
  FDataSetNames := TStringList.Create;
  FVariables    := TStringList.Create;
  FVariables.NameValueSeparator := '=';
  FParameterDeclarations := TObjectList<TReportParameterDecl>.Create(True);
  FExpressionLanguageVersion := 0; // legacy by default
  FTitle        := 'New Report';
end;

destructor TReportModel.Destroy;
begin
  FObjects.Free;
  FPageSettings.Free;
  FFieldNames.Free;
  FDataSetNames.Free;
  FVariables.Free;
  FParameterDeclarations.Free;
  inherited;
end;

procedure TReportModel.ApplyParameterDefaults(AParameters: TStrings);
var
  I: Integer;
  D: TReportParameterDecl;
begin
  if not Assigned(AParameters) then Exit;
  for I := 0 to FParameterDeclarations.Count - 1 do
  begin
    D := FParameterDeclarations[I];
    if (D.Name = '') or (D.DefaultValue = '') then Continue;
    // IndexOfName is case-insensitive for the default TStringList, matching
    // the evaluator's own parameter lookup. A host entry with an empty value
    // is still "supplied" and is left alone.
    if AParameters.IndexOfName(D.Name) < 0 then
      AParameters.Values[D.Name] := D.DefaultValue;
  end;
end;

{ ================= Clear ================= }

procedure TReportModel.Clear;
begin
  FObjects.Clear;
  // PageSettings, FieldNames, Variables and metadata are intentionally kept
end;

end.
