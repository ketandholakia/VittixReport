unit Vittix.Report.Component;

{
  Vittix.Report.Component
  ========================
  TVittixReport — the non-visual report component.

  Drop this on a form exactly like TfrxReport in FastReport.
  It shows as a small icon in the non-visual component tray — no visible
  surface at design-time.

  UserDataSet usage (preferred — FastReport style)
  -------------------------------------------------
    // Drop TVittixUserDataSet on the form, set its DataSet/DataSource,
    // then register it with the report before Execute:

    procedure TForm1.FormCreate(Sender: TObject);
    begin
      VittixReport1.RegisterUserDataSet(dsOrders);   // dsOrders is TVittixUserDataSet
    end;

    procedure TForm1.btnPreviewClick(Sender: TObject);
    begin
      VittixReport1.LoadFromFile('invoice.vrt');
      VittixReport1.Execute;
    end;

  Legacy DataSource usage (still supported)
  ------------------------------------------
    VittixReport1.DataSource := DataSource1;
    VittixReport1.Execute;

  The engine resolution order:
    1. Registered TVittixUserDataSet whose Name matches the band's DataSetName
    2. Primary TVittixUserDataSet (first registered, or only one registered)
    3. Legacy FDataSource.DataSet  (backwards-compatible fallback)
}

interface

uses
  Classes,
  SysUtils,
  Generics.Collections,
  Generics.Defaults,
  DB,
  Vittix.Report.Model,
  Vittix.Report.Serializer,
  Vittix.Report.Engine,
  Vittix.Report.Renderer,
  Vittix.Report.PrintMapping,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.PDF,
  Vittix.Report.Export.VectorPDF,
  Vittix.Report.Export.Text,
  Vittix.Report.Export.HTML,
  Vittix.Report.Export.XLSX,
  Vittix.Report.Export.CSV,
  Vittix.Report.Interfaces,
  Vittix.Report.UserDataSet
{$IFDEF FPC}
  , Vittix.Compat
{$ENDIF};

