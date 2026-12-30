#!/usr/bin/env python3
"""Яркость того, что под баром и под окнами оболочки, для авто-прозрачности (common/Theme.qml).

Раз в секунду-полторы (и сразу после смены воркспейса / окна) снимает grim-ом полосу бара и середину экрана сфокусированного монитора
и печатает строку JSON: {"bar": L, "winHi": L, "winLo": L} — яркость в sRGB (0..1; бар — медиана, окна — 85-й / 15-й процентиль): композитор смешивает
полупрозрачный фон с тем, что под ним, именно в sRGB — в линейной яркости оценка «что под баром»
зависела бы от текущей плотности, и регулятор качался бы.
В кадре есть и сама оболочка (фон бара, текст): медиана отбрасывает текст, а вклад фона
QML вычитает сам — он знает, какая плотность была на экране.

stdin (строки JSON, когда что-то меняется): {"barH": 34, "skip": [x0, x1], "pause": false}
  barH — высота бара в px; skip — доли ширины, которые в полосе бара не считать (картинка бара);
  pause — открыто меню бара: середину не снимать (меню — попап, в списке слоёв Hyprland его нет);
  own — {монитор: [[x, y, w, h], ...]} открытые окна оболочки, A / Lb — плотность и яркость их фона:
  тогда мерим под ними и вычитаем их фон;
  spots — {ключ: {"r": [x, y, w, h] на всём столе, "n": номер показа, "A": плотность}} окна не посреди экрана
  (уведомления, громкость, карточки), у каждого своя плотность: новый показ — замер сразу, до отрисовки,
  потом (A >= 0) — под раскрытым окном. Ответ: {"spots": {ключ: [hi, lo, n, новый показ?]}}.
При полноэкранном окне (игра) ничего не снимает.
"""
import json
import os
import select
import socket
import subprocess
import sys
import time

BAR_EVERY = 1.0    # с: полоса бара
WIN_EVERY = 1.5    # с: середина экрана (под окнами)
AFTER_EVENT = 0.3  # с: после смены окна — замер почти сразу
AFTER_WS = 1.3     # с: после смены воркспейса — когда доиграет анимация переключения
OWN_EVERY = 0.7    # с: под открытыми окнами оболочки
AFTER_OWN = 0.25   # с: окно открылось / сдвинулось — замер почти сразу

params = {"barH": 34, "skip": None, "pause": False, "own": {}, "A": 0.0, "Lb": 0.0, "spots": {}}

# окна оболочки посреди экрана: пока какое-то открыто, середину не снимаем — в кадр попал бы
# их собственный фон, и плотность гонялась бы сама за собой (окна моргали)
OWN_LAYERS = {"qs-launcher", "qs-settings", "qs-windows", "qs-screenshot", "qs-sharepicker",
              "qs-recframe", "qs-notifications", "volume-osd", "qs-layout-osd", "qs-keybinds"}


def own_window_open(mon_name):
    layers = hypr("layers") or {}
    for lv in (layers.get(mon_name) or {}).get("levels", {}).values():
        if any(l.get("namespace") in OWN_LAYERS and l.get("w", 0) > 4 for l in lv):
            return True
    return False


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


def spot_lum(spot, fresh):
    """яркость под окном-«точкой»: до отрисовки — как есть, потом — за вычетом его фона"""
    x, y, w, h = spot["r"]
    img = grab(f"{x},{y} {w}x{h}")
    if not img:
        return None
    st = 2 if h < 150 else 5
    if fresh:
        return median_lum(img, None, st, st, (0.92, 0.08))
    return under_lum(img, float(spot["A"]), float(params.get("Lb") or 0), (0.92, 0.08), st, st)


def hypr(cmd):
    try:
        return json.loads(subprocess.run(["hyprctl", "-j", cmd], capture_output=True, timeout=2).stdout)
    except Exception:
        return None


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


def median_lum(img, skip=None, sx=6, sy=1, q=None):
    """медиана яркости sRGB по каждому sx-му пикселю каждой sy-й строки (текст — меньшинство, отбрасывается);
    q — вместо медианы список долей (0..1): яркость, светлее которой лишь 1-q пикселей"""
    w, h, px = img
    vals = []
    for y in range(0, h, sy):
        row = y * w * 3
        for x in range(0, w, sx):
            if skip and skip[0] <= x / w < skip[1]:
                continue
            i = row + x * 3
            vals.append(0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2])
    if not vals:
        return None
    vals.sort()
    if q:
        return [vals[min(len(vals) - 1, int(f * len(vals)))] / 255 for f in q]
    return vals[len(vals) // 2] / 255


def under_lum(img, A, Lb, q, sx=4, sy=4):
    """яркость того, что ПОД нашим окном: на экране C = A*Lb + (1-A)*B, отсюда B. Текст и рамки окна
    ярче (тёмная тема) или темнее (светлая) любого возможного фона — их отбрасываем"""
    if A > 0.95:
        return None
    w, h, px = img
    lo, hi = A * Lb, A * Lb + (1 - A)
    vals = []
    for y in range(0, h, sy):
        row = y * w * 3
        for x in range(0, w, sx):
            i = row + x * 3
            c = (0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2]) / 255
            if c > hi + 0.02 or c < lo - 0.02:
                continue
            vals.append(max(0.0, min(1.0, (c - lo) / (1 - A))))
    if len(vals) < 20:
        return None
    vals.sort()
    return [vals[min(len(vals) - 1, int(f * len(vals)))] for f in q]


