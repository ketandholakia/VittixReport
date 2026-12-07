; ---------------------------------------------------------------------------
; VittixReport setup script (Inno Setup 6)
;
; Packages the VittixReport Delphi component library and the standalone
; Vittix Report Designer into a single Windows installer:
;
;   - source\            full framework sources (incl. vendored QRCodeGenLib)
;   - packages\          runtime + design-time .dpk/.dproj package projects
;   - Bpl\               prebuilt Win32 .bpl/.dcp files (Delphi 12 / BDS 23.0)
;   - vittixdesigner\    the standalone Vittix Report Designer executable
;   - demo\              demo application, sample .vrt reports, SQLite data
;   - documentation      README, user/developer manuals, testing notes, MIT license
;
; Optional RAD Studio integration ("Integrate with RAD Studio" task):
;   - registers VittixReportDesign.bpl under HKCU Known Packages (BDS 23.0)
;     so the "Vittix Reporting" palette page appears after an IDE restart
;   - appends source\ and Bpl\ to the Library Win32/Win64 search paths
;     (all detected BDS versions: 23.0 Delphi 12, 24.0 Delphi 13)
;   - the component editor finds VittixDesigner.exe via the documented
;     lookup ("..\vittixdesigner\VittixDesigner.exe" relative to the BPL),
;     so double-clicking TVittixReport works out of the box
;
; Build:  installer\build_installer.bat   (or ISCC installer\VittixReport.iss)
; ---------------------------------------------------------------------------

#define AppName "VittixReport"
#ifndef AppVersion
#define AppVersion "1.0.0"
#endif

; Script lives in <repo>\installer, so the repo root is one level up.
; RemoveBackslashUnlessRoot normalizes SourcePath with/without trailing backslash.
#define RepoRoot ExtractFilePath(RemoveBackslashUnlessRoot(SourcePath))

; --- build-artifact guards ---------------------------------------------------
#if !FileExists(RepoRoot + "build\bpl\VittixReportRuntime.bpl")
#error "build\bpl\VittixReportRuntime.bpl not found. Run build.bat (or installer\build_installer.bat -build) first."
#endif
#if !FileExists(RepoRoot + "build\bpl\VittixReportDesign.bpl")
#error "build\bpl\VittixReportDesign.bpl not found. Run build.bat (or installer\build_installer.bat -build) first."
#endif
#if !FileExists(RepoRoot + "build\dcp\VittixReportRuntime.dcp")
#error "build\dcp\VittixReportRuntime.dcp not found. Run build.bat first."
#endif
#if !FileExists(RepoRoot + "vittixdesigner\VittixDesigner.exe")
#error "vittixdesigner\VittixDesigner.exe not found. Run build.bat first."
#endif