type
  TReportLargeReportEvent = procedure(Sender: TObject; APageCount: Integer; var AContinue: Boolean) of object;

  { Callbacks for the private prepare-and-run export helpers below. The
    helpers own the model/engine (and export-document) lifetime so every
    built-in export entry point shares one guard order and teardown path. }
  TPreparedEngineProc = procedure(const AEngine: TReportEngine) of object;
  TPreparedExportDocProc = procedure(const ADoc: TReportExportDocument) of object;

  TVittixReport = class(TComponent)
  private
    FDataSource   : TDataSource;
    FReportJSON   : string;
    FParameters   : TStrings;
    FTwoPassRendering: Boolean;
    FLargeReportThreshold: Integer;
    // Ordered list — first entry is the primary dataset
    FUserDataSets : TList<TVittixUserDataSet>;
    FOnLargeReport: TReportLargeReportEvent;
    FProgress     : IReportProgress;
    FOnBeforePrintReport: TReportBeforePrintReportEvent;
    FOnAfterPrintReport : TReportAfterPrintReportEvent;
    FOnBeforeBand : TReportBeforeBandEvent;
    FOnAfterBand  : TReportAfterBandEvent;
    FOnBeforeObject: TReportBeforeObjectEvent;
    FOnAfterObject : TReportAfterObjectEvent;
    FImageRootPath : string;
    FBlockUncImagePaths: Boolean;
    FOnResolveImagePath: TReportResolveImagePathEvent;
    FOnDiagnostic: TReportDiagnosticEvent;
    FStrictErrors: Boolean;

    function  GetReportJSON: string;
    procedure SetReportJSON(const V: string);
    procedure SetDataSource(const V: TDataSource);
    procedure SetParameters(const V: TStrings);

    // Build the TDataSet / named-dataset map consumed by the engine
    function  ResolvePrimaryDataSet: TDataSet;
    procedure BuildNamedDataSets(
      out APrimary: TDataSet;
      out ANamedDS: TDictionary<string, TDataSet>);
    procedure BuildNamedUserDataSets(
      out APrimary: TVittixUserDataSet;
      out ANamedDS: TDictionary<string, TVittixUserDataSet>);

    // Shared prepare-and-run helpers for the built-in export methods. They
    // centralise load → engine → prepare → teardown so the guard order,
    // DetachDataSet/Free discipline and exception behavior are identical in
    // every export path. See the implementations above ExportToPrinterPDF.
    procedure RunPreparedEngine(const ARun: TPreparedEngineProc); overload;
    procedure RunPreparedExportDoc(
      const ARun: TPreparedExportDocProc); overload;
    procedure RunPreparedExportDoc(
      AStream: TStream; const ARun: TPreparedExportDocProc); overload;
    procedure PreparedExportDocBody(Model: TReportModel;
      const ARun: TPreparedExportDocProc);

  public
    /// <summary>
    ///   Creates a TReportEngine for AModel wired with this component's
    ///   datasets, Parameters, TwoPassRendering, Progress and print events.
    ///   The caller owns the returned engine and must call Prepare (or use
    ///   TReportRenderer.Render) before consuming its pages.
    /// </summary>
    function  CreateEngine(const AModel: TReportModel): TReportEngine;

    /// <summary>
    ///   After engine preparation, fires OnLargeReport if the page count
    ///   exceeds FLargeReportThreshold.  The host can set AContinue=False
    ///   to abort the operation.
    /// </summary>
    function CheckLargeReport(APageCount: Integer): Boolean;

  protected
    /// <summary>
    ///   Configures ARenderer from component state before rendering.
    ///   TReportRenderer.Render overwrites the engine's TwoPassRendering
    ///   from the renderer's own flag, so Execute and Print must mirror the
    ///   component's setting onto the renderer before Render is called.
    /// </summary>
    procedure ConfigureRenderer(ARenderer: TReportRenderer);

    procedure Notification(AComponent: TComponent;
                           Operation: TOperation); override;

  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    // ----- Report file I/O --------------------------------------------------
    procedure LoadFromFile(const AFileName: string);
    procedure SaveToFile(const AFileName: string);

    // ----- UserDataSet registration -----------------------------------------

    /// <summary>
    ///   Register a TVittixUserDataSet with this report.
    ///   The first registered dataset is treated as the primary (master) source.
    ///   Additional datasets are looked up by their component Name when the
    ///   engine resolves a band's DataSetName property.
    ///
    ///   Call this once per dataset, e.g. in FormCreate.
    ///   Safe to call multiple times — duplicates are silently ignored.
    /// </summary>
    procedure RegisterUserDataSet(ADataSet: TVittixUserDataSet);

    /// <summary>Remove a previously registered TVittixUserDataSet.</summary>
    procedure UnregisterUserDataSet(ADataSet: TVittixUserDataSet);

    /// <summary>Remove all registered TVittixUserDataSet instances.</summary>
    procedure ClearUserDataSets;

    // ----- Execution --------------------------------------------------------
    procedure Execute;
    procedure Print; overload;
    { Print with job options (page range, copies, collate, PrinterName, Duplex).
      The no-argument overload is unchanged: all pages, one copy, current
      printer. Start from DefaultPrintJobOptions; an empty PrinterName and
      pdDefault duplex leave the printer as it is. An unknown PrinterName raises
      EReportPrintJob before anything prints. }
    procedure Print(const AOptions: TPrintJobOptions); overload;
    procedure ExportToPDF(const AFileName: string);

    { Legacy / compatibility PDF export: renders the pages and prints them to
      the Windows "Microsoft Print to PDF" device (requires that printer).
      Retained for applications and environments that depend on the printer
      path; ExportToPDF is the default (native Vector) PDF export. }
    procedure ExportToPrinterPDF(const AFileName: string);
    procedure ExportToVectorPDF(const AFileName: string); overload;
    procedure ExportToVectorPDF(AStream: TStream); overload;
    procedure ExportToHTML(const AFileName: string); overload;
    procedure ExportToHTML(AStream: TStream); overload;
    procedure ExportToXLSX(const AFileName: string); overload;
    procedure ExportToXLSX(AStream: TStream); overload;
    procedure ExportToText(const AFileName: string);
    procedure ExportToCSV(const AFileName: string); overload;
    procedure ExportToCSV(AStream: TStream); overload;
    procedure ExportToCSV(const AFileName: string;
      const AOptions: TReportCSVOptions); overload;
    procedure ExportToCSV(AStream: TStream;
      const AOptions: TReportCSVOptions); overload;
    procedure ExportWith(const AExporter: IReportExporter; const AFileName: string);

    { Returns a freshly deserialised model — caller must free }
    function  GetModel: TReportModel;

  published
    // Legacy single-datasource wiring — still works; UserDataSet takes priority
    property DataSource: TDataSource
      read FDataSource write SetDataSource;

    property ReportJSON: string
      read GetReportJSON write SetReportJSON;

    property Parameters: TStrings
      read FParameters write SetParameters;

    property TwoPassRendering: Boolean
      read FTwoPassRendering write FTwoPassRendering default True;

    /// <summary>
    ///   Page count threshold that triggers the OnLargeReport event.
    ///   Default is 500.  Set to 0 to disable the check.
    /// </summary>
    property LargeReportThreshold: Integer
      read FLargeReportThreshold write FLargeReportThreshold default 500;

    /// <summary>
    ///   Fired after engine preparation when the page count exceeds
    ///   LargeReportThreshold.  The host application can set AContinue=False
    ///   to cancel the preview/export/print operation.
    /// </summary>
    property OnLargeReport: TReportLargeReportEvent
      read FOnLargeReport write FOnLargeReport;

    /// <summary>
    ///   Optional progress/cancellation callback forwarded to every engine
    ///   created by CreateEngine (used by Execute, Print and all exports).
    ///   Not published — interface-typed properties cannot be streamed.
    /// </summary>
    property Progress: IReportProgress
      read FProgress write FProgress;

    // Engine print events — relayed to the engine created by CreateEngine.

    property OnBeforePrintReport: TReportBeforePrintReportEvent
      read FOnBeforePrintReport write FOnBeforePrintReport;

    property OnAfterPrintReport: TReportAfterPrintReportEvent
      read FOnAfterPrintReport write FOnAfterPrintReport;

    property OnBeforeBand: TReportBeforeBandEvent
      read FOnBeforeBand write FOnBeforeBand;

    property OnAfterBand: TReportAfterBandEvent
      read FOnAfterBand write FOnAfterBand;

    property OnBeforeObject: TReportBeforeObjectEvent
      read FOnBeforeObject write FOnBeforeObject;

    property OnAfterObject: TReportAfterObjectEvent
      read FOnAfterObject write FOnAfterObject;

    // ----- Data-bound image path policy (R-15) ------------------------------
    // Opt-in. With the defaults, any file path held by an image object's data
    // field is loaded exactly as before (including UNC paths).

    /// <summary>
    ///   When non-empty, a data-supplied image file path must resolve inside
    ///   this folder; relative paths are resolved against it and '..' escapes
    ///   are refused. A refused path renders as a blank image.
    /// </summary>
    property ImageRootPath: string
      read FImageRootPath write FImageRootPath;

    /// <summary>
    ///   Refuses UNC and device-style (\\server\share, \\?\, \\.\) image
    ///   paths. Checked before any file-system access, because merely testing
    ///   a UNC path makes Windows contact the remote host.
    /// </summary>
    property BlockUncImagePaths: Boolean
      read FBlockUncImagePaths write FBlockUncImagePaths default False;

    /// <summary>
    ///   Called for every data-supplied image file path before it is loaded.
    ///   Set AAllow to False to refuse it, or change APath to redirect it; the
    ///   built-in policy above still applies to the result.
    /// </summary>
    property OnResolveImagePath: TReportResolveImagePathEvent
      read FOnResolveImagePath write FOnResolveImagePath;

    /// <summary>
    ///   Called when the engine skips something it used to skip silently
    ///   (failed PrintWhen, non-numeric aggregate value, unparsable subreport,
    ///   unknown band DataSetName) or refuses an image path. Raised once per
    ///   distinct failure per Prepare. An exception raised by the handler
    ///   aborts Prepare (reported as EReportException, like any Prepare failure).
    /// </summary>
    property OnDiagnostic: TReportDiagnosticEvent
      read FOnDiagnostic write FOnDiagnostic;

    /// <summary>
    ///   When True, error-class failures raise EReportDiagnostic instead of
    ///   being skipped. Default False keeps the legacy skip behavior.
    ///   Warnings (e.g. refused image path) never raise.
    /// </summary>
    property StrictErrors: Boolean
      read FStrictErrors write FStrictErrors default False;
  end;

