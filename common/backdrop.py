#!/usr/bin/env python3
"""Яркость того, что под баром и под окнами оболочки, для авто-прозрачности (common/Theme.qml).

Снимает grim-ом полосу бара сфокусированного монитора (2 раза в секунду, а пока на экране что-то меняется — 4)
и места под открытыми окнами оболочки, печатает строки JSON. Яркость — в sRGB (0..1): композитор смешивает
полупрозрачный фон с тем, что под ним, именно в sRGB — в линейной яркости оценка «что под баром» зависела бы
от текущей плотности, и регулятор качался бы.

  {"bar": L} — медиана по полосе бара. В кадре и сам бар: текст медиана отбрасывает, вклад фона QML вычитает сам.
  {"spots": {ключ: [hi, lo, n, вид]}} — яркие / тёмные места под окном (90-й / 10-й процентиль): текст не читается
     на них, а не на «среднем». вид: 1 — окно только что показали, оно ещё не нарисовано (точный замер);
     0 — под раскрытым окном, его фон вычтен; 2 — то же, но на экране что-то сменилось (воркспейс, окна).

stdin (строки JSON, когда что-то меняется):
  barH — высота бара в px; skip — доли ширины, которые в полосе бара не считать (картинка бара);
  poke — счётчик: сменился — бар замерить сейчас же;
  spots — {ключ: {"r": [x, y, w, h] на всём столе, "n": номер показа, "A": плотность фона, "Lb": его яркость}}
     открытые окна оболочки (common/SpotDens.qml); A < 0 — окно ещё раскрывается, вычитать его фон рано.
При полноэкранном окне (игра) бар не снимает, окна — один кадр при показе.
"""
import json
import os
import select
import socket
import subprocess
import sys
import time

BAR_IDLE = 0.5     # с: полоса бара, когда ничего не происходит
BAR_FAST = 0.25    # с: … и пока яркость под баром меняется или только что сменилось окно
FAST_FOR = 3.0
CONFIRM = 0.07     # с: яркость прыгнула — тут же второй кадр: проезжающее под баром окно не считаем
SPOT_EVERY = 0.5   # с: под открытыми окнами оболочки
AFTER_EVENT = 0.1  # с: после смены окна
SETTLE = 0.7       # с: окна доезжают и гаснут — замер посреди этого не последний, перемеряем
BLOCK = 48         # px: место под раскрытым окном меряем квадратами

params = {"barH": 34, "skip": None, "poke": 0, "spots": {}}
inbuf = b""


def read_params():
    # свой буфер: с readline() вторая строка из той же порции застревала бы до следующей записи
    global inbuf
    chunk = os.read(0, 65536)
    if not chunk:
        sys.exit(0)   # оболочка закрыла stdin — выходим
    *lines, inbuf = (inbuf + chunk).split(b"\n")
    for line in lines:
        try:
            params.update(json.loads(line))
        except ValueError:
            pass


def hypr(cmd):
    try:
        return json.loads(subprocess.run(["hyprctl", "-j", *cmd.split()], capture_output=True, timeout=2).stdout)
    except Exception:
        return None


def curve_end(c):
    """доля времени, за которую кривая Безье доходит до 98.5% пути: у плавного конца хвост уже не виден"""
    if not c:
        return 1.0
    end = 1.0
    for i in range(100, -1, -1):
        s = i / 100
        if abs(1 - (3 * (1 - s) ** 2 * s * c["Y0"] + 3 * (1 - s) * s * s * c["Y1"] + s ** 3)) > 0.015:
            break
        end = 3 * (1 - s) ** 2 * s * c["X0"] + 3 * (1 - s) * s * s * c["X1"] + s ** 3
    return end


def ws_time():
    """сколько секунд едет смена воркспейса — из настроек анимаций Hyprland"""
    try:
        if not (hypr("getoption animations:enabled") or {}).get("int", 1):
            return 0.05
        anims, curves = hypr("animations")
        anims, curves = {a["name"]: a for a in anims}, {c["name"]: c for c in curves}
        t = 0.0
        for name in ("workspacesIn", "workspacesOut"):
            a = next((anims[n] for n in (name, "workspaces") if anims.get(n, {}).get("overridden")), anims["global"])
            if a.get("enabled"):
                t = max(t, a["speed"] / 10 * curve_end(curves.get(a.get("bezier"))))
        return min(t, 3.0) + 0.05
    except Exception:
        return 0.8


