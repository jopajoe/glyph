#!/usr/bin/env python3
"""«Не беспокоить» без звука: приложения (Telegram, мессенджеры, браузеры) играют звук уведомления сами,
сервер уведомлений им не мешает. Пока включён DND, шелл пишет сюда «notif <имя приложения>» на каждое
уведомление (кроме срочных). Звук этого приложения, появившийся за ~1.5 с до или после уведомления,
глушится (pactl set-sink-input-mute) и через несколько секунд включается обратно — музыку, звонки и
звуки других программ это не трогает. Звуки с media.role=event (системные «дзынь») глушатся всегда.
Слушает pactl subscribe; без pactl просто выходит."""
import json, re, select, shutil, signal, subprocess, sys, time

WINDOW = 1.5    # с: насколько звук может опередить уведомление или отстать от него
HOLD = 4.0      # с: сколько держать без звука


def norm(s):
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def inputs():
    try:
        out = subprocess.run(["pactl", "-f", "json", "list", "sink-inputs"], capture_output=True, text=True, timeout=3).stdout
        return {str(i["index"]): i.get("properties", {}) for i in json.loads(out or "[]")}
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return {}


def same_app(notif_app, props):
    a = norm(notif_app)
    if not a:
        return False
    names = [norm(props.get(k)) for k in ("application.name", "application.process.binary", "application.id", "node.name")]
    first = norm((notif_app or "").split()[0]) if notif_app.split() else a
    return any(n and (a in n or n in a or (len(first) >= 4 and first in n)) for n in names)


def mute(idx, on):
    subprocess.run(["pactl", "set-sink-input-mute", idx, "1" if on else "0"], capture_output=True, timeout=3)


def main():
    if not shutil.which("pactl"):
        return
    sub = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, text=True, bufsize=1)
    seen = {}       # id -> (время появления, свойства)
    notifs = []     # (время, приложение)
    muted = {}      # id -> когда включить обратно
    known = set(inputs())
    # DND выключили — шелл гасит процесс: успеть вернуть звук
    signal.signal(signal.SIGTERM, lambda *_: (_ for _ in ()).throw(SystemExit))

    def check(idx):
        t, props = seen[idx]
        if idx in muted:
            return
        role = props.get("media.role", "")
        if role in ("event", "notification") or any(abs(t - nt) <= WINDOW and same_app(app, props) for nt, app in notifs):
            mute(idx, True)
            muted[idx] = time.time() + HOLD

    try:
        loop(sub, seen, notifs, muted, known, check)
    except (SystemExit, KeyboardInterrupt):
        pass
    for idx in muted:                            # уходя — ничего не оставить заглушённым
        mute(idx, False)
    sub.terminate()


def loop(sub, seen, notifs, muted, known, check):
    while True:
        r, _, _ = select.select([sys.stdin, sub.stdout], [], [], 0.5)
        now = time.time()
        if sys.stdin in r:
            line = sys.stdin.readline()
            if not line:
                break                      # шелл закрыл — DND выключен
            if line.startswith("notif "):
                notifs.append((now, line[6:].strip()))
                for idx in list(seen):     # звук мог начаться чуть раньше уведомления
                    check(idx)
        if sub.stdout in r:
            ev = sub.stdout.readline()
            if not ev:
                break
            m = re.search(r"'new' on sink-input #(\d+)", ev)
            if m and m.group(1) not in known:
                idx = m.group(1)
                props = inputs().get(idx)
                if props is not None:
                    seen[idx] = (now, props)
                    check(idx)
            m = re.search(r"'remove' on sink-input #(\d+)", ev)
            if m:
                seen.pop(m.group(1), None)
                muted.pop(m.group(1), None)
                known.discard(m.group(1))
        for idx, until in list(muted.items()):   # срок вышел — звук обратно
            if now >= until:
                mute(idx, False)
                del muted[idx]
        notifs[:] = [n for n in notifs if now - n[0] <= WINDOW + 1]
        for idx in [i for i, (t, _) in seen.items() if now - t > WINDOW + 1 and i not in muted]:
            del seen[idx]


main()