// procedure Register;  // registration moved to Vittix.Report.Reg

implementation

uses
  Forms,
  Controls,
  ExtCtrls,
  StdCtrls,
  Dialogs,
  Graphics,
  Vittix.Report.Preview;

// ---------------------------------------------------------------------------
//  Constructor / Destructor
// ---------------------------------------------------------------------------

constructor TVittixReport.Create(AOwner: TComponent);
begin
  inherited;
  FParameters := TStringList.Create;
  FUserDataSets := TList<TVittixUserDataSet>.Create;
  FTwoPassRendering := True;
  FLargeReportThreshold := 500;
end;

destructor TVittixReport.Destroy;
begin
  FUserDataSets.Free;
  FParameters.Free;
  inherited;
end;

// ---------------------------------------------------------------------------
//  Notification — clean up dangling references
// ---------------------------------------------------------------------------

procedure TVittixReport.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited;
  if Operation = opRemove then
  begin
    if AComponent = FDataSource then
      FDataSource := nil;
    if AComponent is TVittixUserDataSet then
      FUserDataSets.Remove(TVittixUserDataSet(AComponent));
  end;
end;

// ---------------------------------------------------------------------------
//  Property accessors
// ---------------------------------------------------------------------------

procedure TVittixReport.SetDataSource(const V: TDataSource);
begin
  if FDataSource = V then Exit;
  if Assigned(FDataSource) then
    FDataSource.RemoveFreeNotification(Self);
  FDataSource := V;
  if Assigned(FDataSource) then
    FDataSource.FreeNotification(Self);
end;

function TVittixReport.GetReportJSON: string;
begin
  Result := FReportJSON;
end;

procedure TVittixReport.SetReportJSON(const V: string);
begin
  FReportJSON := V;
end;

procedure TVittixReport.SetParameters(const V: TStrings);
begin
  FParameters.Clear;
  if Assigned(V) then
    FParameters.Assign(V);
end;

// ---------------------------------------------------------------------------
//  UserDataSet registration
// ---------------------------------------------------------------------------

procedure TVittixReport.RegisterUserDataSet(ADataSet: TVittixUserDataSet);
begin
  if not Assigned(ADataSet) then Exit;
  if FUserDataSets.IndexOf(ADataSet) < 0 then
  begin
    FUserDataSets.Add(ADataSet);
    ADataSet.FreeNotification(Self);
  end;
