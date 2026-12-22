# Reports Catalog

Fixture inventory: this directory contains **44** `.vrt` reports. The runner
discovers 44 (`Reports discovered : 44`), of which 43 execute and
`16_large_preview_warning.vrt` is skipped by design; `regression_baselines.json`
holds the 43 expected page counts. (An early Phase 1 brief referenced 45
fixtures; 44 is the intended, locked inventory — see
`docs/Phase5-Quality-Benchmark-CI.md` §5.)

## Automatic Regression Reports

These reports are included in the standalone designer's **Run Regression Test Reports** flow.
They are lightweight, non-interactive, and expected to render deterministically with sample data.

- `01_simple_masterdata.vrt` - basic master data
- `03_grouped_report.vrt` - grouping
- `05_cangrow_remarks.vrt` - CanGrow remarks
- `06_barcode_test.vrt` - barcode
- `07_imagepath_test.vrt` - image path
- `11_exact_fit_boundary.vrt` - exact-fit pagination
- `12_summary_new_page_header.vrt` - summary page header
- `13_group_header_pagebreak.vrt` - group header page break
- `14_group_footer_pagebreak.vrt` - group footer page break
- `15_large_preview_stress.vrt` - multi-page preview stress
- `17_object_printwhen_core.vrt` - core object PrintWhen
- `18_barcode_printwhen.vrt` - barcode PrintWhen
- `19_displayformat_values.vrt` - DisplayFormat/EditMask
- `20_printwhen_boolean_coercion.vrt` - PrintWhen boolean coercion
- `21_condition_color_boolean_coercion.vrt` - conditional color boolean coercion
- `22_expression_usage_demo.vrt` - expression usage demo
- `23_invalid_datafield_diagnostics.vrt` - invalid DataField diagnostics
- `24_object_event_before_after_masterdata.vrt` - object before/after script demo
- `25_object_event_before_after_expression.vrt` - object before/after script demo
- `26_object_event_unsupported_cases.vrt` - unsupported object script diagnostics
- `27_object_event_image_cases.vrt` - image object script demo
- `30_invoice_named_datasets_contract.vrt` - invoice `TVittixUserDataSet` alias contract
- `31_runtime_parameter_values.vrt` - application-supplied runtime parameter values
- `32_image_binding_values.vrt` - supplied logo/signature paths and missing-image safety
- `33_invoice_multipage_contract.vrt` - invoice items with repeated page header/footer output
- `34_reportdata_contract.vrt` - general-report `ReportData` alias and filter parameter binding
- `46_no_data_band.vrt` - no-data band: an empty source prints the band between the page header and the summary
- `48_columns.vrt` - two column layout: full-width title, page header, summary and footer; rows and the column header flow down then across
- `47_page_variants.vrt` - first-page header/footer (and odd/even variants): page 1 uses the first-page bands, later pages the normal ones

## Manual-only Reports

These reports are intentionally not part of automatic regression and should be run manually.

- `16_large_preview_warning.vrt` - intentionally interactive/heavy preview warning test

## Designer Runtime Demo

- `Runtime Event Callback Demo` lives in `vittixdesigner` and is not a `.vrt` report file.
- It is used to verify host-side object/band/report callback wiring, object event scripting, and parser edge cases.
- `VittixRunner` can be used with `--scripts` to focus on reports that contain object event text.
- `VittixRunner --script-trace` prints script diagnostics without pagination checks.
- `RunTests.bat` runs the full regression suite.
- `RunTests-VectorPDF.bat` runs vector PDF smoke checks and keeps generated PDFs for manual inspection.
- `RunTests-Scripts.bat` runs only script-bearing regression reports.
- `RunTests-ScriptTrace.bat` runs trace-only diagnostics for script-bearing reports.

## Dev/Test Artifacts

- `reports/test*.vrt` files are development artifacts.
- Do not commit new `test*.vrt` files unless they are promoted to official regression reports.
