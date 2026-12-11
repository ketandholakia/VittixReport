unit Test.Vittix.Report.ImagePathPolicy;

{
  R-15: opt-in policy for file paths supplied by the data field of a
  data-bound image object.

  Defaults keep the legacy behavior (any path, UNC included). With
  ImageRootPath / BlockUncImagePaths / OnResolveImagePath configured on the
  engine (the component copies them), a refused path renders as a blank
  image in preview AND in export capture.

  Engine tests observe the result through the export capture: a raster image
  appears as a command only if Draw loaded it; vector files (.svg/.emf/.wmf)
  are captured by file path alone, which exercises the capture-side check.
  No network share is touched: UNC decisions are asserted on the pure
  function and on the engine policy method, never by opening a UNC path.
}

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Data.DB,
  Datasnap.DBClient,
  Vittix.Report.Model,
  Vittix.Report.Engine,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Export.Commands,
  Vittix.Report.Component;

type
  [TestFixture]
  TImagePathPolicyTests = class
  private
    FBase: string;     // unique temp folder for the test
    FRoot: string;     // allowed image root, contains ok.bmp / ok.svg
    FOutside: string;  // sibling folder outside the root
    FVeto: Boolean;
    FRaise: Boolean;
    FRewriteTo: string;
    FSeenPath: string;
    FEventCalls: Integer;
    procedure OnResolve(Sender: TObject; var APath: string; var AAllow: Boolean);
    procedure WriteBmp(const AFileName: string);
    function RunEngine(const AFieldValue: string;
      const AConfigure: TProc<TReportEngine>): TArray<string>;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;

    // ---- pure policy function ----
    [Test] procedure Test_Pure_DefaultAllowsEverythingUnchanged;
    [Test] procedure Test_Pure_BlockUnc_RejectsUncAndDevicePaths;
    [Test] procedure Test_Pure_BlockUnc_AllowsLocalAndRelative;
    [Test] procedure Test_Pure_Root_AllowsInsideAndResolvesRelative;
    [Test] procedure Test_Pure_Root_RejectsEscapes;
    [Test] procedure Test_Pure_Root_SiblingPrefixFolder_Rejected;
    [Test] procedure Test_Pure_Root_CaseInsensitive;
    [Test] procedure Test_Pure_DataUri_DoesNotRaise;

    // ---- engine / capture ----
    [Test] procedure Test_Engine_Default_LoadsPathOutsideAnyRoot_Legacy;
    [Test] procedure Test_Engine_Root_RasterInside_Loads;
    [Test] procedure Test_Engine_Root_RasterOutside_Blank;
    [Test] procedure Test_Engine_Root_RelativeValue_ResolvesUnderRoot;
    [Test] procedure Test_Engine_Root_VectorOutside_NotCaptured;
    [Test] procedure Test_Engine_Root_VectorInside_Captured;
    [Test] procedure Test_Engine_Event_Veto_Blank;
    [Test] procedure Test_Engine_Event_Rewrite_LoadsRedirected;
    [Test] procedure Test_Engine_Event_Raises_FailsClosed;
    [Test] procedure Test_Engine_Event_StillSubjectToRoot;
    [Test] procedure Test_Engine_BlockUnc_PolicyMethodRefusesUnc;
    [Test] procedure Test_Engine_Base64_NotAffectedByRoot;

    // ---- component wiring ----
    [Test] procedure Test_Component_PolicyCopiedToEngine;
  end;

implementation

uses
  Winapi.Windows,
  System.IOUtils,
  System.Types,
  System.UITypes,
  Vcl.Graphics,
  Vittix.Report.Context,
  Vittix.Report.Utils;

const
  // 1x1 transparent PNG, base64 (inline-image data field alternative)
  TinyPngB64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

procedure TImagePathPolicyTests.OnResolve(Sender: TObject; var APath: string;
  var AAllow: Boolean);
begin
  Inc(FEventCalls);
  FSeenPath := APath;
  if FRaise then
    raise Exception.Create('handler failure');
  if FVeto then
    AAllow := False;
  if FRewriteTo <> '' then
    APath := FRewriteTo;
end;

procedure TImagePathPolicyTests.WriteBmp(const AFileName: string);
var
  Bmp: Vcl.Graphics.TBitmap;
begin
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.SetSize(8, 8);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(Rect(0, 0, 8, 8));
    Bmp.SaveToFile(AFileName);
  finally
    Bmp.Free;
  end;
end;

