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


def hdist(a, b):
    d = abs(a - b) % 1.0
    return min(d, 1 - d)


def wall_palette(path):
    """6 цветов терминала из ВСЕХ цветов обоев (как pywal). Много разных — берём самые непохожие;
    мало — каждый разбиваем на соседние оттенки и разную яркость, пока не наберётся 6. Серые — None."""
    try:
        raw = open(path).read() if path and not path.startswith("#") else path
    except OSError:
        return None
    cs = [rgb(h) for h in re.findall(r"#[0-9a-fA-F]{6}", raw or "")]
    hls = []
    for c in cs:
        h, l, s = colorsys.rgb_to_hls(*c)
        if l < 0.92 and (max(c) - min(c) >= 0.12 or (s >= 0.3 and max(c) - min(c) >= 0.05)):   # тёмный, но цветной — тоже цвет (шум в чёрном — нет)
            hls.append((h, l, s))
    if not hls:
        return None
    # обои почти целиком одного цвета (wallcolors: dom — доля цветных пикселей рядом с главным оттенком):
    # вся палитра — из него, соседние оттенки ±12…36° с разной яркостью и сочностью; пятна других цветов не в счёт
    m = re.search(r"dom=([0-9.]+)", raw or "")
    if m and float(m.group(1)) >= 0.6:
        h, l, s = max(hls, key=lambda x: x[2] * (1 - abs(x[1] - 0.5) * 1.6))
        H = to_oklch(colorsys.hls_to_rgb(h, l, s))[2]
        offs = (0, -12, 12, -24, 24, -36)
        chroma = (0.15, 0.12, 0.14, 0.10, 0.13, 0.09)
        light = (0.72, 0.66, 0.78, 0.62, 0.75, 0.68)
        out = [(H + o) % 360 for o in offs]
        return [oklch(light[i], chroma[i], out[i]) for i in sorted(range(6), key=lambda i: (out[i] + 20) % 360)]
    # разные оттенки (ближе 18° — один и тот же), первый в списке — главный цвет обоев
    uniq = []
    for h, l, s in hls:
        if all(hdist(h, u[0]) > 0.05 for u in uniq):
            uniq.append((h, l, s))
    pick = [uniq[0]]
    while len(pick) < 6 and len(pick) < len(uniq):   # самые непохожие: каждый следующий — дальше всех от взятых
        pick.append(max((u for u in uniq if u not in pick), key=lambda u: min(hdist(u[0], p[0]) for p in pick)))
    # не хватает — разбиваем цвета обоев: соседние оттенки ±20°, ±40°…, яркость вперемешку
    orig = list(pick)
    for i in range(1, 8):
        for sign in (1, -1):
            for h, l, s in orig:
                if len(pick) >= 6:
                    break
                nh = (h + sign * 0.055 * i) % 1.0
                if all(hdist(nh, p[0]) > 0.03 for p in pick):
                    dl = (0.1, -0.08, 0.16, -0.12)[len(pick) % 4]
                    pick.append((nh, min(0.75, max(0.3, l + dl)), min(1.0, max(0.5, s))))
    while len(pick) < 6:
        pick.append(pick[len(pick) % len(pick)])
    pick.sort(key=lambda p: (p[0] + 0.05) % 1.0)   # по кругу от красного
    return [colorsys.hls_to_rgb(h, l, max(s, 0.45)) for h, l, s in pick]


