#!/usr/bin/env python3
"""Бинды Hyprland с описаниями — для окна Keybinds (keybinds/ModKeybinds.qml).

Список берём у самого Hyprland (hyprctl binds -j): он полный и ровно такой, какой сейчас работает.
Что бинд делает, Hyprland с Lua-конфигом не говорит (вместо команды — номер), поэтому читаем и конфиг
(hyprland.lua или hyprland.conf и всё, что он подключает) и ищем там строку этого бинда.

Описание, по порядку:
  1. описание из самого бинда (bindd в .conf, description = "..." в Lua);
  2. комментарий в конце строки бинда;
  3. по таблице правил: у Hyprland конечный набор действий (exec, workspace, close, fullscreen…) —
     на каждое своя фраза, в неё подставляется то, что в скобках; для exec — имя приложения из его ярлыка;
  4. ничего не подошло — сама команда.

Печатает JSON: [{"keys": "Win + Q", "desc": "...", "cmd": "...", "run": [...] | null, "submap": ""}]
run — как выполнить бинд из лаунчера (hyprctl dispatch …); null — нельзя (функция Lua, выход из сессии).
"""
import glob, json, os, re, shlex, subprocess, sys

HOME = os.path.expanduser("~")
CONF = os.environ.get("XDG_CONFIG_HOME", HOME + "/.config")

MODBITS = [(64, "SUPER"), (4, "CTRL"), (8, "ALT"), (1, "SHIFT"), (2, "CAPS"), (16, "MOD2"), (32, "MOD3"), (128, "MOD5")]
MODNAME = {"SUPER": "Win", "CTRL": "Ctrl", "ALT": "Alt", "SHIFT": "Shift", "CAPS": "Caps", "MOD2": "Mod2", "MOD3": "Mod3", "MOD5": "Mod5"}
MODALIAS = {"SUPER": "SUPER", "WIN": "SUPER", "LOGO": "SUPER", "MOD4": "SUPER", "META": "SUPER",
            "CTRL": "CTRL", "CONTROL": "CTRL", "ALT": "ALT", "MOD1": "ALT", "SHIFT": "SHIFT",
            "CAPS": "CAPS", "MOD2": "MOD2", "MOD3": "MOD3", "MOD5": "MOD5"}
KEYNAME = {"mouse:272": "LMB", "mouse:273": "RMB", "mouse:274": "MMB", "mouse_down": "wheel down", "mouse_up": "wheel up",
           "Print": "PrtSc", "Return": "Enter", "space": "Space", "Tab": "Tab", "Escape": "Esc",
           "left": "←", "right": "→", "up": "↑", "down": "↓"}
WEAK = "\x00"   # метка «правило не уверено»: тогда лучше комментарий из конфига
DIRS = {"l": "left", "r": "right", "u": "up", "d": "down", "left": "left", "right": "right", "up": "up", "down": "down",
        "t": "up", "b": "down"}

# действия Glyph (hl.dsp.global("qs:…") и qs ipc call …)
GLYPH = {"launcher": "launcher", "windows": "all windows (grid)", "dict": "dictionary / translator", "ai": "AI chat",
         "shell toggleBar": "show / hide the bar", "screenshot shoot": "screenshot / screen recording",
         "launcher toggle": "launcher", "windows toggle": "all windows (grid)", "ai toggle": "AI chat",
         "settings toggle": "Glyph settings", "settings open": "Glyph settings"}


def run(cmd, timeout=3):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def combo(mods, key):
    """нормальная форма: (frozenset модификаторов, клавиша в нижнем регистре)"""
    return (frozenset(mods), key.strip().lower())


def show_keys(mods, key):
    order = [m for _, m in MODBITS if m in mods]
    k = KEYNAME.get(key, KEYNAME.get(key.lower(), key if len(key) > 1 else key.upper()))
    k = re.sub(r"^XF86", "", k)
    return " + ".join([MODNAME[m] for m in order] + [k])


# ---------------- ярлыки приложений: команда -> название ----------------
_apps = None


