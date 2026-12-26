# VittixReport — Development Plan (Execution Schedule)

> **Document status — EXECUTION SCHEDULE derived from the source of truth (2026-09-29).**
> The canonical analysis is [`VittixReport_FullCodeAnalysis.md`](https://github.com/ketandholakia/VittixReport/blob/main/VittixReport_FullCodeAnalysis.md);
> this document turns its §5 (Issues by Severity) and §12 (Refactoring Plan) into a
> sequenced, tracked work list. The report wins on *what and why*; this plan owns
> *when, in what order, and how each item is verified*. Update both as items close.
>
> Created at the project owner's direction. All items are classified under the
> active v1.0 freeze as `[fix]` (bug: the report does not render what the designer
> says), `[test]`, or `[chore]` — no features, no unattached refactors.

> **Release status (updated 2026-12-10):** `v1.0.0` was tagged 2026-10-25 (commit
> `a31dc19`). Waves 0–4 are complete and the feature freeze is lifted; Wave 5 (§7) is
> no longer blocked by the tag, but each item still needs an analysis-first pass and
> owner approval. Remaining owner-owned checks: scaled-display (125%/150%) DPI
> re-probe, clean-machine package/install pass, Firebird recovery/access checks, and
> a manual run of the "Runtime Event Callback Demo" menu item. R-06–R-09 were merged
> to `main` via PR #5 (`post-v1.0/r06-r09`), and `main` also already contains
> `release/v1.0.1-preparation` (PR #7: installer hardening). **`v1.0.1` was tagged
> 2026-12-11 at `3e7f6ba`** (the PR #6 source the owner-accepted installer was
> built from); everything merged to `main` after that commit (R-06..R-14, the
> `Frm.Main` split, designer UI work) is slated for the next release. Installer
> signing/publication and the owner checks above remain open.

---

## Focused consolidation scope approval (2026-10-19)

Owner-approved freeze scope for the isolated branch from
`origin/main` `841a24a9a50122b207db00fae50e2deb4f5d4886`: numeric/BCD/timestamp/
initialization correctness, dataset capability guard, scan-based detail
traversal/restoration, supported pagination, single-object z-order, and atomic
save, with required tests. The approved result excludes BLOB/image-export and
extended JPEG capability, broad BOM changes, runner relocation, scratch cleanup,
and archived-backlog edits. The per-pass detail index is superseded by ordered
scans.

Prior 837/837 automated and owner UI results remain attributed to the preserved
`batch4b-final-20261019-224500` snapshot at reviewed head
`a1f0df36fe52b8e211d474f54d05e30c6bdde986`; they do not verify this reduced
branch. Re-run and report evidence against the focused branch's resulting commit.
The Firebird access/recovery, scaled-display, and clean-machine package/install
checks remain pending. Release readiness remains incomplete.

**Focused branch results at code commit `8dac38d37c70aec8e4391a5919e975f206f51968`:**
Delphi 12 Win32 Release passed **824/824** with no failures, errors, or leaks;
the filtered changed-area run matched **152/152** tests with zero leaks. Strict
runner validation matched **41/41** checked reports (42 discovered, one
documented skip, zero mismatches or execution errors). Resource deltas were GDI
+8 (within the 16 limit), USER 0, and memory 0 KB. With `-IncludePackages`, the
runtime and design packages, designer, and demo builds all passed. Evidence is
in portable worktree artifacts `build/gate/dunitx-console.txt` and
`build/gate/runner-console.txt`. **Owner UI confirmation dated 2026-10-20:**
the owner reports all five checks on the actual checklist passed on the
`codex/consolidation-freeze-fixes` build: save/reopen; cancelled Save-As during
close; failed-save preservation; single-object z-order undo/redo; and
preview/export continuation consistency.
The verified branch HEAD was `9e629778568e2eca788a6fd73660e9036618850b`; the
recorded gate source/test revision was `8dac38d37c70aec8e4391a5919e975f206f51968`.
The intervening branch delta contains tracking updates and a one-line source
comment correction only, with no runtime or test behavior changes. The UI
confirmation is owner-reported interactive evidence, separate from the gate.
Firebird recovery/separate database access, scaled-display behavior, and
clean-machine package/install checks remain pending.

## Freeze-fix aggregate remediation (2026-10-20)

Red-before-green evidence on the focused PR branch: 828 tests ran, 824 passed,
and four new Currency/BCD regression tests failed. The reproduced outputs were
`-99959.88` instead of `300000.125` for a large computed product, scale-6
computed aggregate output was not FMTBCD, and positive/negative SUM/AVG over
ten maximum-range BCD rows failed exact comparisons.

The fix adds bounded exact decimal coefficient arithmetic (64 digits and 64
fractional places), preserves exact scale for supported additive/subtractive
products over numeric literals and exact decimal/integer fields, returns
FMTBCD when Currency cannot represent a wide result, and raises an explicit
error for high-scale expressions outside that grammar instead of silently
falling back to Double. Float fields retain the existing Double path. The
former detail-index diagnostic is removed because it was absent from the
focused branch base and had no in-repository consumers; external consumers
are not presumed absent.

Verification at source/test commit `cd975fd6278a013f400da592bcc2c5adefeb2344`:
focused aggregate and
traversal fixtures **36/36**; Delphi 12 Win32 Release suite **829/829**; zero
failures, errors, and leaks. Strict runner: 42 discovered, 41 matched, one
documented skip, zero mismatches or execution errors. Runtime/design packages,
designer, and demo built successfully with `-IncludePackages`. Resource deltas:
GDI +8 (16 to 24; limit 16), USER 0, memory 0 KB. Earlier 824/824 and 152/152
results remain tied to their prior snapshot. GitHub `Build and Test` run
`39369512939` for head `7d720ec589bda77e6d49dd26167ee2670f514a69` remained
pending without allocated jobs; the Actions runners endpoint reported zero
registered runners. Since this gate requires a self-hosted Windows Delphi
runner, remote CI is blocked by runner availability, not passed. A tracking-
only commit recording this status will trigger another exact-head run.
Firebird recovery/separate test-database access, scaled-display, and clean-
machine package/install checks remain pending; release readiness is not
complete.

## 0. How to work an item

Every `[fix]` item follows the same micro-cycle (mirrors AGENTS.md "Preferred Workflow"):

1. **Red** — write the failing test that reproduces the bug. Commit as `[test] ...`.
   The repo convention: failing tests may land red (see commit `dcf31bc` for the pattern).
2. **Green** — apply the minimal fix. Commit as `[fix] ...` referencing the finding ID,
   e.g. `[fix] vectorpdf+engine: ... (H-1)`.
3. **Gate** — run `powershell -NoProfile -ExecutionPolicy Bypass -File tools\ci_gate.ps1 -IncludePackages`.
   Must end green: 693+ DUnitX tests pass with `Tests Leaked : 0`, `VittixRunner --strict`
   reconciles all 41 baselines, USER handle delta 0, GDI delta ≤ 16.
4. **Baselines** — if a fix *intentionally* changes pagination, update
   `reports/regression_baselines.json` in the same `[fix]` commit and state the reason
   in the commit body. An unexplained baseline change is a bug, not a fix.
5. **Bookkeeping** — tick the item here and in the report's §5 if the issue text needs
   a "fixed in <commit>" note. `[chore]` commit for the bookkeeping, or fold it in.

**Effort scale:** S ≤ 2 h · M ≤ 1 day · L = 2–3 days (solo-developer, includes tests).

**Status vocabulary:** ⬜ pending · 🟨 in progress · ✅ done · ⏸ parked (post-v1.0) ·
⛔ blocked on an open question (see §OQ).

---

## 1. Milestones

| Checkpoint | Content | Exit criteria |
|---|---|---|
| **CP-A — Hygiene & packaging** (Wave 0) | Repo cleanup, package correctness, CI additions | No W1033/W1050 warnings; no tracked junk; `ci_gate.ps1 -IncludePackages` green on a clean checkout |
| **CP-B — Correctness** (Wave 1) | All Critical + High findings fixed test-first | Every Wave-1 item ✅; gates green; no baseline changes except documented |
| **CP-C — Robustness** (Waves 2–3) | Medium batch + consistency work | All scheduled M items ✅; manual checklist (TESTING.md) run once fully |
| **CP-D — Soak & release** (Wave 4) | Freeze-compliant hardening, soak, tag | 1–2 weeks soak with no new P0/P1; then tag `v1.0.0` |
| **Post-v1.0** (Wave 5) | Parked backlog | Started only after `v1.0.0` is tagged (AGENTS.md rule) |

Suggested sequencing is strictly serial between waves (each wave shrinks the risk the
next wave touches), but items inside a wave are independent and can be taken in any order.

---

## 2. Wave 0 — Hygiene & packaging `[chore]`

*No runtime behavior changes. Do this first so later diffs are clean and the
packaging warnings stop burying real ones.*

### DP-01 ✅ Remove tracked junk and backup files — Effort S
- **Files:** `vittixdesigner/bugreport.txt` (tracked crash dump), `source/Vittix.Report.Export.VectorPDF.pas.bak`, `tests/Test.Vittix.Runner.JsonFormatter.pas.bak/.clean/.tmp`, stray local-only clutter (root logs, `1788278426566_n6cw8.json`, one-off bat/ps1 duplicates — untracked, just delete).
- **Action:** `git rm` the tracked ones; delete untracked clutter locally. Add `.bak`/`.clean`/`.tmp` to `.gitignore` if not covered.
- **Done when:** `git ls-files | grep -E "\.(bak|clean|tmp)$|bugreport"` is empty; working tree has no stray logs.

### DP-02 ✅ (`5c7b8ad`) Replace committed 24.7 MB `demo/db/northwind.db` with the SQL seed — Effort S
- **OQ-3 resolved (owner, 2026-10-02): sample provenance** — the committed DB is generated/sample data, not real data; no immediate removal. Proceed with the seed swap below as repo-size hygiene.
- **Files:** `demo/db/northwind.db` (untrack), `demo/db/vittix_demo_sqlite.sql` (already present), `demo/README.md`.
- **Action:** `git rm --cached demo/db/northwind.db`, ignore `*.db` except the small documented `vittixreportdemodb.db` (or that one too — decide), document "run the SQL seed to create northwind.db" in `demo/README.md`.
- **Risk:** demo first-run experience needs one extra step — acceptable for −24 MB repo.
- **Done when:** repo clone size drops; demo README explains regeneration.
- **Done (2026-10-02, `5c7b8ad`):** untracked (`git rm --cached`; file stays on disk locally) + `*.db` ignore with the `vittixreportdemodb.db` exception + README Data section. **Correction (verified):** the seed does NOT create `northwind.db` — a fresh run of `vittix_demo_sqlite.sql` regenerates `vittixreportdemodb.db` exactly (identical tables and row counts); `northwind.db` is the external jpwhite3/northwind-SQLite3 sample and is now documented as a download (matching the app's own missing-file message). No runner/tool/test references either DB. Effect: checkout shrinks ~24.7 MB; the historical blob remains (no history rewrite — existing clones unchanged). Gate: 753/753, 41/41 + 1 policy skip, packaging green, GDI Δ8 / USER Δ0.

### DP-03 ✅ Runtime package: declare implicit units, add `{$RUNONLY}` — Effort S
- **Files:** `packages/VittixReportRuntime.dpk`, `VittixReportRuntime.dproj`.
- **Action:**
  1. Add `{$RUNONLY}` to the .dpk and `<RuntimeOnlyPackage>true</RuntimeOnlyPackage>` to the .dproj.
  2. Add to `contains`: `Vittix.Report.LoadResult`, `Vittix.Report.Objects.Unknown`, and the 17 `Qlp*` QRCodeGenLib units (kills all 19 live `W1033` implicit-import warnings and the consumer duplicate-symbol hazard). Alternative: keep QRCodeGenLib out and add a single facade unit `Vittix.Report.QR` that uses the `Qlp*` units — pick one, don't do both.
- **Done when:** `ci_gate.ps1 -IncludePackages` builds with zero W1033.

### DP-04 ✅ Package project hygiene — Effort S
- **Files:** `packages/VittixReportRuntime.dproj`, `VittixReportDesign.dpk/.dproj`.
- **Action:** add the missing `Vittix.Report.Export.VectorPDF.Subset` DCCReference (dpk has 58 units, dproj 57); drop the vestigial `adortl` require from the design package; point `DCC_BplOutput`/`DCC_DcpOutput` at a repo-relative `build\bpl` path so the F2039 machine-global-output failure seen during analysis can't happen; decide on `LibSuffix` (adding one breaks existing consumers' install paths — default: defer, record decision in `docs/`).
- **Done when:** packages build from a fresh checkout without depending on `C:\Users\Public\Documents\Embarcadero` write access.
- **OQ-4 resolved (owner, 2026-10-02): LibSuffix deferred** — no suffix change before v1.0; revisit post-release only if side-by-side demand appears.

### DP-05 ✅ Documentation corrections `[chore]` — Effort S
- **Files:** `README.md`, `source/Vittix.Report.Component.pas:582-584`, `docs/index.md`.
- **Action:** README feature list: add crosstabs, charts, QR codes (they exist and are tested); qualify the "Win32 or Win64" requirement (packages are built Win32; designer also Win64 via `build.bat`); add Getting-Started pointers to `build.bat`, `tools/ci_gate.ps1`, `TESTING.md`, `reports/` corpus, `tests/`. Fix the stale comment in `Component.pas` (`Render` does **not** free the engine internally — verified against `Renderer.pas:186-214`; the caller's `finally Engine.Free` is correct).
- **Done when:** README matches reality; comment no longer misleads.

### DP-06 ✅ CI additions `[chore]` — Effort S
- **Files:** `.github/workflows/build-and-test.yml`.
- **Action:** add `concurrency:` group and `timeout-minutes:`; publish `tests/dunitx-results.xml` as a test result (NUnit format) instead of a blob artifact; add the demo `VittixReportDemo.dproj` to the `-IncludePackages` build list in `tools/ci_gate.ps1`; note Win64 designer build (`build.bat`) as a manual gate or add a second platform pass if the self-hosted runner allows.
- **Done when:** PRs show test annotations; workflow has timeout+concurrency.

### DP-07 ✅ Make madExcept conditional in the designer `[chore]` — Effort M
- **Files:** `vittixdesigner/VittixDesigner.dpr:8-12`, `VittixDesigner.dproj` (defines `madExcept`).
- **Action:** wrap the madExcept units in `{$IFDEF USE_MADEXCEPT}` and move the define to an opt-in (environment variable in the dproj or a paired .dproj). Designer keeps full crash reporting for licensed builds; licensees without madExcept can still build.
- **Done when:** `VittixDesigner.dproj` builds with and without the define.

**Wave 0 exit:** run the full gate once; commit any baseline drift discovered as its own `[fix]` before starting Wave 1.

---

## 3. Wave 1 — Critical & High `[fix]` (test-first)

*Every item here is a user-visible correctness bug. Order within the wave: DP-08 → DP-09 → DP-10 first (worst blast radius), rest in any order.*

### DP-08 ✅ Undo/redo use-after-free (finding **C-1**) — Effort M — fixed in `1a3feae` + `3e46df0`; DP-22 exception safety landed with it
- **Files:** `source/Vittix.Report.Undo.pas` (`TCommandManager.DoCommand` :276-281, command classes :96-155), `vittixdesigner/Frm.Main.Commands.pas:209-222` **and its twin** `vittixdesigner/Vittix.Designer.Commands.pas:190-203` (both `TReportSnapshotCommand` copies), trigger sites `Frm.Main.pas:5099/5413`.
- **Bug:** a snapshot command replaces the whole `TReportModel`; older undo commands hold raw `TReportObject` pointers into the freed model; `TMoveObjectCommand.Rollback` (`Undo.pas:357-358`) then writes through a dangling pointer. Repro: Band Manager → OK → Undo ×2.
- **Fix approach (minimal, no API break):**
  1. Add a virtual property to `TUndoableAction`: `function InvalidatesObjectRefs: Boolean; virtual;` — `TReportSnapshotCommand` (both copies) overrides it to return `True`.
  2. In `TCommandManager.DoCommand`, when `C.InvalidatesObjectRefs`, call `FUndo.Clear; FRedo.Clear;` *before* `C.Execute`, then `FUndo.Add(C)`.
  3. While there, make `DoCommand`/`UndoLast`/`RedoLast` exception-safe (see DP-22 — fine to land together).
- **Test plan (`[test]` first):** extend `tests/Test.Vittix.Report.Undo.pas`: build a model + two objects; push a `TMoveObjectCommand` per object; push a snapshot-style command marked `InvalidatesObjectRefs`; assert `CanUndo` reflects **only** the snapshot (older entries dropped), and that undoing does not touch the pre-snapshot objects. Use objects owned by a local `TObjectList` so any post-fix dangling access would still be caught by the leak checker/FastMM in debug.
- **Also:** add a defensive `if Assigned(FObj)` guard in `TMoveObjectCommand.Execute/Rollback` (defense-in-depth; the structural fix is the clearing).
- **Done when:** repro sequence no longer corrupts memory (verify in designer manually: Band Manager OK → Undo ×2 → Save → reopen renders identically); test green; gate green.

### DP-09 ✅ — Aggregate cache-key collision (finding **H-1**) — Effort S — fixed in `d0eeed4` + `826bbdf`
- **Files:** `source/Vittix.Report.Expression.Evaluator.pas:1156` (key build), `:1256` (store).
- **Bug:** cache key is the whole expression text, so in `SUM([Amount]) + COUNT([ID])` the COUNT lookup hits SUM's cached entry — silently wrong numbers through the engine (the only path with `Hooks`).
- **Fix:** key on the aggregate node, not the expression: `CacheKey := CModernCacheKeyPrefix + <FuncName> + '(' + <inner-node source text or node identity> + ')' + '@' + IntToStr(ANode.Position);`. Keep the mode prefix. (Snippet and rationale: report §5 H-1.)
- **Test plan:** engine-level test in `tests/Test.Vittix.Report.Phase4B2B.pas` (end-to-end section) with `ExpressionLanguageVersion = 1`, an in-memory dataset, and a text object whose expression is `SUM([Amount]) + COUNT([ID])`; assert the combined value. The existing `Test_Modern_AggregateComposition` misses this because its context has `Hooks = nil` — the new test must go through `TReportEngine`.
- **Done when:** new test red→green; all Phase4B2B + Engine suites green; gate green.

### DP-10 ✅ — Memo segments lose Color/FontName/Size (finding **H-3**) — Effort S — fixed in `478ef24` + `765d11e`
- **Files:** `source/Vittix.Report.Objects.pas:1439-1443` (`AddLineSegment` else-branch), draw path :1646-1658.
- **Bug:** only `Text/Style/Width` are stored; zero-initialized records mean every segment draws `clBlack` with the object's base font, and run advance widths (measured with the *intended* fonts) mismatch what is drawn. Affects HTML memos (`<font color|face|size>`) and conditional font colors, in preview **and** exports.
- **Fix (3 lines, from report §5 H-3):**
```pascal
SetLength(Line.Segments, L + 1);
Line.Segments[L].Text  := S;
Line.Segments[L].Style := Style;
Line.Segments[L].Color := Color;        // missing
Line.Segments[L].FontName := FontName;  // missing
Line.Segments[L].Size := Size;          // missing
Line.Segments[L].Width := W;
```
- **Test plan:** new `tests/Test.Vittix.Report.Objects.Memo.pas`: render a `TReportMemoObject` (`AllowHTML = True`) containing `<font color="clRed">R</font>G` onto a white `TBitmap` via `Draw`; assert at least one pixel has R ≫ G,B (red text present) and at least one dark-grey/black pixel for the unstyled run. Also add an ExportCapture case pinning the memo **runs** carry per-run colors (43_memo_html variant) so the PDF path stays aligned.
- **Done when:** red→green; 43_memo_html baseline unchanged; gate green.

### DP-11 ✅ — CrossTab crash-hardening (finding **H-5**) — Effort M — fixed in `48c0a65` + `7e215df`
- **Files:** `source/Vittix.Report.Objects.CrossTab.pas:235-237` (`FieldByName` ×3 in the record loop), :164-201 (unguarded Variant arithmetic), `PrepareMatrix`.
- **Bug:** a missing RowField/ColumnField/CellField raises `EDatabaseError` and kills the render; a non-numeric cell with `caSum/caAverage/caMin/caMax` raises a Variant conversion error; both unguarded.
- **Fix:** replace `FieldByName` with the `TryGetField` family (`Vittix.Report.Utils`) — on a missing field, emit a diagnostic (reuse the `TReportTraversalDiagnostics` or a `TRenderDiagnostic` channel — pick the lightest existing one) and render the empty-table representation instead of raising. Guard aggregate arithmetic: only numeric `TField` types (or `VarIsNumeric`-style checks) participate; non-numeric cells are skipped and counted for a one-line diagnostic.
- **Test plan:** new `tests/Test.Vittix.Report.Objects.CrossTab.pas`: (a) crosstab whose CellField doesn't exist → render completes, no exception; (b) string cell values with `caSum` → render completes; (c) happy path unchanged vs. current golden output.
- **Done when:** red→green; 42_crosstab_object baseline unchanged; gate green.

### DP-12 ✅ — Chart/CrossTab stale data caches (finding **H-6**) — Effort S — fixed in `8369008` + `c53ed87` (incl. ResetImageCache FPicture latent-bug fix the wider walk exposed)
- **Files:** `source/Vittix.Report.Objects.Chart.pas:109` (`FDataPrepared`), `CrossTab.pas:213` (`FMatrixPrepared`), engine reset loop `Engine.pas:784-786`.
- **Bug:** data caches latch for the object's lifetime; re-running a report against refreshed data draws stale charts/crosstabs.
- **Fix:** add `procedure ResetDataCache; virtual;` (name it consistently with `ResetImageCache`) on `TReportChartObject`/`TReportCrossTabObject`; call it in the same `BeginPass` loop in `Engine.BeginPass` that resets image caches.
- **Test plan:** extend `tests/Test.Vittix.Report.Engine.pas`: render twice against a UserDataSet whose rows change between renders; assert the second render's export-capture commands reflect the new values (chart/crosstab go through `CaptureRenderableObjectAsImage` — assert via the captured image bounds/content hash or expose the prepared data via a test hook).
- **Done when:** red→green; 44_chart_object + 42_crosstab_object baselines unchanged; gate green.

### DP-13 ✅ — Command-line output-write gate (finding **H-7**) — Effort S — fixed in `29a3f8e` (incl. the TReportLoadResult leak on the fallback path); manual steps in TESTING.md §2.1 pending execution
- **Files:** `vittixdesigner/Frm.Main.pas:1215-1217` (silent blank fallback), `:1340-1356` (`FormCloseQuery` writes `FCmdLineOutputFile` unconditionally).
- **Bug:** if the input `.vrt` fails to load in component-editor mode, closing overwrites the source file with a blank report.
- **Fix:** add `FCmdLineInputLoaded: Boolean`; set it on successful load (both the normal and the tolerant fallback path at :1195-1213 — while there, fix the `TReportLoadResult` leak on that path: free `LR` before the fallback re-load); in `FormCloseQuery`, write the output only when `FCmdLineInputLoaded`. Surface the load failure with a non-fatal message (reuse the Problems panel load-diagnostics channel `FLoadDiagnostics`).
- **Test plan:** designer has no automated harness — verify manually per TESTING.md (open designer with a corrupt `.vrt` as cmdline input → close → file untouched; open with a valid file → file updated). Add the steps to TESTING.md §manual.
- **Done when:** manual repro shows the file is preserved; gate green.

### DP-14 ✅ — 96-DPI measurement correctness (finding **H-4**) — Effort L — fixed in `f76882e` + `8c0bfa9`
- **Files:** `source/Vittix.Report.Engine.pas:566` (metafile canvas ref DC), `source/Vittix.Report.Export.VectorPDF.pas:1690` (`MeasureBmp`), `PageSettings.pas:10` (contract), all font-realization paths.
- **Bug:** the geometry model assumes 96-dpi pixels while fonts realize at the *screen's* DPI — wrapping, CanGrow, and PDF measurement drift on any scaled display.
- **Pre-step (spike, `[test]`/`[chore]`):** ✅ DONE 2026-09-30 — designer (PerMonitorV2, `SetProcessDPIAware`) is the drift surface; the console runner is DPI-unaware and stable. Probe: PDF exports of 05/41/43 at 100% vs 125% → **drift visible**: the 05 CanGrow memo wraps at different points at 125% and takes 3 lines where 100% takes 2 (same words, moved break; page counts coincidentally still 6/75/1). Any scaled display therefore renders reports differently from a 100% machine — cross-machine wrapping/CanGrow inconsistency confirmed. 150% follow-up (05): the same memo takes **4** lines; doc-wide text runs scale 308 → 328 → 372 at 100/125/150% — severity grows with the display scale.
- **Fix direction (report §5 H-4):** create the engine metafile canvas and the VectorPDF measure bitmap against a forced 96-dpi reference (dedicated `CreateDC` with overridden `LOGPIXELS*`, or set `Font.PixelsPerInch := 96` on every measurement font). Keep it contained: one helper in `Vittix.Report.Utils` used by both sites.
- **Test plan:** golden test rendering a wrapped memo with a known font at forced-DPI reference canvas and asserting identical `MeasuredBottom` regardless of the machine's `Screen.PixelsPerInch` (mock via the helper's parameter). All 41 baselines must reconcile unchanged on the 96-dpi CI machine.
- **Done when:** helper lands; measurement independent of screen DPI (test proves); spike machine shows matching preview/PDF.
- **Done (2026-10-02):** `NormalizeFontToReferenceDPI` in `Vittix.Report.Utils` (const `VITTIX_REFERENCE_DPI = 96`; reads the point size under the current realization, pins the PPI, re-derives `Height` — no-op at the reference) wired at every measure/draw canvas apply: memo/text styled measure + draws, memo segment loop, CrossTab row-height/cells, Chart title/legend, Barcode + Unknown labels, engine recording canvas, VectorPDF `MeasureBmp` + glyph raster. RED guards (`f76882e`) green: 120-ppi canvas memo 62→62, text 46→46. Full suite 745/745; 41/41 baselines byte-identical (no-op at 96); GDI delta 8 / USER 0. Remaining manual: re-run the OQ-1 probe at 125%/150% to confirm preview/PDF match the 100% baseline.

### DP-15 ✅ — Legacy qualified-field diagnostics (finding **H-2**) — Effort S — behavior-preserving — fixed in `7c9c9d9` + `a1c605f`
- **Files:** `source/Vittix.Report.Expressions.Compat.pas:206-224` (`FieldNameFromToken` discards the `[DS.Field]` qualifier).
- **Bug:** `[Orders.Company]` silently reads the *current* dataset's `Company` — wrong-dataset values in legacy reports.
- **Fix (compat-safe):** do **not** change resolution semantics (the compat evaluator is frozen by contract and differentially tested). Instead: when the qualifier names a dataset that differs from the active one (resolvable via `Context.Hooks.GetNamedDataSet`), emit a diagnostic through the same channel the designer Problems panel already consumes (`OutputDebugString` + a `TReportTraversalDiagnostics` counter), so the new full-analysis-driven workflow can turn hits into report migrations.
- **Test plan:** characterization addition in `Test.Vittix.Report.Phase4B.pas`: qualified token still resolves exactly as before (oracle unchanged) + diagnostic counter incremented.
- **Done when:** oracle tests stay green; diagnostic observable; gate green.

---

## 4. Wave 2 — Medium batch: rendering & data correctness `[fix]`

*Each is small; they batch naturally. Order doesn't matter.*

| ID | Finding | Item | Files / approach | Test | Effort |
|---|---|---|---|---|---|
| DP-16 ✅ (`edf8968`+`2ba0e6c`) | M-6 | Group-break Variant compare — strict identity (original Null-transition claim corrected: Delphi `<>` vs Null is truthy; the real defect was coercion, e.g. `1` vs `'1'` merging groups; `VarSameValue` alone still coerces numeric strings → explicit `VarType` guard) | `Engine.pas:878`: `VarIsNull(FLast) or VarIsNull(New) or (VarType(New) <> VarType(FLast)) or not VarSameValue(New, FLast)` | Engine tests: NULL-transition behavior pin (green before+after) + UDS type-flap test (red→green) | S |
| DP-17 ✅ (`bc5cbe8`+`b2a3e8b`) | M-7 | `DrawText` missing `DT_NOPREFIX` — `&` swallowed | `Objects.pas:819, 829, 901`, `Objects.Unknown.pas:102` | Bitmap render of `AT&T Co`: assert no glyph drop (pixel-width vs. `TextWidth('AT&T Co')` with prefix processing off) | S |
| DP-18 ✅ (`f07ee22`+`a85f2fe`) | M-8 | Crosstab counting pass under-measures; Draw unclipped (fixed: Draw clips to the object bounds; the counting-pass under-measure stays, content is cut at the designer bounds instead of bleeding) | `CrossTab.pas:356-357` vs `:370-481`: wrap Draw in `SaveDC`/`IntersectClipRect` to the measured rect (mirror Memo :1630-1666) | Crosstab taller than its band in a small band → no bleed into the next band (pixel probe below the band bottom is page background) | S |
| DP-19 ✅ (`1e68f6c`+`0e86204`) | M-10 | Chart/CrossTab/Unknown Draw lacked the `ShouldPrintObject` self-guard (original "invisible chart still prints" claim corrected: the engine path was already guarded by `DrawReportObjectWithHooks`; the real gap was direct-draw paths - the designer content layer painted suppressed charts with no hook context) | Added the same `ShouldPrintObject(Self, Context)` self-guard every other class carries to `Chart.pas`, `CrossTab.pas`, `Unknown.pas`; capture re-draw prechecked (`Engine.pas`) so the guard cannot re-evaluate PrintWhen at capture | Direct-draw suppression contract for all three classes (Visible/PrintWhen, pixel probe) + designer content-layer ink probe + engine capture pin (already green, pinned) | S |
| DP-20 ✅ (`b4ae47d`) | M-11 | Chart `DS.Bookmark` leak | `Chart.pas:120`: free via `finally` using `RestoreDataSetBookmark` (`LayoutBookmarks.pas`), matching SubReport (`Objects.pas:1868-1871`) | Covered by the DUnitX leak counter — assert no growth across renders of 44_chart fixture | S |
| DP-21 ✅ (`dbb058e`+`a8b8c79`) | M-9 (part 1) | Barcode scannability minimums (corrections: no repo `.vrt` stores Symbology — compatibility comes from the loader's missing-key default bsLegacy, deliberately unchanged; and the QR quiet zone was vertical-only — the horizontal axis had none at all) | Enforced ≥4-unit quiet zones both sides in the canvas variants and the engine capture (kept in step; full extraction is DP-31); ≥1px bar guard in all three 1D canvas drawers (capture floor geometry is already ≥1px); new-object default bsCode39 | Barcode unit tests: quiet-zone padding present; 100px Code39 renders every bar (was 48/60); designer-created object defaults to Code39; QR quiet zone ≥4 modules (QR rect geometry test updated to the 4-module spec). Visual: `06_barcode_test` fixture scans (manual; fixture renders Code39 via `b0c227a`) | M |
| DP-22 ✅ (landed with DP-08, `3e46df0`) | M-1 (part) | `TCommandManager` exception safety | `Undo.pas:276-297`: `DoCommand` frees the command if `Execute` raises; `UndoLast`/`RedoLast` re-add on failure or free — never leak or strand | Undo unit test: raising command doesn't leak (leak counter) and leaves stacks consistent | S |
| DP-23 ✅ (`e6f62df`+`d3d6263`) | M-1 (part 2) + M-2 | Undo memory growth (fixed: `FUndo` capped at 100, oldest dropped FIFO; `FRedo` implicitly bounded; plain click no longer pushes the no-op `TMultiMoveCommand` - the MouseUp path applies the MouseMove drag threshold) | Cap `FUndo` at N=100 (drop oldest); `DesignerInteractionController.pas`: apply the same drag-threshold used in `MouseMove` before pushing `TMultiMoveCommand` | Undo tests: cap enforced (150 → 100, exactly the survivors undoable); controller tests with a fake `IDesignerSurface`: plain click adds no history entry; real drag still adds one | S |
| DP-24 ✅ (`038f13c`) | M-19 | Atomic save + Save-As/close flow (fixed: temp-file write + swap; path adopted only after success; close decision explicit — cancelled Save-As or failed write keeps the designer open; the Abort/EAbort escape is gone, every prompt caller acts on an explicit result) | `Frm.Main.pas`: `SaveReportTo` (temp file + `TFile.Replace`/`TFile.Move`); `SaveReportAsInteractive` sets `FCurrentFile` only on success; `DialogHelpers.ConfirmSaveIfModified` now returns Boolean; close path uses explicit `CanClose := False` | Manual per TESTING.md 2.2 added (read-only dir → original intact, no `.tmp` left; cancelled Save-As → app stays open; New/Open/template/recent abort on cancel) | S |
| DP-25 ✅ (`038f13c`) | M-20 | Sample dataset written into install dir at startup (fixed: generated data cached under `%LOCALAPPDATA%\VittixDesigner`; load falls back to the cache; writes wrapped and non-fatal; corrupt cache regenerates) | `Frm.Main.pas` + `Frm.Main.SampleDataHelpers.pas`: cache-path helper, non-fatal write, guarded load | Manual per TESTING.md 2.3 added (no `reports\sample_data.json` → cache written under LOCALAPPDATA, nothing next to the exe; read-only location → starts; corrupt cache → regenerates) | S |
| DP-26 ✅ (`4e71171`+`ae38043`) | M-21 | Reject unknown future `.vrt` versions | `Serializer.pas:1399-1401`: `Version > 2` → structured error `UNSUPPORTED_VERSION` (forward-compat, never silently load as v2) | Serializer registry test: v3 document yields the precise error; v1/v2 unchanged | S |
| DP-27 ✅ (`0bc99a6`+`cc887b0`) | M-23 | Parser depth budget too small | `Language.pas:616`: raise `MaxParserDepth` 32 → 256 (stack-safety check still bounds recursion; ~8 increments per paren level today rejects legal 5-deep expressions) | Expression test: 12-level nested parens parse & evaluate | S |
| DP-28 ✅ (`756d819`+`27eeb60`) | M-24 | Locale-dependent number literals | `Tokenizer.pas:149-153`: invariant `TryStrToFloat` (`TFormatSettings.Invariant`); on failure emit `InvalidNumber` diagnostic instead of silent 0 | Tokenizer test with `DecimalSeparator=','` format settings: `1.5` and `1,5` both parse per spec, malformed emits diagnostic | S |
| DP-29 ✅ (`01a7377`+`f6bbde9`) | M-3 | Aggregate cache unbounded growth / O(n²) scan (fixed: row-scoped duplicates collapse into the most recent matching entry; everything else capped at 4096 FIFO; linear scan kept per plan) | `Engine.pas`: collapse in `StoreAggregateCache` via `MatchesExceptRowNumber`; cap `FAggregateCache` at 4096 entries; cache size sampled into `TReportTraversalDiagnostics.AggregateCacheEntries` | Engine tests: 10000 row-scoped evaluations leave 1 entry (was 10000) with same value and a same-row cache hit; 5000 distinct evaluations end at exactly 4096; Phase3/Phase5 cache semantics unchanged | S |

**Wave 2 exit:** ✅ DONE 2026-09-30 — full gate green (729/729 incl. 14 new tests, 41 baselines reconciled, packaging smoke) + one complete manual pass of `TESTING.md` (preview, print, exports, empty/large dataset, long text, images, incl. the DP-21 scan check and the DP-24 save/close + DP-25 startup flows) — all passed, owner-confirmed. The OQ-1 DPI probe was executed alongside this pass (drift visible at 125%; see DP-14).

---

## 5. Wave 3 — Consistency & robustness `[fix]` (needs care / small design calls)

| ID | Finding | Item | Approach & cautions | Effort |
|---|---|---|---|---|
| DP-30 ✅ (`98e9fcc`+`52f9f8b`) | M-14 | Vector PDF: ANSI text drawn in Helvetica while measured with the report font (fixed: both emission sites try the embedded-font shaping first; Helvetica stays the ANSI fallback, raster the non-ANSI last resort; byte-stuffed cp1252 C1 forms are normalised before shaping and survive via ToUnicode; shaped-width underline) | `VectorPDF.pas`: shape-first in plain + rich paths, `NormalizeWinAnsiC1`. Test contract updates (intentional): LatinText_EmbedsReportFont; cp1252 test → ToUnicode-survival; 7 memo/text tests literal→embedded assertions (VAlign parses Tm). Notes: PDF size +~150-560 KB/doc — subsetter keeps full glyph tables (pruning parked, see Wave 5 PDF polish); verified with 41-report suite + Indic tests | M |
| DP-31 ✅ (`e7af431`+`1f2c7ce`) | M-13 | Export capture extracted into per-object virtuals (fixed: `TReportObject.CaptureExportCommands` overridden by Text/Memo/Shape/Image/Line/Barcode/Table/Chart/CrossTab; the engine is now the sink + a two-line dispatcher; the duplicated Code39 table and the divergent capture geometry are gone — one shared layout per symbology serves both the canvas drawers and the capture) | Guard test = the preview-vs-PDF bar-column parity suite (Code39 ×2, legacy, EAN13: red→green; QR pin). Full gate 742/742, 41 baselines, packaging smoke | L |
| DP-32 ✅ (`a450892`+`68a86bf`) | M-18 | Preview memory multiplication + warning math (fixed: vector pages only — no rasters materialised on load; painting/printing replay the metafile; warning counts actual retained bytes; control now handle-gated and console-testable — Phase6 'not testable' note lifted) | `Preview.pas`: drop the raster copies (`FPages`) + eager `Pages[I].Bitmap` access; `EstimateRetainedBytes` = Σ `ENHMETAHEADER.nBytes`; handle-gated `Invalidate`/client access + viewport accessors; `Frm.Preview.pas`: warning uses the estimate (was: assumed raster/page + forced page-0 raster). Verified: load rasterises 0 pages (was 3/3), estimate == sum of metafile bytes, headless create/clear/nav safe | S |
| DP-33 ✅ (`b1f5628`+`b79a5d9`) | M-12 | `TReportTextObject.Font` direct-reference write (fixed: setter copies via `Assign`, CrossTab pattern; the old write leaked the previous font and adopted the caller's object — double-free on teardown, caller mutations leaked into reports; API-behavior change justified in the commit: read path unchanged, no in-repo caller wrote the property wholesale, serializer/sub-property editing unaffected) | `Objects.pas`: `read GetFont write SetFont`; setter assigns into the owned instance. Verified: identity/no-alias/mutation-isolation test; font sub-property paths (serializer, designer font dialog/commands) unchanged | S |
| DP-34 ✅ (`25b522a`+`e7df3e3`) | M-22 | Engine destructor freed bookmarks on an externally-owned dataset (fixed: destroy only reaches the dataset when the engine's own bookmarks-held state says so; new public `DetachDataSet` releases held bookmarks while valid and forgets the dataset — idempotent; all 10 component engine paths detach before free; lifetime contract in the `Create` XML docs) | `Engine.pas` destructor → `DetachDataSet`; `Vittix.Report.Component.pas`: 10 sites. Verified: detach releases while valid + idempotent; destroy with no bookmarks touches nothing (was 1+1 probe calls); post-detach the dataset may die first (test not stageable red — legacy UAF) | S |
| DP-35 ✅ (`dc88584`+`1e0928e`) | M-17 | Content layer cached by a generation counter (fixed: `TouchContent` bumps on band-layout/edit/dataset/drag-frame changes; cached repaints skip the rebuild; zoom stays zoom-independent — the layer is logical). Live fallback now renders through an anisotropic DC transform instead of swapping `Obj.Bounds` — no model mutation during paint, content metrics scale with zoom | Conditional waived by owner; lag quantified by benchmark (soak proxy): rebuild 7/46/98 ms per paint at 36/240/480 objects (vs 1–10 ms cached StretchDraw), paid on every repaint before. Guards: `Test.Vittix.Report.DesignerContentCache` (6 tests: no-change 0×, zoom 0×, edit exactly 1×, InvalidateContent 1×, live ink ×0.51/×1.51, bounds untouched). Full gate 751/751, 41 baselines | M |
| DP-36 ✅ (`c20a2a6`+`a910718`) | M-4 / M-5 | M-4/BUG-005: kept parked but made observable — legacy UDS-aggregate fallbacks counted (`TReportTraversalDiagnostics.LegacyAggregatesOverUserDataSet` + DEBUG log; `TReportAggregates` untouched per the archive's no-partial-patch note; guard fires only for user-dataset-backed contexts). M-5: stays fully parked per the archive ("changing legacy would alter output of existing reports"); zero corpus usage (OQ-2) | Decision executed 2026-10-02 (owner accepted the recommendation: diagnostics for M-4 only; no Problems-panel UI before v1.0). Verified: counter red→green + noise guards; full gate 753/753, 41 baselines | S |

**Wave 3 exit:** ✅ DONE 2026-10-02 — all scheduled items complete: DP-14, DP-30, DP-31, DP-32, DP-33, DP-34, DP-35 (soak condition waived by owner; benchmark evidence recorded), DP-36 (decision executed: M-4 diagnostic shipped, M-5 parked). No scheduled Wave 3 item remains open. Full gate green at exit: **753/753 tests, 0 leaked; 41/41 strict baselines matched (strict PASS); packaging smoke green; GDI Δ8 / USER Δ0.** Exit decisions recorded: **OQ-3 = sample** (northwind.db is sample/demo data — no removal; DP-02 unblocked) and **OQ-4 = defer** (no LibSuffix before v1.0). Owner manual follow-up carried over (not a scheduled item): the OQ-1 scaled-display re-probe (125%/150%) to confirm DP-14 on the scaled machine.

---

## 6. Wave 4 — Soak & v1.0.0 release checklist

**2026-10-07 independent review — new open findings:** The fresh full gate at
`f7c9251` passed (753/753, zero reported leaks, strict 41/41 + 1 policy skip,
GDI delta 8 / USER delta 0, packaging/designer/demo builds). Focused Delphi probes
nevertheless reproduced the following gaps; details, risks and test directions
are in `VittixReport_FullCodeAnalysis.md` §5, “2026-10-07 follow-up”. This is analysis
only: no implementation fix or durable regression test has landed. Prior DP
completion remains historical; overall release readiness is blocked by new P1s.

| Order | Finding | Priority | Status | Required verification |
|---|---|---|---|---|
| 1 | R-01: snapshot undo leaves stale move in redo | P1 | ✅ done 2026-10-08 | Regression red at 753/754; fixed at the command-manager transition boundary; full gate 754/754, strict 41/41, packaging PASS |
| 2 | R-02: report variables lost on save/load | P1 | ✅ done 2026-10-08 | String-object persistence plus legacy empty-array compatibility; raw/round-trip/malformed/render tests; full gate 758/758, strict 41/41, packaging PASS |
| 3 | R-03: invalid detail field renders all details | P1 | ✅ done 2026-10-08 | One-time relationship validation; incomplete/missing fields rejected for TDataSet and wrapped UDS; valid/no-match/unlinked paths pinned; full gate 762/762 |
| 4 | R-04: sparse XLSX rows shift columns | P1 | ✅ done 2026-10-08 | Document-wide X-position column map with five-pixel tolerance; sparse same-page/cross-page addresses pinned; full gate 764/764 |
| 5 | R-05: XLSX numeric inference strips identifier formatting | P2 | ✅ done 2026-10-08 | Conservative invariant numeric inference; leading-zero/long identifiers, rich text, decimal-comma, currency, and dates remain text; full gate 768/768 plus final focused gate 769/769 |
| 6 | R-06: aggregates drop rows when Currency and non-Currency values mix | P1 | ✅ done 2026-10-25 | Fold fix in `TReportAggregates` (mid-scan `UseCurrency` flip folds the Double accumulators into the Currency ones); flip driven red→green via the public `IReportRenderHooks` cache surface (`Test.Vittix.Report.AggregatesMixedTypes`); built-in evaluators are all-Double today (probe-verified), characterization suites green; commits `7e3a059`+`83ceb6c` |
| 7 | R-07: email export breaks on non-ASCII titles and can delete user files | P1 | ✅ done 2026-10-25 | GUID temp folder per export (only its own folder deleted), `SanitizeTitleToAscii` for file name + MAPI subject, `ShowMessage` replaced by a raised MAPI-code exception (`Test.Vittix.Report.Export.Email`); MAPI call untested by design; commits `4abaaff`+`91b5cd4` |
| 8 | R-08: `TReportExportDocument.Destroy` leaks when a temp-file delete fails | P2 | ✅ done 2026-10-25 | Best-effort deletes, owned lists freed in try/finally; `fmShareExclusive` lock test red (raised + leaked) → green with zero reported leaks (`Test.Vittix.Report.Export.Commands`); commits `f599233`+`ac39ed3` |
| 9 | R-09: silent failures unobservable (PrintWhen/parse/aggregate swallows; broken subreport JSON re-parsed per master row) | P2 | ✅ done 2026-10-25 | Four DP-36-pattern counters + DEBUG logs at every swallow site; failed subreport parse cached (same owner + JSON, attempted once per report); `Test.Vittix.Report.SilentFailures` per counter; strict 41/41 baselines unchanged (GDI Δ8 / USER Δ0); commits `390e6fd`+`055834a` |

Use the existing red→green→full-gate workflow for each accepted fix. Local ignored
`build/review-probe/ReviewProbe.dpr` is reproduction evidence only, not permanent
coverage.

**R-06–R-09 release chronology:** rows 6–9 were completed AFTER the `v1.0.0`
release (tagged at `a31dc19`) and are candidates for the next
maintenance/development release — they are not part of the published tag.
**Update 2026-12-11:** they have since been merged to `main` (PR #5), so they ship
with the next release; the branch note below is historical.
The commit SHAs cited in those rows are from the pre-reconciliation
development line; the replay onto the released `main` lives on branch
`post-v1.0/r06-r09`, where the R-06 fix was re-expressed for the released
exact-decimal aggregate design (same fold semantics at the `varCurrency`
flip; see the reconciliation note in `VittixReport_FullCodeAnalysis.md` §5).
Reconciled-branch validation: DUnitX 900/876 with only the environment-gated
FirebirdIntegration failures (identical profile on pristine `origin/main`:
877/853, requires `VITTIX_FB_DATABASE`), 0 leaked; strict 41/41, GDI Δ8 /
USER Δ0; packages/designer/demo build. Do not mark interactive soak or clean-machine checks complete based on
this automated run.

**Wave 4 entry baseline (2026-10-02, pre-DP-02):** HEAD `1db0354`, working tree clean; gate 753/753 tests (0 leaked); strict baselines 41/41 matched + 1 pre-existing skip; packaging smoke green; GDI Δ8 / USER Δ0.

1. All Wave 0–3 items ✅ (or explicitly re-parked with a note here and in the report). — **Progress 2026-10-02: all Wave 0–3 items complete — DP-02 executed (`5c7b8ad`).**
2. Freeze compliance audit: `git log --grep="^\[feature\]"` empty since `v1.0-freeze-start`. — **First automated pass 2026-10-02: PASS.** Zero `[feature]` commits (all `[fix]`/`[test]`/`[chore]`); 0 TODO/FIXME/XXX/HACK in internals; all 9 `OutputDebugString` sites deliberate (DEBUG-gated or documented warning channels); no tracked artifacts (`.dcu/.exe/.bak/.tmp/.log`); compat oracle untouched; packaging parity verified (Runtime 76 units, Design 2 units vs dpk); version metadata 1.0.0.0 on designer + both packages; strict-runner '1 Skipped' = the documented `16_large_preview_warning.vrt` policy skip. Minor items (owner-decidable): demo `VerInfo_Keys` blank (recommend 1.0.0.0 before tag); ~22 local-only gitignored strays at repo root (`.dcu`, stray `VittixRunner.exe`, test XMLs, one-off scripts — working-tree hygiene only, no repo impact).
3. Full manual pass of `TESTING.md` on a clean machine (not just the dev box).
4. Soak: run the 41-report strict suite + the designer interactively for 1–2 weeks of normal use; watch for new P0/P1 → they enter Wave 1 as new findings. — **STARTED 2026-10-02 (see soak log).** Automated half: full-gate re-runs on existing tooling (`tools\ci_gate.ps1`) at checkpoints; interactive half = owner's normal designer use (owner-confirmed only — never assumed). — **Interactive half DONE — owner-confirmed 2026-10-18:** the designer was exercised interactively on a fresh Windows 10 Pro 32-bit VM (22H2, build 19045.3757) and worked; no new P0/P1 reported from the interactive soak. The full gate also passed **on the VM after local VM-only edits to `tools\ci_gate.ps1` and the font test** — recorded with that caveat (modified local tooling; not a pristine-gate run and not a repo checkpoint). The dev-machine fresh-clone gate at `d32f8d9` (2026-10-18 12:34, 774/774) and the committed-HEAD gate at `1ca3875` (2026-10-18 13:14, 777/777) remain the pristine-tooling references and are kept distinct in the soak log below.
5. `VittixReport_FullCodeAnalysis.md` §5: mark every closed finding; move anything still open to Wave 5 with a reason.
6. Tag `v1.0.0`. Then (and only then) unpark Wave 5. — **DONE 2026-10-25:** `v1.0.0` tagged at `a31dc19`; Wave 5 unparked (item-by-item, owner-approved). Steps 3 (clean-machine pass) remains owner-owned and unconfirmed.

**Soak log** — start 2026-10-02; checkpoints use `tools\ci_gate.ps1 -IncludePackages` only (no parallel tooling). The interactive portion must not be marked performed until the owner confirms it.

| Date (IST) | Checkpoint | HEAD | Gate result | Notes |
|---|---|---|---|---|
| 2026-10-02 11:25 | **soak start** | `5ff54e5` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree clean; snapshot taken before any checkpoint |
| 2026-10-03 16:10 | **checkpoint (RETAKEN after the 2026-10-02 designer-lock deferral)** | `777cca7` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree clean; designer quiet (no `VittixDesigner.exe`) — the retake succeeded because the designer was not running; this is a **separate successful checkpoint**, not a reclassification of the 2026-10-02 incident (see Incidents); interactive designer soak still owner-owned and not performed |
| 2026-10-03 16:54 | **checkpoint** | `d5d9ae7` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree clean; designer quiet (no `VittixDesigner.exe`) — **PASS** (green checkpoint); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-03 17:00 | **checkpoint** | `a02e24c` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree clean; designer quiet (no `VittixDesigner.exe`) — **PASS** (green checkpoint); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-03 17:05 | **checkpoint** | `1409a34` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree clean; designer quiet (no `VittixDesigner.exe`) — **PASS** (green checkpoint); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-04 11:54 | **checkpoint** | `97007d9` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree clean; designer quiet (no `VittixDesigner.exe`) — **PASS** (green checkpoint; 2-day soak gate); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-06 16:29 | **checkpoint** | `561ea48` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI Δ8 / USER Δ0 | working tree: pre-existing untracked `installer/` (noted; no source changes); designer quiet (no `VittixDesigner.exe`) — **PASS** (green checkpoint; 2-day soak gate); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-07 17:23 | **checkpoint** | `d706316` | 753/753 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; baselines/oracle byte-identical; GDI delta 8 / USER delta 0 | working tree: pre-existing untracked `installer/` (noted; no source changes); designer quiet (no `VittixDesigner.exe`) - **PASS** (green checkpoint); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-08 | **post-review-fix checkpoint** | `eb95008` | 769/769 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; GDI delta 8 / USER delta 0 | R-01–R-05 committed; tracked tree clean with pre-existing untracked `installer/`; freeze prefixes PASS, no tracked build artifacts, no TODO/FIXME/XXX/HACK markers in product sources; interactive designer soak and clean-machine pass remain owner-owned and incomplete |
| 2026-10-08 16:46 | **checkpoint** | `b0258ec` | 769/769 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; GDI delta 8 / USER delta 0 | working tree: pre-existing untracked `installer/` (noted; no source changes); designer quiet (no `VittixDesigner.exe`) — **PASS** (green checkpoint; 2-day soak gate); count note: 769/769 — the cadence text expects 753/753; the +16 tests are the R-01–R-05 review fixes, consistent with the previous checkpoint (`b0258ec` docs-only on top of `eb95008`); interactive designer soak still owner-owned and not performed; overall soak not complete |
| 2026-10-18 12:34 | **checkpoint (fresh clone from origin)** | `d32f8d9` | 774/774 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; GDI delta 8 / USER delta 0 | brand-new clone of `origin/main` at the pushed tip (CI-like from-scratch build; pristine checkout, clean status); designer quiet - **PASS**; the +5 tests over the 769 baseline are the 2026-10-13 `[fix]` batch (`165c31d`, `21e926a`, `f4e5984`, `cf774a2`, `d32f8d9`); overall soak not complete at this point |
| 2026-10-18 13:01 | **checkpoint (2-day soak gate)** | `d32f8d9` | 777/777 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 skip; packaging PASS; GDI delta 8 / USER delta 0 | **working tree NOT clean at checkpoint**: uncommitted `source/Vittix.Report.LayoutBookmarks.pas` + `tests/Test.Vittix.Report.Engine.pas` (in-progress bookmark-restore exception-safety fix with 3 new tests) - the gate therefore validated HEAD **plus** those changes, not HEAD alone; count note: 777 vs the cadence's 753 - +8 over the 769 baseline = 5 committed `[fix]` tests from the 2026-10-13 fix batch (`165c31d`, `21e926a`, `cf774a2`, `d32f8d9`) + 3 uncommitted bookmark tests; designer quiet (no `VittixDesigner.exe`) - **PASS** (green gate); interactive designer soak and clean-machine pass remain owner-owned and not performed; overall soak not complete |
| 2026-10-18 13:14 | **checkpoint (committed bookmark-exception fix)** | `1ca3875` | 777/777 passed; 0 failed / 0 errored / 0 leaked; strict 41/41 matched + 1 policy skip; packaging PASS; GDI delta 8 / USER delta 0 | working tree clean - HEAD alone: `[test] 1681720` (red fail-injection suite; 775/777 at that commit, 2 expected reds) + `[fix] 1ca3875` (`RestoreDataSetBookmark` frees the bookmark in a `finally`; original exception stays primary); resolves the §5 follow-up bookmark item; supersedes the 13:01 dirty-tree caveat by validating the identical content as a committed clean tree; designer quiet (no `VittixDesigner.exe`) - **PASS** |
| 2026-10-18 | **owner validation — interactive designer soak (fresh Windows 10 Pro 32-bit VM, 22H2 build 19045.3757)** | n/a (VM-local checkout; not a repo checkpoint) | designer interactive soak: owner-confirmed working; full gate PASSED on the VM **after local VM-only edits to `tools\ci_gate.ps1` and the font test** — caveat: modified local tooling, so not a pristine-gate run; its numbers are not recorded as a repo checkpoint | owner-confirmed 2026-10-18; no new P0/P1 reported; the pristine-tooling references remain the dev-machine fresh clone at `d32f8d9` (12:34) and committed HEAD `1ca3875` (13:14) above - kept distinct |

**Incidents:**
- **2026-10-02 11:31 — checkpoint attempt vs running designer (environmental; no fix applied).** The initial checkpoint run was green on tests (753/753 passed, 0 leaked), strict baselines (41/41 matched + 1 policy skip; oracle byte-identical, mismatches 0) and resources (GDI Δ8 / USER Δ0), but the packaging-smoke designer rebuild (`vittixdesigner\VittixDesigner.dproj /t:Build`) failed: `error F2039: Could not create output file 'VittixDesigner.exe'` — `VittixDesigner.exe` (PID 26320) was started at 11:30:03 (interactive soak beginning), locking the build output. The identical full gate passed at 11:25, before the app started; nothing in the tree changed in between except documentation commits. Tests/baselines/oracle untouched; **no fix applied — awaiting owner decision** on checkpoint-vs-running-designer policy (proposal: when a checkpoint finds the designer running, defer-and-log instead of failing; retake today's checkpoint at the next quiet moment or on owner request). Evidence: `build\gate\incident-2026-10-02-designer-lock.txt` (raw msbuild capture; local/ignored).

---

## 7. Wave 5 — Post-v1.0 backlog (unblocked by the `v1.0.0` tag on 2026-10-25; each item needs an analysis-first pass + owner approval)

From report §12 long-term + unscheduled Lows (each needs its own analysis-first pass):

- **Undo hardening `[fix]` (done 2026-12-11, branch `fix/undo-command-guards`):** `TMacroCommand.InvalidatesObjectRefs` now propagates from its children; `TMultiMoveCommand` skips nil items and tolerates short bounds arrays; `TPropertyChangeCommand` is a no-op for a nil target. Pinned by `tests/Test.Vittix.Report.UndoCommands.pas`. The full identity refactor below stays parked.
- **Undo identity refactor:** replace pointer-holding commands with model-path identity (band index + object path) — structural fix beyond DP-08's clearing.
- **`Frm.Main.pas` decomposition:** **Status 2026-12-11 (chore/frm-main-dead-code-cleanup):** dead code removed -- `Vittix.Designer.RuntimeDemo.pas` deleted. `TReportMetadataChangeCommand` is now unified (2026-12-11): the form-bound duplicate in `Frm.Main.pas` was removed and the form uses the single class in `Frm.Main.Commands.pas`, covered by `tests/Test.Vittix.Designer.Preferences.pas` (`Test_MetadataCommand_ExecuteAndRollback`). `Vittix.Designer.Commands.pas` had already been removed earlier (uses-order shadowing no longer exists), and `Frm.Main.PropertyEditorHelpers.pas` is a live, referenced unit (the `PropertyEditHelpers` orphan named below no longer exists). The structural decomposition of `Frm.Main.pas` (4,795 lines) and `Frm.Main.RuntimeDemoUI.pas` (2,668 lines) stays parked for a dedicated refactoring pass. Original item (partly done, kept for history): finish the helpers migration; delete the duplicated command classes (`Frm.Main.Commands.pas` vs `Vittix.Designer.Commands.pas` — uses-order shadowing at `Frm.Main.pas:67/102`), the verbatim sample-dataset copy (:7377-7525), the 4× `BandTypeName`; move the 2,608-line `RunRuntimeEventCallbackDemo` (:2061-4669) out of the production form (a dead twin already exists in `Vittix.Designer.RuntimeDemo.pas`); delete the non-compilable orphan `Frm.Main.PropertyEditHelpers.pas`.
- **Background/progressive rendering** behind `IReportProgress` with cancellation; preview thumbnails; print page-range/collate.
- **BUG-005 `[fix]` — aggregates over `TVittixUserDataSet` (✅ done 2026-12-11; owner-approved Design A + D and DP-36 unfreeze; red `60be923`, fix `b5242eb`, branch `fix/bug-005-uds-aggregates`):** a user dataset that only wraps a `TDataSet` (no OnFirst/OnNext/OnEof/OnGetValue) now evaluates SUM/COUNT/AVG/MIN/MAX over the wrapped dataset, report-level and group-scoped, through the existing aggregate path (`TReportAggregates.EffectiveDataSet`; engine group bookmarks come from the wrapped dataset when it is active and not unidirectional). Event-driven or nil/inactive/unidirectional sources keep the legacy fallback text and the (now scoped) `LegacyAggregatesOverUserDataSet` count, and report the new warning kind `rdkAggregateUnsupportedSource` (once per Prepare). Tests: `Test.Vittix.Report.UDSAggregates` (16) plus four revised pins (three DP-36 characterization tests, one ExpressionAudit). Docs: `docs/EVENTS.md`. Options B (running totals), C (position events) and E (snapshot) stay parked; event-driven aggregation remains unsupported.
- **RTL PDF text** (M-15): proper bidi placement instead of rasterization fallback.
- **Aggregate/performance work:** keyed cache and cached `TField` resolution remain parked. The former optional detail-dataset index idea is superseded by the approved ordered-scan behavior; do not restore it without demonstrated performance need and linked/mutation regression evidence.
- **Schema evolution:** real version migration hooks once v3 semantics exist (DP-26 is the guard rail).
- **PDF polish (M-16 content-stream compression done 2026-12-11, branch `fix/m16-pdf-stream-compression`: page content, font files, CIDToGIDMap and ToUnicode are Flate-compressed when smaller; 41 gate PDFs 23.8 MB -> about 4 MB; tests in `Test.Vittix.Report.PdfStreamCompression.pas`; remaining below):** ~~compress content streams (M-16)~~, per-glyph `Tj` batching, RTL, `/W` width-metric verification (report §14.2), glyf-table pruning in the VectorPDF subsetter (embedding adds ~150-560 KB/document since DP-30).
- **Designer UX:** single INI session (fewer open/write cycles), `%APPDATA%` hive, icon-index robustness, high-DPI designer pass if OQ-1 shows impact.
- **Designer test harness (done 2026-12-11, PR #21 / `da21225`, `tests/Test.Vittix.Report.UndoCommands.pas`, 21 tests; `TReportMetadataChangeCommand` intentionally not covered because it is form-bound):** DUnitX coverage for `TCommandManager` + designer command classes (insurance for the undo contract) — could be pulled into Wave 1 if DP-08 lands without it.
- **Small Low items done 2026-12-11 (branch `fix/property-bridge-enum-guard`):** `PropertyBridge` enum guard (`SaveGridToObject` no longer writes `GetEnumValue`'s -1 or any out-of-range ordinal; red tests in `tests/Test.Vittix.Report.PropertyBridge.pas`) and the `W1050` `CharInSet` cleanup (`Objects.pas:1780`). Still parked: subreport per-draw reparse when `Hooks = nil`, single-line text ellipsis/clip, print stretch mode (owner decisions or non-trivial rendering changes).
- **Low items not scheduled above:** renderer print stretch mode decision, single-line text ellipsis/clip (`Objects.pas:847-849`), subreport per-draw reparse when `Hooks = nil` (`Objects.pas:1816-1821`), image copy duplication + HALFTONE stretching, `W1050` `CharInSet` cleanup (`Objects.pas:1081`), unused-variable hint sweep (`ScriptHost.Adapter` `Cmd_*` templates), `PropertyBridge` enum/-1 guard.

**2026-11-24 external review intake** (findings re-verified against the working tree; details in report §5, "2026-11-24 external static review"):

- **R-10 `[fix]` — XLSX invalid XML characters (P1, ✅ done 2026-11-24):** `EscapeXMLAttr` (`source/Vittix.Report.Export.XLSX.pas:106-113`) handles only `& < > " '`; control characters invalid in XML 1.0 (#0-#8, #11, #12, #14-#31) and lone surrogates reached cell text as-is → Excel prompts to repair the file. Fixed red→green (`9ae752c` test / `564fc2d` fix): `SanitizeXmlText` (fast-path no-op on clean text; keeps tab/LF/CR and valid surrogate pairs) folded into `EscapeXMLAttr` and applied at every cell write site; the two duplicated inline escape blocks now call the shared function. Gate 973 found / 946 passed / 0 leaked at both checkpoints (pre-existing Firebird + PDFSave env failures identical).
- **R-11 `[fix]` — XLSX Excel limit guards (P2, ✅ done; red `20b9b9c`):** no 32,767-char cell limit, no 1,048,576-row / 16,384-col guards; oversized data produced repair-prompting files. Decision: **clamp text, fail loudly on grid size.** Cell text (plain, and rich text clamped cumulatively across runs, line breaks counting as one char) is truncated to 32,767 chars without splitting a surrogate pair; more than 1,048,576 rows or 16,384 columns raises the new `EXlsxLimitExceeded` (checked early, before the O(cells×columns) mapping and sheet assembly). Public additions: `EXlsxLimitExceeded`, `XLSX_MAX_*` constants, `TReportXLSXExporter.ValidateGridLimits`. Tests: over-limit text (plain/rich), at-limit pin, 16,385-column raise, boundary test of `ValidateGridLimits` (the 1,048,577-row case is covered at the validator level only — building a million-command document in a unit test is impractical), surrogate-pair truncation. Gate: 975 passed / 0 leaked (remaining failures = environment-gated Firebird + PDFSave), strict 41/41, GDI Δ8 / USER Δ0, packages/designer/demo build. Note: truncation is silent (no diagnostic); surfacing it belongs with R-16.
- **R-12 `[refactor]` — XLSX sheet assembly O(n²) (✅ closed 2026-12-10 — not reproduced, no refactor made):** the review flagged `SheetXml := SheetXml + ...` per cell as quadratic. Measured on the current code: 60,000 cells export in ~174 ms and 600,000 cells in ~1,664 ms — 10× the cells took ~9.6× the time, i.e. linear in practice (Delphi's in-place string growth makes the repeated append cheap). A `TStringBuilder` rewrite would risk byte-level output changes for no measurable gain, so none was made. Added instead (`[test]`): a byte-identical characterization of `sheet1.xml` + `styles.xml` (MD5 pins over a mixed doc: bold/italic, rich runs with a line break, numeric/identifier/whitespace text, fill + border, two pages) so any future change to the assembly provably changes no bytes, and a scale guard (60,000 cells must export in < 5 s). Reopen only if a real workload shows the cost; at the 1,048,576-row Excel ceiling the sheet string would be on the order of hundreds of MB regardless of the append strategy.
- **R-13 `[fix]` — HTML CSS-value escaping (P2, ✅ done; red `94f3956` / fix `adc1132`):** entity-decoded `'` still terminates the `font-family:'...'` CSS string (`Export.HTML.pas:282-283, 303`); CSS-escape (`\27`) before attribute-encoding.
- **R-14 `[fix]` — atomic HTML/XLSX/text exports (P2, ✅ done; red `32952c1`):** non-PDF file exports wrote in place with `fmCreate`; a mid-export failure left a truncated/partial target. Fixed with a shared `TReportExportFileWriter.WriteAtomic` (`Export.Commands.pas`: hidden sibling temp file, `ReplaceFile`/move on success, temp deleted on any exception) used by HTML `ExportDocument(file)`, XLSX `ExportToFile` and text `ExportToFile`. `ExportDocumentAtomic` was not reused as-is because it is PDF-specific (PDF validation, test hooks). Tests: two red→green failure-path tests + a success-path pin (HTML fixture; XLSX/text share the helper but have no dedicated failure test yet). Gate: 969 passed / 0 leaked (remaining failures = the environment-gated Firebird + PDFSave set), strict 41/41, GDI Δ8 / USER Δ0, packages/designer/demo build.
- **R-15 `[fix]` — image path policy (P2, ✅ done; owner-approved design 2026-12-11: opt-in, behavior unchanged by default, properties + event; red `85d69ca`):** `ResolveImageSource`/Draw loaded whatever path a data field held (`FileExists` + load), so a hostile value like `\\host\share\x.png` triggered outbound SMB/NTLM and could embed local images in exports. Added on `TVittixReport` (published; copied to every engine) and `TReportEngine`: `ImageRootPath` (confine to a folder; relative values resolve against it; `..` escapes and sibling-prefix folders refused), `BlockUncImagePaths` (UNC/device paths refused on the text alone, before any `FileExists`), and `OnResolveImagePath(Sender, var APath, var AAllow)` (veto/rewrite; built-in policy still applies to the result; a raising handler fails closed). Wired through a new separate interface `IReportImagePathPolicy` queried on `Context.Hooks` (a method added to `IReportRenderHooks` would have broken existing implementers), checked at both load sites (Draw and export capture) so preview and exports agree. A refused path renders blank, like a missing file; inline base64/`data:` values and BLOB fields are unaffected. All defaults keep legacy behavior (any path, UNC allowed). Pure logic in `ApplyImagePathPolicy` (`Utils.pas`). Tests: `Test.Vittix.Report.ImagePathPolicy` (21: pure policy, engine/capture incl. vector files, event veto/rewrite/raise, base64, component wiring). Docs: `docs/EVENTS.md`. Limits (documented): a junction/symlink inside the root can still point outside; direct `ExportDocument` callers supply their own paths; SVG external references not audited. Surfacing refused paths as diagnostics belongs with R-16.
- **R-16 `[fix]` — expose swallow diagnostics (P2, ✅ done; owner-approved design 2026-12-11: error-class StrictErrors, event only; red commit on `fix/r16-diagnostics`):** the R-09 counters were engine/test-only, so skipped failures were invisible to hosts. Added `OnDiagnostic(Sender, const ADiagnostic: TReportDiagnostic)` and `StrictErrors` (default False) on `TVittixReport` (published; copied to every engine) and `TReportEngine`. Delivered through a new separate interface `IReportDiagnosticSink` on `Context.Hooks` (existing `IReportRenderHooks` implementers unaffected); records carry Kind/Severity/SourceName/Subject/Message. Six kinds: band/object PrintWhen error, aggregate value error, subreport parse error, band DataSetName not found (all errors) and refused image path (R-15; warning). Reported once per distinct source per `Prepare` (not per row/pass); handler runs before StrictErrors raises; with StrictErrors only error-class kinds raise `EReportDiagnostic` (passed through `Prepare` unwrapped; the subreport cache's outer handler no longer swallows it); warnings never raise; a handler exception aborts Prepare as `EReportException`. Counters and legacy output unchanged. Tests: `Test.Vittix.Report.Diagnostics` (20). Docs: `docs/EVENTS.md`. Not covered (documented): legacy qualified tokens, stream-align refusals, XLSX clamping (exporter has no hooks).
- **R-17 `[chore]` — deprecated MAPI exporter still compiled (✅ done):** resolved by keeping the class compiled and marking it with Delphi's `deprecated` directive (message points at `TReportVectorPDFExporter.ExportDocumentAtomic`). Rationale (owner-approved option): the v1.0.1 release notes and `docs/ADR-Export-PDF.md` §10.1 already commit to retaining `TReportEmailExporter` as a source-compatibility API, so gating it behind an IFDEF or moving it to a compat package would be a breaking change against that commitment. Finding that lowered the urgency: `Winapi.Mapi` resolves `MAPISendMail` dynamically (`GetProcAddress`), so the runtime package has no load-time MAPI32 dependency; only the package and `Test.Vittix.Report.Export.Email` reference the unit (no designer/component call site). The legacy tests silence the deprecation warning locally (`{$WARN SYMBOL_DEPRECATED OFF}`). A hard removal/compat-package move stays a possible v2 decision.
- **R-18 `[fix]` — `CreateEngine` leak guard (✅ done 2026-11-24, `2facf3d`):** `BuildNamedUserDataSets` now runs inside the guarded region with its own try/finally for `NamedUDS`; `NamedDS` releases in the outer finally.

- **Lazarus / Free Pascal port (Phases 0 to 5 done 2026-12-26, except the hand checks of printing, display scaling and Firebird connections from the Lazarus designer; Phase 6 not approved):** Windows-first port from the shared source tree, starting with a throwaway feasibility spike (Phase 0, results in `docs/lazarus-port-phase0-results.md`). Phases, gates, risks and owner decisions are in `docs/lazarus-port-plan.md`.

**Same-day post-v1.0.0 refactors from the 2026-11-24 review (report §12 items 4 and long-term 2):**
- Component export dedup — done (`1fec6fa`), see report §12 item 4.
- `RunRuntimeEventCallbackDemo` (2,610 lines) extracted from `Frm.Main.pas`
  into `Frm.Main.RuntimeDemoUI.pas` (`cb61819`; form state injected via
  `TProc`/`TFunc`/`TFunc<string>`/`TNotifyEvent` callbacks, demo output and
  clipboard handler live in the demo unit; `Frm.Main.pas` 7,648 → 5,058
  lines). Manual follow-up for the owner: run the shipped "Run Runtime Event
  Callback Demo" menu item once and confirm the dialog and Copy button behave
  as before. The remainder of the Frm.Main decomposition (dead
  `Vittix.Designer.RuntimeDemo.pas` twin, duplicated command classes, the
  non-compilable `Frm.Main.PropertyEditHelpers.pas`) stays parked in Wave 5.

---

## 8. Open questions that gate items (from report §14)

| OQ | Question | Gates | Resolution path |
|---|---|---|---|
| OQ-1 | How visible is the 96-DPI drift on scaled displays (125%/150%), and which app manifests make it visible? | DP-14 | **Resolved 2026-09-30: visible.** Designer/demo are PerMonitorV2 (runner/tests DPI-unaware, stable). 05 CanGrow memo: 2 → 3 → 4 lines at 100/125/150% (doc runs 308 → 328 → 372); 41/43 unchanged; page counts stable on the probe set. DP-14 unblocked — fix direction per report §5 H-4. **DP-14 fixed in `8c0bfa9` (2026-10-02);** scaled-machine re-probe (125%/150%) pending owner |
| OQ-2 | Do any real-world reports depend on legacy qualified-field discard / empty-range zeros? | DP-15, DP-36 | **Resolved 2026-10-02: no dependency found.** Scanned all 85 accessible `.vrt` files (79 repo: 25 demo + 42 regression + 2 indic + 10 modern fixtures; 6 user reports in `C:\Users\Admin\Documents`) plus directory sweeps (AppData, Desktop, Downloads, Public). Dataset-qualified tokens: **0** (the only dotted tokens are `[Param.*]` — the runtime-parameter namespace, a different feature). AVG/MIN/MAX aggregates: **0** (aggregates present: SUM ×4 files, COUNT ×1; all crosstab aggregates = Sum). No external/customer corpus exists on this machine — scope noted. Compat oracle stays frozen; DP-15 diagnostics would flag any future hit |
| OQ-3 | `northwind.db` provenance — generated test data or real data? | DP-02 | **Resolved 2026-10-02 (owner): SAMPLE.** The committed `demo/db/northwind.db` is sample/demo data — no privacy removal required. DP-02 (swap the tracked DB for the SQL seed) is unblocked and proceeds as the remaining Wave 0 hygiene item |
| OQ-4 | `LibSuffix` on packages — support multi-version side-by-side installs? | DP-04 | **Resolved 2026-10-02 (owner): DEFER.** No `LibSuffix` before v1.0 — adding one changes existing consumers' install paths; revisit post-v1.0 only if side-by-side demand appears |

---

## 9. Traceability matrix (finding → plan item)

| Report finding | Plan item(s) | Wave |
|---|---|---|
| C-1 | DP-08 (+ DP-22/DP-23 supporting) | 1 |
| H-1 | DP-09 | 1 |
| H-2 | DP-15 | 1 |
| H-3 | DP-10 | 1 |
| H-4 | DP-14 | 1 |
| H-5 | DP-11 | 1 |
| H-6 | DP-12 | 1 |
| H-7 | DP-13 | 1 |
| M-1 | DP-22, DP-23 | 2 |
| M-2 | DP-23 | 2 |
| M-3 | DP-29 | 2 |
| M-4 / M-5 | DP-36 ✅ | 3 |
| M-6 | DP-16 | 2 |
| M-7 | DP-17 | 2 |
| M-8 | DP-18 | 2 |
| M-9 | DP-21 (+ DP-31 extraction) | 2 / 3 |
| M-10 | DP-19 | 2 |
| M-11 | DP-20 | 2 |
| M-12 | DP-33 | 3 |
| M-13 | DP-31 | 3 |
| M-14 | DP-30 | 3 |
| M-15 | Wave 5 (RTL) | 5 |
| M-16 | Wave 5 (PDF polish) | 5 |
| M-17 | DP-35 | 3 |
| M-18 | DP-32 (+ Wave 5 background render) | 3 / 5 |
| M-19 | DP-24 | 2 |
| M-20 | DP-25 | 2 |
| M-21 | DP-26 | 2 |
| M-22 | DP-34 | 3 |
| M-23 | DP-27 | 2 |
| M-24 | DP-28 | 2 |
| Lows (hygiene, docs, packaging) | DP-01…DP-07 | 0 |
| Lows (behavioral, unscheduled) | Wave 5 | 5 |
| §12 long-term program | Wave 5 | 5 |
| R-10…R-18 (2026-11-24 external review) | Wave 5 intake (R-10 scheduled next as `[fix]`) | 5 |

---

*Keep this document's status column current with every `[fix]`/`[test]` commit that
closes an item. When this plan and the report disagree, fix whichever is wrong —
the report is the source of truth on findings; this plan is authoritative on order
and completion state.*
