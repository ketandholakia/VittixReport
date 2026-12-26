# Lazarus / Free Pascal port plan

**Status:** Phases 0 ([results](lazarus-port-phase0-results.md)), 1 (section 9), 2
(section 10), 3 (section 11) and 4 (section 12) done 2026-12-25, and 5 (section 13)
done 2026-12-26, except that printing, display scaling and Firebird connections from
the Lazarus designer still need the owner's hand checks.
Phase 6 is not approved (see `AGENTS.md`).
**Basis:** source survey of `main` at `bd4e02a`. Effort sizes are estimates
made before any code was compiled with Free Pascal (FPC).

## 1. Goal and scope

Run existing VittixReport reports from Lazarus applications on Windows, from the
same source tree as the Delphi library.

**In scope:** the runtime library (load, prepare, preview, print, export), a
Lazarus package, and later the designer.

**Out of scope for now:**

- Linux and macOS (optional Phase 6).
- New report features.
- Any change to the `.vrt` format.
- Any change to the Delphi public API.

## 2. Decisions proposed

| # | Decision | Reason |
|---|---|---|
| D1 | One shared source tree, no fork | Fixes reach both compilers |
| D2 | Windows first (`win32` widget set, Win64) | Metafiles, GDI font data and Uniscribe stay usable |
| D3 | Put compiler differences in a few `Vittix.Compat.*` units, not `{$IFDEF FPC}` throughout | Keeps the main units readable |
| D4 | Compile FPC in Delphi mode with `UnicodeString` as `string` where possible | Existing code assumes UTF-16 indexing; conversion then happens only at LCL boundaries |
| D5 | Replace inline variables with normal `var` blocks in the shared source | No FPC release is confirmed to support them, and Delphi accepts both forms |
| D6 | Keep `TMetafile` in the public API; supply a compatible Windows class for Lazarus | Changing `IReportExporter` would break Delphi users |
| D7 | Delphi remains the reference: when output differs, the Lazarus side changes | Protects existing reports |

D4 is the riskiest decision. Generic string lists, streaming of published
`string` properties, and LCL calls can all behave differently, so Phase 0 tests
it before anything depends on it.

## 3. What the survey found

The library has 66 units and about 38,800 lines, excluding the bundled QR code.

### 3.1 Units with no Windows or VCL dependency

31 units name no Windows or VCL unit themselves, but most of those reach one
through other units. Only **13 units (about 6,000 lines)** are free of them all
the way down:

`Context`, `DataSources`, `Export.Grid`, `Export.VectorPDF.Subset`,
`Expression.Diagnostics`, `Expression.Evaluator`, `Expression.Language`,
`Expression.Mode`, `Expression.Tokenizer`, `LayoutPagination`, `PageSettings`,
`TraversalDiagnostics`, `UserDataSet`.

### 3.2 The main cluster

`Model`, `Objects`, `Bands`, `Serializer`, the barcode, table, chart and cross-tab
objects, and `Undo` all lead to the same group of 13 Windows/VCL-dependent units.
They cannot be ported one at a time: once `Model` is needed, the whole group must
compile. This is the main step in Phase 2.

### 3.3 Dependencies to replace