end;

procedure TVittixReport.UnregisterUserDataSet(ADataSet: TVittixUserDataSet);
begin
  if Assigned(ADataSet) then
    FUserDataSets.Remove(ADataSet);
end;

procedure TVittixReport.ClearUserDataSets;
begin
  FUserDataSets.Clear;
end;

// ---------------------------------------------------------------------------
//  Dataset resolution
//
//  Priority:
//    1. RegisterUserDataSet entries (first = primary, others by .Name)
//    2. Legacy FDataSource.DataSet
// ---------------------------------------------------------------------------

function TVittixReport.ResolvePrimaryDataSet: TDataSet;
begin
  if FUserDataSets.Count > 0 then
    Result := FUserDataSets[0].DataSet
  else if Assigned(FDataSource) then
    Result := FDataSource.DataSet
  else
    Result := nil;
end;

procedure TVittixReport.BuildNamedDataSets(
  out APrimary: TDataSet;
  out ANamedDS: TDictionary<string, TDataSet>);
var
  UDS: TVittixUserDataSet;
  I  : Integer;
begin
  ANamedDS := TDictionary<string, TDataSet>.Create(TIStringComparer.Ordinal);

  if FUserDataSets.Count > 0 then
  begin
    // First registered = primary
    APrimary := FUserDataSets[0].DataSet;

    // All registered datasets indexed by component Name for band lookup
    for I := 0 to FUserDataSets.Count - 1 do
    begin
      UDS := FUserDataSets[I];
      if (UDS.Name <> '') and Assigned(UDS.DataSet) then
        ANamedDS.AddOrSetValue(UDS.Name, UDS.DataSet);
    end;
  end
  else
  begin
    // Legacy fallback
    APrimary := nil;
    if Assigned(FDataSource) then
      APrimary := FDataSource.DataSet;
  end;
end;

procedure TVittixReport.BuildNamedUserDataSets(
  out APrimary: TVittixUserDataSet;
  out ANamedDS: TDictionary<string, TVittixUserDataSet>);
var
  I: Integer;
  UDS: TVittixUserDataSet;
begin
  APrimary := nil;
  ANamedDS := TDictionary<string, TVittixUserDataSet>.Create(TIStringComparer.Ordinal);

  if FUserDataSets.Count = 0 then
    Exit;

  APrimary := FUserDataSets[0];
  for I := 0 to FUserDataSets.Count - 1 do
  begin
    UDS := FUserDataSets[I];
    if UDS.Name <> '' then
      ANamedDS.AddOrSetValue(UDS.Name, UDS);
  end;
end;

// ---------------------------------------------------------------------------
//  CreateEngine — single engine-construction path for Execute / Print / Export
// ---------------------------------------------------------------------------

function TVittixReport.CreateEngine(const AModel: TReportModel): TReportEngine;
var
  Primary  : TDataSet;
  NamedDS  : TDictionary<string, TDataSet>;
  PrimaryUDS: TVittixUserDataSet;
  NamedUDS : TDictionary<string, TVittixUserDataSet>;
begin
  BuildNamedDataSets(Primary, NamedDS);
  try
    // R-18 hygiene: guard the second builder too so NamedDS cannot leak if
    // BuildNamedUserDataSets ever raises (it cannot today; the guard makes
    // that structural rather than incidental).
    BuildNamedUserDataSets(PrimaryUDS, NamedUDS);
    try
      // The engine copies both named-dataset maps in its constructor, so the
      // caller-side dictionaries can be released as soon as it returns.
      if Assigned(PrimaryUDS) then
        Result := TReportEngine.Create(AModel, PrimaryUDS, NamedUDS, FProgress)
      else
        Result := TReportEngine.Create(AModel, Primary, NamedDS, FProgress);
    finally
      NamedUDS.Free;
    end;
  finally
    NamedDS.Free;
  end;

  Result.Parameters.Assign(FParameters);
  Result.TwoPassRendering := FTwoPassRendering;
  Result.OnBeforePrintReport := FOnBeforePrintReport;
  Result.OnAfterPrintReport := FOnAfterPrintReport;
  Result.OnBeforeBand := FOnBeforeBand;
  Result.OnAfterBand := FOnAfterBand;
  Result.OnBeforeObject := FOnBeforeObject;
  Result.OnAfterObject := FOnAfterObject;
  Result.ImageRootPath := FImageRootPath;
  Result.BlockUncImagePaths := FBlockUncImagePaths;
  Result.OnResolveImagePath := FOnResolveImagePath;
  Result.OnDiagnostic := FOnDiagnostic;
  Result.StrictErrors := FStrictErrors;
end;

// ---------------------------------------------------------------------------
//  Report file I/O
// ---------------------------------------------------------------------------

procedure TVittixReport.LoadFromFile(const AFileName: string);
var
  Model: TReportModel;
begin
  Model := TReportSerializer.LoadFromFile(AFileName);
  try
    FReportJSON := TReportSerializer.SaveToJSON(Model);
  finally
    Model.Free;
  end;
end;

