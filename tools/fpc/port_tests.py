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
    "Test.Vittix.Expression.StringNumberFunctions",
    "Test.Vittix.Expression.DateFunctions",
    "Test.Vittix.Expression.StatAggregates",
    "Test.Vittix.Expression.DistinctAggregates",
    "Test.Vittix.Expression.RunningTotals",
    "Test.Vittix.Expression.PageTotals",
    "Test.Vittix.Report.DataSources",
    "Test.Vittix.Report.PortableCore",
]

# Units Free Pascal cannot build yet; their users are skipped.
MISSING_UNITS = {
    "Vittix.Report.Model", "Vittix.Report.Bands", "Vittix.Report.Objects",
    "Vittix.Report.Engine", "Vittix.Report.Export.Commands",
}
REPLACED_UNITS = {
    "Vittix.Report.Expressions": "Fpc.TestSupport",
    "Datasnap.DBClient": "Fpc.TestSupport",
}
NEEDS_MISSING = re.compile(
    r"\b(TReport(Model|Band|BandType|Engine|TextObject|Export\w+)|emLegacy"
    r"|vittixdesigner)\b")

ROUTINE = re.compile(
    r"^(?:class )?(?:procedure|function|constructor|destructor) (T\w+)\.(\w+)", re.M)
RAISES = re.compile(
    r"Assert\.WillRaise\(\s*procedure\s*begin(.*?)\bend\s*,\s*(\w+)\s*\);", re.S)
NOT_RAISES = re.compile(
    r"Assert\.WillNotRaise\(\s*procedure\s*begin(.*?)\bend\s*,\s*nil\s*,(.*?)\);", re.S)


def convert_uses(match):
    names = [n.strip() for n in match.group(1).split(",")]
    kept = []
    for name in names:
        if name in MISSING_UNITS:
            continue
        name = REPLACED_UNITS.get(name, name)
        if name != "System.UITypes":
            name = re.sub(r"^(System|Data)\.", "", name)
        if name not in kept:
            kept.append(name)
    return "uses\n  " + ",\n  ".join(kept) + ";"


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
    code = re.split(r"^initialization\b", tail, maxsplit=1, flags=re.M)[0]

    starts = [m.start() for m in ROUTINE.finditer(code)]
    preamble = code[:starts[0]]
    routines = []
    for begin, end in zip(starts, starts[1:] + [len(code)]):
        owner, method = ROUTINE.match(code, begin).groups()
        routines.append((owner, method, code[begin:end]))

    dropped = {(o, m) for o, m, body in routines if NEEDS_MISSING.search(body)}
    while True:
        more = {(o, m) for o, m, body in routines if (o, m) not in dropped and any(
            o == do and re.search(rf"\b{dm}\b", body.split(";", 1)[1])
            for do, dm in dropped)}
        if not more:
            break
        dropped |= more

    tests, setups = [], {}

    def convert_class(match):
        owner = match.group(1)
        out = []
        for part in split_statements(match.group(3)):
            decl = re.search(r"\b(?:procedure|function|constructor|destructor)\s+(\w+)", part)
            method = decl.group(1) if decl else None
            if "[Test]" in part:
                tests.append((owner, method))
            if "[Setup]" in part:
                setups[owner] = method
            if (owner, method) in dropped:
                # Keep a visibility keyword that precedes the dropped line.
                keep = re.findall(r"^\s*(?:private|protected|public)\b", part, re.M)
                out.append("\n".join(keep))
            else:
                out.append(re.sub(r"\[(Test|Setup)\]\s*", "", part))
        return f"  {owner} = class{match.group(2)}{''.join(out)}\n  end;"

    head = re.sub(r"^\s*\[TestFixture\]\s*\n", "", head, flags=re.M)
    head = re.sub(r"^  (T\w+) = class(\([^)]*\))?(?!\()(.*?)^  end;",
                  lambda m: convert_class(_Class(m)), head, flags=re.M | re.S)

    code = preamble + "".join(b for o, m, b in routines if (o, m) not in dropped)
    code = RAISES.sub(
        r"try\1 Assert.Fail('expected \2'); except on X: \2 do ; end;", code)
    code = NOT_RAISES.sub(
        r"try\1 except on X: Exception do Assert.Fail(X.Message + \2); end;", code)

    text = head + "implementation" + code
    text = re.sub(r"^uses\b(.*?);", convert_uses, text, flags=re.M | re.S)

    kept = [t for t in tests if t not in dropped]
    text += "initialization\n" + "".join(
        "  RegisterTest({0}, '{1}', @{0}.{1}, {2});\n".format(
            o, m, f"@{o}.{setups[o]}" if o in setups else "nil") for o, m in kept)
    return text + "\nend.\n", kept, [t for t in tests if t in dropped]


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
    for name in TESTS:
        text, kept, dropped = convert(name)
        print(f"{name}: {len(kept)} shared, {len(dropped)} skipped")
        for _, method in dropped:
            print(f"    skipped {method}")
        skipped += len(dropped)
        if kept:
            (out / f"{name}.pas").write_text(text, encoding="utf-8")
            units.append(name)
    (out / "FpcTests.lpr").write_text(
        "program FpcTests;\n\n{$APPTYPE CONSOLE}\n\nuses\n  SysUtils, Math, "
        "DUnitX.TestFramework,\n  " + ",\n  ".join(units) + ";\n\nbegin\n"
        "  if RunRegisteredTests > 0 then\n    Halt(1);\nend.\n", encoding="utf-8")
    print(f"skipped in total: {skipped}")


if __name__ == "__main__":
    main()