def events():
    """Сокет событий Hyprland: монитор и полноэкранность перечитываем только когда что-то сменилось."""
    sig, run = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"), os.environ.get("XDG_RUNTIME_DIR")
    if not sig or not run:
        return None
    try:
        so = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        so.connect(f"{run}/hypr/{sig}/.socket2.sock")
        so.setblocking(False)
        return so
    except OSError:
        return None


def grab(geom):
    # без -s: уменьшение в grim стоит ~50 мс CPU, а прочитать полный кадр и взять каждый N-й пиксель — ~10
    try:
        data = subprocess.run(["grim", "-g", geom, "-t", "ppm", "-"], capture_output=True, timeout=3).stdout
    except Exception:
        return None
    # P6\nW H\n255\n<rgb>
    parts = data.split(b"\n", 3)
    if len(parts) < 4 or parts[0] != b"P6":
        return None
    w, h = map(int, parts[1].split())
    return w, h, parts[3]


def lums(img, sx, sy, skip=None):
    """яркость sRGB каждого sx-го пикселя каждой sy-й строки"""
    w, h, px = img
    xs = [x * 3 for x in range(0, w, sx) if not (skip and skip[0] <= x / w < skip[1])]
    return [(0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2]) / 255
            for y in range(0, h, sy) for i in (y * w * 3 + x for x in xs)]


def at(vals, *q):
    vals.sort()
    return [vals[min(len(vals) - 1, int(f * len(vals)))] for f in q]


