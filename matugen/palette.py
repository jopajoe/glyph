#!/usr/bin/env python3
"""Цвета терминала с обоев для matugen ([config.custom_colors]): на каждый слот (красный, жёлтый, зелёный,
голубой, синий, пурпурный) — цвет обоев ближайшего оттенка (±30°, заметно цветной); нет такого — стандартный.
blend = true: matugen подгоняет их под тон обоев, чтобы всё смотрелось одной палитрой.
  palette.py "#hex,#hex,..."   (цвета обоев от wallcolors.py, первые — самые частые)"""
import colorsys, sys

SLOTS = [("red", 0, "#e5484d"), ("yellow", 50, "#e5c07b"), ("green", 120, "#46a758"),
         ("cyan", 185, "#3bbfcf"), ("blue", 220, "#3e7be6"), ("magenta", 295, "#b65fd6")]


def hls(h):
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return colorsys.rgb_to_hls(r, g, b)


cols = [c.strip() for c in (sys.argv[1] if len(sys.argv) > 1 else "").split(",") if len(c.strip().lstrip("#")) == 6]
out = []
for name, hue, default in SLOTS:
    best, bs = None, 0
    for c in cols:
        h, l, s = hls(c)
        chroma = s * (1 - abs(2 * l - 1))
        d = abs(((h * 360 - hue + 540) % 360) - 180)
        if chroma < 0.15 or d > 30:   # почти серый или не тот оттенок
            continue
        score = chroma * (1 - d / 60)  # сочнее и ближе по оттенку — лучше
        if score > bs:
            best, bs = c, score
    out.append((name, best, default))
# на обоях нет ни одного цвета (серые, монохромная схема) — стандартные цвета без подгонки: иначе все станут серыми
blend = "true" if any(b for _, b, _ in out) else "false"
print("\n[config.custom_colors]")
for name, best, default in out:
    print('%s = { color = "%s", blend = %s }' % (name, best or default, blend))
