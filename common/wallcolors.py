#!/usr/bin/env python3
"""Цвета обоев и тема для приложений.

  wallcolors.py scan [--file PATH]
      находит текущие обои (awww/swww, hyprpaper, swaybg, mpvpaper, waywallen, wpaperd),
      для видео берёт кадр через ffmpeg, печатает JSON:
      {"ok", "path", "hue", "sat", "light", "colors": [hex...]}
      Результат кешируется по пути и mtime: повторный вызов — без ffmpeg.

  wallcolors.py apply --targets kitty,gtk --bg #rrggbb --hue H --sat S [--light]
      пишет тему в ~/.cache/glyph/ (kitty-theme.conf, gtk.css), подключает её одной строкой
      в kitty.conf и gtk-3.0/gtk-4.0 gtk.css (с пометкой «glyph»), перечитывает kitty.
  wallcolors.py apply --targets ""   — убрать подключение отовсюду.
"""
import colorsys, json, os, re, shutil, signal, subprocess, sys

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", HOME + "/.cache"), "glyph")
CONF = os.environ.get("XDG_CONFIG_HOME", HOME + "/.config")
MARK = "glyph-theme"
IMG = (".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".tif", ".tiff", ".avif", ".jxl")
VID = (".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".gifv")


def run(cmd, timeout=3):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def media(p):
    p = os.path.expanduser(p.strip().strip("'\""))
    if os.path.isdir(p):   # проект Wallpaper Engine: project.json -> file, иначе превью
        try:
            with open(os.path.join(p, "project.json")) as f:
                pj = json.load(f)
            for k in (pj.get("file", ""), pj.get("preview", "")):
                if k and os.path.isfile(os.path.join(p, k)) and k.lower().endswith(IMG + VID):
                    return os.path.join(p, k)
        except Exception:
            pass
        for k in ("preview.jpg", "preview.png", "preview.gif"):
            if os.path.isfile(os.path.join(p, k)):
                return os.path.join(p, k)
        return ""
    return p if os.path.isfile(p) and p.lower().endswith(IMG + VID) else ""


# ---------------- где обои ----------------
def find_wallpaper():
    for q in ("awww", "swww"):   # «… currently displaying: image: /path»
        if shutil.which(q):
            m = re.search(r"image:\s*(.+)", run([q, "query"]))
            if m and media(m.group(1)):
                return media(m.group(1))
    if shutil.which("wpaperctl"):   # wpaperd
        for line in run(["wpaperctl", "all-wallpapers"]).splitlines() or [run(["wpaperctl", "get-wallpaper"])]:
            v = line.split(":", 1)[-1] if ":" in line and not media(line) else line
            if media(v):
                return media(v)
    if shutil.which("hyprctl"):
        for line in run(["hyprctl", "hyprpaper", "listactive"]).splitlines():
            if "=" in line and media(line.split("=", 1)[1]):
                return media(line.split("=", 1)[1])
    # waypaper — оболочка над swww/swaybg/hyprpaper/mpvpaper: последний выбор в своём конфиге
    try:
        import configparser
        cp = configparser.ConfigParser(interpolation=None)
        cp.read(os.path.join(CONF, "waypaper", "config.ini"))
        v = cp.get("Settings", "wallpaper", fallback="").split(",")[0]
        if media(v):
            wp = media(v)
        else:
            wp = ""
    except Exception:
        wp = ""
    # процессы обойщиков: путь к картинке/видео прямо в командной строке
    names = ("swaybg", "mpvpaper", "waywallen", "wpaperd", "glpaper", "hyprpaper", "wallpaper", "linux-wallpaperengine", "gslapper")
    found = []
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        try:
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                args = [a.decode(errors="ignore") for a in f.read().split(b"\0") if a]
        except Exception:
            continue
        if not args or not any(n in os.path.basename(args[0]) for n in names):
            continue
        for a in args[1:]:
            v = a.split("=", 1)[1] if a.startswith("--") and "=" in a else a
            if media(v):
                found.append((os.path.getmtime(f"/proc/{pid}"), media(v)))
    if found:
        return max(found)[1]   # самый свежий процесс
    return wp


# ---------------- кадр -> пиксели ----------------
def pixels(path):
    from PIL import Image
    if path.lower().endswith(VID):
        if not shutil.which("ffmpeg"):
            return None
        try:
            ppm = subprocess.run(["ffmpeg", "-v", "error", "-ss", "1", "-i", path, "-frames:v", "1",
                                  "-vf", "scale=160:-1", "-f", "image2pipe", "-vcodec", "ppm", "-"],
                                 capture_output=True, timeout=15).stdout
            if not ppm:   # видео короче секунды
                ppm = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-frames:v", "1",
                                      "-vf", "scale=160:-1", "-f", "image2pipe", "-vcodec", "ppm", "-"],
                                     capture_output=True, timeout=15).stdout
            import io
            im = Image.open(io.BytesIO(ppm))
        except Exception:
            return None
    else:
        try:
            im = Image.open(path)
            im.draft("RGB", (320, 320))
        except Exception:
            return None
    im = im.convert("RGB")
    im.thumbnail((160, 160))
    return im


