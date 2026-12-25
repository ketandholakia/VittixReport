"""Compares two RenderDump output folders: python compare_render.py DELPHI FPC

Text output must be equal. Zip packages and PDF streams are compared after
decompression, images and recorded pages by their pixels (needs Pillow).
"""
import base64
import collections
import ctypes
import hashlib
import io
import pathlib
import re
import struct
import sys
import zipfile
import zlib
from multiprocessing import Pool

from PIL import Image, ImageChops


def pdf_parts(data):
    """The PDF with every stream decompressed and the xref offsets removed."""
    def expand(match):
        raw = match.group(1)
        try:
            return b"stream\n" + zlib.decompress(raw) + b"\nendstream"
        except zlib.error:
            return match.group(0)
    data = re.sub(rb"stream\r?\n(.*?)\r?\nendstream", expand, data, flags=re.S)
    data = re.sub(rb"/Length\d? \d+", b"/Length", data)
    data = re.sub(rb"/(Creation|Mod)Date ?\([^)]*\)", b"", data)
    return re.sub(rb"\n\d{10} \d{5} [nf]", b"", re.sub(rb"startxref\s+\d+", b"", data))


def zip_parts(data):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        parts = {n: z.read(n) for n in z.namelist()}
    for name in parts:
        parts[name] = re.sub(rb"\d{4}-\d\d-\d\dT[\d:]+Z", b"", parts[name])
        # The exporter writes columns in dictionary order, which differs.
        parts[name] = re.sub(
            rb"<cols>(.*?)</cols>",
            lambda m: b"".join(sorted(re.findall(rb"<col [^>]*>", m.group(1)))),
            parts[name])
    return parts


def page_pixels(path):
    """Plays a recorded page at 192 DPI. (Pillow stretches the page to the
    drawn area, so a small difference there would move everything.)"""
    gdi = ctypes.windll.gdi32
    for name in ("GetEnhMetaFileW", "CreateCompatibleDC", "CreateDIBSection",
                 "SelectObject"):
        getattr(gdi, name).restype = ctypes.c_void_p
    frame = struct.unpack_from("<4i", path.read_bytes(), 24)
    width, height = (round((frame[i + 2] - frame[i]) * 192 / 2540) for i in (0, 1))
    meta = gdi.GetEnhMetaFileW(str(path))
    dc = gdi.CreateCompatibleDC(None)
    info = struct.pack("<IiiHHIIiiII", 40, width, -height, 1, 32, 0, 0, 0, 0, 0, 0)
    bits = ctypes.c_void_p()
    bitmap = gdi.CreateDIBSection(ctypes.c_void_p(dc), info, 0,
                                  ctypes.byref(bits), None, 0)
    old = gdi.SelectObject(ctypes.c_void_p(dc), ctypes.c_void_p(bitmap))
    ctypes.memset(bits, 255, width * height * 4)
    rect = (ctypes.c_long * 4)(0, 0, width, height)
    if not gdi.PlayEnhMetaFile(ctypes.c_void_p(dc), ctypes.c_void_p(meta), rect):
        raise OSError(f"cannot play {path}")
    gdi.GdiFlush()
    data = ctypes.string_at(bits, width * height * 4)
    gdi.SelectObject(ctypes.c_void_p(dc), ctypes.c_void_p(old))
    gdi.DeleteObject(ctypes.c_void_p(bitmap))
    gdi.DeleteDC(ctypes.c_void_p(dc))
    gdi.DeleteEnhMetaFile(ctypes.c_void_p(meta))
    return Image.frombuffer("RGB", (width, height), data, "raw", "BGRX", 0, 1)


def pixels(path):
    if path.suffix == ".emf":
        return page_pixels(path)
    with Image.open(path) as im:
        return im.convert("RGB")


def html_parts(data):
    """The HTML with each embedded image replaced by a hash of its pixels."""
    def replace(match):
        with Image.open(io.BytesIO(base64.b64decode(match.group(1)))) as im:
            return repr((im.size, hashlib.sha1(im.convert("RGB").tobytes()).hexdigest())).encode()
    return re.sub(rb"data:image/\w+;base64,([A-Za-z0-9+/=\s]+)", replace, data)


def difference(a, b):
    """None when equal, otherwise a short description."""
    kind = a.suffix
    if kind in (".emf", ".img"):
        x, y = pixels(a), pixels(b)
        if x.size != y.size:
            return f"size {x.size} / {y.size}"
        diff = ImageChops.difference(x, y)
        box = diff.getbbox()
        if not box:
            return None
        count = sum(diff.convert("L").histogram()[1:])
        return f"{count} pixels differ in {box}"
    x, y = a.read_bytes(), b.read_bytes()
    if x == y:
        return None
    if kind == ".xlsx":
        x, y = zip_parts(x), zip_parts(y)
        if x == y:
            return None
        names = [n for n in sorted(set(x) | set(y)) if x.get(n) != y.get(n)]
        return "parts " + ", ".join(names)
    if kind == ".pdf":
        x, y = pdf_parts(x), pdf_parts(y)
        if x == y:
            return None
    if kind == ".html":
        x, y = html_parts(x), html_parts(y)
        if x == y:
            return None
    xs, ys = x.split(b"\n"), y.split(b"\n")
    for i, (p, q) in enumerate(zip(xs, ys)):
        if p != q:
            return f"line {i + 1}: {p[:200]!r} / {q[:200]!r}"
    return f"{len(xs)} / {len(ys)} lines"


def check(a, b):
    if a.exists() and b.exists():
        return difference(a, b)
    return "only in " + ("the first folder" if a.exists() else "the second folder")


def main():
    left, right = map(pathlib.Path, sys.argv[1:3])
    names = sorted({p.name for p in left.iterdir()} | {p.name for p in right.iterdir()})
    total, bad = collections.Counter(), collections.Counter()
    with Pool(6) as pool:
        texts = pool.starmap(check, [(left / n, right / n) for n in names], 8)
    for name, text in zip(names, texts):
        kind = pathlib.Path(name).suffix
        total[kind] += 1
        if text:
            bad[kind] += 1
            print(f"{name}: {text}")
    print(", ".join(f"{k} {total[k] - bad[k]}/{total[k]} equal" for k in sorted(total)))
    return 1 if bad or not total else 0


if __name__ == "__main__":
    sys.exit(main())
