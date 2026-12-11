# VittixReport v1.0.2 - Release Notes

> **Status: scope confirmed, not yet tagged.** This document describes what is
> merged to `main` after the `v1.0.1` tag (`3e7f6ba`) and ships in v1.0.2:
> the Designer, pagination phases A-C, installer and CI changes, and the M-16
> PDF stream compression. The v1.0.2 tag, installer signing and publication
> follow the release-gate checks listed at the end of this document.

v1.0.1 and v1.0.0 are unchanged. Everything below is **backward compatible by
default**: the new API is opt-in, and with no new property set, reports render
exactly as in v1.0.1.

## Fixes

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

## Deprecation

- `TReportEmailExporter` is marked `deprecated` (R-17). It stays compiled for
  source compatibility, and no shipped UI uses it. Direct MAPI email export was
  already retired in v1.0.1. Code that references the class will see a
  compiler warning.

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

Local run on 2026-12-11 on `main` at `76a6b5f` (through PR #27), Win32:

- DUnitX: **1099 found, 1072 passed**, 0 leaked. The only failures are environment-gated:
  the Firebird integration tests (need `VITTIX_FB_DATABASE`) and three
  `PDFSave` tests that fail with "Access is denied" on the machine used.
  These sets are unrelated to this release's changes and fail the same way
  without them; they have not been re-run on a clean machine.
- Strict runner: **41/41 baselines matched**; USER handle delta 0, GDI handle
  delta +8 (limit 16).
- Runtime package, design package, Designer and Demo built.
- Hosted CI on the pull requests: Consistency, Hygiene and Documentation
  passed. The Delphi build-and-test workflow did not run (no runner).

## Release gate (owner steps before tagging v1.0.2)

- 125%/150% scaled-display re-probe.
- Clean-machine package and install pass; no installer has been built from
  this source.
- Firebird integration against a fresh disposable database.
- Installer signing and publication.
- Manual run of the "Runtime Event Callback Demo" menu item.
- Tagging `v1.0.2` and publishing the release.

## Upgrade notes

No project, file-format or default-behavior changes are required. To adopt the
new options, set `ImageRootPath` / `BlockUncImagePaths` / `OnResolveImagePath`
and `OnDiagnostic` / `StrictErrors` on the component. Turn `StrictErrors` on in
a test run first: it surfaces templates that rely on silent fallbacks.
