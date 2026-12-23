#!/usr/bin/env python3
"""Пара для темы kitty другой светлоты — как светлая тема Glyph: серые выворачиваются (L -> (1-L)^1.8,
белый текст -> почти чёрный, чёрный фон -> белый), цветные остаются того же оттенка, но темнее и сочнее,
чтобы читались на светлом (для тёмной пары — наоборот светлее).
  kitty-flip.py light|dark [тема.conf] > out.conf   (без темы — стандартные цвета kitty)"""
import colorsys, re, sys

DEFAULT = """foreground #dddddd
background #000000
selection_foreground #000000
selection_background #fffacd
cursor #cccccc
color0 #000000
color1 #cc0403
color2 #19cb00
color3 #cecb00
color4 #0d73cc
color5 #cb1ed1
color6 #0dcdcd
color7 #dddddd
color8 #767676
color9 #f2201f
color10 #23fd00
color11 #fffd00
color12 #1a8fff
color13 #fd28ff
color14 #14ffff
color15 #ffffff
"""

def lum(r, g, b):
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def flip(hexc, to_light):
    r, g, b = (int(hexc[i:i + 2], 16) / 255 for i in (0, 2, 4))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    grey = max(r, g, b) - min(r, g, b) <= 0.2
    if grey:
        l = (1 - l) ** 1.8 if to_light else 1 - l ** (1 / 1.8)
    elif to_light:
        l, s = min(l, 0.38), max(s, 0.7)
    else:
        l = max(l, 0.6)
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    return "#%02x%02x%02x" % tuple(round(max(0, min(1, c)) * 255) for c in (r, g, b))

def main():
    want_light = sys.argv[1] == "light"
    text = open(sys.argv[2]).read() if len(sys.argv) > 2 else DEFAULT
    line = re.compile(r"^(\s*[a-z_0-9]+\s+)#([0-9a-fA-F]{6})\b(.*)$")
    bg = re.search(r"^\s*background\s+#([0-9a-fA-F]{6})", text, re.M)
    is_light = bg is not None and lum(*(int(bg.group(1)[i:i + 2], 16) / 255 for i in (0, 2, 4))) > 0.5
    out = []
    for ln in text.splitlines():
        m = line.match(ln)
        if m and is_light != want_light:
            ln = m.group(1) + flip(m.group(2), want_light) + m.group(3)
        out.append(ln)
    print("# Glyph: %s pair of your kitty theme (matugen/kitty-flip.py)" % ("light" if want_light else "dark"))
    print("\n".join(out))

main()