def apps():
    global _apps
    if _apps is not None:
        return _apps
    _apps = {}
    dirs = [os.environ.get("XDG_DATA_HOME", HOME + "/.local/share")] + \
        os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    for d in reversed(dirs):   # свои ярлыки — поверх системных
        for f in glob.glob(os.path.join(d, "applications", "**", "*.desktop"), recursive=True):
            name = exe = ""
            try:
                for line in open(f, errors="ignore"):
                    if line.startswith("[") and line.strip() != "[Desktop Entry]" and (name or exe):
                        break
                    if line.startswith("Name=") and not name:
                        name = line[5:].strip()
                    elif line.startswith("Exec=") and not exe:
                        exe = line[5:].strip()
            except OSError:
                continue
            fid = os.path.basename(f)[:-8].lower()
            if name:
                _apps["id:" + fid] = name
            if name and exe:
                w = first_word(exe)
                if w:
                    _apps.setdefault(w, name)
    return _apps


def first_word(cmd):
    """первое слово команды без env, sh -c, uwsm app --, flatpak run и путей"""
    try:
        w = shlex.split(cmd)
    except ValueError:
        w = cmd.split()
    while w:
        x = w[0]
        if "=" in x and not x.startswith("-") or x in ("env", "exec", "nohup", "setsid", "uwsm-app", "app2unit", "runapp"):
            w = w[1:]
        elif x == "uwsm" and len(w) > 2:
            w = w[w.index("--") + 1:] if "--" in w else w[2:]
        elif x in ("sh", "bash", "zsh") and len(w) > 2 and w[1] == "-c":
            return first_word(w[2])
        elif x == "flatpak" and len(w) > 2 and w[1] == "run":
            return w[-1].split(".")[-1].lower() if w[-1] else ""
        else:
            return os.path.basename(x)
    return ""


def describe_cmd(cmd):
    c = cmd.strip()
    m = re.search(r"\bqs\s+ipc\s+call\s+(\w+)\s+(\w+)", c)
    if m:
        k = m.group(1) + " " + m.group(2)
        return "Glyph: " + GLYPH.get(k, k)
    low = c.lower()
    if "hyprshutdown" in low or re.search(r"\bexit\(\)|dispatch\s+exit\b", low):
        return "log out (quit Hyprland)"
    if re.search(r"\b(systemctl|loginctl)\s+(poweroff|reboot|suspend|hibernate|lock-session)", low):
        return re.search(r"(poweroff|reboot|suspend|hibernate|lock-session)", low).group(1).replace("-", " ")
    if "grim" in low or "hyprshot" in low or "flameshot" in low:
        return "screenshot"
    if "wpctl" in low or "pactl" in low or "pamixer" in low:
        if "mute" in low:
            return "mute microphone" if "source" in low else "mute sound"
        return "volume up" if re.search(r"\d%?\+|\+\d|-i\b", low) else "volume down" if re.search(r"\d%?-|-\d|-d\b", low) else "sound"
    if "brightnessctl" in low or "light " in low:
        return "brightness up" if "+" in low else "brightness down" if "-" in low else "brightness"
    if "playerctl" in low:
        for k, v in (("play-pause", "play / pause"), ("next", "next track"), ("previous", "previous track"), ("stop", "stop")):
            if k in low:
                return "media: " + v
    w = first_word(c)
    a = apps()
    name = a.get("id:" + w.lower()) or a.get(w) or a.get(w.lower())   # kitty.desktop, а не kitty-open.desktop
    if name:
        return "open " + name
    return WEAK + "run " + (w or c)


# ---------------- Lua ----------------
def lua_tokens_end(s, i):
    """индекс за закрывающей скобкой вызова, начинающегося с s[i] == '(' (строки и комментарии учтены)"""
    d = 0
    n = len(s)
    while i < n:
        c = s[i]
        if c in "\"'":
            q = c
            i += 1
            while i < n and s[i] != q:
                i += 2 if s[i] == "\\" else 1
        elif s.startswith("[[", i):
            j = s.find("]]", i)
            i = n if j < 0 else j + 1
        elif s.startswith("--", i):
            j = s.find("\n", i)
            i = n if j < 0 else j
            continue
        elif c in "({[":
            d += 1
        elif c in ")}]":
            d -= 1
            if d == 0:
                return i + 1
        i += 1
    return n


