#!/usr/bin/env python3
"""Игрушка в лаунчере (Apps -> launcher -> toy): бонсай (cbonsai) и корова с фортуной (cowsay + fortune).
  toy.py has                       -> {"bonsai": true, "cow": true} — что установлено
  toy.py bonsai COLS ROWS SEED LIFE -> {"lines": [[[текст, класс], ...], ...]} — дерево в сетке COLS x ROWS
       классы: w — тёмное дерево, W — светлое, l — тёмные листья, L — светлые, "" — прочее (горшок)
  toy.py cow WIDTH                 -> {"text": "..."}
cbonsai рисует через ncurses (переходы курсора, цвета) даже в режиме -p, поэтому его вывод
собирается здесь маленьким разборщиком терминала в сетку символов."""
import json, os, re, shutil, subprocess, sys

CSI = re.compile(r"\x1b\[([?>=]?)([0-9;\-]*)([@-~])")   # cbonsai пишет и такое: ESC[3-1m


def vt(data, cols, rows):
    """экран после потока команд терминала: [(символ, класс)] по строкам"""
    grid = [[(" ", "")] * cols for _ in range(rows)]
    r = c = 0
    fg, bold = 39, False
    i, n = 0, len(data)

    def cls():
        if fg in (32, 92):
            return "L" if fg == 92 or bold else "l"
        if fg in (33, 93):
            return "W" if fg == 93 or bold else "w"
        return ""

    while i < n:
        ch = data[i]
        if ch == "\x1b":
            m = CSI.match(data, i)
            if m:
                priv, args, cmd = m.groups()
                nums = [int(x) if x.isdigit() else 0 for x in args.split(";")] if args else []
                a = nums[0] if nums else 0
                if priv:
                    pass
                elif cmd in "Hf":
                    r = (nums[0] if len(nums) > 0 and nums[0] else 1) - 1
                    c = (nums[1] if len(nums) > 1 and nums[1] else 1) - 1
                elif cmd == "d":
                    r = (a or 1) - 1
                elif cmd == "G" or cmd == "`":
                    c = (a or 1) - 1
                elif cmd == "A":
                    r -= a or 1
                elif cmd == "B":
                    r += a or 1
                elif cmd == "C":
                    c += a or 1
                elif cmd == "D":
                    c -= a or 1
                elif cmd == "J" and a == 2:
                    grid = [[(" ", "")] * cols for _ in range(rows)]
                elif cmd == "K" and 0 <= r < rows:
                    for x in range(max(0, c), cols):
                        grid[r][x] = (" ", "")
                elif cmd == "X" and 0 <= r < rows:
                    for x in range(max(0, c), min(cols, c + (a or 1))):
                        grid[r][x] = (" ", "")
                elif cmd == "b" and 0 <= r < rows and c > 0:   # повторить предыдущий символ
                    prev = grid[r][c - 1]
                    for _ in range(a or 1):
                        if 0 <= c < cols:
                            grid[r][c] = prev
                        c += 1
                elif cmd == "m":
                    for v in (nums or [0]):
                        if v == 0:
                            fg, bold = 39, False
                        elif v == 1:
                            bold = True
                        elif v == 22:
                            bold = False
                        elif 30 <= v <= 39 or 90 <= v <= 97:
                            fg = v
                i = m.end()
                continue
            # ESC ( B и прочие двухсимвольные
            i += 3 if i + 1 < n and data[i + 1] in "()" else 2
            continue
        if ch == "\b":
            c = max(0, c - 1)
        elif ch == "\r":
            c = 0
        elif ch == "\n":   # голый \n (без tty нет CRLF) — с начала строки
            r += 1
            c = 0
        elif ch >= " ":
            if 0 <= r < rows and 0 <= c < cols:
                grid[r][c] = (ch, cls() if ch != " " else "")
            c += 1
        i += 1
    return grid


