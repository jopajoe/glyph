#!/usr/bin/env python3
"""Текст с куска снимка экрана (screenshot/ModScreenshot.qml, клавиша T): ocr.py снимок.png WxH+X+Y -> текст в stdout.

Распознаёт tesseract всеми установленными языками. Экранный текст мелкий, поэтому кусок увеличиваем, тёмный фон
переворачиваем в светлый. Коды выхода: 0 — текст есть, 1 — текста не нашли, 2 — нет tesseract или языков к нему.
"""
import re
import shutil
import subprocess
import sys

# буквы, которые на экране не отличить: латиница -> кириллица
LAT = "ABCEHKMOPTXaceopxy"
CYR = "АВСЕНКМОРТХасеорху"
TO_CYR, TO_LAT = str.maketrans(LAT, CYR), str.maketrans(CYR, LAT)
WORD = re.compile(r"[A-Za-zА-Яа-яЁё]+")


def script(w):
    """чьё слово: "c", "l" или None — из одних букв-близнецов, так не понять"""
    c = sum(ch not in CYR for ch in w if re.match("[А-Яа-яЁё]", ch))
    l = sum(ch not in LAT for ch in w if re.match("[A-Za-z]", ch))
    return "c" if c > l else "l" if l > c else None


def untwin(line):
    """в русском слове латинские «о» и «с» — русские, и наоборот; слово из одних близнецов — как соседи"""
    ws = list(WORD.finditer(line))
    kind = [script(m.group()) for m in ws]
    out, pos = [], 0
    for i, m in enumerate(ws):
        w, k = m.group(), kind[i]
        if k is None:
            near = {x for x in (next((q for q in reversed(kind[:i]) if q), None), next((q for q in kind[i + 1:] if q), None)) if x}
            k = near.pop() if len(near) == 1 else None
        out += [line[pos:m.start()], w.translate(TO_CYR) if k == "c" else w.translate(TO_LAT) if k == "l" else w]
        pos = m.end()
    return "".join(out) + line[pos:]


def main():
    src, geo = sys.argv[1:3]
    if not shutil.which("tesseract"):
        return 2
    langs = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True).stdout.split("\n")[1:]
    langs = [x for x in langs if x and x not in ("osd", "equ")]
    if not langs:
        return 2
    crop = ["magick", src, "-crop", geo, "+repage", "-colorspace", "Gray"]
    info = subprocess.run(crop + ["-format", "%[fx:mean] %[fx:maxima-minima]", "info:"], capture_output=True, text=True).stdout.split()
    if len(info) != 2 or float(info[1]) < 0.08:
        return 1    # ровная заливка: -normalize сделал бы из неё чёрный прямоугольник, а он «читается» как буква
    dark = float(info[0]) < 0.5
    img = subprocess.run(crop + (["-negate"] if dark else []) + ["-resize", "300%", "-normalize", "-bordercolor", "white",
                         "-border", "20", "-density", "300", "pnm:-"], capture_output=True).stdout
    tsv = subprocess.run(["tesseract", "-", "-", "-l", "+".join(langs), "--psm", "6", "tsv"], input=img, capture_output=True).stdout.decode("utf-8", "replace")
    rows, sure = {}, 0
    for f in (x.split("\t") for x in tsv.split("\n")[1:]):
        if len(f) < 12 or f[0] != "5" or not f[11].strip() or float(f[10]) < 0:
            continue
        rows.setdefault(tuple(map(int, f[1:5])), []).append(f[11].strip())
        sure = max(sure, float(f[10]) if len(f[11].strip()) > 1 else float(f[10]) - 30)   # одиночный символ чаще мерещится
    lines = [untwin(" ".join(w)) for _, w in sorted(rows.items())] if sure >= 50 else []
    if not any(WORD.search(x) or re.search(r"\d", x) for x in lines):
        return 1
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