def split_args(s):
    """аргументы вызова по запятым верхнего уровня"""
    out, d, cur, i, n = [], 0, "", 0, len(s)
    while i < n:
        c = s[i]
        if c in "\"'":
            q = c
            j = i + 1
            while j < n and s[j] != q:
                j += 2 if s[j] == "\\" else 1
            cur += s[i:j + 1]
            i = j + 1
            continue
        if c in "({[":
            d += 1
        elif c in ")}]":
            d -= 1
        if c == "," and d == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += c
        i += 1
    if cur.strip():
        out.append(cur.strip())
    return out


def strip_comments(s):
    return re.sub(r"--[^\n]*", "", s)


def lua_eval(expr, vars):
    """строковое выражение: "a" .. b .. "c" -> текст; неизвестное имя -> {имя}"""
    out = ""
    for t in re.finditer(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'|([A-Za-z_][\w.]*)', expr):
        if t.group(3):
            v = vars.get(t.group(3))
            out += v if v is not None else "{" + t.group(3) + "}"
        else:
            out += (t.group(1) if t.group(1) is not None else t.group(2)).replace('\\"', '"').replace("\\'", "'")
    return out


def lua_files(path, seen):
    if path in seen or not os.path.isfile(path):
        return []
    seen.add(path)
    out = [path]
    try:
        s = open(path, errors="ignore").read()
    except OSError:
        return out
    base = os.path.dirname(path)
    for m in re.finditer(r'\b(?:dofile|loadfile)\s*\(?\s*["\']([^"\']+)["\']', s):
        p = os.path.expanduser(m.group(1))
        out += lua_files(p if os.path.isabs(p) else os.path.join(base, p), seen)
    for m in re.finditer(r'\brequire\s*\(?\s*["\']([^"\']+)["\']', s):
        rel = m.group(1).replace(".", "/") + ".lua"
        for p in (os.path.join(base, rel), os.path.join(CONF, "hypr", rel)):
            out += lua_files(p, seen)
    for m in re.finditer(r'["\']([^"\']+\.lua)["\']', s):   # путь к файлу строкой (hl.source и т.п.)
        p = os.path.expanduser(m.group(1))
        out += lua_files(p if os.path.isabs(p) else os.path.join(base, p), seen)
    return out


def lua_binds(files):
    vars, res = {}, []
    for f in files:
        s = open(f, errors="ignore").read()
        for m in re.finditer(r'^\s*(?:local\s+)?([A-Za-z_]\w*)\s*=\s*(["\'])((?:(?!\2).)*)\2\s*(?:--.*)?$', s, re.M):
            vars.setdefault(m.group(1), m.group(3))
        for m in re.finditer(r"\bhl\.bind\s*\(", s):
            if s[s.rfind("\n", 0, m.start()) + 1:m.start()].lstrip().startswith("--"):
                continue   # закомментированный
            o = m.end() - 1
            e = lua_tokens_end(s, o)
            args = split_args(strip_comments(s[o + 1:e - 1]))
            if len(args) < 2:
                continue
            eol = s.find("\n", e)
            tail = s[e:eol if eol >= 0 else len(s)]
            cm = re.search(r"--\s*(.+?)\s*$", tail)
            comment = cm.group(1) if cm else ""
            first = s[m.start():s.find("\n", m.start())]
            if not comment:
                cm = re.search(r"\)\s*--\s*(.+?)\s*$", first) or re.search(r"--\s*(.+?)\s*$", first)
                comment = cm.group(1) if cm and "function" in first else comment
            opts = args[2] if len(args) > 2 else ""
            dm = re.search(r'description\s*=\s*["\']([^"\']+)', opts)
            keys = lua_eval(args[0], vars)
            parts = [p.strip() for p in keys.split("+")]
            mods, key = set(), parts[-1] if parts else ""
            for p in parts[:-1]:
                if p:
                    mods.add(MODALIAS.get(p.upper(), p.upper()))
            res.append({"mods": mods, "key": key, "action": args[1], "release": bool(re.search(r"release\s*=\s*true", opts)),
                        "comment": (dm.group(1) if dm else "") or comment, "vars": vars, "loop": "{" in key})
    return res, vars


def num_word(v):
    return v.strip().strip('"\'')


