#!/usr/bin/env python3
# Карточка для веб-строки лаунчера: python3 webinfo.py "запрос"
# Печатает JSON построчно: каждая строка — полная карточка на данный момент (что успело прийти),
# последняя — итоговая ("done": true). Части: википедия (заголовок, описание, вступление, картинки),
# пакет в pacman/AUR (установлен ли), Flathub (иконка, скриншоты, описание для программ).
# Картинки: {"p": путь к превью, "big": ссылка на большую} — превью качаются в $XDG_RUNTIME_DIR/qs-launcher-web/
# (у Qt нет User-Agent — Википедия такие режет).
# python3 webinfo.py --fetch URL — скачать большую картинку, напечатать путь.
import concurrent.futures as cf
import hashlib
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.parse
import urllib.request

# описательный User-Agent по правилам Wikimedia (безликие режут лимитом 429)
UA = "QsLauncherCard/1.0 (https://quickshell.org; personal desktop launcher) python-urllib/3"
CACHE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "qs-launcher-web")
os.makedirs(CACHE, exist_ok=True)


def get(url, data=None, timeout=5):
    req = urllib.request.Request(url, data=data, headers={"User-Agent": UA})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


NET_FAIL = []   # запросы, на которые сеть/сервер не ответили: «не нашлось» и «не дозвонились» — разные вещи


def jget(url, data=None):
    try:
        return json.loads(get(url, data))
    except urllib.error.HTTPError as e:
        if e.code == 429 or e.code >= 500:
            NET_FAIL.append(url)
    except OSError:   # нет сети, таймаут, обрыв (URLError — тоже OSError)
        NET_FAIL.append(url)
    except Exception:
        pass
    return None


def fetch_img(url, timeout=8):
    if not url:
        return ""
    ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower()
    if ext not in (".png", ".jpg", ".jpeg", ".webp", ".gif"):
        ext = ".img"
    path = os.path.join(CACHE, hashlib.sha1(url.encode()).hexdigest()[:16] + ext)
    if not os.path.exists(path):
        try:
            b = get(url, timeout=timeout)
            tmp = path + ".%d.part" % threading.get_ident()
            with open(tmp, "wb") as f:
                f.write(b)
            os.replace(tmp, path)
        except Exception:
            return ""
    return path


# ---------- википедия ----------
JUNK = re.compile(r"logo|icon|flag|commons|symbol|wiki|edit|question|ambox|padlock|portal|stub|disambig|crystal|nuvola|oojs|signature", re.I)


def big_of(url, width, orig):
    # большая картинка для просмотра: оригинал, если не огромный, иначе превью шириной 1600
    if orig and (not width or width <= 2000):
        return orig
    # у Wikimedia только стандартные ширины превью (1600 даёт 400) — берём 1280
    return re.sub(r"/\d+px-", "/1280px-", url) if url else orig


def words(s):
    s = (s or "").lower().replace("ё", "е")
    return [w for w in re.split(r"[^\w]+", s) if w]


def relevant(q, *titles):
    # статья про то, что ищешь: каждое слово запроса есть в названии статьи (или в названии-перенаправлении);
    # слова сравниваем по началу — падежи/окончания не мешают ("охлобыстина" ~ "Охлобыстин")
    qw = words(q)
    if not qw:
        return False
    for t in titles:
        tw = words(t)
        if tw and all(any(a[:max(4, len(a) - 2)] == b[:max(4, len(a) - 2)] or a == b for b in tw) for a in qw):
            return True
    return False


