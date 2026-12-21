#!/usr/bin/env python3
"""Яркость того, что под баром и под окнами оболочки, для авто-прозрачности (common/Theme.qml).

Раз в несколько секунд снимает grim-ом полосу бара и середину экрана сфокусированного монитора
и печатает строку JSON: {"bar": L, "win": L} — медиана яркости в sRGB (0..1): композитор смешивает
полупрозрачный фон с тем, что под ним, именно в sRGB — в линейной яркости оценка «что под баром»
зависела бы от текущей плотности, и регулятор качался бы.
В кадре есть и сама оболочка (фон бара, текст): медиана отбрасывает текст, а вклад фона
QML вычитает сам — он знает, какая плотность была на экране.

stdin (строки JSON, когда что-то меняется): {"barH": 34, "skip": [x0, x1]}
  barH — высота бара в px; skip — доли ширины, которые в полосе бара не считать (картинка бара).
При полноэкранном окне (игра) ничего не снимает.
"""
import json
import select
import subprocess
import sys
import time

BAR_EVERY = 3.0   # с
WIN_EVERY = 6.0

params = {"barH": 34, "skip": None}


def read_params():
    while select.select([sys.stdin], [], [], 0)[0]:
        line = sys.stdin.readline()
        if not line:
            sys.exit(0)   # оболочка закрыла stdin — выходим
        try:
            params.update(json.loads(line))
        except ValueError:
            pass


def hypr(cmd):
    try:
        return json.loads(subprocess.run(["hyprctl", "-j", cmd], capture_output=True, timeout=2).stdout)
    except Exception:
        return None


def grab(geom, scale=None):
    cmd = ["grim", "-g", geom, "-t", "ppm"]
    if scale:
        cmd += ["-s", str(scale)]
    cmd.append("-")
    try:
        data = subprocess.run(cmd, capture_output=True, timeout=3).stdout
    except Exception:
        return None
    # P6\nW H\n255\n<rgb>
    parts = data.split(b"\n", 3)
    if len(parts) < 4 or parts[0] != b"P6":
        return None
    w, h = map(int, parts[1].split())
    return w, h, parts[3]




def median_lum(img, skip=None, stride=3):
    w, h, px = img
    vals = []
    for y in range(h):
        row = y * w * 3
        for x in range(0, w, stride):
            if skip and skip[0] <= x / w < skip[1]:
                continue
            i = row + x * 3
            vals.append((0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2]) / 255)
    if not vals:
        return None
    vals.sort()
    return vals[len(vals) // 2]


def main():
    last_win = 0.0
    out = {}
    while True:
        read_params()
        mons = hypr("monitors") or []
        mon = next((m for m in mons if m.get("focused")), None)
        aw = hypr("activewindow") or {}
        if mon and not aw.get("fullscreen"):
            x, y = mon["x"], mon["y"]
            sc = mon.get("scale") or 1
            W, H = round(mon["width"] / sc), round(mon["height"] / sc)
            bh = max(4, int(params.get("barH") or 34))
            img = grab(f"{x},{y} {W}x{bh}")
            if img:
                out["bar"] = median_lum((img[0], img[1], img[2]), params.get("skip"))
            now = time.monotonic()
            if now - last_win >= WIN_EVERY:
                last_win = now
                img = grab(f"{x + W // 4},{y + H // 5} {W // 2}x{H * 3 // 5}", 0.1)
                if img:
                    out["win"] = median_lum(img, None, 1)
            if out:
                print(json.dumps({k: round(v, 4) for k, v in out.items() if v is not None}), flush=True)
        time.sleep(BAR_EVERY)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
