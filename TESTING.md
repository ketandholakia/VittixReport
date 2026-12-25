    # VittixReport Manual Testing Checklist

Use this checklist before releases or major engine changes.

## 0) Automated gate (run this before the manual checklist)

Phase 5 adds a single regression gate. It builds the test project, runs the
DUnitX suite (requiring exit 0 and `Tests Leaked : 0`), builds `VittixRunner`
and runs it with `--strict` (requiring exit 0 — page counts reconciled against
`reports/regression_baselines.json`), and enforces resource thresholds
(USER handle delta 0, bounded GDI delta).

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\ci_gate.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools\ci_gate.ps1 -IncludePackages
```

`tools\fpc\build.ps1` builds the units ported to Free Pascal and runs the tests they
share with this suite (needs Lazarus and Python; see `docs/lazarus-port-plan.md`).
`tools\fpc\compare_render.ps1` renders the tracked reports with Delphi and Free Pascal and
compares the results (also needs Pillow).
`tools\fpc\build_packages.ps1` builds the Lazarus packages and demo, and lets the demo
export its reports.

`-IncludePackages` additionally builds the runtime package, the design package
and the standalone designer. Logs land in `build\gate\`; informational
benchmark timings land in `build\phase5-benchmark-timings.txt`.

CI (`.github/workflows/build-and-test.yml`) runs the same script on a
self-hosted Windows runner with RAD Studio installed. The workflow is
**dispatch-only** (`gh workflow run "Build and Test" --ref <branch>`): no
licensed self-hosted runner is currently registered and Delphi
unattended/build-server licensing is unresolved. A dispatch run is not a PR
status check; verify the run's commit SHA and record the evidence per the
[CI status policy](docs/ci-status-policy.md). See
`docs/archive/Phase5-Quality-Benchmark-CI.md` for the gate contract.

**Known hazard — incremental builds (stale binary).** The gate builds with
`/t:Build`. MSBuild's incremental check works off file-timestamp granularity, so
a source edit made within the same second as a previous build can be missed,
leaving a **stale binary**; the suite then reports failures that do not exist in
the source. This was observed during GAP-005/P2 (a reverted mutation appeared to
still fail until the project was rebuilt).

If a result looks impossible, re-run with `/t:Rebuild` **before** investigating:

```
msbuild tests\VittixReportTests.dproj /t:Rebuild /p:Config=Release /p:Platform=Win32
```

CI is not affected (fresh checkout builds from scratch). Whether the gate should
use `Rebuild` is a deliberate future CI-determinism decision, not a default
change — `Rebuild` costs materially more time.

## 1) Build checks
- Build runtime package/project in Debug.
- Build runtime package/project in Release.
- Build standalone designer.
- Confirm no compile errors.

## 2) Designer smoke test
- New report.
- Open report.
- Save / Save As.
- Preview.
- Export PDF.
- Use Sample Dataset.
- Reload Sample Dataset.

### 2.1) Component-editor command-line mode (DP-13)
`VittixDesigner.exe "<input>.vrt" "<output>.vrt"` writes `<output>` on close
only when `<input>` actually loaded. Verify both branches:

- Valid input: launch with an existing `.vrt` as input and a temp output
  path → edit the title → close → the output file exists and contains the
  edited title.
- Corrupt input: write garbage into `broken.vrt`, launch with it as input
  and a **copy of a good report** as output → close → a message reports the
  load failure and the output file is UNCHANGED (pre-fix it was overwritten
  with a blank report).

**Component-editor close-time safe-save verification (2026-11-03; branch
`codex/component-editor-safe-save-20261103`, base `3e7f6ba`):** The owner
confirmed that the Delphi VCL component editor launches the fixed designer
and edits persist after closing and reopening. This confirms the successful
IDE round trip only. Automated evidence: focused file-save tests 9/9; the
full gate passed 906/906 DUnitX (0 failed/errored/leaked), 41/41 strict
baselines (one policy skip), and Win32 package/designer/demo builds. A
temporary negative control that falsely returned success on a save failure
made `ComponentEditorSave_FailureVetoesCloseAndPreservesEdits` fail (8/9);
the mutation was removed and the focused suite passed again (9/9).
**Isolated VCL failure/retry observation (2026-11-04, agent-operated, not
owner IDE acceptance):** Launched this worktree's built
`vittixdesigner\VittixDesigner.exe` with disposable input/output copies of
`reports\01_simple_masterdata.vrt` under `%LOCALAPPDATA%\Temp\opencode`.
Edited the title to `Safe save retry FINAL 6ac58e1e` (UI Automation observed
the title and `*` marker), held the output with an exclusive file handle,
and requested close. The VCL error dialog read `Could not save report:
System Error. Code: 32. The process cannot access the file because it is
being used by another process`; the output SHA-256 remained
`7cd50d335402afa39b0ef929bd13c2c0698994f5a34e4bced1250a8ff36368f6`.
After dismissing the error the editor was still open, the edited title was
visible, and the `*` unsaved marker remained. Releasing the lock and closing
again exited the process; output parsed as JSON with the edited title.
Reopening that output in a new isolated designer process visibly showed the
same title. **Deviation discovered and repaired before this final run:**
the first failure-path run lost the `*` marker because metadata commit had
cleared its dirty flag; the new regression failed 8/9 against that state,
then passed 9/9 after preserving the modified flag on failure. The full
gate was rerun after the repair: 906/906 DUnitX (0 failed/errored/leaked),
41/41 strict baselines with one policy skip, Win32 runtime/design packages,
designer and demo builds passed. The existing owner IDE round trip above
predates this final marker-only correction; it was not rerun in the IDE.

### 2.2) Atomic save + Save-As/close flow (DP-24)
No automated designer harness exists; verify manually:

- Atomic save: open a report, save it, then make the target file
  read-only (or fill the volume) and save again → an error is reported, the
  ORIGINAL file is unchanged, and no `.tmp` file is left behind.
- Save-As adopts the path only on success: Save-As into a read-only folder
  → the error is reported and a subsequent Ctrl+S still targets the OLD
  path (title bar keeps the old file name).
- Close with a cancelled Save-As: edit the report, close the window → save
  prompt → choose "Yes" → cancel the Save-As dialog → the app STAYS OPEN
  (pre-fix it closed without saving).
- Close with "Yes" and a successful Save-As → a new file is written and the
  app closes.
- Close with "No" → the app closes and the file is NOT modified.
- New / Open / template / recent-file actions with a cancelled save prompt
  → the action is aborted (nothing is replaced).

### 2.3) Sample data set location (DP-25)
- Delete `%LOCALAPPDATA%\VittixDesigner\sample_data.json` if present; launch
  the designer where no `reports\sample_data.json` is available → the app
  starts, generates the sample data, and writes a fresh
  `sample_data.json` under `%LOCALAPPDATA%\VittixDesigner\` — nothing is
  written next to the executable.
- Launch the designer from a read-only location (e.g. a copy under
  `C:\Program Files\...`) with no cached sample data → the app still starts
  (pre-fix: startup failed and the process exited).
- Corrupt `%LOCALAPPDATA%\VittixDesigner\sample_data.json` (write garbage)
  → the app starts and silently regenerates the data.

## 3) Regression runner
- Run: `Report -> Regression Tests -> Run Regression Test Reports`.
- Confirm all automatic reports pass.
- Confirm manual-only report `16_large_preview_warning.vrt` is not auto-run.
- Run `RunTests.bat` for the full regression suite.
- Confirm `RunTests.bat` also validates vector PDF command page counts and `%PDF-` smoke output.
- Confirm `RunTests.bat` validates vector PDF output through both file and `TMemoryStream` export paths.
- Confirm `30_invoice_named_datasets_contract.vrt` renders marker values from the six invoice `TVittixUserDataSet` aliases.
- Confirm `31_runtime_parameter_values.vrt` renders report heading, amount-in-words, bank text, and filter summary from runtime parameters.
- Confirm `32_image_binding_values.vrt` renders supplied logo/signature image paths and suppresses missing image output safely.
- Confirm `33_invoice_multipage_contract.vrt` produces multiple pages with one invoice page-header and page-footer marker per page.
- Confirm `34_reportdata_contract.vrt` renders executed-report rows through the `ReportData` alias and a supplied filter summary parameter.
- Run `RunTests-VectorPDF.bat` to build, run vector PDF smoke checks, and keep generated PDFs for inspection.
- Run `RunTests-Scripts.bat` to build and run only script-bearing regression reports.
- Run `RunTests-ScriptTrace.bat` to build and run trace-only script diagnostics.
- Run `VittixRunner --scripts` if you want the script-bearing filter without the batch wrapper.
- Run `VittixRunner --script-trace` to inspect script-only traces without pagination checks.
- Use `VittixRunner <reportfile.vrt>` to target a specific script case while developing object event handling.
- Use `VittixRunner --keep-vector-pdf` to keep generated vector PDF smoke files under `build\vector-pdf-smoke` for manual inspection.
- Run `VittixRunner --help` to list available runner switches.
- For the complete option, combination, exit-code and strict-mode reference, see the VittixRunner CLI reference.

## 3.1) Vector PDF checks
- Export a simple report with `Export to Vector PDF...`.
- Or run `VittixRunner --keep-vector-pdf` and open the generated PDFs from `build\vector-pdf-smoke`.
- Confirm text and lines are sharp/selectable compared with printer-based PDF output.
- Confirm page count matches preview.
- Confirm PNG and JPEG report images render.
- Confirm unsupported EMF/WMF/SVG images fail gracefully without breaking text or lines.
- Keep `Export PDF` behavior unchanged; it remains the printer-based exporter.
  A report/printer page-size difference is reported **non-interactively** (a
  debug-channel diagnostic via `OutputDebugString`); it must never block with a
  dialog, because this path is used for silent/server-side export. The decision
  is gate-covered by `Test_Mapping_SizeMismatchPredicate`; the non-interactive
  behaviour is verified by review.

## 3.2) Print fidelity (manual — GAP-005/P3)

P3 unified the three printer paths onto one shared mapping and made
`TReportRenderer.Print` draw the **metafile** (vector), matching
`TVittixReportPreview.Print` and the PDF exporter. Bitmaps are no longer used for
printing; the geometry is unchanged (full stretch).

Automated coverage asserts only *what the code asks the printer to draw*
(`tests\Test.Gap005.PrintPath.pas`: the shared mapping, and that the print draw
stays vector). **It cannot prove what a driver renders** — do this by hand after
any change to a print path:

- Print a multi-page report (e.g. `41_twopass_totalpages.vrt`, 75 pages) from the
  **runtime component** (`TVittixReport.Print`) and from the **designer preview**
  Print button; the two must now look the same.
- Check text and line sharpness at 100% — vector output should not show the
  double-resampling blur the old bitmap path produced.
- Confirm page count and page-break positions match the preview exactly.
- Confirm images (PNG/JPEG) and barcodes still render.
- Repeat with a page-size mismatch (A4 report on a Letter printer): distortion is
  expected and pre-existing (full stretch is the deliberate default, P3 decision
  D2). Record it, do not "fix" it here.
- Print job options (`TPrintJobOptions`; designer Print dialog): print pages 2-4
  of a multi-page report and confirm only those pages come out, in order; print
  with Copies = 2 collated and uncollated and confirm the sheet order; cancel the
  dialog and confirm nothing prints. Afterwards print once from another
  application to confirm copies and collate were restored. Automated tests cover
  only the page-range and copies resolution, not the driver.
- Record the printer/driver used, plus pass/fail per item, in the release notes.

If a printer is unavailable, record that the checklist was **not executable** in
this environment rather than marking it passed.

## 4) Manual key reports
- Preview:
- `15_large_preview_stress.vrt`
- `16_large_preview_warning.vrt`
- `22_expression_usage_demo.vrt`
- `23_invalid_datafield_diagnostics.vrt`
- `24_object_event_before_after_masterdata.vrt`
- `25_object_event_before_after_expression.vrt`
- `26_object_event_unsupported_cases.vrt`
- `27_object_event_image_cases.vrt`

## 5) Keyboard tests
- Property panel `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Delete`.
- Canvas `Delete`.
- Arrow nudge.
- `Ctrl+Arrow` move by 1.
- `Shift+Arrow` resize by 1.
- `Ctrl+Shift+Arrow` move by grid size.

## 6) Property panel tests
- Boolean dropdown.
- Enum dropdown.
- DataField dropdown.
- Color picker.
- Font dialog.
- Group rows not editable.

## 7) Rendering tests
- Grouped report.
- CanGrow memo report.
- Barcode report.
- ImagePath report.
- PrintWhen reports.
- Conditional color reports.

## 8) Diagnostics tests
Debug build:
- Unresolved expression token logs once/deduped.
- Invalid DataField logs once/deduped.

Release build:
- No debug diagnostics emitted.

## 9) Memory/GDI stress
- Open/close preview repeatedly.
- Export PDF repeatedly.
- Watch Memory, GDI Objects, USER Objects.
- Large preview warning Yes/No path.

## 10) Git/release checklist
- `git status` clean.
- `reports/README.md` aligned with runner list.
- `TESTING.md` updated if reports/features change.

## 11) Undo/Redo stabilization checklist

### Basic object actions
- Add object -> Undo/Redo.
- Delete object -> Undo/Redo.
- Mouse move -> Undo/Redo.
- Mouse resize -> Undo/Redo.
- Keyboard `Ctrl+Arrow` move -> Undo/Redo.
- Keyboard `Shift+Arrow` resize -> Undo/Redo.

### Property actions
- Property panel Apply -> Undo/Redo.
- Expression Helper OK -> Undo/Redo.
- Font dialog OK -> Undo/Redo.
- Font dialog Cancel -> no undo entry.
- Apply with no change -> no undo entry.
- Edit Report Title -> commit boundary -> Undo/Redo.
- Edit Report Author -> commit boundary -> Undo/Redo.
- Edit Report Description -> Undo/Redo.
- Edit Title + Author before same commit boundary -> one Undo/Redo step.
- Edit Title + Author + Description before same commit boundary -> one Undo/Redo step.
- Tabbing out of Title/Author does not create separate undo entries.
- Save after metadata already committed does not create duplicate undo entry.
- Report Properties Cancel with Description change -> no report change.
- Save/Reopen preserves Title, Author, and Description.

### Band actions
- Add Band -> Undo/Redo.
- Delete selected band -> Undo/Redo.
- Delete child object inside band -> band remains.
- Delete band with children -> Undo/Redo restores children.

### Page Setup
- Page Setup OK with changes -> one Undo/Redo step.
- Page Setup OK with no changes -> no undo entry.
- Page Setup Cancel -> no undo entry.
- Page Setup Undo/Redo preserves earlier undo history.

### Band Manager
- Band Manager Cancel after edits -> no report change and no undo entry.
- Band Manager OK with no changes -> no undo entry.
- Band Manager OK with mixed changes -> one Undo/Redo.
- Previous undo history remains reachable after Band Manager OK.

### Undo/Redo UX
- Edit menu captions show next action name.
- Toolbar hints show next action name.
- Empty stack shows plain disabled Undo/Redo.

### Safety
- Structure tree refreshes after Undo/Redo.
- Property panel does not point to stale/deleted object.
- Preview works after deep Undo/Redo sequence.

### Undo history policy
- New/Open/Load report clears undo history.
- Regression/demo/sample report loading clears undo history.
- Band Manager OK preserves prior undo history and adds one command when changed.
- Band Manager Cancel creates no undo entry.
- Page Setup and Report Metadata commits are undoable.
- Sample dataset / Reload Sample Dataset / Live Database Connection are not document undo actions.

## 12) Structure Tree checklist

### Selection sync
- Select object on canvas -> matching tree node highlights.
- Select band on canvas -> matching tree node highlights.
- Click object node -> designer selects object.
- Click band node -> designer selects band.
- Double-click object/band node -> designer keeps focus/selection.

### Refresh safety
- Add object -> tree updates.
- Delete object -> tree updates.
- Undo/Redo object delete -> tree updates.
- Add band -> tree updates.
- Delete selected band -> tree updates.
- Undo/Redo band delete -> tree updates.
- New/Open/Load report -> tree resets cleanly.

### Context menu
- Right-click object node -> node selected, Delete enabled.
- Right-click band node -> node selected, Delete enabled.
- Right-click Report root -> Delete disabled.
- Right-click empty area -> Delete disabled/no crash.
- Context Delete object -> Undo/Redo works.
- Context Delete band -> Undo/Redo works.
- Expand All / Collapse All -> no undo entry.

### Deferred/not implemented
- Tree rename is not implemented.
- Tree drag/drop reorder is not implemented.
- Tree Add Band/Add Object context actions are not implemented.

## 13) UI/Toolbar checklist

### Toolbar SVG icons
- Main toolbar loads without SVG/ImageList errors.
- Toolbar SVG icons are visible and readable.
- Toolbar SVG icons use dark neutral color, not pale/low-contrast color.
- Existing toolbar buttons still call the same actions.
- Undo/Redo buttons still enable/disable correctly.

### View toggles
- Grid / Snap / Ruler / Margin toggles appear horizontally in one row.
- Grid / Snap / Ruler / Margin toggles are not clipped at normal window size.
- Grid toggle shows/hides grid immediately.
- Snap toggle changes snap behavior.
- Ruler toggle shows/hides ruler immediately.
- Margin toggle shows/hides margin guides immediately.
- View toggles do not create undo entries.
- View toggles do not mark report modified.
- Preview/export output is unchanged by view toggle state.

### Toolbar zoom selector
- Toolbar zoom dropdown appears near Zoom In / Zoom Out.
- Dropdown includes 25%, 50%, 75%, 100%, 150%, 200%, Page width, Whole page.
- Selecting each percentage changes canvas zoom correctly.
- Page width fits visible page width.
- Whole page fits full page in visible area.
- Zoom In / Zoom Out update the dropdown text.
- Mouse-wheel zoom updates the dropdown text.
- Right-panel zoom Apply still syncs with toolbar dropdown if right-panel zoom remains.
- Zoom changes do not create undo entries.
- Zoom changes do not mark report modified.
- Preview/export output is unchanged by zoom state.

## 14) Designer UI / Property Panel checklist

- Selecting an object loads its properties.
- Header shows selected object/band type.
- Header shows object Name when available.
- Apply is disabled when no pending property edits.
- Editing a real property enables Apply.
- Clicking visual group rows does not mark panel dirty.
- Applying property changes creates one undoable batch.
- Apply disables again after successful Apply.
- Changing selection clears/reloads dirty state safely.
- Enter applies only when dirty and does not create noisy no-op undo.
- Property hint/status text appears for common rows.
- Property hint/status text covers DataField.
- Property hint/status text covers Expression.
- Property hint/status text covers PrintWhen.
- Property hint/status text covers FontColor / BackgroundColor / BorderColor.
- Expression Helper still works.
- Font dialog still works.
- Color picker still works.
- DataField picklist still works.

### Designer Event Fields
- Select a band -> [Events] group appears in property panel.
- OnBeforePrint appears once under/near [Events].
- OnAfterPrint appears once under/near [Events].
- OnBeforePrint hint explains persisted band script hook.
- OnAfterPrint hint explains persisted band script hook.
- Hints clarify these fields are different from runtime Delphi callbacks.
- Open OnBeforePrint helper from property ellipsis button.
- Open OnAfterPrint helper from property ellipsis button.
- Band Event Script dialog shows multiline editor.
- Editing OnBeforePrint / OnAfterPrint enables Apply.
- Cancel in Band Event Script dialog keeps property value unchanged.
- Applying event text creates one undoable property batch.
- Undo/Redo restores event text.
- Save/Reopen persists event text.
- Expression Helper still works for expression fields.
- Runtime Event Callback Demo remains unaffected.
- Select object -> [Events] group appears in property panel.
- Object OnBeforePrint / OnAfterPrint appear once under/near [Events].
- Object event helper opens as Object Event Script.
- Object event text saves/reopens.
- Object event text helper remains editor-only (no designer-side validation or execution).
- Band event helper still works.
- Runtime Event Callback Demo covers non-text object mismatch handling and emits `ScriptUnsupported[ObjectType]`.

### Band Event Script Helper
- Select a band and verify [Events] group appears.
- OnBeforePrint has helper/ellipsis editor.
- OnAfterPrint has helper/ellipsis editor.
- Opening helper shows multiline editor.
- Helper shows concise help text.
- Snippet combo/list is visible.
- Insert button inserts selected snippet at caret.
- Snippet text is clearly marked as host-script example/text only.
- Helper shows line/char count.
- Line/char count updates while typing.
- Line/char count updates after snippet insertion.
- Fixed-width editor font is used.
- OK writes edited text back to property grid only.
- OK enables Apply / dirty state.
- Ctrl+Enter closes helper with OK.
- Enter inside editor inserts newline.
- Cancel leaves property value unchanged.
- Dialog does not execute script.
- Dialog does not validate script syntax.
- Snippet insertion does not execute or validate script.
- Cancel discards inserted snippet text.
- Dialog does not auto-apply.
- Applying creates one undoable property batch.
- Undo/Redo restores event script text.
- Apply/Undo/Redo behavior remains unchanged.
- Save/Reopen preserves event script text.
- Expression Helper still works for Expression / PrintWhen / condition fields.
- Font / Color / DataField editors still work.

### Band Event Script Snippets
- Snippet combo/list is visible.
- Snippet label clearly says host-script example / text only.
- Insert button is visible.
- Header / note snippet inserts plain text at caret.
- Visibility placeholder snippet inserts plain text at caret.
- Variable placeholder snippet inserts plain text at caret.
- If / then template inserts plain text at caret.
- Host callback note inserts plain text at caret.
- Snippet insertion updates Lines / Chars count.
- Cancel after snippet insertion leaves property value unchanged.
- OK after snippet insertion writes text back to property grid only.
- Dialog does not validate snippets.
- Dialog does not execute snippets.
- Dialog does not auto-apply.
- Apply / Undo / Redo behavior remains unchanged.

## 15) Event / Script Policy

- See host callback wiring and execution notes in `docs/EVENTS.md`.
- Related runtime persistence/execution checks: `## 16) Object Event Fields Phase A (Persistence Only)` and `## 17) Object Event Fields Phase C (Runtime Execution)`.

