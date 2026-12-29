#!/usr/bin/env python3
"""Цвета обоев.

  wallcolors.py scan [--file PATH]       (watch [--every S] — висит и пишет строку при смене обоев)
      находит текущие обои (awww/swww, hyprpaper, swaybg, mpvpaper, waywallen, wpaperd),
      для видео берёт кадр через ffmpeg, печатает JSON:
      {"ok", "path", "hue", "sat", "light", "colors": [hex...]}
      Результат кешируется по пути и mtime: повторный вызов — без ffmpeg.
      Живые обои (сцены Wallpaper Engine, видео, gif) рисуются не так, как их превью/первый кадр: в watch,
      когда на экране пустой воркспейс без окон, снимаем сам экран (без полосы бара) и берём цвета оттуда —
      один раз на обои (class Live): иначе акцент менялся бы от каждого закрытого окна.
"""
import colorsys, json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", HOME + "/.cache"), "glyph")
CONF = os.environ.get("XDG_CONFIG_HOME", HOME + "/.config")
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
def running(name):
    return any(n.startswith(name) for n in comms())


def waywallen():
    """waywallen: id текущих обоев в config.toml (last_wallpaper у экрана), путь — в его базе (только чтение)"""
    conf = os.path.join(CONF, "waywallen", "config.toml")
    db = os.path.join(os.environ.get("XDG_DATA_HOME", HOME + "/.local/share"), "waywallen", "waywallen-v2.db")
    if not (os.path.isfile(conf) and os.path.isfile(db) and running("waywallen")):
        return ""
    ids, sect = [], ""
    for line in open(conf, errors="ignore"):
        t = line.strip()
        if t.startswith("["):
            sect = t
        m = re.match(r'last_wallpaper\s*=\s*"?(\d+)"?', t)
        if m:
            # у экрана (display.layer-…) — точнее общего [global]
            ids.insert(0, m.group(1)) if sect.startswith("[display") else ids.append(m.group(1))
    if not ids:
        return ""
    try:
        import sqlite3
        c = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=1)
        for i in ids:
            row = c.execute("select p.selected_path, l.path || '/' || it.path, l.path || '/' || coalesce(it.preview_path, '') "
                            "from item it join library l on l.id = it.library_id left join item_probe p on p.item_id = it.id "
                            "where it.id = ?", (int(i),)).fetchone()
            for v in row or ():
                if not v:
                    continue
                if media(v):
                    return media(v)
                if os.path.isfile(v) and media(os.path.dirname(v)):   # сцена (scene.pkg) — её превью
                    return media(os.path.dirname(v))
    except Exception:
        pass
    return ""


_comms = (0.0, {})


def comms():
    """имена запущенных процессов — один проход по /proc: {имя: [pid…]}; не чаще раза в 5 с
    (сканер зовёт каждые полсекунды, а процессы обойщиков меняются редко)"""
    import time
    global _comms
    if time.monotonic() - _comms[0] < 5:
        return _comms[1]
    out = {}
    for pid in os.listdir("/proc"):
        if pid.isdigit():
            try:
                with open(f"/proc/{pid}/comm") as f:
                    out.setdefault(f.read().strip(), []).append(pid)
            except Exception:
                pass
    _comms = (time.monotonic(), out)
    return out


