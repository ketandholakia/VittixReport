# Using VittixReport with Lazarus

VittixReport prepares, previews, prints and exports reports in Lazarus programs for
64-bit Windows. Reports are still designed in the Delphi-built `VittixDesigner.exe`; the
report files are the same.

Tested with Lazarus 5.0RC2 and Free Pascal 3.2.4. Other versions, 32-bit Windows, Linux
and macOS are untested.

## Install

1. In Lazarus, choose **Package > Open Package File (.lpk)** and open
   `packages\lazarus\VittixReportDesign.lpk`. It finds `VittixReport.lpk` beside it.
2. Click **Use > Install** and let Lazarus rebuild itself.
3. After the restart, the component palette has a **Vittix Reporting** page with
   `TVittixReport`, `TVittixUserDataSet` and `TVittixReportPreview`.

For **Design Report...** on the component's right-click menu, put `VittixDesigner.exe` in
the Lazarus folder. A designer built in this source tree is found without copying. The
Lazarus windows are disabled while the designer is open.

To use the library without installing anything into the IDE, open `VittixReport.lpk` and
choose **Use > Add to Project**.

## Use

With a `TVittixReport` named `Report` on the form and its `DataSource` set:

```pascal
Report.LoadFromFile('invoice.vrt');
Report.Execute;                    // preview
Report.Print;                      // default printer
Report.ExportToPDF('invoice.pdf'); // also HTML, XLSX, CSV and text
```

`demo\lazarus\VittixLazDemo.lpi` is a complete example on SQLdb and SQLite. It uses the
SQLite library included in Windows 10 and later, or `sqlite3.dll` if that is beside the
program.

## Differences from Delphi

- **Text is UTF-16 in the library and UTF-8 in most Lazarus projects.** Values convert by
  themselves; a cast such as `UnicodeString(FileName)` removes the compiler's warning. In
  an event handler, declare text parameters as `UnicodeString`. For example:

    ```pascal
    procedure ReportResolveImagePath(Sender: TObject;
      var APath: UnicodeString; var AAllow: Boolean);
    ```

- **Email export is not included.** It uses the deprecated MAPI interface. Export to PDF
  and send the file with a mail library.
- **There is no designer inside a Lazarus program**, and no designer toolbox components.
- **Compressed data differs.** PDF, XLSX and PNG files can have other bytes than Delphi's
  for the same content.

If the compiler reports "Internal error 200510011", use **Run > Clean up and Build**.
