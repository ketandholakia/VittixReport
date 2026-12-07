# VittixReport Windows Installer

Inno Setup 6 script that packages the VittixReport component library and the
standalone Vittix Report Designer into `build\installer\VittixReport-<version>-setup.exe`.

The installer output lands under `build\installer\`, which is already covered by
the repo-wide `build/` gitignore rule — no tracked build output.

## Prerequisites

- Inno Setup 6 (<https://jrsoftware.org/isdl.php>) — default install path is detected
- Built artifacts from the repo (run `build.bat` first, or use the `-build` switch):
  - `build\bpl\VittixReportRuntime.bpl`, `build\bpl\VittixReportDesign.bpl`
  - `build\dcp\VittixReportRuntime.dcp`, `build\dcp\VittixReportDesign.dcp`
  - `vittixdesigner\VittixDesigner.exe` (Win32; a Win64 build under
    `vittixdesigner\Win64\Release\` is picked up automatically if present)
  - `demo\VittixReportDemo.exe`
  - `demo\db\northwind.db` (optional, included automatically when present —
    see `demo\README.md` for the download source)

## Building

```bat
:: compile setup only (artifacts must already exist)
installer\build_installer.bat

:: rebuild everything (packages + designer via build.bat), then compile setup
installer\build_installer.bat -build

:: explicit version string
installer\build_installer.bat 1.0.0
```

Or directly: `ISCC installer\VittixReport.iss /DAppVersion=1.0.0`

The script fails fast with a clear `#error` when required artifacts are missing.

## What the setup installs

```
C:\Program Files (x86)\VittixReport\   (default per-machine target)
  README.md, LICENSE, USER_MANUAL.md, DEVELOPER_MANUAL.md, TESTING.md
  source\            full framework sources incl. ThirdParty\QRCodeGenLib
  packages\          VittixReportRuntime.dpk / VittixReportDesign.dpk (+ dproj, res)
  Bpl\               prebuilt Win32 VittixReportRuntime/Design .bpl + .dcp (Delphi 12)
  vittixdesigner\    VittixDesigner.exe   (see designer-lookup note below)
  demo\              VittixReportDemo.exe + sources, db\, vrt\ sample reports
```

Components: **core** (always installed) and **demo** (optional; included in the
"Full" installation type).

## RAD Studio integration (optional task)

When "Integrate with RAD Studio" is ticked (only offered when a supported IDE
is detected), the installer, per-user (HKCU — no admin rights needed):

- registers `VittixReportDesign.bpl` in `Known Packages` so the
  **Vittix Reporting** palette page (with `TVittixReport`) appears —
  **restart RAD Studio once** after installation;
- appends `<install>\source` and `<install>\Bpl` to the Library **Win32**
  search path and `<install>\source` to the **Win64** search path for every
  detected BDS version (23.0 = Delphi 12; 24.0 = Delphi 13, for which the
  packages should be recompiled from the installed `packages\` projects —
  the prebuilt BPL/DCP are Delphi 12 binaries and are only registered with
  a Delphi 12 IDE).

The design-time BPL loads `VittixReportRuntime.bpl` from the same folder;
the IDE resolves package dependencies through the added `Bpl\` search path
entry, so no system `PATH` change is required.

**Designer lookup from the IDE:** `TVittixReport`'s component editor locates
the standalone designer via its documented fallback chain
(`..\vittixdesigner\VittixDesigner.exe` relative to the design BPL — see
`source\Vittix.Report.ComponentEditor.pas`). The install layout satisfies
that lookup, so double-clicking `TVittixReport` opens the designer directly.

## Uninstall

Standard Windows "Apps & features" / Start-menu uninstall. The uninstaller
also removes the registry entries it created: Known Packages value, library
search path segments (restoring the exact pre-install value), and shortcuts.
Files added by the user under the install folder (e.g. edited reports) are
left in place if the folder is not empty, per Inno Setup defaults.

## Silent / scripted installation

```bat
:: per-machine (default), no IDE integration
VittixReport-1.0.0-setup.exe /VERYSILENT /TASKS=""

:: per-user, with IDE integration
VittixReport-1.0.0-setup.exe /VERYSILENT /CURRENTUSER /TASKS="idesetup"

:: demo only
VittixReport-1.0.0-setup.exe /VERYSILENT /TYPE=compact /COMPONENTS="core" /MERGETASKS=""
```

## Note on the feature freeze

This installer is packaging infrastructure only: it installs existing build
outputs and repository files as-is and touches no component source. All
installer code lives in this `installer\` directory (new files only), so it
does not conflict with the v1.0 feature freeze.