### Current supported items
- Runtime Delphi lifecycle callbacks:
- OnBeforePrintReport
- OnAfterPrintReport
- OnBeforeBand
- OnAfterBand
- OnBeforeObject
- OnAfterObject
- Persisted band event text:
- TReportBand.OnBeforePrint
- TReportBand.OnAfterPrint
- Band event text is stored in `.vrt` and interpreted by the host application callback/script layer.
- Designer does not validate or execute script text.
- Runtime Delphi callbacks are not stored in `.vrt`.

### Object event fields
- Persisted object `OnBeforePrint` / `OnAfterPrint` fields are supported.
- Object event text is stored in `.vrt` when non-empty and omitted when empty.
- Runtime callback assignment remains host-side and is not stored in `.vrt`.
- Designer editing remains text-only (no validation/compilation/execution).

## 16) Object Event Fields Phase A (Persistence Only)
- Old `.vrt` files load unchanged.
- Empty object `OnBeforePrint` / `OnAfterPrint` fields are omitted on save.
- Non-empty object `OnBeforePrint` / `OnAfterPrint` values save and reload correctly.
- Persistence-only baseline validated before runtime execution phase.

## 17) Object Event Fields Phase C (Runtime Execution)
- Object event fields appear under `[Events]` in property panel.
- Object Event Script helper opens for object `OnBeforePrint` and `OnAfterPrint`.
- Save/load preserves non-empty object event text.
- Empty object event fields are omitted from `.vrt` serialization.
- Empty object event fields keep output unchanged.
- Non-empty object `OnBeforePrint` executes during final render pass.
- Non-empty object `OnAfterPrint` executes during final render pass.
- Object event text does not execute during counting pass.
- Script host receives object `OnBeforePrint` text and object context during final render.
- Script host receives object `OnAfterPrint` text only when object draw completes.
- Script-host `OnObjectBeforePrint` and runtime `OnBeforeObject` can both cancel print;
- script-host cancel runs first and skips runtime `OnBeforeObject`.
- Demo host parser supports `CanPrint := False`.
- Demo host parser supports `Text := 'literal'` for `TReportTextObject`.
- Demo host parser supports `Text := Field('FieldName')` for `TReportTextObject`.
- Demo host parser supports `Visible := False|True`.
- Demo host parser supports `AnchorRight := False|True`.
- Demo host parser supports `AnchorBottom := False|True`.
- Demo host parser supports `Background := clColorName` for `TReportTextObject`.
- Demo host parser supports `FontColor := clColorName` for `TReportTextObject`.
- Demo host parser supports `FontSize := <integer>` for `TReportTextObject`.
- Demo host parser supports `FontName := <string>` for `TReportTextObject`.
- Demo host parser supports `FontBold := False|True` for `TReportTextObject`.
- Demo host parser supports `FontItalic := False|True` for `TReportTextObject`.
- Demo host parser supports `HAlign := Left|Center|Right` for `TReportTextObject`.
- Demo host parser supports `VAlign := Top|Center|Bottom` for `TReportTextObject`.
- Demo host parser supports `PrintWhen := <string>` for `TReportTextObject`.
- Demo host parser supports `DataField := <string>` for `TReportTextObject`.
- Demo host parser supports `Expression := <string>` for `TReportTextObject`.
- Demo host parser supports `DisplayFormat := <string>` for `TReportFieldObject`.
- Demo host parser supports `EditMask := <string>` for `TReportFieldObject`.
- Demo host parser supports `FontColorCondition := <string>` for `TReportTextObject`.
- Demo host parser supports `Stretch := False|True` for `TReportImageObject`.
- Demo host parser supports `Center := False|True` for `TReportImageObject`.
- Demo host parser supports `Proportional := False|True` for `TReportImageObject`.
- Demo host parser supports `DataField := <string>` for `TReportImageObject`.
- Demo host parser supports `BorderColor := clColorName` for `TReportImageObject`.
- Demo host parser supports `BorderVisible := False|True` for `TReportImageObject`.
- Demo host parser supports `BorderWidth := <integer>` for `TReportImageObject`.
- Demo host parser supports `BorderColor := clColorName` for `TReportTextObject`.
- Demo host parser supports `Transparent := False|True` for `TReportTextObject`.
- Demo host parser supports `AutoSize := False|True` for `TReportTextObject`.
- Demo host parser supports `WordWrap := False|True` for `TReportTextObject`.
- Demo host parser supports `BorderVisible := False|True` for `TReportTextObject`.
- Demo host parser supports `BorderWidth := <integer>` for `TReportTextObject`.
- Demo host parser supports `PaddingLeft := <integer>` for `TReportTextObject`.
- Demo host parser supports `PaddingTop := <integer>` for `TReportTextObject`.
- Demo host parser supports `PaddingRight := <integer>` for `TReportTextObject`.
- Demo host parser supports `PaddingBottom := <integer>` for `TReportTextObject`.
- Demo host parser supports `FontColorOnTrue := clColorName` for `TReportTextObject`.
- Demo host parser supports `BackgroundOnTrue := clColorName` for `TReportTextObject`.
- Demo host parser supports `BorderColorOnTrue := clColorName` for `TReportTextObject`.
- Demo host parser supports `BackgroundCondition := <string>` for `TReportTextObject`.
- Demo host parser supports `BorderColorCondition := <string>` for `TReportTextObject`.
- Unsupported script commands are logged by host/demo and do not crash.
- Unsupported script diagnostics include reason tags (for example:
- `ScriptUnsupported[UnknownCommand]`, `ScriptUnsupported[FieldSyntax]`, `ScriptUnsupported[ColorValue]`).
- Demo parser command handling is routed through reusable host-side adapter logic (behavior unchanged).
- Runtime Event Callback Demo subtest `Text := Field('CustomerName')` reports PASS.
- Runtime Event Callback Demo subtest `Background := clYellow` reports PASS.
- Runtime Event Callback Demo subtest `AnchorRight := True` reports PASS.
- Runtime Event Callback Demo subtest `AnchorBottom := True` reports PASS.
- Runtime Event Callback Demo subtest `FontColor := clNavy` reports PASS.
- Runtime Event Callback Demo subtest `FontName := Arial` reports PASS.
- Runtime Event Callback Demo subtest `FontBold := True` reports PASS.
- Runtime Event Callback Demo subtest `FontItalic := True` reports PASS.
- Runtime Event Callback Demo subtest `HAlign := Center` reports PASS.
- Runtime Event Callback Demo subtest `VAlign := Bottom` reports PASS.
- Runtime Event Callback Demo subtest `PrintWhen := Value > 0` reports PASS.
- Runtime Event Callback Demo subtest `DataField := CustomerName` reports PASS.
- Runtime Event Callback Demo subtest `Expression := Value + 1` reports PASS.
- Runtime Event Callback Demo subtest `DisplayFormat := #,##0.00; EditMask := '!99;0;_'` reports PASS.
- Runtime Event Callback Demo subtest `FontColorCondition := Value > 0` reports PASS.
- Runtime Event Callback Demo subtest `Stretch := False; Center := True; Proportional := False` reports PASS.
- Runtime Event Callback Demo subtest `DataField := ImagePath` reports PASS.
- Runtime Event Callback Demo subtest `BorderColor := clOlive` reports PASS.
- Runtime Event Callback Demo subtest `FontSize := 14` reports PASS.
- Runtime Event Callback Demo subtest `Transparent := False` reports PASS.
- Runtime Event Callback Demo subtest `AutoSize := True` reports PASS.
- Runtime Event Callback Demo subtest `WordWrap := True` reports PASS.
- Runtime Event Callback Demo subtest `BorderVisible := True` reports PASS.
- Runtime Event Callback Demo subtest `BorderWidth := 3` reports PASS.
- Runtime Event Callback Demo subtest `PaddingLeft := 12` reports PASS.
- Runtime Event Callback Demo subtest `PaddingTop := 7` reports PASS.
- Runtime Event Callback Demo subtest `PaddingRight := 9` reports PASS.
- Runtime Event Callback Demo subtest `PaddingBottom := 4` reports PASS.
- Runtime Event Callback Demo subtest `FontColorOnTrue := clMaroon` reports PASS.
- Runtime Event Callback Demo subtest `BackgroundOnTrue := clYellow` reports PASS.
- Runtime Event Callback Demo subtest `BorderColorOnTrue := clRed` reports PASS.
- Runtime Event Callback Demo subtest `BackgroundCondition := Value > 0` reports PASS.
- Runtime Event Callback Demo subtest `BorderColorCondition := Value < 100` reports PASS.
- Runtime Event Callback Demo subtest `Visible := False` reports PASS.
- Runtime Event Callback Demo subtest `Text := 'O''Reilly'` (escaped quote literal) reports PASS.
- Runtime Event Callback Demo subtest whitespace-normalized sequence `Visible := True ; Text := 'WS'` reports PASS.
- Runtime Event Callback Demo subtest trailing semicolon sequence `Text := 'Tail'; ; ;` reports PASS.
- Runtime Event Callback Demo subtest invalid command `Foo := 1` reports PASS for unsupported handling.
- Runtime Event Callback Demo subtest `Text := Field(CustomerName)` reports `FieldSyntax` unsupported PASS.
- Runtime Event Callback Demo subtest `Text := Field('   ')` reports `FieldName` unsupported PASS.
- Runtime Event Callback Demo subtest `Background := clNotAColor` reports `ColorValue` unsupported PASS.
- Runtime Event Callback Demo subtest `Visible := Maybe` reports `VisibleValue` unsupported PASS.
- Runtime Event Callback Demo subtest `Text := Demo` reports `TextLiteral` unsupported PASS.
- Runtime Event Callback Demo subtest `CanPrint := Maybe` reports `CanPrintValue` unsupported PASS.
- Runtime Event Callback Demo subtest `Foo := 1; Visible := Maybe; Text := Demo; Foo := 1` reports multi-invalid aggregation PASS.
- Runtime Event Callback Demo subtest `Text := 'OK'; Foo := 1; Visible := True; Text := Demo` reports mixed valid+invalid sequence PASS.
- Runtime Event Callback Demo subtest `CanPrint := False; Foo := 1; Text := Demo` reports short-circuit PASS.
- Runtime Event Callback Demo subtest `Text := 'A;B'; Foo := 1` reports quoted-semicolon + unsupported PASS.
- Runtime Event Callback Demo subtest on non-text object `Text := 'X'; Background := clYellow` reports object-type mismatch PASS.
- Runtime Event Callback Demo supports bounded semicolon command sequences and reports PASS.
- `CanPrint := False; ...` short-circuits remaining commands for that object.
- In the mixed short-circuit subtest, no `UnknownCommand` or `TextLiteral` unsupported lines are emitted after `CanPrint := False`.
- Quote-aware semicolon split works: `Text := 'A;B'; Visible := True`.
- Quote-aware semicolon + unsupported mix keeps `A;B` as one literal and still reports following `UnknownCommand`.
- Object-type mismatch subtest reports `ScriptUnsupported[ObjectType]` for text-only commands on non-text objects.
- Runtime Event Callback Demo shows compact parser edge-case summary (EscapedQuote/WhitespaceNormalization/TrailingSemicolon).
- Runtime Event Callback Demo shows unsupported-command diagnostics grouped by subtest.
- Runtime Event Callback Demo shows compact unsupported-reason summary with per-reason counts.
- Runtime Event Callback Demo unsupported reason summary includes `UnknownCommand` when invalid command subtest runs.
- Runtime Event Callback Demo unsupported reason summary includes:
- `UnknownCommand`, `FieldSyntax`, `FieldName`, `ColorValue`, `VisibleValue`, `TextLiteral`, `CanPrintValue`.
- Multi-invalid aggregation subtest confirms duplicate reason counting (for example `UnknownCommand` appears twice in one script and is counted accordingly).
- Mixed valid+invalid sequence confirms left-to-right behavior: valid commands apply while unsupported commands are still tagged and counted.
- Band script behavior remains unchanged.
- Preview and export use consistent object event execution behavior.