def lua_describe(a, vars, ws=None):
    """фраза по тексту действия Lua; ws — номер воркспейса для биндов из цикла"""
    t = re.sub(r"\s+", " ", a.strip())
    def arg_of(name):
        m = re.search(name + r"\s*=\s*(\"[^\"]*\"|'[^']*'|[\w.+-]+)", t)
        if not m:
            return None
        v = num_word(m.group(1))
        return str(ws) if ws is not None and not v.lstrip("+-").isdigit() and not v.startswith(("e", "r", "special")) else v
    if t.startswith("function"):
        if "zoom_factor" in t:
            z = re.search(r"zoom_factor\s*=\s*([\d.]+)", t)
            return "zoom (hold)" if z and float(z.group(1)) > 1 else "zoom off"
        body = re.sub(r"^function\s*\([^)]*\)\s*|\s*end$", "", t)
        # внутри функции — те же правила: смена лейаута, вызовы hl.dsp.*, команды
        if re.search(r"\blayout\s*=", body) or "tiled_layout" in body:
            names = sorted(set(re.findall(r'["\'](dwindle|master|scrolling|monocle|hy3|columns)["\']', body)))
            return "switch window layout" + (" (" + " / ".join(names) + ")" if names else "")
        m2 = re.search(r"hl\.dsp\.[\w.]+\s*\((?:[^()]|\([^()]*\))*\)", body)
        if m2:
            return lua_describe(m2.group(0), vars, ws)
        m2 = re.search(r"hl\.exec_cmd\s*\((.*?)\)\s*(?:$|\b(?:end|local|if|hl)\b)", body)
        if m2:
            return describe_cmd(lua_eval(m2.group(1), vars))
        return WEAK + "Lua function: " + (body[:60] + "…" if len(body) > 60 else body)
    m = re.match(r"hl\.dsp\.(\w+(?:\.\w+)?)\s*\((.*)\)$", t)
    if not m:
        return t
    fn, inner = m.group(1), m.group(2).strip()
    if fn == "exec_cmd":
        return describe_cmd(lua_eval(inner, vars))
    if fn == "global":
        g = lua_eval(inner, vars)
        return "Glyph: " + GLYPH.get(g.split(":", 1)[-1], g.split(":", 1)[-1]) if g.startswith("qs:") else "global shortcut " + g
    if fn == "exit":
        return "log out (quit Hyprland)"
    if fn == "dpms":
        act = arg_of("action") or "toggle"
        return {"on": "screen on", "off": "screen off", "toggle": "screen on / off"}.get(act, "screen " + act)
    if fn in ("window.close", "close"):
        return "close window"
    if fn in ("window.kill", "kill"):
        return "kill window"
    if fn in ("window.float", "float"):
        return "floating on / off"
    if fn in ("window.pin", "pin"):
        return "pin window (on every workspace)"
    if fn in ("window.fullscreen", "fullscreen"):
        return "fullscreen"
    if fn in ("window.pseudo", "pseudo"):
        return "pseudotile"
    if fn in ("window.drag", "drag"):
        return "move window with the mouse"
    if fn in ("window.resize", "resize"):
        return "resize window with the mouse"
    if fn in ("window.move", "move", "focus"):
        w, d = arg_of("workspace"), arg_of("direction")
        who = "move window" if fn != "focus" else None
        if w is not None:
            if w.startswith("special"):
                return (who + " to" if who else "show") + " special workspace"
            rel = re.match(r"^[emr]?([+-])\d+$", w)
            if rel:
                return (who + " to" if who else "go to") + (" next" if rel.group(1) == "+" else " previous") + " workspace"
            return (who + " to" if who else "go to") + " workspace " + w
        if d is not None:
            return (who if who else "focus") + " " + DIRS.get(d, d)
        return who or "focus"
    if fn in ("toggle_special", "workspace.toggle_special"):
        return "special workspace (scratchpad)"
    if fn == "layout":
        msg = lua_eval(inner, vars)
        return layout_msg(msg)
    return WEAK + fn.replace(".", " ").replace("_", " ") + ((" " + lua_eval(inner, vars)) if inner and '"' in inner else "")