def main():
    so = events()
    buf = b""
    state = {"dirty": True, "mon": None, "full": False}
    next_bar = next_win = next_spot = 0.0
    seen = {}        # окна-«точки»: ключ -> номер показа, для которого замер уже был
    last_poll = 0.0
    ws_until = 0.0   # до этого момента идёт анимация смены воркспейса
    while True:
        spots = params.get("spots") or {}
        seen = {k: n for k, n in seen.items() if k in spots}
        got = {}
        for k, s in spots.items():
            if seen.get(k) != s["n"]:   # окно показывают — оно ещё не нарисовано (и в полноэкранной игре: один кадр)
                seen[k] = s["n"]
                v = spot_lum(s, True)
                if v:
                    got[k] = [round(v[0], 4), round(v[1], 4), s["n"], 1]
        if got:
            print(json.dumps({"spots": got}), flush=True)
        now = time.monotonic()
        # без сокета событий — перечитываем раз в 5 с
        if state["dirty"] or (so is None and now - last_poll > 5):
            mons = hypr("monitors") or []
            state["mon"] = next((m for m in mons if m.get("focused")), None)
            state["full"] = bool((hypr("activewindow") or {}).get("fullscreen"))
            state["dirty"] = False
            last_poll = now
        mon = state["mon"]
        out = {}
        if mon and not state["full"]:
            x, y = mon["x"], mon["y"]
            sc = mon.get("scale") or 1
            W, H = round(mon["width"] / sc), round(mon["height"] / sc)
            if now >= next_bar:
                next_bar = now + BAR_EVERY
                img = grab(f"{x},{y} {W}x{max(4, int(params.get('barH') or 34))}")
                if img:
                    out["bar"] = median_lum(img, params.get("skip"))
            own = (params.get("own") or {}).get(mon.get("name")) or []
            if own and now >= next_win:
                # окна оболочки открыты: мерим прямо под ними, вычитая их фон (как бар — себя)
                next_win = now + OWN_EVERY
                A, Lb = float(params.get("A") or 0), float(params.get("Lb") or 0)
                hi_lo = []
                for rx, ry, rw, rh in own:
                    img = grab(f"{x + rx},{y + ry} {rw}x{rh}")
                    v = img and under_lum(img, A, Lb, (0.85, 0.15))
                    if v:
                        hi_lo.append(v)
                if hi_lo:
                    out["winHi"], out["winLo"] = max(v[0] for v in hi_lo), min(v[1] for v in hi_lo)
                    out["under"] = 1
            elif now >= next_win:
                next_win = now + WIN_EVERY
                img = None if params.get("pause") or own_window_open(mon.get("name")) else grab(f"{x + W // 4},{y + H // 5} {W // 2}x{H * 3 // 5}")
                if img:
                    # окна лежат где угодно, а текст не читается на самых светлых (тёмная тема) / тёмных (светлая)
                    # кусках, а не на «среднем»: тёмный Dolphin со светлыми пятнами давал медиану ~0 и прозрачность
                    out["winHi"], out["winLo"] = median_lum(img, None, 12, 12, (0.85, 0.15))
        out = {k: round(v, 4) for k, v in out.items() if v is not None}
        steady = {k: s for k, s in spots.items() if s.get("A", -1) >= 0} if not state["full"] else {}
        if steady and now >= next_spot:
            next_spot = now + OWN_EVERY
            got = {}
            for k, s in steady.items():
                v = spot_lum(s, False)
                if v:
                    got[k] = [round(v[0], 4), round(v[1], 4), s["n"], 0]
            if got:
                out["spots"] = got
        if out:
            print(json.dumps(out), flush=True)
        # ждём до следующего замера, просыпаясь на параметры от QML и события Hyprland
        wait = max(0.05, min([next_bar, next_win] + ([next_spot] if steady else [])) - time.monotonic())
        r = select.select([0] + ([so] if so else []), [], [], wait)[0]
        if 0 in r:
            before = json.dumps(params.get("own"), sort_keys=True)
            read_params()
            if json.dumps(params.get("own"), sort_keys=True) != before:
                next_win = min(next_win, time.monotonic() + AFTER_OWN)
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
            for ev in lines:
                name = ev.split(b">>", 1)[0]
                if name in (b"focusedmon", b"fullscreen", b"monitoradded", b"monitorremoved", b"activewindowv2"):
                    state["dirty"] = True
                if name in (b"workspace", b"workspacev2", b"focusedmon"):
                    # переключение: кадры посреди анимации не берём — ждём её конца (и плановый замер тоже)
                    t = time.monotonic() + AFTER_WS
                    next_win = max(next_win, t) if next_win > time.monotonic() else t
                    next_bar = max(next_bar, t) if next_bar > time.monotonic() else t
                    ws_until = t
                elif name in (b"activewindowv2", b"openwindow", b"closewindow") and time.monotonic() >= ws_until:
                    next_win = min(next_win, time.monotonic() + AFTER_EVENT)
                    next_bar = min(next_bar, time.monotonic() + AFTER_EVENT)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