| Delphi dependency | Where | Lazarus approach |
|---|---|---|
| `System.*`, `Vcl.*`, `Data.*` unit names | Everywhere | Short names (`SysUtils`), resolved by Delphi unit scope names |
| Inline variables (133) | 13 units; most in `Engine`, `Export.HTML` | Moved to `var` blocks in Phase 1 (D5) |
| Anonymous methods (about 25) | 10 units; most in `Component` | Named methods; FPC 3.2.4 does not support them |
| `System.JSON` (300+ references) | `Serializer`, `Objects.Unknown` | Small `Vittix.Compat.JSON` unit with the same class names over `fpjson` |
| `TMetafile` | `Engine`, `Renderer`, `Preview`, `Objects`, `DesignerControl`, `Interfaces`, PDF, email and EMF exporters, `Serializer` | `Vittix.Compat.Metafile`, a Windows EMF wrapper |
| `System.Rtti` | `PropertyBridge`, `Undo` | `TypInfo` property access |
| PNG, JPEG, GIF classes | `Objects`, `Serializer`, exporters | LCL image classes; check alpha handling |
| Printers, `WinSpool` | `PrintMapping`, `Preview`, `Renderer`, `Export.PDF` | LCL `Printers` (`Printer4Lazarus`); check paper size and margins |
| `usp10.dll`, `GetFontData` | `Export.VectorPDF` | Same Windows calls |
| `System.Zip`, `Xml.XMLDoc` | `Export.XLSX`, `Export.VectorPDF.SVG` | FPC `zipper`, `DOM`/`XMLRead` |
| `DesignIntf`, `DesignEditors` | `ComponentEditor`, `Reg` | `LazarusPackageIntf`, `ComponentEditors` |
| FireDAC, ADO, madExcept | Designer application only | SQLdb; no madExcept |
| DUnitX | Tests | Shared test bodies, see section 6 |

The bundled QR code library already contains Free Pascal support.

## 4. Phases

Each phase ends at a gate. Do not start the next phase until its gate passes and
the owner approves. Sizes are relative: S, M, L, XL.

### Phase 0: feasibility spike (S)

Throwaway code on a branch, not merged.

1. Install and record exact Lazarus and FPC versions.
2. Find out what that FPC supports: anonymous methods, `reference to`, generic
   `TComparer<T>.Construct`, `TArray<T>`, dotted unit names, unit aliases.
3. Test D4: published `string` properties, `TStringList`, `TField.AsString` and
   canvas text output with Unicode data.
4. Compile the 13 independent units and evaluate a few expressions.
5. Record text, a line and an image into an EMF from a Lazarus canvas, save it,
   and compare it with the Delphi result. Evaluate the existing Lazarus
   `TMetafile` component, including its licence, before writing a new one.
6. Measure the same strings in Delphi and Lazarus at 96 DPI and compare widths.

**Gate:** a short results note confirms or changes D1 to D7. **Stop the port** if
canvas text measurement cannot be made to match, because page breaks would differ.

### Phase 1: portable core (M)

1. Convert inline variables, as separate behaviour-neutral commits.
2. Add the `Vittix.Compat.*` units that Phase 0 showed are needed.
3. Port the 13 units and their tests.
4. Add an FPC build script.

**Gate:** ported expression tests pass under FPC; the full Delphi suite still passes.

### Phase 2: model and files (L)

1. Add the JSON and image compatibility units.
2. Compile the main cluster (section 3.2), including `Model`, `Objects`, `Bands`
   and `Serializer`.
3. Load and save every `.vrt` file in `reports/` and `demo/vrt/`.

**Gate:** each file, loaded and saved by both compilers, gives equivalent JSON;
unknown objects and Unicode text survive.

### Phase 3: engine and output on Windows (XL)

1. Port the engine and renderer using the metafile wrapper.
2. Port exporters in this order: CSV, text, HTML, XLSX, vector PDF.
3. Port the preview control and printing.
4. Port email last, or leave it out: its MAPI exporter is already deprecated.

**Gate:** for the regression reports, page counts, page breaks and export commands
match Delphi. PDFs are compared visually, including Indic text. Preview and
physical printing are checked by hand at 100%, 125% and 150% scaling.

### Phase 4: component and package (M)

1. Port `TVittixReport` and its events.
2. Create runtime and design-time `.lpk` packages with component registration.
3. Add a small Lazarus demo using SQLdb and SQLite.
4. Document installation and known differences.

**Gate:** the package installs in a clean Lazarus, and a new project can preview,
print and export a report. **This is the first releasable version**, with reports
still designed in the Delphi designer.

### Phase 5: designer (XL)

1. Port `DesignerControl`, selection, interaction and undo.
2. Convert the forms to `.lfm` and replace the few controls with no LCL equivalent.
3. Replace FireDAC and ADO connections with SQLdb.

**Gate:** open, edit, undo, save and preview work, and saved files reopen
unchanged in the Delphi designer.