procedure TImagePathPolicyTests.Setup;
begin
  FBase := TPath.Combine(TPath.GetTempPath, 'vittix_r15_' + TGUID.NewGuid.ToString);
  FRoot := TPath.Combine(FBase, 'root');
  FOutside := TPath.Combine(FBase, 'outside');
  TDirectory.CreateDirectory(FRoot);
  TDirectory.CreateDirectory(FOutside);
  WriteBmp(TPath.Combine(FRoot, 'ok.bmp'));
  WriteBmp(TPath.Combine(FOutside, 'out.bmp'));
  // Vector files are captured by path alone (FileExists + extension).
  TFile.WriteAllText(TPath.Combine(FRoot, 'ok.svg'), '<svg xmlns="http://www.w3.org/2000/svg"/>');
  TFile.WriteAllText(TPath.Combine(FOutside, 'out.svg'), '<svg xmlns="http://www.w3.org/2000/svg"/>');
  FVeto := False;
  FRaise := False;
  FRewriteTo := '';
  FSeenPath := '';
  FEventCalls := 0;
end;

procedure TImagePathPolicyTests.TearDown;
begin
  if TDirectory.Exists(FBase) then
    TDirectory.Delete(FBase, True);
end;

function TImagePathPolicyTests.RunEngine(const AFieldValue: string;
  const AConfigure: TProc<TReportEngine>): TArray<string>;
var
  Model: TReportModel;
  Band: TReportBand;
  Img: TReportImageObject;
  DS: TClientDataSet;
  Doc: TReportExportDocument;
  Engine: TReportEngine;
  Page: TReportExportPage;
  Cmd: TReportExportCommand;
  List: TList<string>;
begin
  DS := TClientDataSet.Create(nil);
  DS.FieldDefs.Add('Img', ftString, 2000);
  DS.CreateDataSet;
  DS.AppendRecord([AFieldValue]);
  DS.First;

  Model := TReportModel.Create;
  Band := TReportBand.Create;
  Band.BandType := btPageHeader;
  Band.Height := 200;
  Img := TReportImageObject.Create;
  Img.Bounds := Rect(10, 10, 110, 60);
  Img.DataField := 'Img';
  Band.Children.Add(Img);
  Model.Objects.Add(Band);

  Doc := TReportExportDocument.Create;
  Engine := TReportEngine.Create(Model, DS, nil, nil);
  List := TList<string>.Create;
  try
    Engine.ExportDocument := Doc;
    if Assigned(AConfigure) then
      AConfigure(Engine);
    Engine.Prepare;
    for Page in Doc.Pages do
      for Cmd in Page.Commands do
        if Cmd is TReportExportImageCommand then
          List.Add(TReportExportImageCommand(Cmd).Source);
    Result := List.ToArray;
  finally
    List.Free;
    Doc.Free;
    Engine.Free;
    Model.Free;
    DS.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Pure function
// ---------------------------------------------------------------------------

procedure TImagePathPolicyTests.Test_Pure_DefaultAllowsEverythingUnchanged;
var
  P, R: string;
begin
  for P in ['C:\imgs\a.png', '\\host\share\a.png', 'rel\a.png', '..\a.png',
            '\\?\C:\a.png'] do
  begin
    Assert.IsTrue(ApplyImagePathPolicy(P, '', False, R), 'default must allow ' + P);
    Assert.AreEqual(P, R, 'default must not rewrite ' + P);
  end;
end;

procedure TImagePathPolicyTests.Test_Pure_BlockUnc_RejectsUncAndDevicePaths;
var
  P, R: string;
begin
  for P in ['\\host\share\a.png', '//host/share/a.png', '\\?\C:\a.png',
            '\\.\pipe\x', '\\127.0.0.1\c$\a.png'] do
    Assert.IsFalse(ApplyImagePathPolicy(P, '', True, R), 'must block ' + P);
end;

procedure TImagePathPolicyTests.Test_Pure_BlockUnc_AllowsLocalAndRelative;
var
  P, R: string;
begin
  for P in ['C:\imgs\a.png', 'rel\a.png', 'a.png'] do
  begin
    Assert.IsTrue(ApplyImagePathPolicy(P, '', True, R), 'must allow ' + P);
    Assert.AreEqual(P, R);
  end;
end;

procedure TImagePathPolicyTests.Test_Pure_Root_AllowsInsideAndResolvesRelative;
var
  R: string;
