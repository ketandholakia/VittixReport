# VittixReport User Manual

## Overview
VittixReport provides a visual report designer and runtime engine for Delphi VCL applications. It enables users to design, preview, and export reports with bands, data fields, images, tables, barcodes, and more.

## Launching the Designer
- Open `vittixdesigner/VittixDesigner.dproj` in Delphi 12.2 and run the application.

## Main Window Layout
- **Objects Toolbox**: Drag objects (Label, Field, Image, Table, Barcode, etc.) onto the canvas.
- **Designer Canvas**: Arrange bands and objects visually.
- **Properties Panel**: Edit properties of the selected object.
- **Menus/Toolbar**: File, Edit, Insert, Align, View, Report, Preview, Export.

## Basic Operations
- **New/Open/Save**: Create or load `.vrt` report files.
- **Save PDF**: Save the current report as a Vector PDF (Windows 10+). The main window's Export to PDF uses a user-selected destination and does not require a mail client.
- **Save as... (preview)**: Save the previewed report as PDF, HTML, Excel (.xlsx), CSV or plain text (.txt). The file extension you type picks the format; if it is missing or unknown, the selected file type decides. PDF is the default. Text is what Copy All (Ctrl+Shift+C) copies: tabs between objects on a line and a blank line between pages; columns are not lined up by position, so use CSV or Excel when they matter.
- **Email... (preview)**: saves the report as a PDF in your temporary folder and opens a new message with it attached in your mail program; nothing is sent until you send it. Also in the right-click menu. It needs a desktop mail program that supports Windows Simple MAPI (classic Outlook or Thunderbird, for example); the new Outlook for Windows and webmail generally do not, and the designer then tells you where the PDF is so you can attach it yourself. A cancelled message's copy is deleted; other copies are removed after a day, the next time you email.
- **Undo/Redo**: Unlimited undo/redo for all actions.
- **Insert Bands**: Add report sections (title, header, footer, master data, summary).
- **Insert Objects**: Place visual elements in bands.
- **Align/Distribute**: Align and space objects with toolbar buttons.
- **Barcodes**: the barcode object's `Symbology` supports Code 39, Code 128, EAN-13, QR, and (new) **EAN-8**, **UPC-A**, **ITF-14** (GTIN-14), **UPC-E** and **Code 93**. For these, give the digits without the check digit (7, 11 or 13 digits) and it is added; a value that already includes a check digit must have the right one. UPC-E takes 6 digits (number system 0 is assumed), 7 digits (number system 0 or 1 first) or 8 digits (with the check digit). Code 93 takes the 43 standard characters (`0-9 A-Z - . space $ / + %`, lowercase is upcased) and adds its two check characters; For all 128 ASCII characters (lowercase, punctuation, control characters) use **Code 93 Full ASCII**, which encodes them with the special prefix symbols and is read back as the same text by Full ASCII scanners; plain Code 93 keeps upcasing lowercase. A wrong check digit, wrong length, unsupported character or a non-digit draws no bars rather than a wrong symbol. Leave generous white space around EAN/UPC symbols (scanners need a quiet zone); the object draws no light margin of its own. For ITF-14, switch on the barcode object's **BearerBar** property to draw the bearer-bar frame the standard asks for when printing directly on corrugated board: a frame two narrow modules thick (at least 2 px) around the bars, inside the object, with the text line below it. It is ignored for every other symbology, and is skipped when the object is too small to hold both frame and bars. Older builds do not know the new symbologies and would draw plain bars instead (and ignore BearerBar).
- **EAN/UPC add-ons**: on EAN-13, UPC-A and UPC-E, write a 2- or 5-digit supplement after a `+` in the value or data field, for example `9780306406157+90000` (ISBN with price). Any other add-on length, or a non-digit, draws no bars. With `ShowText` on, the add-on bars are shorter and its digits sit above them; on a very low object all bars keep full height and the whole value is printed below. An add-on makes the symbol wider (by more than half for 5 digits), so widen the object to keep it scannable.
- **Zoom/View**: Zoom in/out, toggle grid/rulers/margins.
- **Underline and strikeout**: set them in a text object's **Font...** dialog. They are saved in the report and appear in the preview, print and PDF, HTML and Excel output. Older builds do not read them and show the text without.

