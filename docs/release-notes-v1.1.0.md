# VittixReport v1.1.0 - Release Notes

> **Status: release candidate in preparation, not yet tagged.** This document
> describes what is on `main` after the `v1.0.1` tag (`3e7f6ba`). The work was
> first scoped as v1.0.2, which was never tagged; it is now v1.1.0 because of
> the new features added since. The tag, installer signing and publication
> follow the release-gate checks at the end of this document.

v1.0.1 and v1.0.0 are unchanged. The new API and the new report-file keys are
opt-in. Some fixes do change what existing reports print; read **Output
changes** before upgrading.

## Output changes

- A group header with **Start New Page** no longer leaves extra blank pages, so
  such reports have fewer pages. On the pages after the first, the column header
  prints only below the group header.
- A data band with **Start New Page** under a page header no longer leaves a
  first page holding only the headers.
- Underline and strikeout set in the designer are now saved in the report and
  appear in PDF, HTML and Excel output.
- Excel cells that are italic but not bold are now italic.
- EAN-13 barcodes whose left half used an even-parity 2 were drawn wrongly and
  could not be scanned; they are now correct.
- Aggregates over wrapped user datasets and compressed PDF streams also change
  output; see **Fixes**.

## New features

### Layout and printing

- Multi-column page layout (`PageSettings.ColumnCount` / `ColumnGap`), with
  column settings and a column guide in the designer. A report with a
  sub-report in a column band prints in one column and says so.
- New bands: first-page header and footer, odd/even page header and footer
  variants, and a no-data band.
- Printing: page range, copies, collate, printer by name and duplex. Duplex has
  not been tried on a duplex printer.

### Text, styles and expressions

- Named report styles and ordered conditional style rules (colours, bold,
  italic, underline, strikeout, font size), with editors in the designer.
  Renaming a style updates its uses.
- Scalar functions `REPLACE`, `LEFT`, `RIGHT`, `PADLEFT`, `PADRIGHT`,
  `SPLITPART`, `FLOOR`, `CEIL`, `MOD`, `DATEADD`, `DATEDIFF`, `FORMATDATE`.
- Aggregates `MEDIAN`, `VARIANCE`, `STDDEV`, `VARIANCEP`, `STDDEVP`,
  `COUNTDISTINCT`.
- Running totals `RUNNINGSUM`, `RUNNINGCOUNT`, `REPORTRUNNINGSUM`, page totals
  `PAGESUM` / `PAGECOUNT`, and carried/brought-forward values.

### Barcodes

- EAN-8, UPC-A, UPC-E, ITF-14 (with optional bearer bars), Code 93 and Code 93
  Full ASCII, and EAN-2 / EAN-5 add-ons.

### Parameters, export and preview

- Report parameters declared in the report file, with defaults and fixed lookup
  lists, a designer editor and a value prompt before preview.
- PDF bookmarks from group headers and clickable hyperlinks from text objects.
- CSV export (`TReportCSVExporter`, `ExportToCSV`). CSV and Excel read a column
  report column by column.
- Designer preview: save as PDF, HTML, Excel, CSV or text; find (Ctrl+F); page
  thumbnails (F4); copy page or all text; email the report as a PDF through the
  installed mail program. Handing the message to a real mail client has not
  been checked.

### Designer

- Design against a read-only SQLite or Firebird query (Report > Data
  Connection). The password is not saved, and nothing is stored in the report.
- Clearer panels, structure tree, menus, status bar and dialogs.

## Fixes

- **Files:** underline and strikeout are kept on save and in exports; PDF
  cross-reference entries are now 20 bytes, as the specification requires.
- **Designer:** garbled characters and unreadable dialog banners are fixed;
  objects have their own icons; a report opened from the command line is saved
  back to its file; grid units are labelled and sized correctly; the Band tool
  button no longer puts a band inside a band.

- **Aggregates (R-06):** `SUM`/`AVG`/`MIN`/`MAX` no longer drop rows when
  Currency and non-Currency values are mixed in one scan.
- **Email exporter (R-07):** non-ASCII report titles no longer break export,
  and cleanup deletes only the exporter's own temporary folder.
- **Export documents (R-08):** `TReportExportDocument.Destroy` no longer leaks
  when a temporary-file delete fails.
- **XLSX (R-10):** characters that are invalid in XML 1.0 (control characters,
  lone surrogates) are removed from cell text, which previously made Excel
  prompt to repair the file.