def find_wallpaper():
    # спрашиваем обойщик, только если его демон запущен: без демона `awww query` ждёт сокет ~0.5 с,
    # а сканер зовёт это каждые полсекунды (у кого стоит, но не используется — пустая трата)
    up = comms()
    for q in ("awww", "swww"):   # «… currently displaying: image: /path»
        if shutil.which(q) and q + "-daemon" in up:
            m = re.search(r"image:\s*(.+)", run([q, "query"]))
            if m and media(m.group(1)):
                return media(m.group(1))
    if shutil.which("wpaperctl") and "wpaperd" in up:   # wpaperd
        for line in run(["wpaperctl", "all-wallpapers"]).splitlines() or [run(["wpaperctl", "get-wallpaper"])]:
            v = line.split(":", 1)[-1] if ":" in line and not media(line) else line
            if media(v):
                return media(v)
    if shutil.which("hyprctl") and "hyprpaper" in up:
        for line in run(["hyprctl", "hyprpaper", "listactive"]).splitlines():
            if "=" in line and media(line.split("=", 1)[1]):
                return media(line.split("=", 1)[1])
    ww = waywallen()
    if ww:
        return ww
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
    # командная строка — только у процессов с подходящим именем (comm обрезан до 15 символов)
    pids = [p for n, ps in up.items() if any(x[:15] in n or n in x for x in names) for p in ps]
    for pid in pids:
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
        # у почти чёрных/белых HLS-насыщенность врёт: #0b0000 — «100% красный», хотя глазу это чёрный.
        # Насыщенность глушим реальной разницей каналов (chroma): меньше ~0.25 — цвет блёкнет до серого
        chroma = (max(r, g, b) - min(r, g, b)) / 255
        s *= min(1.0, chroma / 0.25)
        cols.append({"hex": "#%02x%02x%02x" % (r, g, b), "share": c / total, "h": h * 360, "l": l, "s": s})
    # оттенок: «заметный» цвет — доля × насыщенность; почти серые и почти чёрные/белые не в счёт
    def score(c):
        vivid = c["s"] * (1 - abs(c["l"] - 0.5) * 1.6)
        return c["share"] ** 0.6 * max(0.0, vivid)
    best = max(cols, key=score)
    if score(best) < 0.03:   # обои серые: оттенок есть, но насыщенность почти ноль
        best = max(cols, key=lambda c: c["share"])
    # цвет — не одна плашка, а все близкие по оттенку (±25°, не серые): их средние яркость и насыщенность
    near = [c for c in cols if c["s"] > 0.25 and abs(((c["h"] - best["h"] + 540) % 360) - 180) <= 25] or [best]
    w = sum(c["share"] for c in near)
    l = sum(c["l"] * c["share"] for c in near) / w
    s = sum(c["s"] * c["share"] for c in near) / w
    avg_l = sum(c["l"] * c["share"] for c in cols)
    # насколько обои одного цвета: доля цветных пикселей в ±35° от главного оттенка
    # (kittyfix: почти всё одного цвета — палитра терминала только из его оттенков)
    near_n = col_n = 0
    for r, g, b in (im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()):
        h2, l2, s2 = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        if s2 * (1 - abs(l2 - 0.5) * 1.6) > 0.06 and max(r, g, b) - min(r, g, b) > 24:   # шум в чёрном — не цвет
            col_n += 1
            if abs(((h2 * 360 - best["h"] + 540) % 360) - 180) <= 35:
                near_n += 1
    dom = near_n / col_n if col_n else 0.0
    return {"dom": round(dom, 3), "hue": round(best["h"]) % 360, "sat": round(min(1.0, s), 3), "l": round(l, 3),
            "light": round(avg_l, 3), "colors": [c["hex"] for c in cols],
            "shares": [round(c["share"], 3) for c in cols]}   # доля каждого цвета на обоях


def Image_MEDIANCUT():
    from PIL import Image
    return Image.Quantize.MEDIANCUT


# ---------------- живые обои: цвета с экрана ----------------
LIVE = os.path.join(CACHE, "wallcolors-live.json")
OWN_OK = {"qs-bar", "qs-desk-corner", "qs-desktop"}   # слои оболочки, которые обоям не мешают


def animated(path):
    """сцена (её превью рядом со scene.pkg / project.json), видео, gif — живые: превью врёт"""
    d = os.path.dirname(path)
    return path.lower().endswith(VID + (".gif",)) or os.path.isfile(os.path.join(d, "scene.pkg")) \
        or os.path.isfile(os.path.join(d, "project.json"))


def hyprj(cmd):
    try:
        return json.loads(run(["hyprctl", "-j", cmd]) or "null")
    except Exception:
        return None


def screen_clear():
    """монитор, на котором сейчас видны одни обои: пустой воркспейс, без полноэкранных, спец-воркспейса и чужих слоёв"""
    if not shutil.which("grim"):
        return None
    ws = hyprj("activeworkspace")   # чаще всего окна есть — дальше не спрашиваем
    if not ws or ws.get("windows", 1) or ws.get("hasfullscreen"):
        return None
    mons, layers = hyprj("monitors"), hyprj("layers")
    mon = next((m for m in mons or [] if m.get("focused")), None)
    if not mon or (mon.get("specialWorkspace") or {}).get("name"):
        return None
    # закреплённые окна (pin) видны на всех воркспейсах
    if any(c.get("pinned") and c.get("monitor") == mon.get("id") for c in hyprj("clients") or []):
        return None
    for lv, ls in (((layers or {}).get(mon.get("name")) or {}).get("levels") or {}).items():
        for l in ls:
            ns, w, h = l.get("namespace", ""), l.get("w", 0), l.get("h", 0)
            if ns.startswith("qs-"):
                if ns not in OWN_OK and w > 4:
                    return None
            elif str(lv) in ("2", "3") and w > 4 and h > 60:   # чужие уведомления, меню, лаунчеры; тонкая полоса — бар
                return None
    return mon


def screen_frame(mon):
    """кадр обоев с монитора из screen_clear()"""
    sc = mon.get("scale") or 1
    W, H = round(mon["width"] / sc), round(mon["height"] / sc)
    top = 48   # полоса бара (и его тень) — не обои
    try:
        from PIL import Image
        import io
        ppm = subprocess.run(["grim", "-g", f"{mon['x']},{mon['y'] + top} {W}x{H - top}", "-s", "0.1", "-t", "ppm", "-"],
                             capture_output=True, timeout=3).stdout
        im = Image.open(io.BytesIO(ppm)).convert("RGB")
        im.thumbnail((160, 160))
        return im
    except Exception:
        return None


PALV = 2   # версия расчёта палитры: поменялась — кэш живых обоев пересчитывается


def live_get(path):
    try:
        with open(LIVE) as f:
            r = json.load(f).get(path)
        return r if r and r.get("v") == PALV else None   # посчитано старой версией — пересчитать
    except Exception:
        return None