### Object Event / PrintWhen Ordering Regression
1. Create or use a report object with:
- `PrintWhen` expression that evaluates to `False`.
- Persisted `OnBeforePrint` text.
- Persisted `OnAfterPrint` text.
- Runtime `OnBeforeObject` callback.
- Runtime `OnAfterObject` callback.
2. Preview or export the report.
3. Confirm:
- Object is not drawn.
- Persisted `OnBeforePrint` text is not executed.
- Persisted `OnAfterPrint` text is not executed.
- Runtime `OnBeforeObject` callback is not called.
- Runtime `OnAfterObject` callback is not called.
4. Change `PrintWhen` so it evaluates to `True`.
5. Preview or export again.
6. Confirm execution order:
- `PrintWhen`.
- Persisted object `OnBeforePrint`.
- Runtime `OnBeforeObject`.
- Object draw.
- Persisted object `OnAfterPrint`.
- Runtime `OnAfterObject`.

Expected result:
- Object persisted event text and runtime object callbacks are gated by `PrintWhen`.
- Skipped objects must not execute before/after event logic.
- Preview and export follow the same object event execution path and order.
- If object script-host `OnBeforePrint` sets `CanPrint=False`, runtime `OnBeforeObject`, draw, persisted `OnAfterPrint`, and runtime `OnAfterObject` are skipped.