# ---- OKLCH: одинаковая L здесь — одинаковая яркость на глаз (для гармоничной светлой палитры) ----
def _lin(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def _gam(v):
    return 12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055


def to_oklch(c):
    r, g, b = (_lin(v) for v in c)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    import math
    return L, math.hypot(A, B), math.degrees(math.atan2(B, A)) % 360


def oklch(L, C, H):
    """OKLCH → rgb; не влезает в sRGB — насыщенность ниже, оттенок и яркость те же"""
    import math
    for _ in range(40):
        A, B = C * math.cos(math.radians(H)), C * math.sin(math.radians(H))
        l = (L + 0.3963377774 * A + 0.2158037573 * B) ** 3
        m = (L - 0.1055613458 * A - 0.0638541728 * B) ** 3
        s = (L - 0.0894841775 * A - 1.2914855480 * B) ** 3
        rgb_ = (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
        if all(-0.001 <= v <= 1.001 for v in rgb_):
            return tuple(_gam(max(0, min(1, v))) for v in rgb_)
        C *= 0.92
    return tuple(_gam(max(0, min(1, v))) for v in rgb_)


def wall_hues(path):
    """оттенки цветных цветов обоев (OKLCH), по порядку — главный первым"""
    try:
        raw = open(path).read() if path and not path.startswith("#") else path
    except OSError:
        return []
    out = []
    for h in re.findall(r"#[0-9a-fA-F]{6}", raw or ""):
        L, C, H = to_oklch(rgb(h))
        if C >= 0.03 and 0.08 < L < 0.97:
            out.append(H)
    return out


def grey_hue(path):
    """оттенок почти серых обоев (OKLCH): среднее по кругу, вес — цветность и место в списке; чисто серые — холодный"""
    import math
    try:
        raw = open(path).read() if path and not path.startswith("#") else path
    except OSError:
        raw = ""
    x = y = 0.0
    for i, h in enumerate(re.findall(r"#[0-9a-fA-F]{6}", raw or "")):
        c = rgb(h)
        w = (max(c) - min(c)) / (1 + i * 0.3)
        H = math.radians(to_oklch(c)[2])
        x, y = x + w * math.cos(H), y + w * math.sin(H)
    return math.degrees(math.atan2(y, x)) % 360 if math.hypot(x, y) > 0.02 else 255


def grey_light(path, bg):
    """светлая тема на серых обоях: стандартные красный/зелёный/синий на белом выглядят светофором — тянем их
    оттенки к оттенку обоев и приглушаем: цвета различимы, но из одной гаммы"""
    H0 = grey_hue(path)
    out = {}
    for n, h in enumerate((22, 150, 95, 262, 320, 210), 1):
        H = h + max(-35, min(35, 0.4 * ((H0 - h + 180) % 360 - 180)))   # не дальше 35°: красный остаётся красноватым
        for k, L, C, need in ((n, 0.53, 0.09, 4.5), (n + 8, 0.45, 0.11, 6.0)):
            col = oklch(L, C, H)
            while contrast(col, bg) < need and L > 0.2:
                L -= 0.01
                col = oklch(L, C, H)
            out["color%d" % k] = col
    return out


def light_from(cols, hues, prim):
    """светлая — из той же палитры, что тёмная (цвета обоев), а не своя: оттенок и сочность те же, только
    темнее по OKLCH (там темнее — не значит бурее, в отличие от HLS), пока не читается на светлом фоне.
    Яркие — на шаг глубже и сочнее. Текст тёмно-серый, фон/выделение/серые чуть в цвет обоев"""
    out = {}
    ph = to_oklch(prim)[2] if prim and to_oklch(prim)[1] > 0.02 else (hues[0] if hues else 260)
    tint = 0.012 if hues else 0.004
    bg = oklch(0.975, tint, ph)
    def deepen(c, L0, cmin, need, boost=1.0):
        L, C, H = to_oklch(c)
        C = max(cmin, C) * boost
        L = L0   # в средний тон: тёмные цвета обоев иначе так и остаются почти чёрными
        col = oklch(L, C, H)
        while contrast(col, bg) < need and L > 0.2:
            L -= 0.01
            col = oklch(L, C, H)
        return col
    for n in range(1, 7):
        c = cols.get("color%d" % n)
        if c is None:
            continue
        out["color%d" % n] = deepen(c, 0.6, 0.11, 4.0)
        out["color%d" % (n + 8)] = deepen(c, 0.52, 0.13, 5.0, 1.15)
    out["background"] = bg
    out["cursor_text_color"] = bg
    out["foreground"] = oklch(0.36, 0.03 if hues else 0.01, ph)
    out["cursor"] = out["foreground"]
    out["selection_background"] = oklch(0.88, 0.05 if hues else 0.01, ph)
    out["selection_foreground"] = out["foreground"]
    out["color0"] = oklch(0.30, 0.02, ph)
    out["color8"] = oklch(0.58, 0.02, ph)
    out["color7"] = oklch(0.62, 0.015, ph)    # «белый» на светлом — видимый серый (иначе пропадает)
    out["color15"] = oklch(0.54, 0.015, ph)
    return out


def main():
    path = sys.argv[1]
    text = open(path).read()
    line = re.compile(r"(?m)^(\s*(color\d+|background|foreground|cursor_text_color|cursor|selection_background|selection_foreground)\s+)(#[0-9a-fA-F]{6})")
    cols = {m.group(2): rgb(m.group(3)) for m in line.finditer(text)}
    bg = cols.get("background")
    if not bg:
        return
    # фон — заметно в цвете обоев (у matugen surface почти белый / чёрный): подмешать основной цвет
    m = re.search(r"(?m)^# glyph-primary (#[0-9a-fA-F]{6})", text)
    prim = rgb(m.group(1)) if m else None
    light = lum(bg) >= 0.5
    if prim and max(prim) - min(prim) > 0.08 and not light:
        k = 0.10 if lum(bg) < 0.5 else 0.14
        bg = tuple(b * (1 - k) + p * k for b, p in zip(bg, prim))
        cols["background"] = bg
    dark_bg = lum(bg) < 0.5
    no_hue = False
    base6 = wall_palette(sys.argv[2] if len(sys.argv) > 2 else "")
    if base6:
        for n, c in enumerate(base6, 1):
            cols["color%d" % n] = c
    else:
        # серые обои / нет списка: стандартные (matugen их обесцветил бы)
        std = {1: "#e5484d", 2: "#46a758", 3: "#e5c07b", 4: "#3e7be6", 5: "#b65fd6", 6: "#3bbfcf"}
        chroma = lambda c: max(c) - min(c)
        if all(chroma(cols.get("color%d" % n, (0, 0, 0))) < 0.06 for n in range(1, 7)):
            no_hue = True
            for n, h in std.items():
                cols["color%d" % n] = rgb(h)
    if light:
        new = light_from(cols, wall_hues(sys.argv[2] if len(sys.argv) > 2 else ""), prim)
        if no_hue:
            new.update(grey_light(sys.argv[2] if len(sys.argv) > 2 else "", new["background"]))
        text = line.sub(lambda m: m.group(1) + (hexc(new[m.group(2)]) if m.group(2) in new else m.group(3)), text)
        open(path, "w").write(text)
        return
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