def layout_msg(msg):
    p = msg.split()
    if not p:
        return "layout"
    if p[0] == "togglesplit":
        return "split direction"
    if p[0] in ("swapcol", "swapwindow") and len(p) > 1:
        return "swap column " + DIRS.get(p[1], p[1])
    if p[0] in ("colresize",) and len(p) > 1:
        return "column wider" if p[1].startswith("+") else "column narrower" if p[1].startswith("-") else "column width " + p[1]
    if p[0] == "focus" and len(p) > 1:
        return "focus column " + DIRS.get(p[1], p[1])
    if p[0] == "movewindowto" and len(p) > 1:
        return "move window " + DIRS.get(p[1], p[1])
    return WEAK + "layout: " + msg


def lua_resolve(a, vars, ws=None):
    """текст действия для hyprctl dispatch: имена переменных -> их строки, переменная цикла -> номер"""
    out, i = "", 0
    for m in re.finditer(r'"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|\b[A-Za-z_]\w*\b(?!\s*[(.=])', a):
        out += a[i:m.start()]
        w = m.group(0)
        if w[0] in "\"'":
            out += w
        elif w in vars:
            out += json.dumps(vars[w])
        elif ws is not None and re.search(r"(workspace|key)\s*=\s*$", out) is not None:
            out += str(ws)
        else:
            out += w
        i = m.end()
    return out + a[i:]


# ---------------- .conf ----------------
def conf_files(path, seen, vars):
    if path in seen or not os.path.isfile(path):
        return []
    seen.add(path)
    out = [path]
    for line in open(path, errors="ignore"):
        t = line.split("#", 1)[0].strip()
        m = re.match(r"\$(\w+)\s*=\s*(.*)$", t)
        if m:
            vars[m.group(1)] = m.group(2).strip()
        m = re.match(r"source\s*=\s*(.+)$", t)
        if m:
            for p in glob.glob(os.path.expanduser(subst(m.group(1).strip(), vars))):
                out += conf_files(p, seen, vars)
    return out


def subst(s, vars):
    return re.sub(r"\$(\w+)", lambda m: vars.get(m.group(1), m.group(0)), s)


def conf_binds(files, vars):
    res = []
    for f in files:
        for line in open(f, errors="ignore"):
            m = re.match(r"\s*bind(\w*)\s*=\s*(.*)$", line)
            if not m:
                continue
            body, _, comment = m.group(2).partition("#")
            flags = m.group(1)
            p = [x.strip() for x in subst(body, vars).split(",")]
            desc = ""
            if "d" in flags and len(p) >= 4:
                desc = p.pop(2)
            if len(p) < 3:
                continue
            mods = set()
            for x in re.split(r"[\s_+]+", p[0].upper()):
                if x:
                    mods.add(MODALIAS.get(x, x))
            res.append({"mods": mods, "key": p[1], "disp": p[2], "arg": ",".join(p[3:]).strip(),
                        "release": "r" in flags, "comment": desc or comment.strip()})
    return res


def conf_describe(disp, arg):
    d, a = disp.lower(), arg.strip()
    if d == "exec" or d == "execr":
        return describe_cmd(a)
    if d == "global":
        return "Glyph: " + GLYPH.get(a.split(":", 1)[-1], a) if a.startswith("qs:") else "global shortcut " + a
    simple = {"killactive": "close window", "forcekillactive": "kill window", "togglefloating": "floating on / off",
              "fullscreen": "fullscreen", "pseudo": "pseudotile", "pin": "pin window (on every workspace)",
              "togglesplit": "split direction", "exit": "log out (quit Hyprland)", "togglegroup": "group windows",
              "centerwindow": "center window", "movewindow": "move window with the mouse",
              "resizewindow": "resize window with the mouse"}
    if d in simple and not (d in ("movewindow",) and a):
        return simple[d]
    if d in ("workspace",):
        return "go to " + ("next" if a.startswith(("+", "e+", "r+")) else "previous" if a.startswith(("-", "e-", "r-")) else "") \
            + (" workspace" if a[:1] in "+-er" and not a.isdigit() else "workspace " + a)
    if d in ("movetoworkspace", "movetoworkspacesilent"):
        return "move window to workspace " + a + (" (stay)" if d.endswith("silent") else "")
    if d == "togglespecialworkspace":
        return "special workspace (scratchpad)" + (" " + a if a else "")
    if d == "movefocus":
        return "focus " + DIRS.get(a, a)
    if d in ("movewindow", "swapwindow"):
        return ("move" if d == "movewindow" else "swap") + " window " + DIRS.get(a, a)
    if d == "resizeactive":
        return "resize window " + a
    if d == "layoutmsg":
        return layout_msg(a)
    if d == "submap":
        return "submap " + a
    if d == "dpms":
        return {"on": "screen on", "off": "screen off"}.get(a.split()[0] if a else "", "screen on / off")
    return WEAK + (d + " " + a).strip()