## Designing with your own data
The designer starts with built-in sample data. **Report > Data Connection...** replaces it with the result of one query on a SQLite or Firebird database: the field list, the canvas, the expression helper and the preview then use that query.
- Only a single `SELECT` (or `WITH ... SELECT`) statement is accepted, and the database is opened read-only.
- For Firebird, leave **Server** empty for a database on this computer. The Firebird client library (`fbclient.dll`) must be installed, or chosen in **Client library**; it has to match the designer (32-bit).
- The connection and query are remembered in the designer's preferences. The password is not saved (it is kept only until the designer closes), and nothing is stored in the `.vrt` file.
- The whole result is loaded, so limit large tables in the query (for example `select first 500 ...` on Firebird, `... limit 500` on SQLite).
- **Report > Use Sample Data** switches back. Opening a built-in sample, template or demo report also switches back.
- This is for designing only. Your application still supplies its own dataset to the report at runtime.

## Columns

A report can flow its rows down one column, then the next, then onto a new page. Set **Columns** and **Column gap** in the Page Setup dialog. The canvas then draws a dashed purple line where the first column ends, in the bands that print inside a column (it follows the margin guides' visibility). From code:

```pascal
Report.Model.PageSettings.ColumnCount := 2;  // 1 = no columns
Report.Model.PageSettings.ColumnGap := 16;   // page units between columns
```

- In a column: data rows, detail rows, column header, group headers and group footers. A column header repeats at the top of each column.
- Across the page: report title, page header and footer, summary, overlay and the no-data band. The summary starts below the longest column.
- Design column bands within the column width: (page width - side margins - gaps) / columns. Anything further right is clipped.
- A sub-report in a column band makes the report print in one column (`OnDiagnostic` reports it).
- CSV and Excel export read each page a column at a time, so each record keeps its own row. Text export follows the report's bands and is not affected by columns.
- An older VittixReport opens such a file and prints it in one column.

## Keyboard Shortcuts
| Action | Shortcut |
|--------|----------|
| New report | Ctrl+N |
| Open | Ctrl+O |
| Save | Ctrl+S |
| Undo/Redo | Ctrl+Z / Ctrl+Y |
| Cut/Copy/Paste | Ctrl+X/C/V |
| Delete | Del |
| Select All | Ctrl+A |
| Nudge | Arrow keys |
| Preview | F5 |

## Report File Format
- Reports are saved as JSON (`.vrt`).
- Example:
```json
{
  "Version": 2,
  "Title": "Sales Report",
  "Objects": [ ... ]
}
```

## Printing and Exporting
- Use the Preview window to review pages.
- In the Preview window press **Ctrl+F** to find text: type the text and press Enter (F3 / Shift+F3 or the Next and Previous buttons step through the matches, wrapping around; the counter shows "3 of 12"). Matching is case-insensitive unless **Match case** is ticked. The matching text objects are highlighted (the current one in orange) and the preview moves to its page. Escape closes the find bar. A match highlights the whole text object, not the single word; images, charts and barcodes are not searched.
- Press **F4** in the Preview window to show or hide a strip of page thumbnails on the left. Click a thumbnail to go to that page; the strip follows the page you are on. Thumbnails are drawn on demand from the rendered pages, so long reports stay light.
- Press **Ctrl+C** in the Preview window to copy the text of the current page, or **Ctrl+Shift+C** to copy all text (also in the right-click menu). Objects on the same row are separated by tabs, so columns paste into Excel or Word as columns. Images, charts and barcodes are not copied, and there is no selection of part of a page.
- Click **Print** to choose the printer, a page range, the number of copies and collate; or choose **Save as...** from the preview (PDF, HTML or Excel), or **Save PDF** from the File menu.
- Host applications can print without a dialog through `Report.Print(Options)`: start from `DefaultPrintJobOptions` and set `FromPage`/`ToPage`, `Copies`, `Collate`, `PrinterName` (by name; an unknown name raises `EReportPrintJob`) and `Duplex` (`pdSimplex`, `pdLongEdge`, `pdShortEdge`; `pdDefault` keeps the printer's own setting, and printers without duplex support print as usual). The printer and its settings are restored after the job.
- Direct email/MAPI sending is retired from the UI; save the PDF and attach it manually.

## Expressions and Events
- Text objects can embed field and variable references such as `[Name]`.
- **Modern expression functions** (reports with `ExpressionLanguageVersion = 1`; legacy expressions are unchanged). Text: `REPLACE(s, find, with)` (case-sensitive), `LEFT(s, n)`, `RIGHT(s, n)` (clamp to the text length), `PADLEFT(s, width, fill)`, `PADRIGHT(s, width, fill)` (first fill character, never truncates, width up to 100000), `SPLITPART(s, delimiter, index)` (1-based; past the end gives empty text). Numbers: `FLOOR(n)`, `CEIL(n)`, `MOD(a, b)` (sign follows `a`; `b` = 0 is an error). Dates: `DATEADD(date, n, unit)` and `DATEDIFF(date1, date2, unit)` with unit `'d'`, `'m'` or `'y'` (month and year steps clamp to the end of a shorter month; `DATEDIFF` counts calendar boundaries crossed, so 31 Dec to 1 Jan is one month and one year), and `FORMATDATE(date, pattern)` using Delphi date patterns such as `yyyy-mm-dd hh:nn:ss`, always with English month and day names regardless of the machine locale. A NULL argument gives NULL; a wrong type or out-of-range argument is a reported expression error. An older build reports an unknown-function error for a report that uses them.
- **Statistical aggregates** (modern mode only): `MEDIAN(x)`, `VARIANCE(x)` / `STDDEV(x)` (sample, divides by n-1) and `VARIANCEP(x)` / `STDDEVP(x)` (population, divides by n). They cover the same group or dataset range as `SUM`, skip nulls, and return null when there is no value (the sample forms also with a single value). `MEDIAN` of an even number of values is the average of the two middle ones. A non-numeric value is an error, as for `SUM`.
- **Distinct count** (modern mode only): `COUNTDISTINCT(x)` counts the different non-null values of `x` in the group or dataset. Text is compared ignoring case (like `=`); numbers, dates and booleans are compared by value. An empty range gives 0.
- **Conditional aggregates** (modern mode): wrap the value in `IF` and return `NULL` for the rows to leave out; every aggregate skips nulls. Examples: `SUM(IF([Paid] = 1, [Amount], NULL))`, `COUNT(IF([Amount] > 100, 1, NULL))`, `COUNTDISTINCT(IF([Paid] = 1, [Customer], NULL))`.
- **Running totals** (modern mode only): `RUNNINGSUM(x)` adds `x` over the data rows up to the current one and restarts at each group; `RUNNINGCOUNT(x)` counts non-null values the same way; `REPORTRUNNINGSUM(x)` never restarts (`REPORTRUNNINGSUM(1)` numbers the rows). The value follows the data row, so a row hidden by `PrintWhen` still counts. A group footer shows the total of its group and the report summary the total of the report. `RUNNINGSUM` and `RUNNINGCOUNT` are empty in page header and footer, column header, overlay and detail bands.
- **Page totals** (modern mode only): in a page footer, `PAGESUM(x)` and `PAGECOUNT(x)` total the data rows of that page, and `REPORTRUNNINGSUM(x)` gives the amount carried forward; in a page header, `REPORTRUNNINGSUM(x)` gives the amount brought forward (empty on the first page). A row belongs to the page its master band starts on, and hidden rows still count, so the page totals add up to the report total. On a page without data rows `PAGESUM` is empty and `PAGECOUNT` is 0. Outside page footers `PAGESUM` and `PAGECOUNT` are empty. Detail band rows are not included.
- Common uses are conditional formatting, `DisplayFormat`/`EditMask` on fields, `PrintWhen` visibility rules, and `SUM()` aggregates in group footers.
- Runtime `OnBeforePrint` / `OnAfterPrint` callbacks are assigned by the host application in Delphi code; the designer does not execute persisted event text.
- A report file may declare the runtime parameters it uses (`ParameterDeclarations`: name, type, default, caption). Declared defaults fill any `[Param.Name]` the host application did not supply; a value set in `Parameters` always wins. Edit them with **Report > Parameters...** (name, type, default, caption; changes can be undone). When a report declares parameters, **Preview** first asks for their values (prefilled with the last value used in this designer session, else the default; each value is checked against its type). Cancel aborts the preview. Reports without declarations preview directly, and the values are not saved in the report file. A parameter can also list its allowed values in the Choices column (separated by semicolons, for example `North; South; East`): the preview prompt then shows a drop-down instead of a free-text field. Choices must match the parameter type, must not repeat, and the default must be one of them; Boolean parameters cannot have choices. Lists loaded from a dataset are not available.
- Group header bands have an optional **BookmarkExpression** property (for example `[Region]`). When set, the PDF export adds one bookmark per printed group header, nested by group level, so the PDF viewer shows a navigable outline. Leave it empty for no bookmarks; other band types ignore it.
- A **No Data** band (Insert > Band, or the band manager) prints once, right after the page header and before the summary, only when the report has a master band and its data source returned no rows (for example a "No records found" message). With data the band never prints; the summary still prints on an empty report as before. Older reader versions do not know this band type, so a report that uses it should be opened with the current release.
- **Conditional styles.** Besides the single `FontColorCondition` / `BackgroundCondition` / `BorderColorCondition` pairs, a text object (label, field, memo) can carry an ordered list of `StyleRules` in the `.vrt` file: each rule has a `Condition` expression and optional `RuleFontColor`, `RuleBackground`, `RuleBorderColor` (an omitted colour is left alone). Resolution per row: the object's own colours, then its named style, then the single conditions, then every rule whose condition is true in list order; a later rule overrides an earlier one for any colour both set. An empty or invalid condition never applies. A report can define reusable named `Styles` (`Name` plus the same three colours, `Bold`, `Italic`, `Underline`, `StrikeOut` and `FontSize`); a text object points at one with `StyleName`, and a rule can name one with `RuleStyle` (its inline colours are applied on top). Names are case-insensitive and an unknown name is ignored. **Bold and italic:** a named style (`Bold`, `Italic`) and a rule (`RuleBold`, `RuleItalic`) can switch them with `true` or `false`; a missing key leaves the object's font, or an earlier choice, as it was, and `false` can un-bold a Label. They apply in the same order: the object's font, its named style, then each matching rule. A `CanGrow` / auto-size object is measured in the resulting font. In a memo, HTML tags still add on top. Preview, print and every export use the same result. These keys are written only when used; older readers ignore them. **Underline, strikeout and size** work the same way: a named style (`Underline`, `StrikeOut`, `FontSize`) and a rule (`RuleUnderline`, `RuleStrikeOut`, `RuleFontSize`) can set them, in the same order; a size is in points, and a missing key or `0` keeps the earlier size. The row height of a `CanGrow` / auto-size object follows the new size; an object that does not grow keeps its box, so larger text can be clipped. In the designer, **Report > Styles... (renaming a style there also updates every object and rule that used the old name; deleting a style does not, so references to a deleted style are left as they were)** edits the named styles, and the **Style Rules** row at the top of a text object's property panel (click its ... button) edits that object's rules: add, remove and reorder rules, double-click a Condition to open the expression editor, a Style cell to pick a defined style, a colour cell to pick a colour, or a Bold / Italic / Underline / Strikeout cell to step through empty, On and Off; type the Size cell (1 to 400). OK is refused for an invalid colour, On/Off value or size, or an undefined style name, and warns (without blocking) about an empty or unparseable condition. Both dialogs are undoable.
- **First Page Header** and **First Page Footer** bands replace the normal page header or footer on page 1 only; the two are chosen independently, so a first-page header with no first-page footer keeps the normal footer. Page header and page footer bands also have a **PageVariant** property (All, Odd, Even): add one Odd and one Even band for alternating pages (page 1 counts as odd). Per page the choice is: first-page band on page 1, else the odd/even band for that page, else the normal (All) band, else nothing. A band that is taller on some pages simply fits fewer rows on those pages. Plain-text export prints the normal/odd header and footer once. Older readers do not know the first-page band types, so use the current release for reports that use them.
- Text, label, field and memo objects have an optional **Hyperlink** property: a URL, which may contain `[Field]` tokens (for example `https://example.com/customer/[CustomerId]`). In the PDF export the object becomes a clickable link over its whole area. Only `http`, `https` and `mailto` targets are accepted; anything else (such as `file:` or `javascript:`) is silently ignored. Spaces and non-ASCII characters are percent-encoded; other reserved characters inside field values are not. Links are PDF-only; HTML, Excel and the preview do not show them. Per-run links inside memo HTML, image links and a table of contents are not available yet.
- See the demo templates and the report events reference for working examples.

## Troubleshooting
- Ensure all required bands and objects are placed.
- **CSV export:** `ExportToCSV` on the component (file or stream), or CSV in the preview's Save dialog. It is built from the rendered pages, so values, sorting, groups and totals match the preview: one line per visual row, the same columns throughout, values as displayed. Images, charts, barcode bars and other graphics are not included, and a memo's HTML tags are removed. By default a column header appears once and page headers, page footers and overlays are left out. The file is UTF-8 with a byte-order mark, CRLF line ends and standard quoting. Text starting with `=`, `+`, `-` or `@` gets a leading `'` so a spreadsheet does not run it as a formula (signed numbers such as `-5` are left alone). `TReportCSVOptions.Defaults` can be changed before export: `Delimiter` (for example `;` or a tab), `IncludeRepeatedBands` and `FormulaProtection`. A header that is not aligned with its values lands in its own column, as in the Excel export.
- Vector PDF saving needs no printer driver. The optional **Export to PDF (Printer / compatibility)** path requires "Microsoft Print to PDF" (Windows 10+).

## More Help
- See the README for project structure and integration.
- For advanced usage, see the Developer Manual.
- For event scripting rules, see the report events reference.
- For ready-made examples, see the demo templates.