- **XLSX limits (R-11):** cell text is clamped to Excel's 32,767 characters
  without splitting a surrogate pair. A sheet over 1,048,576 rows or 16,384
  columns now raises the new `EXlsxLimitExceeded` instead of writing a file
  Excel cannot open.
- **HTML export (R-13):** font names are CSS-escaped, closing a style break-out
  through an apostrophe in a font name.
- **File exports (R-14):** HTML, XLSX and text exports to a file are written to
  a temporary sibling and swapped in, so a failed export no longer leaves a
  partial file or overwrites a good one.
- **Engine (R-18):** `CreateEngine` no longer leaks a named dataset when the
  second dataset builder fails.
- **Component:** `OnLargeReport`/`LargeReportThreshold` are now honoured by
  Execute, Print and the export paths; named datasets are matched
  case-insensitively with a logged fallback; `TVittixUserDataSet` cursor and
  controls are protected during master loops and supported by `ExportToText`;
  `FitPage` is called directly.
- **PDF:** font subsetting handles TrueType collections.
- **Aggregates over user datasets (BUG-005):** `SUM`/`COUNT`/`AVG`/`MIN`/`MAX` in a
  band driven by a `TVittixUserDataSet` that wraps a `TDataSet` now return the
  real totals, including in group footers. **Output change:** these used to print
  the fallback text (for example `SUM(10)`). Event-driven user datasets are still
  unsupported: they keep the old output and now report the warning
  `rdkAggregateUnsupportedSource` through `OnDiagnostic`.
- **Data sources:** the JSON, CSV and REST scaffold data sources no longer raise
  from every member (including `Active` and `EOF`). They now behave like an
  inactive dataset source: `Active=False`, `EOF=True`, `RecordCount=0`, no
  exceptions. The classes remain public; nothing in the library uses them.
- **Component editor:** edits are preserved when saving the output fails.
- **Undo hardening:** a macro command now reports `InvalidatesObjectRefs` when
  any child does, so the history is cleared around a macro that contains a
  report snapshot (previously stale entries could survive). Moving objects and
  changing a property by name no longer crash on a nil target or on bounds
  arrays shorter than the item list; they skip the missing entries.
- **Designer property grid:** typing an unknown or out-of-range enum value in
  the grid no longer writes an invalid ordinal (-1) into the property; the
  property keeps its previous value. Enums are still edited by name.
- **PDF size (M-16):** the vector PDF exporter now Flate-compresses page
  content, embedded font files, CIDToGIDMaps and ToUnicode CMaps (only when
  that makes a stream smaller; images were already compressed). On the 41
  regression reports the PDFs total about 4 MB instead of 23.8 MB (-84%).
  **Output change:** the PDF bytes differ from v1.0.1 (the rendered pages do
  not), and tools that search raw PDF bytes for text operators now need to
  inflate the streams first. No API change.
- **Build:** the compiler warning W1050 in `Objects.pas` is gone. The base64
  check for inline images now uses `CharInSet`, so a non-ASCII character can
  no longer be mistaken for a base64 character.

## New opt-in API

All defaults keep the previous behavior. Details and examples are in
`docs/EVENTS.md`.

- **Image path policy (R-15)** on `TVittixReport` and `TReportEngine`:
  `ImageRootPath`, `BlockUncImagePaths` and `OnResolveImagePath`. They control
  which file paths a data-bound image may load. A refused path renders blank in
  preview, print and every export. Inline base64 and BLOB images are not
  affected. Limits: a junction or symbolic link inside the root can still
  point outside it, and hand-built export documents supply their own paths.
- **Diagnostics (R-16)** on `TVittixReport` and `TReportEngine`:
  `OnDiagnostic` reports failures the engine skips by design (band and object
  `PrintWhen` errors, non-numeric aggregate rows, unparsable subreports,
  unknown band `DataSetName`) and refused image paths, once per distinct
  source per `Prepare`. `StrictErrors` (default `False`) raises
  `EReportDiagnostic` for the error-class kinds instead of skipping them.
- New public types: `IReportImagePathPolicy`, `IReportDiagnosticSink`,
  `TReportDiagnostic` with its kind and severity enums, `EReportDiagnostic`,
  `TReportResolveImagePathEvent`, `TReportDiagnosticEvent`. They are separate
  interfaces on purpose, so existing `IReportRenderHooks` implementers keep
  compiling.

