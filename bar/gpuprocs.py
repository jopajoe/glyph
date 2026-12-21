#!/usr/bin/env python3
# Кто грузит видеокарту: по строке «load vram name» на процесс, сначала самые прожорливые.
# load — % ядра (sm), vram — МиБ. NVIDIA — nvidia-smi pmon; иначе DRM fdinfo (amdgpu, intel):
# два замера времени движков за 0.7 с. Нет данных — пустой вывод.
import os, re, shutil, subprocess, time


def comm(pid):
    try:
        with open(f"/proc/{pid}/comm") as f:
            return f.read().strip()
    except OSError:
        return ""


def nvidia():
    out = subprocess.run(["nvidia-smi", "pmon", "-c", "1", "-s", "um"],
                         capture_output=True, text=True, timeout=5).stdout
    procs = {}
    for line in out.splitlines():
        if line.startswith("#"):
            continue
        f = line.split()
        if len(f) < 10 or not f[1].isdigit():
            continue
        num = lambda s: float(s) if s.replace(".", "", 1).isdigit() else 0.0
        pid = f[1]
        p = procs.setdefault(pid, {"load": 0.0, "vram": 0.0})
        p["load"] += num(f[3])
        p["vram"] += num(f[9])
    return procs


def fdinfo_sample():
    data = {}
    for pid in filter(str.isdigit, os.listdir("/proc")):
        d = f"/proc/{pid}/fdinfo"
        try:
            fds = os.listdir(d)
        except OSError:
            continue
        seen, eng, vram = set(), 0, 0
        for fd in fds:
            try:
                with open(f"{d}/{fd}") as f:
                    txt = f.read()
            except OSError:
                continue
            m = re.search(r"^drm-client-id:\s*(\d+)", txt, re.M)
            if not m or m.group(1) in seen:
                continue
            seen.add(m.group(1))
            for k, v in re.findall(r"^drm-engine-([\w-]+):\s*(\d+) ns", txt, re.M):
                eng += int(v)
            for v, unit in re.findall(r"^drm-memory-(?:vram|local):\s*(\d+)\s*(\w*)", txt, re.M):
                vram += int(v) * {"KiB": 1024, "MiB": 1 << 20}.get(unit, 1)
        if seen:
            data[pid] = (eng, vram)
    return data


def drm():
    a, t0 = fdinfo_sample(), time.monotonic()
    time.sleep(0.7)
    b, dt = fdinfo_sample(), time.monotonic() - t0
    procs = {}
    for pid, (eng, vram) in b.items():
        busy = max(0, eng - a.get(pid, (eng, 0))[0]) / (dt * 1e9) * 100
        procs[pid] = {"load": min(100.0, busy), "vram": vram / (1 << 20)}
    return procs


def main():
    procs = {}
    try:
        if shutil.which("nvidia-smi"):
            procs = nvidia()
        if not procs:
            procs = drm()
    except Exception:
        return
    rows = [(p["load"], p["vram"], comm(pid) or pid) for pid, p in procs.items()]
    rows = [r for r in rows if r[0] > 0 or r[1] > 0]
    rows.sort(key=lambda r: (-r[0], -r[1]))
    for load, vram, name in rows[:6]:
        print(f"{load:.0f} {vram:.0f} {name}")


main()
