#!/usr/bin/env python3
"""Читаемость цветов терминала после matugen (хук kitty, до kitten themes): каждый ANSI-цвет на фоне
темы должен читаться — контраст (WCAG) не ниже 4.5 у цветных и белого, 3 у «чёрных». Не хватает —
яркость сдвигается от фона, оттенок остаётся. Яркие (color9..14) — тот же цвет обоев, но сочнее и на шаг
контрастнее обычных, чтобы отличались. Серые обои — стандартные цвета (matugen их обесцветил бы).
  kittyfix.py ~/.config/kitty/themes/Matugen.conf"""
import colorsys, re, sys


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def hexc(c):
    return "#%02x%02x%02x" % tuple(round(max(0, min(1, v)) * 255) for v in c)


def lum(c):
    f = lambda v: v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (f(v) for v in c)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def fix(c, bg, need, sat=None, step=0.0):
    """яркость цвета — прочь от фона, пока контраст не станет need; step — ещё на столько дальше от фона"""
    h, l, s = colorsys.rgb_to_hls(*c)
    if sat is not None:
        s = max(0.0, min(1.0, sat))
    dark_bg = lum(bg) < 0.5
    l = max(0.0, min(1.0, l + step if dark_bg else l - step))
    out = colorsys.hls_to_rgb(h, l, s)
    for _ in range(60):
        if contrast(out, bg) >= need:
            break
        l = min(1.0, l + 0.02) if dark_bg else max(0.0, l - 0.02)
        out = colorsys.hls_to_rgb(h, l, s)
    return out


def main():
    path = sys.argv[1]
    text = open(path).read()
    line = re.compile(r"(?m)^(\s*(color\d+|background|cursor_text_color)\s+)(#[0-9a-fA-F]{6})")
    cols = {m.group(2): rgb(m.group(3)) for m in line.finditer(text)}
    bg = cols.get("background")
    if not bg:
        return
    # фон — заметно в цвете обоев (у matugen surface почти белый / чёрный): подмешать основной цвет
    m = re.search(r"(?m)^# glyph-primary (#[0-9a-fA-F]{6})", text)
    prim = rgb(m.group(1)) if m else None
    if prim and max(prim) - min(prim) > 0.08:
        k = 0.10 if lum(bg) < 0.5 else 0.14
        bg = tuple(b * (1 - k) + p * k for b, p in zip(bg, prim))
        cols["background"] = bg
    dark_bg = lum(bg) < 0.5
    # серые обои (схема monochrome): matugen обесцвечивает и цвета терминала — тогда стандартные
    std = {1: "#e5484d", 2: "#46a758", 3: "#e5c07b", 4: "#3e7be6", 5: "#b65fd6", 6: "#3bbfcf"}
    chroma = lambda c: max(c) - min(c)
    if all(chroma(cols.get("color%d" % n, (0, 0, 0))) < 0.06 for n in range(1, 7)):
        for n, h in std.items():
            cols["color%d" % n] = rgb(h)
    new = {}
    for n in range(1, 7):                      # цветные: обычные и яркие
        base = cols.get("color%d" % n)
        if base is None:
            continue
        h, l, s = colorsys.rgb_to_hls(*base)
        new["color%d" % n] = fix(base, bg, 4.5, max(s, 0.45))
        new["color%d" % (n + 8)] = fix(new["color%d" % n], bg, 6.0 if dark_bg else 5.5, min(1.0, max(s, 0.45) + 0.2), 0.08)
    # «чёрный» и «белый»: серые с лёгким оттенком фона, все читаются как текст
    h, l, s = colorsys.rgb_to_hls(*(prim if prim else bg))
    grey = lambda L: colorsys.hls_to_rgb(h, L, min(s, 0.25))   # серые — с оттенком обоев
    if dark_bg:
        new["color0"], new["color8"] = fix(grey(0.25), bg, 2.2), fix(grey(0.45), bg, 3.5)
        new["color7"], new["color15"] = fix(grey(0.78), bg, 7), fix(grey(0.95), bg, 12)
    else:
        new["color0"], new["color8"] = fix(grey(0.12), bg, 12), fix(grey(0.42), bg, 4.5)
        new["color7"], new["color15"] = fix(grey(0.62), bg, 3), fix(grey(0.78), bg, 2.2)
    new["background"] = bg
    new["cursor_text_color"] = bg
    text = line.sub(lambda m: m.group(1) + (hexc(new[m.group(2)]) if m.group(2) in new else m.group(3)), text)
    open(path, "w").write(text)


main()