# ---------------- сборка ----------------
GROUPS = ["apps", "Glyph", "windows", "layout", "workspaces", "media & system", "other"]


def group_of(desc, cmd):
    d = desc.lower()
    if d.startswith("glyph:"):
        return "Glyph"
    if d.startswith(("open ", "run ")):
        return "apps"
    if d.startswith("pin window"):
        return "windows"
    if "workspace" in d or "scratchpad" in d:
        return "workspaces"
    if re.search(r"layout|split|column", d):
        return "layout"
    if re.search(r"volume|mute|brightness|media:|\bscreen\b|log out|screenshot|zoom|sound|microphone|suspend|reboot|poweroff|lock", d):
        return "media & system"
    if re.search(r"window|focus|floating|fullscreen|pin|pseudotile|swap", d):
        return "windows"
    return "other"


def pick_desc(rule, comment):
    """правило уверено — его фраза (комментарии в конфигах часто заметки: «dwindle only»), иначе комментарий"""
    if not rule.startswith(WEAK):
        return rule
    return comment or rule.lstrip(WEAK)


# бинды, без которых шелл неполный: что делает, клавиши по умолчанию (как в hypr/glyph.lua), как узнать среди биндов
NEEDED = [
    ("launcher", "SUPER + R", "qs:launcher", r"qs:launcher\b|ipc call launcher (toggle|open)\b"),
    ("clipboard", "SUPER + ALT + V", "qs:clipboard", r"qs:clipboard\b|ipc call launcher clipboard\b"),
    ("all windows", "SUPER + A", "qs:windows", r"qs:windows\b|ipc call windows\b"),
    ("dictionary", "SUPER + D", "qs:dict", r"qs:dict\b|ipc call bar open dict\b"),
    ("AI chat", "SUPER + I", "qs:ai", r"qs:ai\b|ipc call ai\b"),
    ("screenshot", " + Print", "exec:qs ipc call screenshot shoot", r"ipc call screenshot\b"),
]


def check(out, is_lua):
    """--check: каких шелловских биндов нет — и строки, которые их добавят (Lua или .conf, как у человека)"""
    have = " \n".join((b.get("cmd") or "") for b in out)
    miss = []
    for what, keys, act, rx in NEEDED:
        if re.search(rx, have):
            continue
        if act.startswith("exec:"):
            lua = 'hl.bind("%s", hl.dsp.exec_cmd("%s"))' % (keys, act[5:])
            conf = "bind = %s, exec, %s" % (keys.replace(" + ", ", ").strip(", "), act[5:])
        else:
            lua = 'hl.bind("%s", hl.dsp.global("%s"))' % (keys, act)
            conf = "bind = %s, global, %s" % (keys.replace(" + ", ", ").strip(", "), act)
        mods, _, key = keys.rpartition(" + ")
        miss.append({"what": what, "keys": show_keys(set(mods.split(" + ")) - {""}, key.strip()) if mods.strip() else key.strip(),
                     "line": ("%s   -- Glyph: %s" % (lua, what)) if is_lua else ("%s   # Glyph: %s" % (conf, what))})
    print(json.dumps({"missing": miss, "lua": is_lua,
                      "lines": "\n".join(m["line"] for m in miss)}, ensure_ascii=False))