- **Styles, parameters and columns:** `TReportStyleDef`, `TStyleRule`,
  `TReportStyleFlag`, `TReportParameterDecl`, the `StyleName`, `StyleRules`,
  `Hyperlink`, `BookmarkExpression` and `BearerBar` properties, and
  `ColumnCount` / `ColumnGap` / `ColumnWidth` on the page settings. Code that
  builds the style records should start from `Default(...)`.
- **Printing and export:** `TPrintJobOptions` with new `Print` overloads,
  `TReportCSVExporter`, `TReportCSVOptions`, `ExportToCSV`, export bookmarks,
  and new preview members for highlights and thumbnails.
- **Enumerations:** values were appended to the band type and barcode symbology
  enumerations. A `case` statement over them may need new branches.

## Deprecation

- `TReportEmailExporter` is marked `deprecated` (R-17). It stays compiled for
  source compatibility, and no shipped UI uses it. Direct MAPI email export was
  already retired in v1.0.1. Code that references the class will see a
  compiler warning. The designer preview's new Email button does not use this
  class; it has its own code that opens a message for the user to send.

## Internal changes (no user-visible behavior)

- New designer and library undo-command test harness
  (`Test.Vittix.Report.UndoCommands.pas`, 21 tests), a `PropertyBridge`
  test unit (6 tests), and the PDF stream-compression coverage
  (`Test.Vittix.Report.PdfStreamCompression.pas`, 6 tests, with a shared
  stream-inflation helper, `Test.Vittix.Report.PdfHelpers.pas`, that the
  existing PDF-byte tests now use to read compressed content).
- `TReportMetadataChangeCommand` now exists once, in `Frm.Main.Commands.pas`
  (the form-bound duplicate in `Frm.Main.pas` was removed); the dead
  `Vittix.Designer.RuntimeDemo.pas` twin was deleted.

## Other changes on main since the tag

- Designer: dark-theme contrast, persisted window bounds, multi-word command
  palette, status-bar indicators, preview progress and cancel dialog; the main
  form and its helpers were split into smaller units (refactors, no format
  change).
- Pagination phases A-C (streaming sub-reports, master-linked nested details
  keep event-driven re-ranging) and the oversized-row forced-break contract.
- Installer hardening and Inno Setup packaging commits, and hosted CI
  (hygiene, consistency, documentation checks; the Delphi gate is
  dispatch-only until a licensed runner exists). These are tooling and
  packaging changes, not library behavior; they are **not** covered by the
  owner acceptance recorded for the v1.0.1 installer.

## Verification evidence

Local run of `tools\ci_gate.ps1 -IncludePackages` on 2026-12-23, on `main` at
`4393a4c` plus the 1.1.0 version changes, Win32:

- DUnitX: **1723 found, 1723 passed**, 0 failed, 0 errored, 0 leaked, including
  the Firebird tests against a disposable database.
- Strict runner: **44 baselines matched**, 1 intentional policy skip; USER handle
  delta 0, GDI handle delta +8 (limit 16).
- Runtime package, design package, Designer and Demo built, each with file and
  product version 1.1.0.0.
- The installer script also built the Win64 Designer and an unsigned trial
  `VittixReport-1.1.0-setup.exe` from `17d48a9`, and its payload checks passed.
  Setup has not been run anywhere.

## Release gate (owner steps before tagging v1.1.0)

- 125%/150% scaled-display re-probe.
- Run a clean-machine or VM package and install pass; the installer has only
  been built, never installed.
- Firebird recovery and access checks.
- Check a real print of a column report, duplex printing, the preview's Email
  button with a mail client, and CSV / Excel output in a spreadsheet program.
- Installer signing and publication.
- Manual run of the "Runtime Event Callback Demo" menu item.
- Tagging `v1.1.0` and publishing the release.

## Upgrade notes

No project changes are required. Existing report files open as before; the new
keys are written only when a feature is used. Opening a report that uses the new
features in v1.0.1 has not been tested and should not be relied on. Check the
**Output changes** section against reports that use new-page bands.

To adopt the image and diagnostic options, set `ImageRootPath` /
`BlockUncImagePaths` / `OnResolveImagePath` and `OnDiagnostic` / `StrictErrors`
on the component. Turn `StrictErrors` on in a test run first: it surfaces
templates that rely on silent fallbacks.