def palette(im):
    q = im.quantize(colors=12, method=Image_MEDIANCUT())
    pal = q.getpalette()[:36]
    counts = sorted(q.getcolors(), reverse=True)
    total = sum(c for c, _ in counts) or 1
    cols = []
    for c, i in counts:
        r, g, b = pal[3 * i:3 * i + 3]
        h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        cols.append({"hex": "#%02x%02x%02x" % (r, g, b), "share": c / total, "h": h * 360, "l": l, "s": s})
    # оттенок: «заметный» цвет — доля × насыщенность; почти серые и почти чёрные/белые не в счёт
    def score(c):
        vivid = c["s"] * (1 - abs(c["l"] - 0.5) * 1.6)
        return c["share"] ** 0.6 * max(0.0, vivid)
    best = max(cols, key=score)
    if score(best) < 0.03:   # обои серые: оттенок есть, но насыщенность почти ноль
        best = max(cols, key=lambda c: c["share"])
    avg_l = sum(c["l"] * c["share"] for c in cols)
    return {"hue": round(best["h"]) % 360, "sat": round(min(1.0, best["s"]), 3),
            "light": round(avg_l, 3), "colors": [c["hex"] for c in cols]}


def Image_MEDIANCUT():
    from PIL import Image
    return Image.Quantize.MEDIANCUT


def scan(override):
    path = media(override) if override else find_wallpaper()
    if not path:
        return {"ok": False, "error": "wallpaper not found"}
    key = f"{path}|{os.path.getmtime(path)}"
    cf = os.path.join(CACHE, "wallcolors.json")
    try:
        with open(cf) as f:
            c = json.load(f)
        if c.get("key") == key:
            return c
    except Exception:
        pass
    im = pixels(path)
    if im is None:
        return {"ok": False, "path": path, "error": "cannot read " + os.path.basename(path)}
    res = {"ok": True, "path": path, **palette(im), "key": key}
    os.makedirs(CACHE, exist_ok=True)
    with open(cf, "w") as f:
        json.dump(res, f)
    return res


# ---------------- тема для приложений ----------------
def hx(h, s, l):
    r, g, b = colorsys.hls_to_rgb((h % 360) / 360, max(0, min(1, l)), max(0, min(1, s)))
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def scheme(bg, hue, sat, light):
    r, g, b = (int(bg[i:i + 2], 16) / 255 for i in (1, 3, 5))
    _, bl, _ = colorsys.rgb_to_hls(r, g, b)
    s = min(sat, 0.9)
    lift = (lambda d: bl - d) if light else (lambda d: bl + d)
    acc = hx(hue, max(0.45, s) if s > 0.03 else 0, 0.42 if light else 0.62)   # без оттенка — серый акцент
    fg = hx(hue, 0.12 * s, 0.12 if light else 0.88)
    # ANSI: смысл цветов остаётся (красный — ошибки), но они слегка тянутся к оттенку обоев
    base = {"red": 0, "green": 125, "yellow": 45, "blue": 215, "magenta": 300, "cyan": 180}
    pull = lambda h0: h0 + (((hue - h0 + 540) % 360) - 180) * 0.15
    cs = 0.35 + 0.4 * max(0.3, s)
    nL, bL = (0.40, 0.32) if light else (0.62, 0.72)
    ansi = [hx(hue, 0.25 * s, lift(0.10))]
    ansi += [hx(pull(base[k]), cs, nL) for k in ("red", "green", "yellow", "blue", "magenta", "cyan")]
    ansi += [hx(hue, 0.10 * s, 0.30 if light else 0.75)]
    ansi += [hx(hue, 0.20 * s, lift(0.30))]
    ansi += [hx(pull(base[k]), cs + 0.1, bL) for k in ("red", "green", "yellow", "blue", "magenta", "cyan")]
    ansi += [fg]
    return {"bg": bg, "fg": fg, "acc": acc, "acc_fg": "#ffffff" if light else "#000000",
            "bg2": hx(hue, 0.6 * s, lift(0.05)), "bg3": hx(hue, 0.6 * s, lift(0.10)),
            "dim": hx(hue, 0.12 * s, 0.45 if light else 0.6), "ansi": ansi}


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def hook(conf, line, on, top):
    """одна строка с пометкой MARK в чужом конфиге: добавить / убрать, остальное не трогаем"""
    try:
        with open(conf) as f:
            lines = f.read().splitlines()
    except FileNotFoundError:
        if not on:
            return
        lines = []
    keep = [l for l in lines if MARK not in l]
    if on:
        keep = [line] + keep if top else keep + [line]
    if keep != lines:
        if keep or on:
            write(conf, "\n".join(keep) + "\n")
        else:
            os.remove(conf)   # файл был только ради нашей строки