begin
  Assert.IsTrue(ApplyImagePathPolicy('C:\imgs\sub\a.png', 'C:\imgs', False, R));
  Assert.AreEqual('C:\imgs\sub\a.png', R);

  Assert.IsTrue(ApplyImagePathPolicy('logos\a.png', 'C:\imgs', False, R));
  Assert.AreEqual('C:\imgs\logos\a.png', R, 'relative resolves against the root');

  Assert.IsTrue(ApplyImagePathPolicy('C:\imgs\sub\..\a.png', 'C:\imgs\', False, R));
  Assert.AreEqual('C:\imgs\a.png', R, 'dot segments normalized, trailing slash on root ok');
end;

procedure TImagePathPolicyTests.Test_Pure_Root_RejectsEscapes;
var
  P, R: string;
begin
  for P in ['..\a.png', 'sub\..\..\a.png', 'C:\imgs\..\a.png',
            'D:\imgs\a.png', '\a.png', '\\host\share\a.png'] do
    Assert.IsFalse(ApplyImagePathPolicy(P, 'C:\imgs', False, R), 'must reject ' + P);
end;

procedure TImagePathPolicyTests.Test_Pure_Root_SiblingPrefixFolder_Rejected;
var
  R: string;
begin
  // "C:\imgs2" starts with the text "C:\imgs" but is a different folder.
  Assert.IsFalse(ApplyImagePathPolicy('C:\imgs2\a.png', 'C:\imgs', False, R));
  Assert.IsFalse(ApplyImagePathPolicy('C:\imgs', 'C:\imgs', False, R),
    'the root folder itself is not a file inside it');
end;

procedure TImagePathPolicyTests.Test_Pure_Root_CaseInsensitive;
var
  R: string;
begin
  Assert.IsTrue(ApplyImagePathPolicy('c:\IMGS\a.png', 'C:\imgs', False, R));
end;

procedure TImagePathPolicyTests.Test_Pure_DataUri_DoesNotRaise;
var
  R: string;
begin
  // Inline data values reach the policy too (it decides "may this be tried
  // as a file?"); malformed-as-path values must never raise.
  Assert.WillNotRaise(
    procedure
    begin
      ApplyImagePathPolicy('data:image/png;base64,' + TinyPngB64, 'C:\imgs', False, R);
      ApplyImagePathPolicy(TinyPngB64, 'C:\imgs', True, R);
    end);
end;

// ---------------------------------------------------------------------------
// Engine / capture
// ---------------------------------------------------------------------------

procedure TImagePathPolicyTests.Test_Engine_Default_LoadsPathOutsideAnyRoot_Legacy;
var
  Srcs: TArray<string>;
begin
  Srcs := RunEngine(TPath.Combine(FOutside, 'out.bmp'), nil);
  Assert.AreEqual(1, Length(Srcs), 'no policy configured = legacy: any path loads');
end;

procedure TImagePathPolicyTests.Test_Engine_Root_RasterInside_Loads;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  Srcs := RunEngine(TPath.Combine(FRoot, 'ok.bmp'),
    procedure(E: TReportEngine) begin E.ImageRootPath := Root; end);
  Assert.AreEqual(1, Length(Srcs));
end;

procedure TImagePathPolicyTests.Test_Engine_Root_RasterOutside_Blank;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  // The file exists and is a valid BMP; the policy must still refuse it.
  Srcs := RunEngine(TPath.Combine(FOutside, 'out.bmp'),
    procedure(E: TReportEngine) begin E.ImageRootPath := Root; end);
  Assert.AreEqual(0, Length(Srcs), 'a path outside ImageRootPath must render blank');
end;

procedure TImagePathPolicyTests.Test_Engine_Root_RelativeValue_ResolvesUnderRoot;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  Srcs := RunEngine('ok.bmp',
    procedure(E: TReportEngine) begin E.ImageRootPath := Root; end);
  Assert.AreEqual(1, Length(Srcs), 'relative value resolves against the root, not the CWD');
  Assert.AreEqual(TPath.Combine(FRoot, 'ok.bmp'), Srcs[0]);
end;

procedure TImagePathPolicyTests.Test_Engine_Root_VectorOutside_NotCaptured;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  // Vector files are captured by FileExists alone (no Draw-loaded picture),
  // so this is the capture-side check.
  Srcs := RunEngine(TPath.Combine(FOutside, 'out.svg'),
    procedure(E: TReportEngine) begin E.ImageRootPath := Root; end);
  Assert.AreEqual(0, Length(Srcs));
end;

procedure TImagePathPolicyTests.Test_Engine_Root_VectorInside_Captured;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  Srcs := RunEngine(TPath.Combine(FRoot, 'ok.svg'),
    procedure(E: TReportEngine) begin E.ImageRootPath := Root; end);
  Assert.AreEqual(1, Length(Srcs));
end;

procedure TImagePathPolicyTests.Test_Engine_Event_Veto_Blank;
var
  Srcs: TArray<string>;
  Path: string;
begin
  Path := TPath.Combine(FRoot, 'ok.bmp');
  FVeto := True;
  Srcs := RunEngine(Path,
    procedure(E: TReportEngine) begin E.OnResolveImagePath := OnResolve; end);
  Assert.AreEqual(0, Length(Srcs), 'a vetoed path must render blank');
  Assert.IsTrue(FEventCalls > 0, 'handler must be consulted');
  Assert.AreEqual(Path, FSeenPath, 'handler receives the raw data value');
end;

procedure TImagePathPolicyTests.Test_Engine_Event_Rewrite_LoadsRedirected;
var
  Srcs: TArray<string>;
begin
  FRewriteTo := TPath.Combine(FRoot, 'ok.bmp');
  Srcs := RunEngine('placeholder-that-does-not-exist.bmp',
    procedure(E: TReportEngine) begin E.OnResolveImagePath := OnResolve; end);
  Assert.AreEqual(1, Length(Srcs), 'a rewritten path is the one that loads');
  Assert.AreEqual(FRewriteTo, Srcs[0]);
end;

procedure TImagePathPolicyTests.Test_Engine_Event_Raises_FailsClosed;
var
  Srcs: TArray<string>;
begin
  FRaise := True;
  Assert.WillNotRaise(
    procedure
    begin
      Srcs := RunEngine(TPath.Combine(FRoot, 'ok.bmp'),
        procedure(E: TReportEngine) begin E.OnResolveImagePath := OnResolve; end);
    end);
  Assert.AreEqual(0, Length(Srcs), 'a failing handler must deny, not allow');
end;

procedure TImagePathPolicyTests.Test_Engine_Event_StillSubjectToRoot;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  // The handler redirects to a file outside the root: the built-in policy
  // still applies to the rewritten path.
  FRewriteTo := TPath.Combine(FOutside, 'out.bmp');
  Srcs := RunEngine(TPath.Combine(FRoot, 'ok.bmp'),
    procedure(E: TReportEngine)
    begin
      E.ImageRootPath := Root;
      E.OnResolveImagePath := OnResolve;
    end);
  Assert.AreEqual(0, Length(Srcs));
end;

procedure TImagePathPolicyTests.Test_Engine_BlockUnc_PolicyMethodRefusesUnc;
var
  Model: TReportModel;
  Engine: TReportEngine;
  Policy: IReportImagePathPolicy;
  Resolved: string;
begin
  Model := TReportModel.Create;
  Engine := TReportEngine.Create(Model, TDataSet(nil), nil, nil);
  try
    Engine.BlockUncImagePaths := True;
    Assert.IsTrue(Supports(Engine, IReportImagePathPolicy, Policy),
      'the engine exposes the policy interface through its hooks');
    Assert.IsFalse(Policy.TryResolveImagePath('\\host\share\a.png', Resolved));
    Assert.IsTrue(Policy.TryResolveImagePath('C:\imgs\a.png', Resolved));
    Engine.BlockUncImagePaths := False;
    Assert.IsTrue(Policy.TryResolveImagePath('\\host\share\a.png', Resolved),
      'default stays permissive');
  finally
    Policy := nil;
    Engine.Free;
    Model.Free;
  end;
end;

procedure TImagePathPolicyTests.Test_Engine_Base64_NotAffectedByRoot;
var
  Srcs: TArray<string>;
  Root: string;
begin
  Root := FRoot;
  // Inline base64 never touches the file system, so the root does not apply.
  // A base64 image has no file Source; assert it still renders by checking
  // that the capture produced one command carrying bytes.
  Srcs := RunEngine('data:image/png;base64,' + TinyPngB64,
    procedure(E: TReportEngine) begin E.ImageRootPath := Root; end);
  Assert.AreEqual(1, Length(Srcs), 'inline base64 image must still render');
end;

// ---------------------------------------------------------------------------
// Component wiring
// ---------------------------------------------------------------------------

procedure TImagePathPolicyTests.Test_Component_PolicyCopiedToEngine;
var
  Comp: TVittixReport;
  Model: TReportModel;
  Engine: TReportEngine;
begin
  Comp := TVittixReport.Create(nil);
  Model := TReportModel.Create;
  try
    Assert.AreEqual('', Comp.ImageRootPath, 'default = unrestricted');
    Assert.IsFalse(Comp.BlockUncImagePaths, 'default = UNC allowed');
    Assert.IsFalse(Assigned(Comp.OnResolveImagePath));

    Comp.ImageRootPath := FRoot;
    Comp.BlockUncImagePaths := True;
    Comp.OnResolveImagePath := OnResolve;
    Engine := Comp.CreateEngine(Model);
    try
      Assert.AreEqual(FRoot, Engine.ImageRootPath);
      Assert.IsTrue(Engine.BlockUncImagePaths);
      Assert.IsTrue(Assigned(Engine.OnResolveImagePath));
    finally
      Engine.Free;
    end;
  finally
    Model.Free;
    Comp.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TImagePathPolicyTests);

end.