procedure TVittixReport.SaveToFile(const AFileName: string);
var
  Model: TReportModel;
begin
  if FReportJSON = '' then Exit;
  Model := TReportSerializer.LoadFromJSON(FReportJSON);
  try
    TReportSerializer.SaveToFile(Model, AFileName);
  finally
    Model.Free;
  end;
end;

function TVittixReport.GetModel: TReportModel;
begin
  if FReportJSON = '' then
    Result := TReportModel.Create
  else
    Result := TReportSerializer.LoadFromJSON(FReportJSON);
end;

// ---------------------------------------------------------------------------
//  Preview helper
// ---------------------------------------------------------------------------

type
  TPreviewNavHelper = class
    Preview: TVittixReportPreview;
    Renderer: TReportRenderer;
    procedure PrevClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure ZoomInClick(Sender: TObject);
    procedure ZoomOutClick(Sender: TObject);
    procedure FitWidthClick(Sender: TObject);
    procedure FitPageClick(Sender: TObject);
    procedure ZoomResetClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
  end;

procedure TPreviewNavHelper.PrevClick(Sender: TObject);     begin Preview.GoPrev;          end;
procedure TPreviewNavHelper.NextClick(Sender: TObject);     begin Preview.GoNext;          end;
procedure TPreviewNavHelper.ZoomInClick(Sender: TObject);   begin Preview.ZoomIn;          end;
procedure TPreviewNavHelper.ZoomOutClick(Sender: TObject);  begin Preview.ZoomOut;         end;
procedure TPreviewNavHelper.FitWidthClick(Sender: TObject); begin Preview.FitWidth;        end;
procedure TPreviewNavHelper.FitPageClick(Sender: TObject);  begin Preview.FitPage;         end;
procedure TPreviewNavHelper.ZoomResetClick(Sender: TObject); begin Preview.ZoomPercent := 100; end;

procedure TPreviewNavHelper.SaveClick(Sender: TObject);
var
  Dlg: TSaveDialog;
begin
  if not Assigned(Renderer) then
    Exit;
  if not Assigned(Renderer.ExportDocument) or
     (Renderer.ExportDocument.Pages.Count = 0) then
  begin
    MessageDlg('No pages were generated. Add a MasterData band with objects ' +
      'and ensure a DataSet is assigned.', mtWarning, [mbOK], 0);
    Exit;
  end;

  Dlg := TSaveDialog.Create(nil);
  try
    Dlg.Filter     := 'PDF Files (*.pdf)|*.pdf|All Files (*.*)|*.*';
    Dlg.DefaultExt := 'pdf';
    Dlg.Title      := 'Save Report as PDF';
    Dlg.Options    := [ofOverwritePrompt, ofPathMustExist, ofEnableSizing];
    Dlg.FileName   := 'VittixReport.pdf';
    if not Dlg.Execute then
      Exit;
    try
      TReportVectorPDFExporter.ExportDocumentAtomic(
        Renderer.ExportDocument, Dlg.FileName);
    except
      on E: Exception do
        MessageDlg('PDF save error: ' + E.Message, mtError, [mbOK], 0);
    end;
  finally
    Dlg.Free;
  end;
end;

// ---------------------------------------------------------------------------
//  Renderer configuration (shared by Execute and Print)
// ---------------------------------------------------------------------------

procedure TVittixReport.ConfigureRenderer(ARenderer: TReportRenderer);
begin
  ARenderer.Parameters.Assign(FParameters);
  ARenderer.TwoPassRendering := FTwoPassRendering;
end;

// ---------------------------------------------------------------------------
//  Execute — modal preview
// ---------------------------------------------------------------------------

procedure TVittixReport.Execute;
var
  Model    : TReportModel;
  Renderer : TReportRenderer;
  Frm      : TForm;
  Preview  : TVittixReportPreview;
  Toolbar  : TPanel;
  BtnClose, BtnPrev, BtnNext, BtnSavePDF   : TButton;
  BtnZoomIn, BtnZoomOut, BtnZoom100: TButton;
  BtnFitPage, BtnFitWidth          : TButton;
  NavHelp  : TPreviewNavHelper;
  ExportDoc: TReportExportDocument;
  Engine: TReportEngine;