def wiki(q, lang):
    api = f"https://{lang}.wikipedia.org/w/api.php?"
    # поиск по тексту находит что угодно (имя упомянуто в чужой статье) — берём только подходящую по названию
    s = jget(api + urllib.parse.urlencode({"action": "query", "format": "json", "formatversion": "2", "list": "search",
                                            "srsearch": q, "srlimit": "8", "srprop": "redirecttitle"}))
    hits = ((s or {}).get("query") or {}).get("search") or []
    pick = next((h["title"] for h in hits if relevant(q, h.get("title"), h.get("redirecttitle"))), None)
    if not pick:
        return None
    p = {"action": "query", "format": "json", "formatversion": "2", "titles": pick,
         "prop": "extracts|pageimages|description|info", "exintro": "1", "explaintext": "1",
         "exsentences": "5", "piprop": "thumbnail|name|original", "pithumbsize": "480", "inprop": "url", "redirects": "1"}
    d = jget(api + urllib.parse.urlencode(p))
    pages = ((d or {}).get("query") or {}).get("pages") or []
    if not pages or pages[0].get("missing"):
        return None
    pg = pages[0]
    th, og = pg.get("thumbnail") or {}, pg.get("original") or {}
    return {"title": pg.get("title", ""), "desc": pg.get("description", ""), "extract": re.sub(r"\s*\([\s,;]*\)", "", pg.get("extract") or "").strip(),      # от вырезанного произношения остаются пустые скобки
            "url": pg.get("fullurl", ""), "lang": lang, "pageimage": pg.get("pageimage", ""), "api": api,
            "pics": [{"u": th["source"], "big": big_of(th["source"], og.get("width"), og.get("source"))}] if th.get("source") else []}


def wiki_more(w):
    # остальные картинки статьи (фото, без значков и флагов): по порядку статьи и с её подписями
    head = {"action": "query", "format": "json", "formatversion": "2", "prop": "imageinfo", "iiprop": "url|size|mime", "iiurlwidth": "500"}
    key = lambda t: t.split(":", 1)[-1].replace("_", " ")
    lead = key(w["pageimage"]) if w["pageimage"] else ""
    ml = jget(w["api"].split("/w/")[0] + "/api/rest_v1/page/media-list/" + urllib.parse.quote(w["title"].replace(" ", "_"), safe=""))
    caps = {}
    for it in (ml or {}).get("items") or []:
        t = it.get("title", "")
        if it.get("type") == "image" and not t.lower().endswith(".svg") and not JUNK.search(t) and key(t) != lead:
            caps[key(t)] = re.sub(r"\[\w+\]", "", ((it.get("caption") or {}).get("text") or "")).strip()
    names = sorted(list(caps)[:14], key=lambda k: not caps[k])[:10]        # с подписью — вперёд, порядок статьи сохраняется
    p = dict(head, titles="|".join("File:" + n for n in names)) if names else dict(head, titles=w["title"], generator="images", gimlimit="40")
    d = jget(w["api"] + urllib.parse.urlencode(p))
    out = []
    order = {n: i for i, n in enumerate(names)}
    for im in sorted(((d or {}).get("query") or {}).get("pages") or [], key=lambda x: order.get(key(x.get("title", "")), 99)):
        t = im.get("title", "")
        ii = (im.get("imageinfo") or [{}])[0]
        if ii.get("mime") not in ("image/jpeg", "image/png", "image/webp"):
            continue
        if JUNK.search(t) or lead and lead == key(t):
            continue
        iw, ih = ii.get("width", 0), ii.get("height", 0)
        if iw < 300 or ih < 160 or not 0.45 < iw / ih < 3:
            continue
        u = ii.get("thumburl") or ii.get("url")
        out.append({"u": u, "big": big_of(u, iw, ii.get("url")), "w": iw, "h": ih, "t": caps.get(key(t), "")})
    return out[:4]


# ---------- пакеты: официальные репозитории (локальная база pacman) и AUR ----------
def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=4).stdout
    except Exception:
        return ""


def candidates(*names):
    seen = []
    for n in names:
        if not n:
            continue
        n = re.sub(r"\s*\(.*?\)", "", n).strip().lower()
        for c in (n.replace(" ", "-"), n.replace(" ", "")):
            for v in (c, c + "-desktop", c + "-bin"):
                if re.fullmatch(r"[a-z0-9@._+-]+", v) and v not in seen:
                    seen.append(v)
    return seen[:12]