### Phase 6: Linux and macOS (optional, XL)

Needs a page format that is not EMF, a new font and text-shaping layer such as
HarfBuzz with FreeType, and new file-permission and printing code. The existing
`TReportExportDocument` command list is a good starting point, but it does not yet
cover everything the metafile records. This needs its own plan.

## 5. Risks

| Risk | Effect | Mitigation |
|---|---|---|
| Text measures differently in LCL and VCL | Different page breaks | Phase 0 test; call GDI directly for measurement |
| UTF-8/UTF-16 mix-ups | Corrupt text, barcodes or PDF glyphs | D4; Unicode cases in every phase |
| Shared-source edits break Delphi | Regression for current users | Small commits; full Delphi gate on every one |
| JSON number and escape formatting differs | Changed `.vrt` files | Phase 2 comparison of both compilers |
| Number, date and currency formats differ | Wrong printed values | Tests with fixed `TFormatSettings` |
| Overflow and range behaviour differs | Different aggregate results | Port the aggregate tests early |
| Metafile or GDI handle leaks | Instability on large reports | `heaptrc` and handle counts on the large-dataset report |
| Two compilers to maintain | Slower fixes | FPC build in CI from Phase 1 |

## 6. Testing

- The existing DUnitX suite stays the reference and is not rewritten.
- 64 of the test units name no Windows or VCL unit directly. They are the first
  candidates to port, though many still reach the main cluster.
- Port tests alongside the units they cover. Decided in Phase 1: test bodies are
  shared, not copied. `tools/fpc/port_tests.py` generates FPC units from the DUnitX
  sources and lists every test it has to skip.
- Generate reference data (JSON, page counts, export commands) from Delphi and
  compare it with the FPC output.
- Cover empty datasets, null fields, large datasets, long wrapped text and images
  in Phase 3.

## 7. Working rules

- Keep each phase on its own branch and merge only when its gate passes.
- Do not mix a compiler-compatibility change with a behaviour change.
- If the port exposes a Delphi bug, fix it separately as `[fix]` with a failing
  test first.
- List any known Lazarus difference in the package documentation.

## 8. Owner decisions needed

1. Approve Phase 0 only. Later phases are approved from its results.
2. Confirm Windows first (D2).
3. Confirm the minimum Lazarus and FPC versions after Phase 0.
4. Decide whether the designer (Phase 5) is wanted, or whether the runtime package
   is enough.

## 9. Phase 1 results (2026-12-25)

Branch `port/lazarus-phase1`. Run the FPC side with:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\build.ps1
```

| Check | Result |
|---|---|
| FPC 3.2.4 Win64: 13 independent units | Build from the shared source |
| FPC: shared tests | 114 of 114 pass, no leaks; 31 skipped (engine, model or legacy mode) |
| Delphi Win32 suite | 1,721 of 1,746 pass, no leaks. The other 25 need a Firebird database and fail the same way on `main` |
| Delphi `VittixRunner --strict` | 44 of 44 page-count baselines match |
| Delphi packages, designer and demo | Build |
| New compiler warnings | None |

What changed:

- 133 inline variables in 13 units moved to `var` sections with the types Delphi had
  inferred.
- The 13 units use short RTL names (`SysUtils`). Delphi finds them through a project's
  unit scope names, which every project here sets and new Delphi projects have by
  default. **A project that cleared its scope names must add `System` and `Data`.**
- `Vittix.Compat` (FPC only) reproduces Delphi's `RoundTo` and `ContainsText` and sets
  UTF-8 for `TStringList`.

Findings for later phases:

- `RoundTo` in `Vittix.Compat` matched Delphi Win64 bit for bit on 400,000 values.
  Delphi Win32 calculates with 80-bit numbers and itself disagrees with Delphi Win64 on
  0.85% of that sample, all halves. Compare Lazarus output with Win64.
- FPC does not release an object created directly in a call to a `const` interface
  parameter. `TVittixReport.ExportWith` has such a parameter, so check it in Phase 4.
- FPC cannot create format settings from a locale name.
- No FPC build runs in CI yet: the workflow's self-hosted runner is not registered.

## 10. Phase 2 results (2026-12-25)

Branch `port/lazarus-phase2`. Build and test with `tools\fpc\build.ps1`, then compare
report files across compilers with:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\compare_vrt.ps1
```