begin
  if FReportJSON = '' then
    raise Exception.Create(
      'No report design loaded. Call LoadFromFile first.');

  Model := TReportSerializer.LoadFromJSON(FReportJSON);
  try
    ExportDoc := nil;
    Renderer := TReportRenderer.Create;
    try
      // Capture the semantic export document as well, so the preview's
      // "Save PDF" button can produce a Vector PDF after the engine and
      // renderer - both freed by this method below - are gone.  (Render does
      // NOT free the engine; the caller owns it.)
      ExportDoc := TReportExportDocument.Create;
      Renderer.ExportDocument := ExportDoc;
      ConfigureRenderer(Renderer);
      Engine := CreateEngine(Model);
      try
        Renderer.Render(Engine, Model.PageSettings.PageWidth, Model.PageSettings.PageHeight);
        if not CheckLargeReport(Engine.PageCount) then
          Exit;
      finally
        Engine.DetachDataSet;
        Engine.Free;
      end;

      NavHelp := TPreviewNavHelper.Create;
      try
        Frm := TForm.Create(nil);
        try
          Frm.Caption  := Model.Title + ' — Preview';
          Frm.Width    := 900;
          Frm.Height   := 700;
          Frm.Position := poScreenCenter;

          Toolbar            := TPanel.Create(Frm);
          Toolbar.Parent     := Frm;
          Toolbar.Align      := alTop;
          Toolbar.Height     := 40;
          Toolbar.BevelOuter := bvNone;

          BtnClose             := TButton.Create(Frm);
          BtnClose.Parent      := Toolbar;
          BtnClose.Caption     := 'Close';
          BtnClose.Left        := 8;   BtnClose.Top := 4;
          BtnClose.Width       := 72;
          BtnClose.ModalResult := mrCancel;

          BtnPrev         := TButton.Create(Frm);
          BtnPrev.Parent  := Toolbar;
          BtnPrev.Caption := '< Prev';
          BtnPrev.Left    := 92;   BtnPrev.Top := 4;  BtnPrev.Width := 72;

          BtnNext         := TButton.Create(Frm);
          BtnNext.Parent  := Toolbar;
          BtnNext.Caption := 'Next >';
          BtnNext.Left    := 172;  BtnNext.Top := 4;  BtnNext.Width := 72;

          BtnSavePDF         := TButton.Create(Frm);
          BtnSavePDF.Parent  := Toolbar;
          BtnSavePDF.Caption := 'Save PDF...';
          BtnSavePDF.Left    := 250; BtnSavePDF.Top := 4; BtnSavePDF.Width := 88;

          BtnZoomOut         := TButton.Create(Frm);
          BtnZoomOut.Parent  := Toolbar;
          BtnZoomOut.Caption := 'Zoom -';
          BtnZoomOut.Left    := 342; BtnZoomOut.Top := 4; BtnZoomOut.Width := 72;

          BtnZoomIn         := TButton.Create(Frm);
          BtnZoomIn.Parent  := Toolbar;
          BtnZoomIn.Caption := 'Zoom +';
          BtnZoomIn.Left    := 422; BtnZoomIn.Top := 4;  BtnZoomIn.Width := 72;

          BtnZoom100         := TButton.Create(Frm);
          BtnZoom100.Parent  := Toolbar;
          BtnZoom100.Caption := '100%';
          BtnZoom100.Left    := 502; BtnZoom100.Top := 4; BtnZoom100.Width := 60;

          BtnFitPage         := TButton.Create(Frm);
          BtnFitPage.Parent  := Toolbar;
          BtnFitPage.Caption := 'Fit Page';
          BtnFitPage.Left    := 570; BtnFitPage.Top := 4; BtnFitPage.Width := 72;

          BtnFitWidth         := TButton.Create(Frm);
          BtnFitWidth.Parent  := Toolbar;
          BtnFitWidth.Caption := 'Fit Width';
          BtnFitWidth.Left    := 650; BtnFitWidth.Top := 4; BtnFitWidth.Width := 72;

          Preview        := TVittixReportPreview.Create(Frm);
          Preview.Parent := Frm;
          Preview.Align  := alClient;
          Preview.LoadFromRenderer(Renderer);

          NavHelp.Preview      := Preview;
          NavHelp.Renderer     := Renderer;
          BtnPrev.OnClick      := NavHelp.PrevClick;
          BtnNext.OnClick      := NavHelp.NextClick;
          BtnZoomIn.OnClick    := NavHelp.ZoomInClick;
          BtnZoomOut.OnClick   := NavHelp.ZoomOutClick;
          BtnFitWidth.OnClick  := NavHelp.FitWidthClick;
          BtnFitPage.OnClick   := NavHelp.FitPageClick;
          BtnZoom100.OnClick   := NavHelp.ZoomResetClick;
          BtnSavePDF.OnClick  := NavHelp.SaveClick;

          Frm.ShowModal;
        finally
          Frm.Free;
        end;
      finally
        NavHelp.Free;
      end;
    finally
      Renderer.Free;
      ExportDoc.Free;   // nil-safe; owns the export document for the modal preview
    end;
  finally
    Model.Free;
  end;
end;

// ---------------------------------------------------------------------------
//  Print
// ---------------------------------------------------------------------------

procedure TVittixReport.Print;
begin
  Print(DefaultPrintJobOptions);
end;

procedure TVittixReport.Print(const AOptions: TPrintJobOptions);
var
  Model  : TReportModel;
  Renderer: TReportRenderer;
  Engine: TReportEngine;
begin
  if FReportJSON = '' then
    raise Exception.Create('No report design loaded.');

  Model := TReportSerializer.LoadFromJSON(FReportJSON);
  try
    Renderer := TReportRenderer.Create;
    try
      ConfigureRenderer(Renderer);
      Engine := CreateEngine(Model);
      try
        Renderer.Render(Engine, Model.PageSettings.PageWidth, Model.PageSettings.PageHeight);
        if not CheckLargeReport(Engine.PageCount) then
          Exit;
      finally
        Engine.DetachDataSet;
        Engine.Free;
      end;
      Renderer.Print(AOptions);
    finally
      Renderer.Free;
    end;
  finally
    Model.Free;
  end;
