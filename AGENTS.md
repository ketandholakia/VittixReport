# VittixReport Codex Instructions

## ✅ POST-1.0 STATUS (v1.0.0 tagged 2026-10-25)

`v1.0.0` is tagged (commit `a31dc19`), so the v1.0 feature freeze below is **lifted**
and the Wave 5 backlog is no longer blocked by the freeze. The project is now in
maintenance mode. `v1.0.1` is tagged (2026-12-11, commit `3e7f6ba`, the source the
accepted installer was built from); work on `main` after that commit targets the
next release:

- Bug fixes (`[fix]`), tests (`[test]`) and documentation (`[chore]`) remain the default
  and preferred work; keep the red → green → full-gate workflow.
- Parked Wave 5 / §12 items may be started, but each needs its own analysis-first pass
  and owner approval before implementation. Large refactors still require asking first.
- Changes that add or alter public API (e.g. R-15, R-16 in `DEVELOPMENT_PLAN.md` §7)
  need explicit owner sign-off and docs.
- `[feature]` and `[refactor]` commit prefixes are permitted again, but only for
  owner-approved items.
- Owner checks still pending (not gated by the tag): scaled-display (125%/150%)
  re-probe, clean-machine package/install pass, Firebird recovery/access checks.

The section below is kept as the historical record of the freeze rules.

## ⛔ (HISTORICAL — LIFTED 2026-10-25) V1.0 FEATURE FREEZE (was active 2026-09-28 → v1.0.0)

The freeze baseline is tagged `v1.0-freeze-start`. Until `v1.0.0` was tagged, ONLY these changes were allowed:

- `[fix]` Bug fixes (P0/P1 from the prioritized issue list in `VittixReport_FullCodeAnalysis.md` §5, or bugs found during soak)
- `[test]` Tests, golden files, failing-test reproductions
- `[chore]` Documentation corrections for existing behavior only

FORBIDDEN during the freeze:

- New features
- New plan files
- Refactors not attached to a bug
- "Small improvements"
- Finishing deferred plan items merely for completeness

Commit prefixes during the freeze: `[fix] ...`, `[test] ...`, `[chore] ...` only. No `[feature]` commits.

Feature-vs-bug test:

> Does the report render what the designer says it should?
>
> - YES → not a bug → park it in the Refactoring Plan (`VittixReport_FullCodeAnalysis.md` §12) and stop.
> - NO → bug → write a failing test → fix it.

## Development Plan — Source of Truth

`VittixReport_FullCodeAnalysis.md` (repository root) is the single source of truth for
development planning:

- §5 (Issues by Severity) is the working bug queue for `[fix]` work.
- §12 (Refactoring Plan) is where parked ideas and deferred plan work live.
  Parked work was blocked until v1.0.0 shipped (done 2026-10-25); it may now be
  started item by item with owner approval.

`DEVELOPMENT_PLAN.md` (repository root) is the execution schedule derived from the
report: work items (DP-xx) with fix approach, test plan, and completion status,
organized in waves. Work items in plan order; keep its status column current.

All superseded planning documents (backlogs, bug queues, per-feature development
plans, phase/programme documents, analyses and code reviews) are archived under
`docs/archive/` — historical record only, not current guidance.

## Project Type

This repository is a Delphi VCL report component/library named VittixReport.

It is not a business application.

The goal is to improve the reusable reporting engine, designer, preview, print, and export system.

## Main Priorities

1. Stability
2. Backward compatibility
3. Rendering correctness
4. Pagination correctness
5. Memory and GDI resource safety
6. Performance
7. Clean component API
8. Designer usability
9. Export/print consistency

## Hard Rules

- Do not rewrite the full component.
- Do not change public APIs without explaining why.
- Do not rename public classes, methods, properties, units, or file formats unless required.
- Do not remove existing features.
- Keep changes small and incremental.
- Prefer bug fixes before new features.
- Separate analysis from code changes.
- Ask before large refactoring.
- Always explain risky changes before applying them.
- Preserve compatibility with existing report files where possible.

## Delphi Rules

- Use try/finally for owned objects.
- Avoid memory leaks.
- Avoid GDI leaks.
- Free TBitmap, TFont, TStream, TObjectList, and temporary canvases safely.
- Be careful with TCanvas and Printer.Canvas.
- Do not assume datasets are active.
- Check Assigned before using optional objects/events.
- Avoid repeated FieldByName calls inside large loops.
- Avoid blocking UI during long report preparation where possible.

## Report Engine Rules

Check carefully:
- Band layout
- Page breaks
- CanGrow / CanShrink
- KeepTogether
- Page header/footer
- Group header/footer
- Detail band repetition
- Text wrapping
- Long text
- Null field values
- Empty datasets
- Large datasets
- Image scaling
- Margins
- DPI conversion
- Preview/print/export mismatch

## Preferred Workflow

For every task:

1. Analyze first.
2. List risks.
3. Suggest small changes.
4. Modify only after clear plan.
5. Keep commits logically grouped.
6. Provide testing steps.

## Testing Expectations

After changes, verify:
- Existing demo reports still open.
- Existing reports still render.
- Preview works.
- Print path still works.
- PDF/export output matches preview as much as possible.
- Empty dataset report works.
- Large dataset report works.
- Long text wrapping works.
- Images render correctly.
- No obvious memory or GDI leaks.