def runs(row):
    """строка сетки -> куски одного класса"""
    out = []
    for ch, k in row:
        if out and out[-1][1] == k:
            out[-1][0] += ch
        else:
            out.append([ch, k])
    return out


def grow(cols, rows, seed, life):
    env = dict(os.environ, TERM="xterm-256color", COLUMNS=str(cols), LINES=str(rows))
    try:
        p = subprocess.run(["cbonsai", "-p", "-s", str(seed), "-L", str(life), "-M", "5", "-b", "1"],
                           capture_output=True, text=True, env=env, timeout=10, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        return None
    out = p.stdout
    # -p: после выхода из полноэкранного режима дерево печатается заново, обычными строками — берём его
    k = out.rfind("\x1b[?1049l")
    if k >= 0:
        out = out[k + len("\x1b[?1049l"):]
    return vt(out, cols, rows + 4)


def bonsai(cols, rows, seed, life):
    blank = lambda r: all(ch == " " for ch, _ in r)
    # крона упёрлась в верх (или в края) — её срезает, остаются голые ветки: берём самое большое дерево, что влезает
    def trim(g):
        g = list(g or [])
        while g and blank(g[0]):
            g.pop(0)
        while g and blank(g[-1]):
            g.pop()
        return g
    # life 6..44 от шелла = возраст; рост дерева — доля высоты панели, взрослое — во весь рост.
    # Перебираем размеры cbonsai, берём то, что ближе к нужной высоте и не срезано верхом/краями
    frac = max(0.35, min(1.0, (life - 6) / 34))
    want = frac * (rows - 1)
    key = "%d:%d:%d:%d" % (cols, rows, seed, round(want))
    cache = os.path.expanduser("~/.cache/glyph/bonsai-fit.json")
    try:
        memo = json.load(open(cache))
    except (OSError, ValueError):
        memo = {}
    if key in memo:   # уже подбирали: сразу то дерево
        g = trim(grow(cols, rows, *memo[key]))
        if g:
            return {"lines": [runs(r) for r in g]}
    best, bestd, pick = [], None, None
    for sd in range(seed, seed + 6):   # тот же росток, несколько вариантов формы — какой встанет во весь рост
        cut = 0
        for L in range(6, 90, 3):
            g = trim(grow(cols, rows, sd, L))
            if not g:
                continue
            if len(g) >= rows or any(r[0][0] != " " or r[-1][0] != " " for r in g):   # срезано верхом/краями
                cut += 1
                if cut >= 3:
                    break
                continue
            cut = 0
            d = abs(len(g) - want)
            if bestd is None or d < bestd or (d == bestd and len(g) > len(best)):
                best, bestd, pick = g, d, (sd, L)
        if bestd is not None and bestd < 1 and sd == seed:
            break
    if pick:
        memo = {k: v for k, v in list(memo.items())[-200:]}
        memo[key] = pick
        try:
            os.makedirs(os.path.dirname(cache), exist_ok=True)
            json.dump(memo, open(cache, "w"))
        except OSError:
            pass
    grid = best
    return {"lines": [runs(r) for r in grid]}


def cow(width):
    try:
        f = subprocess.run(["fortune", "-s"], capture_output=True, text=True, timeout=5).stdout.strip()
        if not f:
            f = "moo"
        t = subprocess.run(["cowsay", "-W", str(width)], input=f, capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.TimeoutExpired):
        t = ""
    return {"text": t.rstrip("\n")}


def main():
    a = sys.argv[1:]
    if not a or a[0] == "has":
        print(json.dumps({"bonsai": bool(shutil.which("cbonsai")),
                          "cow": bool(shutil.which("cowsay") and shutil.which("fortune"))}))
    elif a[0] == "bonsai":
        print(json.dumps(bonsai(int(a[1]), int(a[2]), int(a[3]), max(0, min(200, int(a[4]))))))
    elif a[0] == "cow":
        print(json.dumps(cow(int(a[1]) if len(a) > 1 else 36)))


main()