def blocks(img, st, keep):
    """под раскрытым окном: [яркие, тёмные] места по квадратам. Свои текст, значки и выделенная строка в кадре
    неотличимы от фона, когда окно почти прозрачное (белый текст принимали за яркие обои, и окно темнело само от
    себя). Но квадрат они целиком не закрывают: в тёмной теме фон — его тёмная часть, в светлой — светлая"""
    w, h, px = img
    cell = {}
    for y in range(0, h, st):
        for x in range(0, w, st):
            i = (y * w + x) * 3
            v = keep((0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2]) / 255)
            if v is not None:
                cell.setdefault((x // BLOCK, y // BLOCK), []).append(v)
    pairs = [at(v, 0.25, 0.75) for v in cell.values() if len(v) >= 6]
    return [at([p[0] for p in pairs], 0.9)[0], at([p[1] for p in pairs], 0.1)[0]] if len(pairs) >= 3 else None


def bar_lum(img):
    vals = lums(img, 12, 2, params.get("skip"))
    return at(vals, 0.5)[0] if vals else None


def spot_lum(spot, fresh):
    """яркие и тёмные места под окном: до отрисовки — как есть, потом — за вычетом его фона:
    на экране C = A*Lb + (1-A)*B, отсюда B. Текст и рамки окна ярче (тёмная тема) или темнее (светлая)
    любого возможного фона — их отбрасываем; что не отбросилось — см. blocks()"""
    x, y, w, h = spot["r"]
    A, Lb = float(spot["A"]), float(spot.get("Lb") or 0)
    if not fresh and A > 0.95:
        return None
    img = grab(f"{x},{y} {w}x{h}")
    if not img:
        return None
    st = max(2, round((img[0] * img[1] / 4000) ** 0.5))
    if fresh:
        vals = lums(img, st, st)
        return [round(v, 4) for v in at(vals, 0.9, 0.1)] if len(vals) >= 20 else None
    lo, hi = A * Lb, A * Lb + (1 - A)
    out = blocks(img, min(st, BLOCK // 5), lambda c: max(0.0, min(1.0, (c - lo) / (1 - A))) if lo - 0.02 <= c <= hi + 0.02 else None)
    return [round(v, 4) for v in out] if out else None


def say(**out):
    print(json.dumps(out), flush=True)


def main():
    so = events()
    buf = b""
    mon, full, dirty = None, False, True
    next_bar = next_spot = last_poll = 0.0
    settle = 0.0       # до этого момента окна на экране ещё доезжают после смены
    ws_until = 0.0     # до этого момента едет смена воркспейса: кадры посреди неё не берём
    fast_until = 0.0
    prev, tries = None, 0
    seen = {}          # окна: ключ -> номер показа, для которого замер уже был
    changed = set()    # окна, под которыми с последнего замера что-то могло смениться
    ws_wait = ws_time()
    poke = params["poke"]
    while True:
        spots = params.get("spots") or {}
        seen = {k: n for k, n in seen.items() if k in spots}
        # окно показывают — оно ещё не нарисовано; этот замер ждут, он первый
        got = {}
        for k, s in spots.items():
            if seen.get(k) != s["n"]:
                seen[k] = s["n"]
                changed.discard(k)
                if time.monotonic() < settle:
                    changed.add(k)   # под ним ещё едут или гаснут окна — потом перемерить
                v = spot_lum(s, True)
                if v:
                    got[k] = [*v, s["n"], 1]
        if got:
            say(spots=got)
        now = time.monotonic()
        # без сокета событий — перечитываем раз в 5 с
        if dirty or (so is None and now - last_poll > 5):
            mon = next((m for m in hypr("monitors") or [] if m.get("focused")), None)
            full = bool((hypr("activewindow") or {}).get("fullscreen"))
            dirty, last_poll = False, now
        if params["poke"] != poke:
            poke, prev = params["poke"], None
            next_bar = max(now, ws_until)
        if now >= next_bar:
            next_bar = now + (BAR_FAST if now < fast_until else BAR_IDLE)
            img = None
            if mon and not full:
                W = round(mon["width"] / (mon.get("scale") or 1))
                if mon.get("transform", 0) % 2:
                    W = round(mon["height"] / (mon.get("scale") or 1))
                img = grab(f"{mon['x']},{mon['y']} {W}x{max(4, int(params.get('barH') or 34))}")
            L = bar_lum(img) if img else None
            if L is not None:
                if prev is not None and abs(L - prev) > 0.04:
                    fast_until = now + FAST_FOR
                    tries += 1
                else:
                    tries = 0
                if 0 < tries < 6:
                    next_bar = time.monotonic() + CONFIRM
                else:
                    say(bar=round(L, 4))
                prev = L
        steady = {} if full else {k: s for k, s in spots.items() if s["A"] >= 0}
        if steady and now >= next_spot:
            next_spot = now + SPOT_EVERY
            got = {}
            for k, s in steady.items():
                v = spot_lum(s, False)
                if v:
                    got[k] = [*v, s["n"], 2 if k in changed else 0]
                    if now >= settle:
                        changed.discard(k)
            if got:
                say(spots=got)
        # ждём до следующего замера, просыпаясь на параметры от QML и события Hyprland
        wait = max(0.0, min([next_bar] + ([next_spot] if steady else [])) - time.monotonic())
        r = select.select([0] + ([so] if so else []), [], [], wait)[0]
        if 0 in r:
            read_params()
        if so and so in r:
            try:
                chunk = so.recv(65536)
            except OSError:
                chunk = b""
            if not chunk:
                so = None   # Hyprland перезапустился — дальше по таймеру
                continue
            buf += chunk
            *lines, buf = buf.split(b"\n")
            now = time.monotonic()
            for name in {ev.split(b">>", 1)[0] for ev in lines}:
                if name in (b"focusedmon", b"fullscreen", b"monitoradded", b"monitorremoved", b"activewindowv2"):
                    dirty = True
                if name == b"configreloaded":
                    ws_wait = ws_time()
                if name in (b"workspacev2", b"focusedmon"):
                    ws_until = now + ws_wait
                    settle = max(settle, ws_until)
                if name in (b"workspacev2", b"focusedmon", b"openwindow", b"closewindow", b"fullscreen", b"activewindowv2"):
                    changed.update(params.get("spots") or {})
                    settle = max(settle, now + SETTLE)
                    prev, fast_until = None, now + FAST_FOR
                    next_bar = max(ws_until, min(next_bar, now + AFTER_EVENT))
                    next_spot = max(ws_until, min(next_spot, now + AFTER_EVENT))


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