def packages(cands):
    if not cands:
        return None
    installed = set(run(["pacman", "-Qq"] + cands).split())
    # одним вызовом: pacman печатает найденные пакеты блоками через пустую строку
    found = {}
    for block in run(["pacman", "-Si"] + cands).split("\n\n"):
        f = dict(re.findall(r"^(\w[\w ]*?)\s*:\s*(.*)$", block, re.M))
        if f.get("Name"):
            found.setdefault(f["Name"], f)
    for c in cands:
        if c in found:
            f = found[c]
            return {"src": f.get("Repository", "repo"), "name": c, "ver": f.get("Version", ""),
                    "desc": f.get("Description", ""), "url": f.get("URL", ""), "installed": c in installed}
    d = jget("https://aur.archlinux.org/rpc/v5/info?" + urllib.parse.urlencode([("arg[]", c) for c in cands]))
    res = {r["Name"]: r for r in (d or {}).get("results") or []}
    for c in cands:
        if c in res:
            r = res[c]
            return {"src": "aur", "name": c, "ver": r.get("Version", ""), "desc": r.get("Description") or "",
                    "url": r.get("URL") or "", "votes": r.get("NumVotes", 0), "installed": c in installed}
    return None


# ---------- flathub: иконка и скриншоты программ ----------
def norm(s):
    return re.sub(r"[^a-zа-яё0-9]", "", (s or "").lower())


def flathub(n, keys):
    d = jget("https://flathub.org/api/v2/search", json.dumps({"query": n}).encode())
    for h in ((d or {}).get("hits") or [])[:5]:
        if norm(h.get("name")) in keys:
            a = jget("https://flathub.org/api/v2/appstream/" + urllib.parse.quote(h["app_id"])) or {}
            shots = []
            for s in a.get("screenshots") or []:
                sz = s.get("sizes") or []
                if isinstance(sz, dict):   # старый формат: {"624x351": url}
                    sz = [{"width": k.split("x")[0], "height": k.split("x")[-1], "src": v} for k, v in sz.items()]
                sz = [x for x in sz if x.get("src")]
                if not sz:
                    continue
                wd = lambda x: int(x.get("width") or 0)
                small = min(sz, key=lambda x: abs(wd(x) - 624))
                big = max(sz, key=wd)
                shots.append({"u": small["src"], "big": big["src"], "w": wd(small), "h": int(small.get("height") or 0), "t": s.get("caption") or ""})
                if len(shots) >= 3:
                    break
            return {"name": h.get("name", ""), "summary": h.get("summary", ""), "dev": a.get("developer_name", ""),
                    "app_id": h["app_id"], "icon": {"u": h["icon"], "big": h["icon"]} if h.get("icon") else None,
                    "shots": shots}
    return None


