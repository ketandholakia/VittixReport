"""Writes the Lazarus form files (.lfm) from the Delphi ones (.dfm).

Usage: dfm_to_lfm.py          write vittixdesigner/*.lfm
       dfm_to_lfm.py --check  only report .lfm files that are out of date

The .dfm files stay the ones to edit. This script leaves out what the LCL does
not have and renames what it calls differently.
"""

import re
import sys
from pathlib import Path

FOLDER = Path(__file__).resolve().parents[2] / "vittixdesigner"

# Positions the VCL saves for itself, and properties without an LCL equivalent.
DROPPED = {
    "DesignSize", "EllipsisPosition", "ExplicitHeight", "ExplicitLeft",
    "ExplicitTop", "ExplicitWidth", "ImageName", "OldCreateOrder",
    "Padding.Bottom", "Padding.Right", "TextHeight",
}
DROPPED_FOR = {
    ("TImageList", "Bitmap"),          # a placeholder the designer clears
    ("TImageList", "ColorDepth"),
    ("TImageList", "DrawingStyle"),
    ("TValueListEditor", "KeyOptions"),
    ("TfrmMain", "ActiveControl"),     # names a control that no longer exists
}
# The LCL has one value per axis; the forms use the same on both sides.
RENAMED = {
    "Padding.Left": "ChildSizing.LeftRightSpacing",
    "Padding.Top": "ChildSizing.TopBottomSpacing",
}


# Values the LCL needs because its own defaults differ.
ADDED_FOR = {"TStatusBar": ["SimplePanel = False"]}


def children(lines, start):
    """Line numbers of the objects directly inside the one at start."""
    found = []
    depth = 0
    for number in range(start + 1, len(lines)):
        if re.match(r"\s*(object|inherited|inline) ", lines[number]):
            if depth == 0:
                found.append(number)
            depth += 1
        elif lines[number].strip() == "end":
            if depth == 0:
                break
            depth -= 1
    return found


def own(lines, start, name):
    """The line and value of one of an object's own properties."""
    for number in range(start + 1, len(lines)):
        text = lines[number].strip()
        if text == "end" or re.match(r"(object|inherited|inline) ", text):
            break
        if text.startswith(name + " = "):
            return number, text[len(name) + 3:]
    return None, None


def move_into_group_boxes(lines):
    """The LCL measures positions in a group box from below its caption."""
    for start, line in enumerate(lines):
        if not re.match(r"\s*object \w+: TGroupBox", line):
            continue
        for child in children(lines, start):
            for number in range(child + 1, len(lines)):
                if lines[number].strip() == "end":
                    break
                # One line can hold several properties.
                for axis, offset in (("Left", 2), ("Top", 18)):
                    lines[number] = re.sub(
                        rf"(?<![\w.]){axis} = (\d+)",
                        lambda m: f"{axis} = {int(m[1]) - offset}",
                        lines[number])
    return lines


def keep_order(lines):
    """Controls that share a side are placed by position in the LCL. The VCL
    places tool buttons, and controls at the same position, as they are listed.
    """
    for start, line in enumerate(lines):
        opened = re.match(r"\s*object \w+: (\w+)", line)
        if not opened:
            continue
        inside = children(lines, start)
        if opened[1] == "TToolBar":
            left = 0
            for child in inside:
                number, _ = own(lines, child, "Left")
                lines[number] = re.sub(r"= .*", f"= {left}", lines[number])
                left += int(own(lines, child, "Width")[1] or 31)
            continue
        for side, axis in (("alLeft", "Left"), ("alTop", "Top")):
            used = set()
            for child in inside:
                if own(lines, child, "Align")[1] != side:
                    continue
                number, value = own(lines, child, axis)
                if number is None:
                    continue
                value = int(value)
                while value in used:
                    value += 1
                used.add(value)
                lines[number] = re.sub(r"= .*", f"= {value}", lines[number])
    return lines


def convert(text):
    out = []
    classes = []
    skip_until = None
    lines = text.splitlines()
    for line in lines:
        if skip_until:
            if line.rstrip().endswith(skip_until):
                skip_until = None
            continue
        opened = re.match(r"\s*(?:object|inherited|inline) \w+: (\w+)", line)
        if opened:
            classes.append(opened[1])
            out.append(line)
            indent = re.match(r"\s*", line)[0] + "  "
            out += [indent + extra for extra in ADDED_FOR.get(opened[1], [])]
            continue
        if line.strip() == "end" and classes:
            classes.pop()
            out.append(line)
            continue
        prop = re.match(r"\s*([\w.]+) =(.*)", line)
        if prop and classes and (
                prop[1] in DROPPED or (classes[-1], prop[1]) in DROPPED_FOR):
            value = prop[2].strip()
            if value in ("{", "("):
                skip_until = {"{": "}", "(": ")"}[value]
            continue
        if prop and prop[1] in RENAMED:
            line = line.replace(prop[1], RENAMED[prop[1]], 1)
        out.append(line)
    return "\n".join(keep_order(move_into_group_boxes(out))) + "\n"


def main():
    check = "--check" in sys.argv
    stale = []
    for dfm in sorted(FOLDER.glob("*.dfm")):
        lfm = dfm.with_suffix(".lfm")
        text = convert(dfm.read_text(encoding="utf-8-sig"))
        if check:
            if not lfm.exists() or lfm.read_text(encoding="utf-8") != text:
                stale.append(lfm.name)
        else:
            lfm.write_bytes(text.replace("\n", "\r\n").encode("utf-8"))
    if stale:
        print("Out of date, run tools/fpc/dfm_to_lfm.py: " + ", ".join(stale))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