def reload_kitty():
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        try:
            with open(f"/proc/{pid}/comm") as f:
                if f.read().strip() == "kitty":
                    os.kill(int(pid), signal.SIGUSR1)   # kitty перечитывает kitty.conf
        except Exception:
            pass


def apply(targets, bg, hue, sat, light):
    t = set(x for x in targets.split(",") if x)
    if t:
        c = scheme(bg, hue, sat, light)
    # ---- kitty ----
    kconf = os.path.join(CONF, "kitty", "kitty.conf")
    kitty_on = "kitty" in t and os.path.isfile(kconf)
    if kitty_on:
        a = c["ansi"]
        write(os.path.join(CACHE, "kitty-theme.conf"),
              "# made by Glyph from the window tint / wallpaper colours\n"
              f"background {c['bg']}\nforeground {c['fg']}\ncursor {c['acc']}\ncursor_text_color {c['bg']}\n"
              f"selection_background {c['acc']}\nselection_foreground {c['acc_fg']}\n"
              f"url_color {c['acc']}\nactive_border_color {c['acc']}\ninactive_border_color {c['dim']}\n"
              f"active_tab_background {c['acc']}\nactive_tab_foreground {c['acc_fg']}\n"
              f"inactive_tab_background {c['bg2']}\ninactive_tab_foreground {c['dim']}\n"
              + "".join(f"color{i} {a[i]}\n" for i in range(16)))
    if os.path.isfile(kconf):
        before = open(kconf).read()
        hook(kconf, f"include {CACHE}/kitty-theme.conf  # {MARK}: added by Glyph, remove to undo", kitty_on, False)
        if kitty_on or open(kconf).read() != before:
            reload_kitty()
    # ---- GTK 3 / 4 (libadwaita берёт именованные цвета из gtk.css; приложения — после перезапуска) ----
    gtk_on = "gtk" in t
    if gtk_on:
        css = ("/* made by Glyph from the window tint / wallpaper colours */\n"
               f"@define-color accent_color {c['acc']};\n@define-color accent_bg_color {c['acc']};\n"
               f"@define-color accent_fg_color {c['acc_fg']};\n"
               f"@define-color window_bg_color {c['bg']};\n@define-color window_fg_color {c['fg']};\n"
               f"@define-color view_bg_color {c['bg']};\n@define-color view_fg_color {c['fg']};\n"
               f"@define-color headerbar_bg_color {c['bg2']};\n@define-color headerbar_fg_color {c['fg']};\n"
               f"@define-color sidebar_bg_color {c['bg2']};\n@define-color sidebar_fg_color {c['fg']};\n"
               f"@define-color card_bg_color {c['bg2']};\n@define-color card_fg_color {c['fg']};\n"
               f"@define-color popover_bg_color {c['bg3']};\n@define-color popover_fg_color {c['fg']};\n"
               f"@define-color dialog_bg_color {c['bg2']};\n@define-color dialog_fg_color {c['fg']};\n"
               # GTK 3 (Adwaita)
               f"@define-color theme_bg_color {c['bg']};\n@define-color theme_fg_color {c['fg']};\n"
               f"@define-color theme_base_color {c['bg']};\n@define-color theme_text_color {c['fg']};\n"
               f"@define-color theme_selected_bg_color {c['acc']};\n@define-color theme_selected_fg_color {c['acc_fg']};\n")
        write(os.path.join(CACHE, "gtk.css"), css)
    for v in ("gtk-3.0", "gtk-4.0"):
        hook(os.path.join(CONF, v, "gtk.css"),
             f'@import url("file://{CACHE}/gtk.css"); /* {MARK}: added by Glyph, remove to undo */', gtk_on, True)
    if gtk_on and shutil.which("gsettings"):
        run(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", "prefer-light" if light else "prefer-dark"])
    print(json.dumps({"ok": True, "targets": sorted(t)}))


def main():
    a = sys.argv[1:]
    get = lambda k, d="": a[a.index(k) + 1] if k in a and a.index(k) + 1 < len(a) else d
    if a and a[0] == "apply":
        apply(get("--targets"), get("--bg", "#000000"), float(get("--hue", "0")), float(get("--sat", "0")), "--light" in a)
    else:
        print(json.dumps(scan(get("--file"))))


if __name__ == "__main__":
    main()