### Object Event Scripting Demo
- Object event scripts execute in the final render pass only.
- Object event scripts remain skipped during counting pass.
- Object event cancel path suppresses runtime object callbacks and draw.
- Parser supports text literals, `Field(...)`, `Visible`, `Background`, case-insensitive keys, and multi-command scripts.
- Unsupported commands are tagged with reason codes and logged once per occurrence.
- Non-text object mismatch coverage is present and should report `ScriptUnsupported[ObjectType]`.

## 18) Designer UI / Variables checklist

### Variables panel
- Variables panel appears in the designer left area.
- System variables group appears.
- Variables list includes Date, Time, Page, Page#, TotalPages, TotalPages#, Line, Line#.
- Deferred variables CopyName#, TableRow, TableColumn are safely handled or marked unsupported.

### Insertion
- Double-click Date inserts supported token into Text/Expression row.
- Double-click Page inserts supported page token.
- Double-click TotalPages inserts supported total-pages token.
- Double-click Line inserts supported line/record token.
- Unsupported variable double-click shows safe message and does not insert misleading token.
- No compatible property row selected -> safe fallback/no crash.

### Runtime
- [Date] renders safely.
- [Time] renders safely.
- [Page] / [Page#] render page number.
- [TotalPages] / [TotalPages#] render total pages.
- [Line] / [Line#] render record/line value where dataset context exists.
- Existing legacy tokens still work:
- [PageNo]
- [TotalPages]
- [ReportTitle]
- [ReportDate]
- [DateTime]
- [RecNo]

### Regression
- Dataset Fields panel still works.
- Expression Helper still works.
- Property Apply undo still works.
- Preview/export still works.
- Regression Test Reports still run.

## 19) Engine / Runtime Events checklist

- Host application callback wiring examples are documented in `docs/EVENTS.md`.
- For object persisted event ordering checks, see `## 17) Object Event Fields Phase C (Runtime Execution)`.

### No-handler baseline
- Existing reports render unchanged when no event callbacks are assigned.
- Preview output unchanged.
- Export output unchanged.
- Regression Test Reports still pass.

### Report events
- OnBeforePrintReport fires once per final render/export.
- OnAfterPrintReport fires once after final render/export.
- OnBeforePrintReport cancel behavior is safe if implemented.

### Band events
- OnBeforeBand fires before actual band print.
- OnAfterBand fires after actual band print.
- OnBeforeBand CanPrint=False skips band safely if implemented.
- Existing band script-string OnBeforePrint/OnAfterPrint still executes.

### Object events
- OnBeforeObject fires before actual object print.
- OnAfterObject fires after actual object print.
- OnBeforeObject CanPrint=False skips object safely.
- Existing PrintWhen behavior remains unchanged.

### Pass behavior
- Events do not fire during measurement/counting pass.
- Events fire only during final render pass unless explicitly documented.
- TotalPages output remains stable.

### Safety
- Nil/unassigned event handlers are safe.
- Event exceptions behave consistently with engine policy.
- Preview and export use the same event path.
- No .vrt schema/serializer change is required for runtime callbacks.





