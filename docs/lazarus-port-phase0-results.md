# Lazarus port: Phase 0 results

**Date:** 2026-12-25. **Outcome:** the port is feasible on Windows; the stop condition
(text measurement that cannot be matched) was not met.
**Toolchain:** Lazarus 5.0RC2, FPC 3.2.4 (Win64), against Delphi 12 (Win64).
**Rerun:** `bash spike/lazarus/run.sh` on branch `spike/lazarus-phase0`. The library
source was not modified; the spike patches temporary copies.

## Results

| Test | Result |
|---|---|
| 13 independent units compile | All 13, with patches to 2 |
| Same 58 expressions in both compilers | 56 identical, 2 differ |
| Text width, height and wrapped height: 630 combinations of font, size, style and text, including Hindi | 630 identical |
| Same page recorded to EMF, drawn by Delphi | 3 pixels differ out of 51,206 inked |
| UTF-16 `string` in RTTI, dictionaries and component streaming | Works |

## Language support in FPC 3.2.4

| Feature | Supported |
|---|---|
| Anonymous methods, `reference to` | No |
| Inline variables, `for var` | No |
| `System.SysUtils`-style unit names | No (a few, such as `System.UITypes`, exist) |
| `TObjectList<T>`, `TComparer<T>.Construct` with a plain function, `TArray<T>` | Yes |
| String and `TFormatSettings` helpers | Yes |

## Problems found

1. **`ROUND` differs on some halves.** `ROUND(-2.345, 2)` gives -2.35 in Delphi and
   -2.34 in FPC. The two `RoundTo` functions compute differently. The port needs its
   own version that reproduces Delphi, including banker's rounding (`ROUND(2.5, 0)`
   is 2). No replacement has been proven yet.
2. **`CONTAINS` ignores case only for ASCII.** `CONTAINS('Éa', 'é')` is true in Delphi
   and false in FPC. Comparing after `UnicodeUpperCase` works.
3. **`TStringList` loses Unicode by default.** It stores ANSI strings, so Hindi text
   is corrupted until `SetMultiByteConversionCodePage(CP_UTF8)` is called. A plain FPC
   program must do this itself.
4. **`TArray.Sort<T>`** must become `TArrayHelper<T>.Sort`.
5. **A record cannot be a published property**, which affects
   `TReportPageSettings.Margins`. It must be public under FPC.
6. **The bundled `TMetafile` is incomplete.** Lazarus has `TMetafile` and
   `TMetafileCanvas` in TAChart's `TADrawerWMF`. Recording and saving work, but
   `LoadFromFile`, `LoadFromStream` and `SaveToStream` raise "Not Implemented".
   Its licence is modified LGPL, so check that before copying any code.

## Decisions

| # | Result |
|---|---|
| D1 shared source, D2 Windows first, D7 Delphi is the reference | Confirmed |
| D3 compatibility units | Confirmed; the first needs are rounding, text search and array sorting |
| D4 UTF-16 strings | Confirmed for the cases tested, with the code page call above |
| D5 no inline variables | Confirmed as required; anonymous methods must be replaced too |
| D6 `TMetafile` in the public API | Confirmed; write a small wrapper with the missing methods |

**Unit names (changed):** unit aliases are not the answer. Write `SysUtils` rather
than `System.SysUtils` in shared units: Delphi resolves short names through a
project's unit scope names. The comparison programs do this under Delphi; the
library units have not been built that way yet.

## Not tested

- Display scaling. This PC runs at 96 DPI, so 125% and 150% remain open.
- Delphi Win32, the platform the CI gate uses. Its floating-point results may differ
  from Win64.
- The main cluster (`Model`, `Objects`, `Serializer`), the engine, PDF and printing.
- A stable Lazarus. This is a release candidate; Lazarus 4.8 on winget ships the
  older FPC 3.2.2.

## Recommendation

Approve Phase 1. Its extra work is modest: replace the 25 or so anonymous methods along
with the inline variables, and add tests that pin `ROUND` and Unicode `CONTAINS`.
