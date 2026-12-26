"""Generates Free Pascal test units from the DUnitX sources in tests/.

Usage: port_tests.py OUTPUT_DIR

The DUnitX files stay the only copy of each test. FPC 3.2.4 has no attributes
or anonymous methods, so this script turns [Test] into explicit registrations
and Assert.WillRaise/WillNotRaise into try blocks. A test that needs a unit
not ported yet is left out and listed, together with anything that calls it.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

TESTS = [
    "Test.Gap005.LazyRaster",
    "Test.Gap005.OutputGuard",
    "Test.Gap005.PrintPath",
    "Test.Vittix.Expression.DateFunctions",
    "Test.Vittix.Expression.DistinctAggregates",
    "Test.Vittix.Expression.PageTotals",
    "Test.Vittix.Expression.RunningTotals",
    "Test.Vittix.Expression.StatAggregates",
    "Test.Vittix.Expression.StringNumberFunctions",
    "Test.Vittix.PrintJobDuplexPrinter",
    "Test.Vittix.PrintJobOptions",
    "Test.Vittix.Report.AggregatesCurrency",
    "Test.Vittix.Report.AggregatesMixedTypes",
    "Test.Vittix.Report.BarcodeAddOns",
    "Test.Vittix.Report.BlobImages",
    "Test.Vittix.Report.CapabilityGuard",
    "Test.Vittix.Report.Characterization",
    "Test.Vittix.Report.Columns",
    "Test.Vittix.Report.Component",
    "Test.Vittix.Report.DataSources",
    "Test.Vittix.Report.Diagnostics",
    "Test.Vittix.Report.DpiReference",
    "Test.Vittix.Report.DrawSuppression",
    "Test.Vittix.Report.Engine",
    "Test.Vittix.Report.Export.CSV",
    "Test.Vittix.Report.Export.Commands",
    "Test.Vittix.Report.Export.HTML",
    "Test.Vittix.Report.Export.PDFSave",
    "Test.Vittix.Report.Export.XLSX",
    "Test.Vittix.Report.ExportCapture",
    "Test.Vittix.Report.ExpressionAudit",
    "Test.Vittix.Report.Expressions",
    "Test.Vittix.Report.FileCompatibility",
    "Test.Vittix.Report.FileSave",
    "Test.Vittix.Report.CanvasState",
    "Test.Vittix.Report.FontDecorations",
    "Test.Vittix.Report.GroupPageBreaks",
    "Test.Vittix.Report.ImagePathPolicy",
    "Test.Vittix.Report.IndicVectorPDF",
    "Test.Vittix.Report.LoadFromFileDiagnostics",
    "Test.Vittix.Report.NamedStyles",
    "Test.Vittix.Report.NoDataBand",
    "Test.Vittix.Report.Objects",
    "Test.Vittix.Report.Objects.Barcode",
    "Test.Vittix.Report.Objects.Chart",
    "Test.Vittix.Report.Objects.CrossTab",
    "Test.Vittix.Report.Objects.Memo",
    "Test.Vittix.Report.Objects.QR",
    "Test.Vittix.Report.Objects.Text",
    "Test.Vittix.Report.PageVariants",
    "Test.Vittix.Report.Pagination.Nested",
    "Test.Vittix.Report.Pagination.Planner",
    "Test.Vittix.Report.Pagination.Streaming",
    "Test.Vittix.Report.ParameterChoices",
    "Test.Vittix.Report.ParameterDeclarations",
    "Test.Vittix.Report.PdfBookmarkProducer",
    "Test.Vittix.Report.PdfHyperlinks",
    "Test.Vittix.Report.PdfOutline",
    "Test.Vittix.Report.PdfStreamCompression",
    "Test.Vittix.Report.PdfXref",
    "Test.Vittix.Report.Phase1",
    "Test.Vittix.Report.Phase2",
    "Test.Vittix.Report.Phase3",
    "Test.Vittix.Report.Phase4A",
    "Test.Vittix.Report.Phase4B",
    "Test.Vittix.Report.Phase4B2B",
    "Test.Vittix.Report.Phase5.Benchmark",
    "Test.Vittix.Report.Phase6.DetailTraversal",
    "Test.Vittix.Report.Phase6.OutputCoverage",
    "Test.Vittix.Report.PortableCore",
    "Test.Vittix.Report.PreviewRetention",
    "Test.Vittix.Report.Serializer",
    "Test.Vittix.Report.Serializer.Registry",
    "Test.Vittix.Report.SilentFailures",
    "Test.Vittix.Report.StyleFontOptions",
    "Test.Vittix.Report.StyleFonts",
    "Test.Vittix.Report.StyleRules",
    "Test.Vittix.Report.UDSAggregates",
    "Test.Vittix.Report.UndoCommands",
    "Test.Vittix.Report.VectorPDF.JPEG",
    "Test.Vittix.Designer.Chrome",
    "Test.Vittix.Designer.Columns",
    "Test.Vittix.Designer.DataConnection",
    "Test.Vittix.Designer.ParameterDeclarations",
    "Test.Vittix.Designer.ParameterPrompt",
    "Test.Vittix.Designer.Preferences",
    "Test.Vittix.Designer.PreviewCopyText",
    "Test.Vittix.Designer.PreviewEmail",
    "Test.Vittix.Designer.PreviewExport",
    "Test.Vittix.Designer.PreviewFind",
    "Test.Vittix.Designer.PreviewThumbnails",
    "Test.Vittix.Designer.StyleCosmetics",
    "Test.Vittix.Designer.StyleRename",
    "Test.Vittix.Designer.StyleRows",
    "Test.Vittix.Designer.StyleRuleRows",
    "Test.Vittix.Report.DesignerContentCache",
    "Test.Vittix.Report.DesignerLoad",
    "Test.Vittix.Report.DesignerZoom",
    "Test.Vittix.Report.PropertyBridge",
    "Test.Vittix.Report.Undo",
]

# Test units without tests of their own that the ones above use.
HELPERS = ["Test.Vittix.Report.ExpressionLegacyReference",
           "Test.Vittix.Report.PdfHelpers"]

# The library units Free Pascal builds. The test program uses all of them.
PORTED_UNITS = set((ROOT / "tools/fpc/units.txt").read_text().split())

REPLACED_UNITS = {
    "datasnap.dbclient": ["Fpc.TestSupport"],
    "system.json": ["Vittix.Compat.JSON"],
    "system.ioutils": ["System.IOUtils", "Vittix.Compat", "Fpc.TestSupport"],
    "system.hash": ["Fpc.TestSupport"],
    "system.diagnostics": ["Fpc.TestSupport"],
    "system.regularexpressions": ["Fpc.TestSupport"],
    "system.strutils": ["StrUtils", "Fpc.TestSupport"],
    "system.zip": ["Fpc.TestSupport"],
    "system.zlib": ["ZStream", "Fpc.TestSupport"],
    "xml.xmlintf": ["Vittix.Compat.XML"],
    "xml.xmldoc": ["Vittix.Compat.XML"],
    "winapi.accctrl": [],
    "winapi.activex": ["Fpc.TestSupport"],
    "winapi.aclapi": ["Fpc.TestSupport"],
    "vcl.imaging.gifimg": ["Vittix.Compat.Graphics"],
    "vcl.printers": ["Printers", "Vittix.Compat.Printers"],
    "system.netencoding": ["System.NetEncoding", "Vittix.Compat"],
    "vcl.imaging.pngimage": ["Vittix.Compat.Graphics"],
    "vcl.imaging.jpeg": ["Vittix.Compat.Graphics"],
    "vcl.graphics": ["Graphics", "Vittix.Compat.Graphics"],
    "firedac.comp.client": ["Fpc.TestSupport"],
    "firedac.stan.def": [],
    "firedac.stan.async": [],
    "firedac.dapt": [],
    "firedac.phys.sqlite": [],
    "firedac.phys.fb": [],
    "data.fmtbcd": ["FmtBcd", "Fpc.TestSupport"],
    "data.sqltimst": [],  # FPC datasets return TDateTime instead
    "winapi.windows": ["Windows", "Vittix.Compat.Windows"],
}

# Names that only units not ported yet declare, and Delphi-only mechanisms:
# SQL timestamp variants, and GetClass for graphics (see FindGraphicClass).
NEEDS_MISSING = re.compile(
    r"\b(TReportEmail\w*|MasterFields|MasterSource|COLOR_RGBALPHA|ComponentEditorSave\w*"
    r"|VarSQLTimeStamp\w*|GetClass)\b")

# Tests that cannot pass with Free Pascal, for reasons outside the library.
SKIPPED_TESTS = {
    "Test_SheetAndStyles_ByteIdentical_Characterization_R12":
        "worksheet columns are in dictionary order, which differs",
    "Test_TransparentPng_PreviewAndVectorPDF_TransparencyDiscrepancy_Characterization":
        "pins that Delphi's preview paints transparent pixels black; here they are clear",
    "Test_FilePathGIF_VectorPDF_ContainsImage": "the LCL cannot write the GIF it needs",
    "Test_Detail_MidPassDeletedBookmark_FallsBackWithCorrectOutput":
        "TBufDataset accepts bookmarks of deleted rows",
    "Test_Firebird_ReadsAndRefusesWrites":
        "needs a 64-bit Firebird client; the Delphi suite covers the behaviour",
    "Test_GroupBands_On_BookmarklessData_StillPrepares":
        "TBufDataset cannot work without bookmarks",
}

# Leak tracing makes these 15 times slower; they run in a build without it.
STRESS_TESTS = [
    "Test_Bearer_OtherSymbologies_Ignore",
    "Test_BlobJPEG_DrawPath_RendersAndNullStaysEmpty",
    "Test_BlobPNG_DrawPath_RendersPerRow_NoCrossRowReuse",
    "Test_DP29_AggregateCache_CapEnforced_FIFO",
    "Test_DP29_RowScopedAggregates_DoNotGrowCache",
    "Test_LargeSheet_ExportScalesRoughlyLinearly_R12",
    "Test_NestedRecursionDepth_Guarded",
]

ROUTINE = re.compile(
    r"^(?:class )?(?:procedure|function|constructor|destructor) (?:(T\w+)\.)?(\w+)", re.M)
RAISES = re.compile(
    r"Assert\.WillRaise(?:Any)?\(\s*procedure\s*begin(.*?)\bend"
    r"(?:\s*,\s*(\w+))?\s*(?:,.*?)?\);", re.S)
NOT_RAISES = re.compile(
    r"Assert\.WillNotRaise\(\s*procedure\s*begin(.*?)\bend"
    r"(?:\s*,\s*nil\s*,(.*?))?\);", re.S)


def convert_uses(match, used):
    """used: the units of an earlier uses clause; a unit may be listed once."""
    text = re.sub(r"\{[^$].*?\}|//[^\n]*", "", match.group(1), flags=re.S)
    kept = []
    for name in (n.strip() for n in text.split(",")):
        if name.startswith("Vittix.Report.") and name not in PORTED_UNITS:
            continue
        for unit in REPLACED_UNITS.get(name.lower(), [name]):
            if unit not in ("System.UITypes", "System.IOUtils", "System.NetEncoding"):
                unit = re.sub(r"^(System|Data|Vcl)\.", "", unit)
            # The compat units must come after the units they override.
            if unit in kept:
                kept.remove(unit)
            kept.append(unit)
    kept = [unit for unit in kept if unit.lower() not in used]
    used.update(unit.lower() for unit in kept)
    return "uses\n  " + ",\n  ".join(kept) + ";"


def test_cases(owner, method, decl):
    """Turns [TestCase('Name', 'a,b')] into methods without parameters."""
    types = []
    for names, kind in re.findall(r"(?:const\s+)?([\w, ]+?)\s*:\s*(\w+)",
                                  re.search(r"\bprocedure\s+\w+\s*\((.*?)\)\s*;", decl, re.S).group(1)):
        types += [kind.lower()] * len(names.split(","))
    declarations, bodies, methods = "", "", []
    for name, values in re.findall(r"\[TestCase\('(\w+)',\s*'([^']*)'\)\]", decl):
        values = values.split(",")
        if len(values) != len(types):
            raise SystemExit(f"{owner}.{method}: unsupported test case {name}")
        arguments = ", ".join(f"'{v}'" if t == "string" else v
                              for t, v in zip(types, values))
        methods.append(f"{method}_{name}")
        declarations += f"\n    procedure {method}_{name};"
        bodies += (f"procedure {owner}.{method}_{name};\nbegin\n"
                   f"  {method}({arguments});\nend;\n\n")
    return declarations, bodies, methods


def split_statements(body):
    """Splits a class body at semicolons outside parentheses and comments."""
    parts, start, depth, i = [], 0, 0, 0
    while i < len(body):
        c = body[i]
        if c == "{":
            i = body.index("}", i)
        elif c in "([":
            depth += 1
        elif c in ")]":
            depth -= 1
        elif c == ";" and depth == 0:
            parts.append(body[start:i + 1])
            start = i + 1
        i += 1
    parts.append(body[start:])
    return parts


def convert(name):
    text = (ROOT / "tests" / f"{name}.pas").read_text(encoding="utf-8-sig")
    head, tail = re.split(r"^implementation\b", text, maxsplit=1, flags=re.M)
    parts = re.split(r"^initialization\b", tail, maxsplit=1, flags=re.M)
    if len(parts) == 1:
        parts = [re.sub(r"^end\.\s*\Z", "", tail, flags=re.M), "end.\n"]
    code, start = parts
    start = re.sub(r"^\s*TDUnitX\.RegisterTestFixture\([^;]*;\s*?\n", "", start, flags=re.M)

    starts = [m.start() for m in ROUTINE.finditer(code)]
    preamble = code[:starts[0]]
    routines = []
    for begin, end in zip(starts, starts[1:] + [len(code)]):
        owner, method = ROUTINE.match(code, begin).groups()
        body = code[begin:end]
        routines.append((owner, method, body))
        # A type declared after the routine stays when the routine is dropped.
        done = re.search(r"^end;", body, re.M)
        rest = body[done.end():] if done else ""
        if re.search(r"^type\b", rest, re.M):
            routines[-1] = (owner, method, body[:done.end()] + "\n")
            routines.append((None, "", rest))

    dropped = {(o, m) for o, m, body in routines
               if NEEDS_MISSING.search(body) or m in SKIPPED_TESTS
               or m.startswith("Test_NonBookmark")}
    while True:
        more = {(o, m) for o, m, body in routines if (o, m) not in dropped and any(
            do in (None, o) and re.search(rf"\b{dm}\b", body.split(";", 1)[1])
            for do, dm in dropped)}
        if not more:
            break
        dropped |= more

    tests, setups, teardowns, case_bodies = [], {}, {}, []

    def convert_class(match):
        owner = match.group(1)
        out = []
        for part in split_statements(match.group(3)):
            decl = re.search(r"\b(?:procedure|function|constructor|destructor)\s+(\w+)", part)
            method = decl.group(1) if decl else None
            cases = ""
            if "[TestCase(" in part and (owner, method) not in dropped:
                cases, bodies, methods = test_cases(owner, method, part)
                case_bodies.append(bodies)
                tests.extend((owner, m) for m in methods)
            elif "[Test]" in part:
                tests.append((owner, method))
            if re.search(r"\[Setup(Fixture)?\]", part):
                setups[owner] = method
            if re.search(r"\[TearDown(Fixture)?\]", part):
                teardowns[owner] = method
            if (owner, method) in dropped:
                # Keep a visibility keyword that precedes the dropped line.
                keep = re.findall(r"^\s*(?:private|protected|public)\b", part, re.M)
                out.append("\n".join(keep))
            else:
                part = re.sub(r"\[TestCase\([^\]]*\)\]\s*", "", part)
                out.append(re.sub(r"\[(Test|(Setup|TearDown)(Fixture)?)\]\s*", "", part) + cases)
        return f"  {owner} = class{match.group(2)}{''.join(out)}\n  end;"

    head = re.sub(r"^\s*\[TestFixture\]\s*\n", "", head, flags=re.M)
    head = re.sub(r"^  (T\w+) = class(\([^)]*\))?(?!\()(.*?)^  end;",
                  lambda m: convert_class(_Class(m)), head, flags=re.M | re.S)

    code = preamble + "".join(b for o, m, b in routines if (o, m) not in dropped)
    code += "".join(case_bodies)
    # FPC cannot parse a constructor on a nested generic; give the type a name.
    nested = "TArray<TObjectList<TReportObject>>"
    if nested + ".Create(" in code:
        code = code.replace(nested + ".Create(", "TNestedArray.Create(")
        first = ROUTINE.search(code).start()
        code = (code[:first] + f"type\n  TNestedArray = {nested};\n\n"
                + code[first:])
    # Lazarus sizes aligned controls only once their form is shown.
    code = code.replace("    Preview.HandleNeeded;\n    Preview.LoadFromRenderer",
                        "    Frm.Left := -5000;\n    Frm.Show;\n    Preview.LoadFromRenderer")
    # Printers and Zipper declare an fmCreate of their own.
    code = re.sub(r"(?<!\.)\bfmCreate\b", "Classes.fmCreate", code)
    code = re.sub(r"\bChr\(", "Char(", code)  # FPC's Chr is an 8-bit character
    code = re.sub(r"(\w+\.Picture\.Graphic)\.ClassName",
                  r"DelphiGraphicClassName(\1)", code)
    code = RAISES.sub(
        lambda m: f"try{m[1]} Assert.Fail('expected {m[2] or 'an exception'}'); "
        f"except on X: ETestFailure do raise; on X: {m[2] or 'Exception'} do ; end;", code)
    code = NOT_RAISES.sub(
        lambda m: f"try{m.group(1)} except on X: Exception do "
        f"Assert.Fail(X.Message + {m.group(2) or repr('')}); end;", code)

    text = head + "implementation" + code
    # FPC's TStringDynArray holds 8-bit strings.
    text = re.sub(r"\bTStringDynArray\b", "TArray<string>", text)
    text = re.sub(r"\bstring\.Join\(('[^']*'), (\w+)\.ToStringArray\)", r"JoinStrings(\1, \2)", text)
    text = text.replace("TDirectory.GetFiles(", "FindFiles(")
    text = re.sub(r"NewXMLDocument;\s*Doc\.XML\.Text := (\w+);\s*Doc\.Active := True;",
                  r"ParseXMLText(\1);", text)
    text = text.replace("TFile.GetSize(", "FileByteCount(")
    text = text.replace("TDirectory.SetLastWriteTime(", "SetFolderTime(")
    text = re.sub(r"\bVarType\(", "DelphiVarType(", text)
    text = text.replace("Vcl.Graphics.", "Graphics.")
    text = text.replace("TFDMemTable", "TClientDataSet")
    used = set()
    text = re.sub(r"^uses\b(.*?);", lambda m: convert_uses(m, used), text,
                  flags=re.M | re.S)

    def address(owner, methods):
        return f"@{owner}.{methods[owner]}" if owner in methods else "nil"

    kept = [t for t in tests if t not in dropped]
    text += "initialization\n" + "".join(
        "  RegisterTest({0}, '{1}', @{0}.{1}, {2}, {3});\n".format(
            o, m, address(o, setups), address(o, teardowns)) for o, m in kept)
    return text + start, kept, [t for t in tests if t in dropped]


class _Class:
    """Gives convert_class the optional ancestor as an empty string."""

    def __init__(self, match):
        self._match = match

    def group(self, index):
        return self._match.group(index) or ""


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    skipped = 0
    units = []
    for name in HELPERS:
        (out / f"{name}.pas").write_text(convert(name)[0], encoding="utf-8")
    for name in TESTS:
        text, kept, dropped = convert(name)
        print(f"{name}: {len(kept)} shared, {len(dropped)} skipped")
        for _, method in dropped:
            reason = SKIPPED_TESTS.get(method)
            print(f"    skipped {method}" + (f": {reason}" if reason else ""))
        skipped += len(dropped)
        if kept:
            (out / f"{name}.pas").write_text(text, encoding="utf-8")
            units.append(name)
    (out / "FpcTests.lpr").write_text(
        "program FpcTests;\n\n{$APPTYPE CONSOLE}\n\nuses\n  Interfaces, SysUtils, Forms, "
        "DUnitX.TestFramework,\n  " + ",\n  ".join(sorted(PORTED_UNITS) + units) + ";\n\nbegin\n  Application.Initialize;\n"
        f"  StressTests := '{','.join(STRESS_TESTS)}';\n"
        "  if RunRegisteredTests > 0 then\n    Halt(1);\nend.\n", encoding="utf-8")
    print(f"skipped in total: {skipped}")


if __name__ == "__main__":
    main()