def main():
    try:
        hb = json.loads(run(["hyprctl", "-j", "binds"]) or "[]")
    except ValueError:
        hb = []
    lua = os.path.join(CONF, "hypr", "hyprland.lua")
    conf = os.path.join(CONF, "hypr", "hyprland.conf")
    cfg_lua, cfg_conf, lvars = [], [], {}
    if os.path.isfile(lua):
        cfg_lua, lvars = lua_binds(lua_files(lua, set()))
    if os.path.isfile(conf):
        cv = {}
        cfg_conf = conf_binds(conf_files(conf, set(), cv), cv)
    cfg = cfg_lua + cfg_conf
    used = set()
    out = []
    for b in hb:
        mods = {n for bit, n in MODBITS if b.get("modmask", 0) & bit}
        key = b.get("key") or ""
        if not key and b.get("keycode"):
            key = "code:%d" % b["keycode"]
        ck = combo(mods, key)
        disp, arg = b.get("dispatcher", ""), b.get("arg", "")
        lua_disp = re.match(r"HL\.Dispatcher\((\w+)\)", disp)
        rel = bool(b.get("release"))
        # строка конфига с этими клавишами (при нескольких — с тем же release, по порядку)
        cands = [i for i, c in enumerate(cfg) if i not in used and not c.get("loop") and combo(c["mods"], c["key"]) == ck]
        pick = next((i for i in cands if cfg[i]["release"] == rel), cands[0] if cands else None)
        ws = None
        if pick is None and key:   # бинд из цикла: та же раскладка модификаторов, клавиша — переменная
            for i, c in enumerate(cfg):
                if c.get("loop") and frozenset(c["mods"]) == frozenset(mods) and \
                        (not lua_disp or lua_disp.group(1) in c["action"] or lua_disp.group(1) == "move" and "move" in c["action"]):
                    pick = i
                    ws = 10 if key == "0" else int(key) if key.isdigit() else None
                    break
        c = cfg[pick] if pick is not None else None
        if pick is not None and not c.get("loop"):
            used.add(pick)
        desc, cmd, runv = b.get("description") or "", "", None
        if c is not None and "action" in c:          # Lua
            a = re.sub(r"\s+", " ", c["action"]).strip()
            desc = desc or pick_desc(lua_describe(a, c["vars"], ws), c["comment"])
            if a.startswith("function"):
                cmd = "Lua function"
            else:
                m = re.match(r"hl\.dsp\.exec_cmd\s*\((.*)\)$", a)
                cmd = lua_eval(m.group(1), c["vars"]) if m else lua_resolve(a, c["vars"], ws)
                runv = ["hyprctl", "dispatch", lua_resolve(a, c["vars"], ws)]
        elif c is not None:                            # .conf
            desc = desc or pick_desc(conf_describe(c["disp"], c["arg"]), c["comment"])
            cmd = (c["disp"] + " " + c["arg"]).strip()
            runv = ["hyprctl", "dispatch", c["disp"], c["arg"]] if c["arg"] else ["hyprctl", "dispatch", c["disp"]]
        else:                                          # строки в конфиге не нашли — по тому, что сказал Hyprland
            if lua_disp:
                desc = desc or {"focus": "focus / go to workspace", "move": "move window", "close": "close window",
                                "fullscreen": "fullscreen", "float": "floating on / off", "exec_cmd": "run a command"}.get(
                                    lua_disp.group(1), lua_disp.group(1).replace("_", " "))
                cmd = lua_disp.group(1)
            else:
                desc = desc or conf_describe(disp, arg).lstrip(WEAK)
                cmd = (disp + " " + arg).strip()
                runv = ["hyprctl", "dispatch", disp, arg] if arg else ["hyprctl", "dispatch", disp]
        if b.get("mouse") or key.startswith("mouse"):
            runv = None   # мышиные бинды (тащить окно) из лаунчера не выполнить
        if re.search(r"\bexit\b|hyprshutdown|poweroff|reboot|suspend|hibernate|dpms|\block|screen o", (cmd or "") + " " + (desc or "") + " " + disp, re.I):
            runv = None   # выход из сессии, сон, экран (DPMS), блокировка — только руками
        out.append({"keys": show_keys(mods, key) + (" (release)" if rel else ""), "desc": desc, "cmd": cmd,
                    "run": runv, "submap": b.get("submap", ""), "group": group_of(desc, cmd)})
    out.sort(key=lambda b: GROUPS.index(b["group"]))   # по разделам; внутри — как в конфиге (sort устойчивый)
    if "--check" in sys.argv:
        check(out, os.path.isfile(lua))
        return
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    main()