# ---------- сборка: всё параллельно, карточка печатается по мере готовности ----------
def main():
    q = " ".join(sys.argv[1:]).strip()
    # тот же запрос недавно — отдаём из кэша (меньше запросов к Википедии)
    cf_path = os.path.join(CACHE, "q2-" + hashlib.sha1(q.lower().encode()).hexdigest()[:16] + ".json")
    try:
        if time.time() - os.path.getmtime(cf_path) < 6 * 3600:
            with open(cf_path) as f:
                sys.stdout.write(f.read().strip() + "\n")
            return
    except OSError:
        pass

    lang = "ru" if re.search(r"[а-яё]", q, re.I) else "en"
    st = {"q": q, "wiki": None, "flat": None, "pkg": None, "done": False}
    lock = threading.Lock()

    def emit():
        with lock:
            line = json.dumps(st, ensure_ascii=False)
            sys.stdout.write(line + "\n")
            sys.stdout.flush()
        return line

    ex = cf.ThreadPoolExecutor(16)

    def imgs(lst):
        # превью параллельно; в карточку попадают только скачавшиеся
        paths = list(ex.map(lambda x: fetch_img(x["u"]), lst))
        return [dict(x, p=p) for x, p in zip(lst, paths) if p]

    def do_wiki():
        w = wiki(q, lang) or (wiki(q, "en") if lang == "ru" else None)
        # подсказки вроде «фильм дурак смотреть онлайн»: статьи по всей фразе нет — отбрасываем слова с конца
        # («… смотреть онлайн», «… актеры»), но не короче двух слов, чтобы не уйти в слишком общее
        ws = q.split()
        for n in range(len(ws) - 1, 1, -1):
            if w:
                break
            w = wiki(" ".join(ws[:n]), lang)
        if not w:
            return None
        more = ex.submit(wiki_more, w)
        pics = w.pop("pics")
        w["imgs"] = []
        st["wiki"] = w
        emit()                                  # текст статьи — сразу
        main = ex.submit(imgs, pics[:1])
        rest = more.result()
        # размеры и подписи известны раньше самих картинок: окно сразу встаёт по ним и потом не прыгает
        w["gal"] = [{k: x[k] for k in ("w", "h", "t")} for x in (rest[:3] if pics else rest[1:4])]
        emit()
        w["imgs"] = main.result()               # главная картинка
        if w["imgs"]:
            emit()
        w["imgs"] = w["imgs"] + imgs(rest[:4 - len(w["imgs"])])
        w.pop("gal")
        emit()                                  # остальные
        return w

    def do_flat(names):
        keys = {norm(n) for n in names if n}
        for n in names:
            if not n:
                continue
            f = flathub(n, keys)
            if f:
                f["iconPic"] = (imgs([f["icon"]]) or [None])[0] if f["icon"] else None
                f["shotPics"] = []
                st["flat"] = f
                emit()
                f["shotPics"] = imgs(f["shots"])
                emit()
                return f
        return None

    def do_pkg(names):
        p = packages(candidates(*names))
        if p and not st["pkg"]:
            st["pkg"] = p
            emit()
        return p

    fw = ex.submit(do_wiki)
    ff = ex.submit(do_flat, [q])
    fp = ex.submit(do_pkg, [q])
    w = fw.result()
    title = w["title"] if w and norm(w["title"]) != norm(q) else None
    # статья называется иначе, чем запрос ("телеграм" -> Telegram): ищем программу и пакет и по названию статьи
    late = []
    if title:
        if not ff.result():
            late.append(ex.submit(do_flat, [title]))
        if not fp.result():
            late.append(ex.submit(do_pkg, [title]))
    ff.result()
    fp.result()
    for f in late:
        f.result()
    if st["flat"] and not st["pkg"]:
        do_pkg([st["flat"]["name"]])
    ex.shutdown(wait=False)
    st["done"] = True
    if NET_FAIL and not (st["wiki"] or st["flat"] or st["pkg"]):
        st["failed"] = True   # лаунчер скажет «no connection» и попробует ещё раз
    if st["wiki"]:
        st["wiki"].pop("api", None)
    line = emit()
    if st["wiki"] or st["flat"] or st["pkg"]:
        try:
            os.makedirs(CACHE, exist_ok=True)
            with open(cf_path, "w") as f:
                f.write(line)
        except OSError:
            pass
    # большие версии картинок — заранее, отдельным фоновым процессом (лаунчер не ждёт):
    # по клику картинка откроется сразу в полном размере
    bigs = [x["big"] for x in ((st["wiki"] or {}).get("imgs") or []) + ((st["flat"] or {}).get("shotPics") or []) if x.get("big")]
    if bigs:
        sys.stdout.flush()
        subprocess.Popen([sys.executable, os.path.abspath(__file__), "--prefetch"] + bigs[:7],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)


if len(sys.argv) > 2 and sys.argv[1] == "--prefetch":
    with cf.ThreadPoolExecutor(6) as ex2:
        list(ex2.map(lambda u: fetch_img(u, timeout=20), sys.argv[2:]))
elif len(sys.argv) > 2 and sys.argv[1] == "--fetch":
    u = sys.argv[2]
    p = fetch_img(u, timeout=20)
    for wdt in (1280, 960, 640):   # такой ширины нет — пробуем поменьше
        if p or not re.search(r"/\d+px-", u):
            break
        p = fetch_img(re.sub(r"/\d+px-", "/%dpx-" % wdt, u), timeout=20)
    print(p)
else:
    main()