| Check | Result |
|---|---|
| FPC 3.2.4 Win64: 31 units, including `Model`, `Objects`, `Bands` and `Serializer` | Build from the shared source |
| Report files in the repository, loaded and saved by Delphi Win64 and FPC | All 83 byte-identical |
| 127 extra files (Unicode, unknown objects, malformed JSON, odd values, pictures) | 120 byte-identical; the other 7 are explained below |
| FPC: shared tests | 412 of 412 pass, no leaks; 106 skipped (engine, exporters, designer or Delphi-only) |
| Delphi Win32 suite | 1,731 of 1,756 pass, no leaks. The other 25 are the same Firebird tests as on `main` |
| Delphi `VittixRunner --strict` | 44 of 44 page-count baselines match |
| Delphi packages, designer and demo | Build |
| New compiler warnings | None |

The 7 files that differ:

- Four PNG and two GIF pictures. Lazarus writes different compressed bytes; the PNG
  pixels are the same.
- One file with a badly typed value, where only the runtime's error text differs.

What changed:

- `Vittix.Compat.JSON`, `Vittix.Compat.Graphics` and `Vittix.Compat.Windows` are new and
  FPC only. JSON is our own implementation, not a layer over `fpjson`, because number
  text, escapes and rejected input must match Delphi exactly.
- In Delphi builds, unit names and a few equivalent expressions changed, and unused
  units were removed. No public API or file format change.
- Projects now also need the `Vcl` unit scope name, besides `System` and `Data`. New VCL
  projects have it. `Winapi` is not needed: the runner and test projects do not set it.

Free Pascal 3.2.4 and Lazarus problems worked around:

- `TFile.WriteAllText` fails, text reading ignores the byte order mark and accepts
  invalid UTF-8, and Base64 decoding damages bytes above 127.
- `TRttiProperty.SetValue` rejects `string` properties, which broke undo.
- `Chr` returns an 8-bit character. Use `Char(...)` in shared code.
- Constants such as `6.25 / 3` are calculated in single precision without `-CF64`. A
  Lazarus package must set that option.
- Lazarus damages icon masks and drops animation frames when it saves pictures, so
  report files keep the original bytes.

Known limits and points for later phases:

- "Internal error 200510011" can appear when only some units are rebuilt. Use "Clean up
  and build"; the script always does.
- `TMetafile` for FPC stores and reloads pictures but cannot record yet. That is Phase 3.
- Icons and GIFs newly loaded from disk still use the Lazarus classes, so the damage
  above can occur when they are first saved. Fix this in Phase 5.
- Lazarus reports 72 DPI until `Application` is initialised. This affects font sizes in
  console programs (Phase 3).

## 11. Phase 3 results (2026-12-25)