def live_put(path, res):
    try:
        with open(LIVE) as f:
            d = json.load(f)
    except Exception:
        d = {}
    d[path] = dict(res, v=PALV)
    if len(d) > 50:   # хватит последних
        d = dict(list(d.items())[-50:])
    os.makedirs(CACHE, exist_ok=True)
    with open(LIVE, "w") as f:
        json.dump(d, f)


def scan(override):
    path = media(override) if override else find_wallpaper()
    if not path:
        return {"ok": False, "error": "wallpaper not found"}
    if animated(path):
        lv = live_get(path)
        if lv:
            return lv
    key = f"{path}|{os.path.getmtime(path)}"
    cf = os.path.join(CACHE, "wallcolors.json")
    try:
        with open(cf) as f:
            c = json.load(f)
        if c.get("key") == key and c.get("v") == PALV:   # старый кэш без долей — пересчитать
            return c
    except Exception:
        pass
    im = pixels(path)
    if im is None:
        return {"ok": False, "path": path, "error": "cannot read " + os.path.basename(path)}
    res = {"ok": True, "path": path, **palette(im), "key": key, "v": PALV}
    os.makedirs(CACHE, exist_ok=True)
    with open(cf, "w") as f:
        json.dump(res, f)
    return res


class Live:
    """Одни обои — один цвет. Сцена шевелится, и каждый новый кадр даёт чуть другие цвета, поэтому экран снимаем
    один раз: SHOTS кадров, палитра по всем сразу, результат — в кэш навсегда. Показываем его, только если успели
    вскоре после смены обоев; позже — лишь запоминаем на следующий раз, чтобы цвет не менялся посреди работы."""
    SETTLE, GAP, SHOTS, WINDOW = 6, 2, 3, 20   # с: дать сцене загрузиться; между кадрами; кадров; когда ещё можно сменить цвет
    CLEAR = 1.5   # с: столько экран должен простоять пустым — закрытое окно ещё гаснет, а воркспейс уезжает

    def __init__(self):
        self.key = None

    def pick(self, r, now):
        """r — ответ scan(); -> что показывать"""
        if not r.get("ok"):
            return r
        path = r["path"]
        if not animated(path):
            self.key = None
            return r
        key = (path, os.path.getmtime(path))
        if key != self.key:
            self.key, self.res, self.t0, self.next, self.shots = key, r, now, now + self.SETTLE, []
            self.clear_at = None
            # снято раньше, без этих проверок (в кадр могло попасть гаснущее окно), — переснять, но показывать пока старое
            self.done, self.old = bool(r.get("clean")), bool(r.get("live"))
        if not self.done and now >= self.next:
            mon = screen_clear()
            if mon is None:
                self.clear_at = None
                self.next = now + (0 if now - self.t0 < self.WINDOW else 2)   # спешить уже некуда
                return self.res
            if self.clear_at is None:
                self.clear_at = now
            if now - self.clear_at < self.CLEAR:
                return self.res
            self.next = now + self.GAP
            im = screen_frame(mon)
            if screen_clear() is None:   # пока снимали, что-то открылось
                self.clear_at = im = None
            if im is not None and max(hi - lo for lo, hi in im.getextrema()) > 16:   # ровная заливка — сцена ещё не нарисована
                self.shots.append(im)
            if len(self.shots) >= self.SHOTS:
                self.done = True
                res = {"ok": True, "path": path, **palette(glue(self.shots)), "live": True, "clean": True}
                self.shots = []
                live_put(path, res)
                if now - self.t0 <= self.WINDOW and not self.old:
                    self.res = res
        return self.res


def glue(ims):
    """кадры друг под другом: палитра считается сразу по всем"""
    from PIL import Image
    o = Image.new("RGB", (max(i.width for i in ims), sum(i.height for i in ims)))
    y = 0
    for i in ims:
        o.paste(i, (0, y))
        y += i.height
    return o


def main():
    a = sys.argv[1:]
    get = lambda k, d="": a[a.index(k) + 1] if k in a and a.index(k) + 1 < len(a) else d
    if a and a[0] == "watch":
        # один процесс: раз в --every с ищет обои; строка JSON — только когда они сменились
        import time
        every = float(get("--every", "1.5"))
        last, live, misses = None, Live(), 0
        while True:
            try:
                r = live.pick(scan(get("--file")), time.monotonic())
                # обойщик переписывает свой конфиг — обои на миг «пропадают»: верим только третьему разу подряд
                misses = 0 if r.get("ok") else misses + 1
                k = (r.get("path"), r.get("ok"), r.get("hue"), round(r.get("sat", 0), 2), round(r.get("l", 0), 2))
                if k != last and (r.get("ok") or misses >= 3 or last is None):
                    last = k
                    print(json.dumps(r), flush=True)
            except Exception as e:
                print(json.dumps({"ok": False, "error": str(e)[:200]}), flush=True)
            time.sleep(every)
    print(json.dumps(scan(get("--file"))))


if __name__ == "__main__":
    main()