end;

// ---------------------------------------------------------------------------
//  ExportToPDF  (default: native Vector PDF)
//
//  Since the Vector PDF migration the default PDF export is the native vector
//  writer.  It needs no printer driver and supports silent / server-side
//  export.  The printer-based implementation is preserved unchanged as
//  ExportToPrinterPDF (compatibility path).
// ---------------------------------------------------------------------------

procedure TVittixReport.ExportToPDF(const AFileName: string);
begin
  ExportToVectorPDF(AFileName);
end;

// ---------------------------------------------------------------------------
//  Shared prepare-and-run export helpers
// ---------------------------------------------------------------------------

{ Loads the model, prepares a fresh engine and hands it to ARun. The engine
  is detached and freed even when ARun raises. }
procedure TVittixReport.RunPreparedEngine(const ARun: TPreparedEngineProc);
var
  Model  : TReportModel;
  Engine : TReportEngine;
begin
  if not Assigned(ARun) then
    raise Exception.Create('Export callback is not assigned.');
  if FReportJSON = '' then
    raise Exception.Create('No report design loaded.');

  Model := TReportSerializer.LoadFromJSON(FReportJSON);
  try
    Engine := CreateEngine(Model);
    try
      Engine.Prepare;
      if not CheckLargeReport(Engine.PageCount) then
        Exit;
      ARun(Engine);
    finally
      Engine.DetachDataSet;
      Engine.Free;
    end;
  finally
    Model.Free;
  end;
end;

{ Core of the export-document family (Vector PDF / HTML / XLSX): the engine
  captures into a fresh TReportExportDocument owned here; ARun receives it.
  Callers must have validated the stream (if any) before calling — the
  stream overload below enforces the original check order. }
procedure TVittixReport.PreparedExportDocBody(
  Model: TReportModel; const ARun: TPreparedExportDocProc);
var
  Engine : TReportEngine;
  ExportDoc: TReportExportDocument;
begin
  ExportDoc := TReportExportDocument.Create;
  try
    Engine := CreateEngine(Model);
    try
      Engine.ExportDocument := ExportDoc;
      Engine.Prepare;
      if not CheckLargeReport(Engine.PageCount) then
        Exit;
      ARun(ExportDoc);
    finally
      Engine.DetachDataSet;
      Engine.Free;
    end;
  finally
    ExportDoc.Free;
  end;
end;

procedure TVittixReport.RunPreparedExportDoc(
  const ARun: TPreparedExportDocProc);
var
  Model: TReportModel;
begin
  if not Assigned(ARun) then
    raise Exception.Create('Export callback is not assigned.');
  if FReportJSON = '' then
    raise Exception.Create('No report design loaded.');

  Model := TReportSerializer.LoadFromJSON(FReportJSON);
  try
    PreparedExportDocBody(Model, ARun);
  finally
    Model.Free;
  end;
end;

procedure TVittixReport.RunPreparedExportDoc(
  AStream: TStream; const ARun: TPreparedExportDocProc);
var
  Model: TReportModel;
begin
  if not Assigned(ARun) then
    raise Exception.Create('Export callback is not assigned.');
  if FReportJSON = '' then
    raise Exception.Create('No report design loaded.');
  if not Assigned(AStream) then
    raise EArgumentNilException.Create('AStream');

  Model := TReportSerializer.LoadFromJSON(FReportJSON);
  try
    PreparedExportDocBody(Model, ARun);
  finally
    Model.Free;
  end;
end;

type
  { What one export writes and where to. Its methods are the callbacks of the
    helpers above; Free Pascal 3.2 has no anonymous methods. }
  TExportJob = class
  public
    FileName: string;
    Stream: TStream;
    CSVOptions: TReportCSVOptions;
    Exporter: IReportExporter;
    constructor Create(const AFileName: string; AStream: TStream = nil);
    procedure PrinterPDF(const AEngine: TReportEngine);
    procedure Custom(const AEngine: TReportEngine);
    procedure VectorPDF(const ADoc: TReportExportDocument);
    procedure HTML(const ADoc: TReportExportDocument);
    procedure XLSX(const ADoc: TReportExportDocument);
    procedure CSV(const ADoc: TReportExportDocument);
  end;

constructor TExportJob.Create(const AFileName: string; AStream: TStream);
begin
  inherited Create;
  FileName := AFileName;
  Stream := AStream;
end;

procedure TExportJob.PrinterPDF(const AEngine: TReportEngine);
begin
  TReportPDFExporter.ExportToFile(AEngine.Pages, FileName);
end;

procedure TExportJob.Custom(const AEngine: TReportEngine);
begin
  Exporter.ExportPages(AEngine.Pages, FileName);
end;