Branch `port/lazarus-phase3`. Run the tests with `tools\fpc\build.ps1` (about 80 s), then
compare rendered reports across compilers (about 55 s) with:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\compare_render.ps1
```

| Check | Result |
|---|---|
| FPC 3.2.4 Win64: 51 units, now with the engine, renderer, exporters, printing and preview | Build from the shared source |
| 71 tracked reports rendered by Delphi Win64 and FPC | Same page counts and export commands |
| Their CSV, text, HTML, XLSX and vector PDF files (69 of each) | Equal, see the note below |
| 268 recorded pages, drawn at 192 DPI | Pixel-identical |
| Preview window at 100%, 150% and 200% zoom | Pixel-identical |
| 5,000-row report prepared four times | GDI handles return to the same count; 1.4 s against 1.1 s with Delphi |
| FPC: shared tests | 1,137 of 1,137 pass, no leaks; 70 skipped |
| Report files loaded and saved by both compilers | All 83 byte-identical |
| Delphi Win32 suite | 1,737 of 1,762 pass, no leaks. The other 25 are the same Firebird tests as on `main` |
| Delphi `VittixRunner --strict` | 44 of 44 page-count baselines match |
| Delphi packages, designer and demo | Build, with no new warnings |

"Equal" allows for three differences that do not change the result: PDF streams are
compared after decompression, HTML pictures by pixels, and the order of XLSX column
definitions is ignored. The reports get made-up data, with long text, empty values,
pictures and Indic text. Two reports stop with the same error in both compilers, because
that data lacks a field they need, so they have no exported files.

**Still to be checked by hand:** preview and printing on a real printer at 100%, 125% and
150% display scaling. No printer output was made.

What changed:

- `Vittix.Compat.Messages`, `Printers`, `XML` and `Zip` are new and FPC only.
  `Vittix.Compat.Graphics` now records metafiles through the Windows API.
- A Lazarus project needs the `Printer4Lazarus` package.
- Email is left out: it uses the deprecated MAPI interface.
- Seven slow tests run in a second build without leak tracing, which makes them up to 15
  times slower. Five tests, and those that need data without bookmarks, cannot apply to
  FPC; `tools/fpc/port_tests.py` lists the reasons. The other skipped tests need units
  that are not ported yet.

Free Pascal 3.2.4 and Lazarus problems worked around:

- `string.IndexOf` returns wrong positions. Use `Pos` in shared code.
- `TNetEncoding.Base64.Encode` for streams writes wrong bytes.
- `TStringList.SaveToStream` writes no byte order mark unless `WriteBOM` is set.
- `TStringStream` needs an explicit encoding.
- One-pixel pens do not scale when a recorded page is enlarged.

Three bugs found on the way are fixed for Delphi too:

- XLSX export dropped emoji.
- An expression such as `1 < 2 < 3` leaked memory each time it was evaluated.
- Preview and print drew text in the wrong font, and lines without their colour and width,
  on rows after the first. 43 of the 71 tracked reports were affected, and they now look
  different: text that appeared in Segoe UI has the font set in the designer. Page counts
  and exported files are unchanged. Use `RestoreCanvasDC`, not `RestoreDC`, on a canvas.

Found in the Delphi code, not fixed:

- `Export.PDF` looks up "Microsoft Print to PDF" without checking that it exists. If it
  is missing, the default printer would probably be used. Not tested.
## 12. Phase 4 results (2026-12-25)

Branch `port/lazarus-phase4`. Installation, use and differences are described in
[Using VittixReport with Lazarus](lazarus.md). Build the packages and the demo, and let
the demo export its reports (about 50 s), with:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\build_packages.ps1
```

| Check | Result |
|---|---|
| `VittixReport.lpk` and `VittixReportDesign.lpk` | Build with `lazbuild` |
| Installed into a copy of Lazarus 5.0RC2 with new settings | Lazarus rebuilds, starts and shows the "Vittix Reporting" page |
| Demo on SQLdb and SQLite, an ordinary Lazarus project | Preview opens and "Fit Page" works; 2 reports exported to PDF, HTML, XLSX, CSV and text |
| "Design Report..." with a stand-in for the designer | Changes come back, with accents intact; closing without saving changes nothing |
| FPC 3.2.4 Win64: 52 units, now with `TVittixReport` | 1,165 of 1,165 tests pass, no leaks; 67 skipped |
| Reports rendered, and report files saved, by Delphi and FPC | Equal: all 71 and all 83 |
| Delphi Win32 suite | 1,737 of 1,762 pass, no leaks. The other 25 are the same Firebird tests as on `main` |
| Delphi `VittixRunner --strict`, packages, designer and demo | 44 of 44 baselines match; all build |

**Gate: met, except for printed output.** `Print` runs without an error, but no page was
seen. "Microsoft Print to PDF" on the test PC fails with Windows error 126, and nothing
was sent to the real printer.

**Still to be checked by hand:** printing on a real printer, preview at 125% and 150%
display scaling, and "Design Report..." with the real designer.

What changed for Delphi:

- `TPreparedEngineProc` and `TPreparedExportDocProc` in `Vittix.Report.Component` are now
  method types (`of object`) instead of `reference to`, because Free Pascal 3.2.4 has no
  anonymous methods. Only private methods use them, so no caller should notice.
- `Vittix.Report.Aggregates` uses `Vittix.Report.Expressions` only in its implementation.
  With the circular reference in its interface, Free Pascal stored an outdated checksum
  and could not reuse the package's compiled units.

**After merging GitHub `main` (PRs 40 and 41, 2026-12-26):** all 1,767 Delphi Win32 tests
pass, including the Firebird tests, which only needed a test database. All 1,180 FPC tests
pass, with 68 skipped; the comparisons and package checks above still pass. The new
decimal tests showed that Free Pascal prints `-0.00` for an amount such as -0.001, so
`Vittix.Compat` now has a `FormatFloat` that follows Delphi.

## 13. Phase 5 results (2026-12-26)

Branch `port/lazarus-phase5`. `vittixdesigner/lazarus/VittixDesigner.lpi` builds the
designer from the same units as the Delphi project; `tools\fpc\build_packages.ps1` builds
it too. The `.dfm` files stay the ones to edit: `tools/fpc/dfm_to_lfm.py` writes the `.lfm`
files from them, and the package build fails if they are out of date.

| Check | Result |
|---|---|
| Same edits by both designers on all 71 reports: drag, arrow key, property change, align, same width, distribute, delete, add band, undo all, redo all | The report is identical after every step; undoing everything restores the original |
| A file opened, edited with mouse and keyboard, undone, redone and saved with Ctrl+S | Saved files identical to the Delphi designer's (2 reports) |
| 18 windows side by side with Delphi's, including the preview | Same content; small differences are listed in [lazarus.md](lazarus.md) |
| SQLite connection | Reads, refuses writes, does not create a missing file |
| Started like "Design Report..." does it: file given, window closed | Ends with code 0; the saved report is identical to the Delphi designer's |
| Firebird connection | **Not tried**: it needs a 64-bit Firebird client, and none was on the test PC |
| FPC 3.2.4 Win64 suite, now with the designer's tests | 1,463 pass, no leaks; 28 skipped |
| Delphi gate (`tools\ci_gate.ps1 -IncludePackages`, with a Firebird test database) | 1,768 of 1,768 tests pass, no leaks; 44 of 44 baselines match; packages, designer and demo build |
| Reports rendered, and report files saved, by Delphi and FPC | Equal: all 71 and all 83, except for the failure described below |

**Gate: met.** Saved files equal those of the Delphi designer, so they reopen there
unchanged.

**Open: an unexplained access violation in the comparison program.** `compare_render.ps1`
failed in 2 of 5 runs, both while the Delphi and FPC suites were running too, and both on
`reports/23_invalid_datafield_diagnostics.vrt`. The one stack trace obtained shows the
program adding a field name to a `TStringList`, before the report library prepares the
report. About 200 repeats, alone and under load, did not bring it back, so the cause is
unknown and memory damaged earlier by the library cannot be ruled out. If it happens again,
the full stack trace is in `build\fpc-render\fpc\out\0046.txt`.

**Still to be checked by hand:** a Firebird connection from the Lazarus designer, and the
printing and display scaling checks left from Phases 3 and 4.

What changed for Delphi:

- The designer's units no longer use anonymous methods or inline variables. Callback types
  are still `reference to` in Delphi.
- `Frm.Main` lost an unused image collection and unused ADO and FireDAC units.
- When the main window is destroyed, it no longer refreshes its field list. In Lazarus
  that crashed the designer each time it was closed.
- Opening Page Setup leaked a small object each time. Fixed separately.

Findings, also present in the Delphi designer and not changed here:

- The Expression Helper window opens without its OK and Cancel buttons: they are anchored
  to the right and land outside the window.
- In the test program, each edit took the Delphi designer one to three seconds on a small
  report, before this phase as well. The cause was not looked for.
- Bands with the same order number are shown in an order that depends on the sort, which
  is not stable. Lazarus now uses the same sort.