[Setup]
AppId={{B7E91D42-8C3A-4F6E-9D25-1A0C7E4B8F63}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Ketan Dholakia
AppCopyright=Copyright (c) 2026 Ketan Dholakia
DefaultDirName={autopf}\VittixReport
DefaultGroupName=VittixReport
PrivilegesRequiredOverridesAllowed=dialog
LicenseFile={#RepoRoot}LICENSE
SetupIconFile={#RepoRoot}branding\vittix-report.ico
UninstallDisplayIcon={app}\vittixdesigner\VittixDesigner.exe
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
OutputDir=..\build\installer
OutputBaseFilename=VittixReport-{#AppVersion}-setup
SetupLogging=yes

[Types]
Name: "full"; Description: "Full installation (component library, designer, demo)"; Flags: iscustom
Name: "compact"; Description: "Component library and designer only (no demo)"

[Components]
Name: "core"; Description: "VittixReport sources, packages, prebuilt BPL/DCP and Report Designer"; Types: full compact; Flags: fixed
Name: "demo"; Description: "Demo application, sample reports and SQLite databases"; Types: full

[Tasks]
Name: "idesetup"; Description: "Integrate with RAD Studio (register design-time package, add library search paths)"; Check: DelphiInstalled
Name: "desktopicon"; Description: "Create a &desktop shortcut for Vittix Report Designer"; Flags: unchecked

[Files]
; --- documentation -----------------------------------------------------------
Source: "{#RepoRoot}README.md"; DestDir: "{app}"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}LICENSE"; DestDir: "{app}"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}USER_MANUAL.md"; DestDir: "{app}"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}DEVELOPER_MANUAL.md"; DestDir: "{app}"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}TESTING.md"; DestDir: "{app}"; Components: core; Flags: ignoreversion

; --- framework sources (recursive, incl. ThirdParty\QRCodeGenLib) ------------
Source: "{#RepoRoot}source\*"; DestDir: "{app}\source"; Components: core; Excludes: "__history,__history\*,*\__history\*,*.dcu,*.local,*.identcache,*.~*,*.bak"; Flags: recursesubdirs createallsubdirs ignoreversion

; --- package projects ---------------------------------------------------------
Source: "{#RepoRoot}packages\*.dpk"; DestDir: "{app}\packages"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}packages\*.dproj"; DestDir: "{app}\packages"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}packages\*.res"; DestDir: "{app}\packages"; Components: core; Flags: ignoreversion

; --- prebuilt Win32 packages (BDS 23.0) ---------------------------------------
Source: "{#RepoRoot}build\bpl\*.bpl"; DestDir: "{app}\Bpl"; Components: core; Flags: ignoreversion
Source: "{#RepoRoot}build\dcp\*.dcp"; DestDir: "{app}\Bpl"; Components: core; Flags: ignoreversion

; --- standalone designer -------------------------------------------------------
; Installed under vittixdesigner\ so the IDE component editor's documented
; fallback (..\vittixdesigner\VittixDesigner.exe relative to the BPL) resolves.
Source: "{#RepoRoot}vittixdesigner\VittixDesigner.exe"; DestDir: "{app}\vittixdesigner"; Components: core; Flags: ignoreversion
#if FileExists(RepoRoot + "vittixdesigner\Win64\Release\VittixDesigner.exe")
Source: "{#RepoRoot}vittixdesigner\Win64\Release\VittixDesigner.exe"; DestDir: "{app}\vittixdesigner\Win64"; Components: core; Flags: ignoreversion
#endif

; --- demo application ----------------------------------------------------------
Source: "{#RepoRoot}demo\VittixReportDemo.exe"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\*.pas"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\*.dfm"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\*.dpr"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\*.dproj"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\*.res"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\README.md"; DestDir: "{app}\demo"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\db\vittixreportdemodb.db"; DestDir: "{app}\demo\db"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\db\vittix_demo_sqlite.sql"; DestDir: "{app}\demo\db"; Components: demo; Flags: ignoreversion
#if FileExists(RepoRoot + "demo\db\northwind.db")
Source: "{#RepoRoot}demo\db\northwind.db"; DestDir: "{app}\demo\db"; Components: demo; Flags: ignoreversion
#endif
Source: "{#RepoRoot}demo\vrt\*.vrt"; DestDir: "{app}\demo\vrt"; Components: demo; Flags: ignoreversion
Source: "{#RepoRoot}demo\vrt\README.md"; DestDir: "{app}\demo\vrt"; Components: demo; Flags: ignoreversion

[Icons]
Name: "{group}\Vittix Report Designer"; Filename: "{app}\vittixdesigner\VittixDesigner.exe"; WorkingDir: "{app}\vittixdesigner"; Comment: "Standalone visual report designer for .vrt reports"
Name: "{group}\Vittix Report Demo"; Filename: "{app}\demo\VittixReportDemo.exe"; WorkingDir: "{app}\demo"; Components: demo; Comment: "Sample-browser style demo: preview, design and export the bundled reports"
Name: "{group}\Sample Reports"; Filename: "{app}\demo\vrt"; Components: demo; Comment: "Sample .vrt report files used by the demo"
Name: "{group}\User Manual"; Filename: "{app}\USER_MANUAL.md"; Comment: "VittixReport user manual"
Name: "{group}\Installation Folder"; Filename: "{app}"
Name: "{group}\Uninstall VittixReport"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Vittix Report Designer"; Filename: "{app}\vittixdesigner\VittixDesigner.exe"; WorkingDir: "{app}\vittixdesigner"; Tasks: desktopicon

[Run]
Filename: "{app}\vittixdesigner\VittixDesigner.exe"; Description: "Launch Vittix Report Designer"; Flags: postinstall nowait skipifsilent unchecked

[Code]
const
  // RAD Studio BDS versions supported for IDE integration.
  // 23.0 = Delphi 12 (ships prebuilt Win32 BPL/DCP), 24.0 = Delphi 13 (compile from source).
  BdsVersionCount = 2;
  StateRootKey = 'Software\VittixReport\Installer';

// PascalScript has no typed array constants; keep the list in one function.
function BdsVersion(const AIndex: Integer): string;
begin
  if AIndex = 0 then
    Result := '23.0'
  else
    Result := '24.0';
end;

function BdsInstalled(const AVersion: string): Boolean;
begin
  Result :=
    RegKeyExists(HKCU, 'Software\Embarcadero\BDS\' + AVersion) or
    RegKeyExists(HKLM, 'Software\Embarcadero\BDS\' + AVersion);
end;

function DelphiInstalled(): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to BdsVersionCount - 1 do
    if BdsInstalled(BdsVersion(I)) then
    begin
      Result := True;
      Exit;
    end;
end;

function DirInSearchPath(const AList, ADir: string): Boolean;
var
  Parts: TStringList;
  I: Integer;
begin
  Result := False;
  Parts := TStringList.Create;
  try
    Parts.StrictDelimiter := True;
    Parts.Delimiter := ';';
    Parts.DelimitedText := AList;
    for I := 0 to Parts.Count - 1 do
      if Lowercase(Trim(RemoveBackslashUnlessRoot(Parts[I]))) =
         Lowercase(Trim(RemoveBackslashUnlessRoot(ADir))) then
      begin
        Result := True;
        Exit;
      end;
  finally
    Parts.Free;
  end;
end;

// Appends ADir to the BDS library search path, preserving the effective
// pre-install value in StateRootKey so uninstall can restore it exactly.
procedure AddSearchPath(const AVersion, ALibSubKey, ADir: string);
var
  LibKey, StateKey, OldVal, NewVal: string;
  HadHkcu: Boolean;
begin
  LibKey := 'Software\Embarcadero\BDS\' + AVersion + '\Library\' + ALibSubKey;
  StateKey := StateRootKey + '\' + AVersion + '\' + ALibSubKey;

  // Effective value: HKCU wins when present, otherwise fall back to HKLM.
  HadHkcu := RegQueryStringValue(HKCU, LibKey, 'Search Path', OldVal);
  if not HadHkcu then
    if not RegQueryStringValue(HKLM, LibKey, 'Search Path', OldVal) then
      OldVal := '';

  if DirInSearchPath(OldVal, ADir) then
    Exit;

  RegWriteStringValue(HKCU, StateKey, 'Original', OldVal);
  RegWriteDWordValue(HKCU, StateKey, 'HadHkcuValue', Ord(HadHkcu));

  if OldVal = '' then
    NewVal := ADir
  else
    NewVal := OldVal + ';' + ADir;
  RegWriteStringValue(HKCU, LibKey, 'Search Path', NewVal);
end;

procedure RemoveSearchPath(const AVersion, ALibSubKey: string);
var
  LibKey, StateKey, OldVal: string;
  HadHkcu: Cardinal;
begin
  LibKey := 'Software\Embarcadero\BDS\' + AVersion + '\Library\' + ALibSubKey;
  StateKey := StateRootKey + '\' + AVersion + '\' + ALibSubKey;

  // Only undo what we changed: if no install-state was recorded, the value
  // was never touched by us (task deselected or separate install).
  if RegQueryStringValue(HKCU, StateKey, 'Original', OldVal) then
  begin
    if RegQueryDWordValue(HKCU, StateKey, 'HadHkcuValue', HadHkcu) and (HadHkcu <> 0) then
      RegWriteStringValue(HKCU, LibKey, 'Search Path', OldVal)
    else
      RegDeleteValue(HKCU, LibKey, 'Search Path');
  end;
  RegDeleteKeyIncludingSubKeys(HKCU, StateKey);
  // Clean up empty keys we may have created, never keys holding other data.
  RegDeleteKeyIfEmpty(HKCU, LibKey);
  RegDeleteKeyIfEmpty(HKCU, 'Software\Embarcadero\BDS\' + AVersion + '\Library');
  RegDeleteKeyIfEmpty(HKCU, 'Software\Embarcadero\BDS\' + AVersion);
  RegDeleteKeyIfEmpty(HKCU, 'Software\Embarcadero\BDS');
  RegDeleteKeyIfEmpty(HKCU, 'Software\Embarcadero');
end;

procedure RegisterKnownPackages;
var
  KnownKey: string;
begin
  // Prebuilt BPLs are Delphi 12 (BDS 23.0) only; a 23.0 IDE must be present.
  if not BdsInstalled('23.0') then
    Exit;
  KnownKey := 'Software\Embarcadero\BDS\23.0\Known Packages';
  RegWriteStringValue(HKCU, KnownKey, ExpandConstant('{app}\Bpl\VittixReportDesign.bpl'),
    'Vittix Report design-time package (palette page: Vittix Reporting)');
end;

procedure UnregisterKnownPackages;
begin
  RegDeleteValue(HKCU, 'Software\Embarcadero\BDS\23.0\Known Packages',
    ExpandConstant('{app}\Bpl\VittixReportDesign.bpl'));
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  I: Integer;
  AppDir: string;
begin
  if CurStep <> ssPostInstall then
    Exit;
  if not WizardIsTaskSelected('idesetup') then
    Exit;

  AppDir := AddBackslash(ExpandConstant('{app}'));
  for I := 0 to BdsVersionCount - 1 do
  begin
    if not BdsInstalled(BdsVersion(I)) then
      Continue;
    AddSearchPath(BdsVersion(I), 'Win32', AppDir + 'source');
    AddSearchPath(BdsVersion(I), 'Win32', AppDir + 'Bpl');
    AddSearchPath(BdsVersion(I), 'Win64', AppDir + 'source');
  end;
  RegisterKnownPackages;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  I: Integer;
begin
  if CurUninstallStep <> usUninstall then
    Exit;

  for I := 0 to BdsVersionCount - 1 do
  begin
    RemoveSearchPath(BdsVersion(I), 'Win32');
    RemoveSearchPath(BdsVersion(I), 'Win64');
  end;
  UnregisterKnownPackages;
  RegDeleteKeyIncludingSubKeys(HKCU, StateRootKey);
  RegDeleteKeyIfEmpty(HKCU, 'Software\VittixReport');
end;