procedure TExportJob.VectorPDF(const ADoc: TReportExportDocument);
begin
  if Assigned(Stream) then
    TReportVectorPDFExporter.ExportDocument(ADoc, Stream)
  else
    TReportVectorPDFExporter.ExportDocument(ADoc, FileName);
end;

procedure TExportJob.HTML(const ADoc: TReportExportDocument);
begin
  if Assigned(Stream) then
    TReportHTMLExporter.ExportDocument(ADoc, Stream)
  else
    TReportHTMLExporter.ExportDocument(ADoc, FileName);
end;

procedure TExportJob.XLSX(const ADoc: TReportExportDocument);
begin
  if Assigned(Stream) then
    TReportXLSXExporter.ExportToStream(ADoc.Pages, Stream)
  else
    TReportXLSXExporter.ExportToFile(ADoc.Pages, FileName);
end;

procedure TExportJob.CSV(const ADoc: TReportExportDocument);
begin
  if Assigned(Stream) then
    TReportCSVExporter.ExportToStream(ADoc.Pages, Stream, CSVOptions)
  else
    TReportCSVExporter.ExportToFile(ADoc.Pages, FileName, CSVOptions);
end;

// ---------------------------------------------------------------------------
//  ExportToPrinterPDF  (legacy / compatibility: Windows printer driver)
// ---------------------------------------------------------------------------

procedure TVittixReport.ExportToPrinterPDF(const AFileName: string);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create(AFileName);
  try
    RunPreparedEngine(Job.PrinterPDF);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToVectorPDF(const AFileName: string);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create(AFileName);
  try
    RunPreparedExportDoc(Job.VectorPDF);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToVectorPDF(AStream: TStream);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create('', AStream);
  try
    RunPreparedExportDoc(AStream, Job.VectorPDF);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToHTML(const AFileName: string);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create(AFileName);
  try
    RunPreparedExportDoc(Job.HTML);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToHTML(AStream: TStream);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create('', AStream);
  try
    RunPreparedExportDoc(AStream, Job.HTML);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToXLSX(const AFileName: string);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create(AFileName);
  try
    RunPreparedExportDoc(Job.XLSX);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToXLSX(AStream: TStream);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create('', AStream);
  try
    RunPreparedExportDoc(AStream, Job.XLSX);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToCSV(const AFileName: string);
begin
  ExportToCSV(AFileName, TReportCSVOptions.Defaults);
end;

procedure TVittixReport.ExportToCSV(AStream: TStream);
begin
  ExportToCSV(AStream, TReportCSVOptions.Defaults);
end;

procedure TVittixReport.ExportToCSV(const AFileName: string;
  const AOptions: TReportCSVOptions);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create(AFileName);
  try
    Job.CSVOptions := AOptions;
    RunPreparedExportDoc(Job.CSV);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToCSV(AStream: TStream;
  const AOptions: TReportCSVOptions);
var
  Job: TExportJob;
begin
  Job := TExportJob.Create('', AStream);
  try
    Job.CSVOptions := AOptions;
    RunPreparedExportDoc(AStream, Job.CSV);
  finally
    Job.Free;
  end;
end;

procedure TVittixReport.ExportToText(const AFileName: string);
var
  Model     : TReportModel;
  Primary   : TDataSet;
  NamedDS   : TDictionary<string, TDataSet>;
  PrimaryUDS: TVittixUserDataSet;
  NamedUDS  : TDictionary<string, TVittixUserDataSet>;
begin
  if FReportJSON = '' then
    raise Exception.Create('No report design loaded.');

  Model := nil;
  NamedDS := nil;
  NamedUDS := nil;
  try
    Model := TReportSerializer.LoadFromJSON(FReportJSON);
    if FUserDataSets.Count > 0 then
    begin
      BuildNamedUserDataSets(PrimaryUDS, NamedUDS);
      TReportTextExporter.ExportUserDataSetToFile(
        Model, PrimaryUDS, NamedUDS, FParameters, AFileName);
    end
    else
    begin
      BuildNamedDataSets(Primary, NamedDS);
      TReportTextExporter.ExportToFile(
        Model, Primary, NamedDS, FParameters, AFileName);
    end;
  finally
    NamedUDS.Free;
    NamedDS.Free;
    Model.Free;
  end;
end;

procedure TVittixReport.ExportWith(const AExporter: IReportExporter;
  const AFileName: string);
var
  Job: TExportJob;
begin
  if not Assigned(AExporter) then
    raise Exception.Create('Report exporter is not assigned.');

  Job := TExportJob.Create(AFileName);
  try
    Job.Exporter := AExporter;
    RunPreparedEngine(Job.Custom);
  finally
    Job.Free;
  end;
end;

// ---------------------------------------------------------------------------
//  CheckLargeReport
// ---------------------------------------------------------------------------

function TVittixReport.CheckLargeReport(APageCount: Integer): Boolean;
begin
  Result := True; // default: continue
  if (FLargeReportThreshold > 0) and (APageCount > FLargeReportThreshold) and
     Assigned(FOnLargeReport) then
    FOnLargeReport(Self, APageCount, Result);
end;

end.
