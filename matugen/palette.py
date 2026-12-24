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
    out.append((name, best, default, hue))
# на обоях нет ни одного цвета (серые, монохромная схема) — стандартные цвета без подгонки: иначе все станут серыми
blend = "true" if any(o[1] for o in out) else "false"
# чего на обоях нет — стандартный цвет, но оттенком на четверть к главному цвету обоев (не дальше 15°,
# чтобы красный остался красным, а зелёный зелёным) и с насыщенностью обоев
main = next((c for c in cols if (lambda h, l, s: s * (1 - abs(2 * l - 1)) >= 0.15)(*hls(c))), None)


def pull(default, hue):
    if not main:
        return default
    mh, ml, ms = hls(main)
    h, l, s = hls(default)
    d = ((mh * 360 - hue + 540) % 360) - 180
    nh = ((hue + max(-15, min(15, d / 4))) % 360) / 360
    r, g, b = colorsys.hls_to_rgb(nh, l, max(0.35, min(0.9, (s + ms) / 2)))
    return "#%02x%02x%02x" % tuple(round(v * 255) for v in (r, g, b))


print("\n[config.custom_colors]")
for name, best, default, hue in out:
    print('%s = { color = "%s", blend = %s }' % (name, best or pull(default, hue), blend))
