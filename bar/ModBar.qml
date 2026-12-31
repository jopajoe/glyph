// Quickshell: верхний бар.
// Часть общей оболочки (shell.qml, запуск qs-run)
// Слева: лого, воркспейсы Hyprland (клик переключает, колесо листает), активное окно.
// По центру: cava. Справа: CPU, GPU, RAM, раскладка, сеть (nmcli: Wi-Fi, VPN), bluetooth, микрофон, громкость, трей, погода, дата и время.
// Звук, трей, погода и календарь открывают ASCII-меню с анимацией.
// IPC: qs ipc call bar open audio|calendar|weather|bluetooth|net   /   qs ipc call bar dict   /   qs ipc call bar trayMenu N

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import "../common"
import "../common/pxtimes.js" as Px

Scope {
    id: root

    // ---- настройки ----
    readonly property string fontName: Settings.mono
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    // размер шрифта бара (Settings > Bar look): чётные 12..предел по экрану (Settings.maxBarFont); бар растёт вместе с ним
    readonly property int fontSize: Math.max(12, Math.min(Settings.maxBarFont, Math.round((Number(Settings.get("bar", "fontSize")) || 12) / 2) * 2))
    // меню бара (CPU, GPU, звук, сеть...): свой размер шрифта — Look → bar → menu size (по умолчанию 16);
    // "same as bar" — как текст бара
    readonly property int menuFontSize: { const v = Number(Settings.get("bar", "menuSize")); return v >= 10 && v <= 32 ? v : fontSize; }
    readonly property int barHeight: fontSize + 16
    readonly property int iconSize: sz(15)
    // все размеры бара заданы для шрифта 12 px: значки, отступы и счётчики растут вместе с текстом
    function sz(px) { return Math.round(px * fontSize / 12); }
    readonly property int pic: Math.min(sz(18), fontSize + 6)   // картинки (трей) — не выше бара
    readonly property int popupGap: 12   // отступ всех всплывающих окон от бара
    // фон ~60% чёрного; в светлой теме плотнее — шейдер темы делает его белым (common/Theme.qml)
    readonly property color bgColor: Theme.bgBar(0.6)
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#8a8a8a")
    readonly property real restOp: 0.95   // кнопки бара в покое чуть приглушены, при наведении — полная яркость
    readonly property color warnColor: "#ff7a7a"
    // разделитель между группами (Settings > bar > separator); none — без знака, только зазор
    readonly property string sep: { const v = Settings.get("bar", "separator"); return !v || v === "none" ? "" : String(v); }
    readonly property int sepGap: sep ? sz(16) : sz(10)   // без знака — такой же зазор, как внутри группы
    // тайминги из Fx для inline-компонентов (синглтон из папки в них не резолвится)
    readonly property int fxReveal: Fx.revealMs
    readonly property int fxClose: Fx.closeMs
    readonly property int fxCloseEasing: Fx.closeEasing
    // меню, у которых после развёртки ASCII-рамка превращается в белую линию (пусто = выключено)
    // трей: эти значки видны всегда (id или его часть, без учёта регистра), остальные — в выдвижном ящике
    readonly property var trayPinned: ["telegram", "vesktop"]
    readonly property var lineBorderKinds: ["audio", "cpu", "gpu", "ram", "calendar", "weather", "power", "tray", "player", "bluetooth", "net", "dict", "pomo", "mixer", "theme", "screen", "sleep", "privacy"]
    readonly property real cavaHeadroom: Math.max(0.2, Math.min(1, Number(Settings.get("cava", "height")) || 0.95))

    // ---- слип мод ----
    // N мин без активности → гасим монитор (по умолчанию выключено), любое движение/клавиша → включаем.
    // 15 мин → systemctl suspend. Видео/игры с idle-inhibit (браузер, mpv) не дают сработать.
    // Аварийно вернуть экран: SUPER+ALT+D или из TTY: hyprctl dispatch 'hl.dsp.dpms({ action = "on" })'
    // ВАЖНО: у dpms только табличная форма { action = "on"/"off" }; всё другое = toggle.
    // настройки — в меню арча → sleep, хранятся в ~/.local/state/qs-sleep.json (0 = никогда)
    property int screenOffSec: 0         // по умолчанию экран сам не гаснет
    property int suspendSec: 900
    property bool sleepMedia: true       // звук/плеер держат экран
    property bool caffeine: false        // вообще не гасить и не засыпать
    readonly property var screenOffSteps: [0, 60, 120, 180, 300, 600, 900, 1200, 1800, 3600]
    readonly property var suspendSteps: [0, 300, 600, 900, 1200, 1800, 2700, 3600, 5400, 7200]
    function sleepStep(steps, cur, dir) {
        let i = steps.indexOf(cur);
        if (i < 0) i = steps.findIndex(v => v > cur);
        if (i < 0) i = steps.length - 1;
        return steps[Math.max(0, Math.min(steps.length - 1, i + dir))];
    }
    function sleepFmt(sec) {
        if (!sec) return "never";
        return sec < 3600 ? (sec / 60) + " min" : (sec / 3600) + " h";
    }
    // текущая палитра KDE (её пишет matugen или своя схема): акцент и текст — для symbolic-иконок трея
    property string kdeAccent: ""
    property string kdeText: ""
    property string kdeIcons: ""   // [Icons] Theme из kdeglobals; пусто — breeze, как у Qt с платформой kde
    readonly property string trayCacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/glyph/tray"
    // argv: имя иконки, куда положить, цвет текста, акцент, тема иконок. Ищем SVG сами (iconPath отдаёт
    // image://icon/..., который рисует Qt): своя тема из kdeglobals, потом breeze и hicolor; нет — код 1
    readonly property string trayRecolorPy: "import re,sys,os,glob\n"
        + "name,out,txt,acc,th=sys.argv[1:6]\n"
        + "dirs=[d+'/icons' for d in [os.path.expanduser('~/.local/share')]+os.environ.get('XDG_DATA_DIRS','/usr/local/share:/usr/share').split(':')]\n"
        + "src=None\n"
        + "for t in [x for x in [th,'breeze','hicolor'] if x]:\n"
        + "  c=[f for d in dirs for f in glob.glob(d+'/'+t+'/**/'+name+'.svg',recursive=True)]\n"
        + "  if c: src=sorted(c,key=lambda f:(0 if '/22/' in f else 1 if '/24/' in f else 2,f))[0]; break\n"
        + "if not src: sys.exit(1)\n"
        + "s=open(src).read()\n"
        + "s=re.sub(r'(\\.ColorScheme-Text\\s*\\{[^}]*?color:\\s*)#[0-9a-fA-F]{3,8}',lambda m:m.group(1)+txt,s)\n"
        + "s=re.sub(r'(\\.ColorScheme-(?:Accent|Highlight)\\s*\\{[^}]*?color:\\s*)#[0-9a-fA-F]{3,8}',lambda m:m.group(1)+acc,s)\n"
        + "os.makedirs(os.path.dirname(out),exist_ok=True)\n"
        + "[os.remove(f) for f in glob.glob(os.path.dirname(out)+'/'+name+'-*.svg') if f!=out]\n"
        + "open(out,'w').write(s)\n"
    function kdeHex(v) {
        v = String(v || "").trim();
        if (/^#[0-9a-fA-F]{6}$/.test(v)) return v.toLowerCase();
        const m = /^(\d+),(\d+),(\d+)/.exec(v);
        return m ? "#" + [m[1], m[2], m[3]].map(x => (+x).toString(16).padStart(2, "0")).join("") : "";
    }
    function parseKde(t) {
        const sec = n => { const i = t.indexOf("[" + n + "]\n"); if (i < 0) return ""; const j = t.indexOf("\n[", i + 1); return t.slice(i, j < 0 ? t.length : j); };
        const val = (b, k) => { const m = new RegExp("^" + k + "=(.*)$", "m").exec(b); return m ? kdeHex(m[1]) : ""; };
        kdeAccent = val(sec("Colors:Selection"), "BackgroundNormal");
        kdeText = val(sec("Colors:Window"), "ForegroundNormal");
        const ti = /^Theme=(.*)$/m.exec(sec("Icons"));
        kdeIcons = ti ? ti[1].trim() : "";
    }
    FileView {
        path: Quickshell.env("HOME") + "/.config/kdeglobals"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseKde(text())
    }
    FileView {
        id: sleepFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-sleep.json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(text());
                if (typeof o.screen === "number") root.screenOffSec = o.screen;
                if (typeof o.suspend === "number") root.suspendSec = o.suspend;
                if (typeof o.media === "boolean") root.sleepMedia = o.media;
                if (typeof o.caffeine === "boolean") root.caffeine = o.caffeine;
            } catch (e) {}
        }
    }
    function sleepSave() {
        sleepFile.setText(JSON.stringify({ screen: screenOffSec, suspend: suspendSec, media: sleepMedia, caffeine: caffeine }));
    }

    // пока играет звук (cava видит не-нули) или какой-то плеер в Playing — таймеры сна стоят;
    // после тишины отсчёт 5/15 мин начинается заново
    property real soundLast: 0
    property bool mediaActive: false
    Timer {
        interval: 2000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.mediaActive = Date.now() - root.soundLast < 15000
            || Mpris.players.values.some(p => p.isPlaying)
    }

    IdleMonitor {
        enabled: !root.caffeine && root.screenOffSec > 0 && !(root.sleepMedia && root.mediaActive)
        timeout: Math.max(1, root.screenOffSec)
        respectInhibitors: true
        // "on" — только от реального ввода: если монитор просто выключили (звук уведомления, кофеин),
        // isIdle тоже падает в false, и экран бы зря просыпался. Мышь/клавиши будит и сам Hyprland.
        onIsIdleChanged: if (isIdle || enabled) Quickshell.execDetached(["hyprctl", "dispatch",
            isIdle ? 'hl.dsp.dpms({ action = "off" })' : 'hl.dsp.dpms({ action = "on" })'])
    }

    IdleMonitor {
        enabled: !root.caffeine && root.suspendSec > 0 && !(root.sleepMedia && root.mediaActive)
        timeout: Math.max(1, root.suspendSec)
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) Quickshell.execDetached(["systemctl", "suspend"])
    }

    // ---- системные данные ----
    property int cpu: 0
    property int gpu: 0
    property int ramPct: 0
    property real ramUsedGb: 0
    property bool netUp: false
    property bool netChecked: false   // до первой проверки OFFLINE не показываем
    property var cava: []
    // стиль cava (Settings > Visualizer > style): dots — брайль, остальное рисуется прямоугольниками / линией
    readonly property string cavaStyle: String(Settings.get("cava", "style") || "dots")
    property var cavaPeaks: []
    property real cavaPeakT: 0
    function cavaPeakStep() {   // шапки пиков: держатся и падают с ускорением, как в старых плеерах
        const now = Date.now(), dt = Math.min(0.1, (now - cavaPeakT) / 1000 || 0.016);
        cavaPeakT = now;
        const c = cava, p = cavaPeaks.length === c.length ? cavaPeaks.slice() : c.map(v => ({ v: v, s: 0 }));
        for (let i = 0; i < c.length; i++) {
            const q = p[i];
            if (c[i] >= q.v) { q.v = c[i]; q.s = 0; }
            else { q.s += dt * 260; q.v = Math.max(c[i], q.v - q.s * dt); }
        }
        cavaPeaks = p;
        cavaPeaksFalling = p.some((q, i) => q.v > (c[i] || 0) + 0.01);
    }
    // в тишине cava шлёт одинаковые нулевые кадры, их пропускаем — шапки тогда добиваем своим таймером,
    // иначе замирают в воздухе, когда музыку выключили
    property bool cavaPeaksFalling: false
    Timer {
        interval: 33; repeat: true
        running: root.cavaStyle === "peaks" && root.cavaPeaksFalling
        onTriggered: if (Date.now() - root.cavaPeakT > 30) root.cavaPeakStep()
    }
    // ---- экранное время: каждые 10 с активное окно получает 10 с, пока человек не отошёл (3 мин без ввода) ----
    // файл: { "2026-12-08": { t: секунды за день, a: { класс: секунды } } }
    readonly property string stPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-screentime.json"
    property var st: ({})
    property int stRev: 0                 // меню перерисовывается по счётчику, объект st меняется на месте
    property bool stDirty: false
    FileView {
        id: stFile
        path: root.stPath
        printErrors: false
        onLoaded: { try { root.st = JSON.parse(text()) || {}; root.stRev++; } catch (e) {} }
    }
    IdleMonitor { id: stIdle; timeout: 180; respectInhibitors: true }   // видео/звонки держат "не idle"
    function stDay(d) { return Qt.formatDate(d || new Date(), "yyyy-MM-dd"); }
    function stName(tl) {
        const raw = String((tl && ((tl.wayland && tl.wayland.appId) || (tl.lastIpcObject || {}).class)) || "").toLowerCase().replace(/\.desktop$/, "");
        if (!raw) return "";
        // org.telegram.desktop -> telegram, com.mitchellh.ghostty -> ghostty
        const parts = raw.split(".").filter(x => !["org", "com", "io", "net", "dev", "app", "desktop"].includes(x));
        return parts.length ? parts[parts.length - 1] : raw;
    }
    // ---- значки приложений в воркспейсах: имя (как в экранном времени) -> глиф Nerd Font ----
    readonly property var appGlyphs: ({
        discord: 0xF066F, vesktop: 0xF066F, spotify: 0xF04C7, vscode: 0xF0A1E, code: 0xF0A1E,
        zen: 0xF0239, firefox: 0xF0239, chromium: 0xF059F, chrome: 0xF059F,
        claude: 0xF0674, kitty: 0xF489, ghostty: 0xF489, foot: 0xF489, alacritty: 0xF489, wezterm: 0xF489,
        telegram: 0xF2C6, telegramdesktop: 0xF2C6, steam: 0xF04D3, studio: 0xF044A, obs: 0xF044A,
        dolphin: 0xF024B, nemo: 0xF024B, thunar: 0xF024B, nautilus: 0xF024B,
        mpv: 0xF0FCE, blender: 0xF00AB, obsidian: 0xF082E,
        imv: 0xF021F, nsxiv: 0xF021F, feh: 0xF021F, darktable: 0xF0100, lightcraft: 0xF0100,
        qbittorrent: 0xF01DA, anydesk: 0xF0379, pwvucontrol: 0xF057E, pavucontrol: 0xF057E,
        openrgb: 0xF03D8, osu: 0xF0297
    })
    function appGlyph(name) {
        const g = appGlyphs[name] ?? (/^steam_app|gamescope|\.exe$/.test(name) ? 0xF0297 : 0xF08C6);
        return String.fromCodePoint(g);
    }
    function tlAddr(tl) {
        const a = String(tl.address || "");
        return a.startsWith("0x") ? a : "0x" + a;
    }
    // где окна стоят на экране: { "0xaddr": [floating, x, y, воркспейс] } — из lastIpcObject (hyprctl clients).
    // Перестановку колонок в скроллинге (swapcol) Hyprland событием не сообщает, поэтому раз в 0.5 с
    // перечитываем окна через сокет Hyprland (без запуска процесса); после событий окон — сразу
    property var winPos: ({})
    function winPosRead() {
        const m = {};
        for (const tl of Hyprland.toplevels.values) {
            const o = tl.lastIpcObject;
            if (o && o.at) m[tlAddr(tl)] = [o.floating ? 1 : 0, o.at[0], o.at[1], o.workspace ? o.workspace.id : 0];
        }
        if (JSON.stringify(m) !== JSON.stringify(winPos)) winPos = m;
    }
    Timer { id: winPosLater; interval: 60; onTriggered: root.winPosRead() }   // refreshToplevels отвечает асинхронно
    function winPosRefresh() { Hyprland.refreshToplevels(); winPosLater.restart(); }
    Timer { id: winPosSoon; interval: 150; onTriggered: root.winPosRefresh() }
    Timer { interval: 500; repeat: true; running: !stIdle.isIdle; triggeredOnStart: true; onTriggered: root.winPosRefresh() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            // новое окно или переезд на другой воркспейс: значок ждёт, пока станет известно место, — спрашиваем сразу
            if (/^(openwindow|movewindow)/.test(event.name)) root.winPosRefresh();
            if (/^(openwindow|closewindow|movewindow|changefloatingmode|activewindowv2|workspace|fullscreen)/.test(event.name)) winPosSoon.restart();
        }
    }
    // приложения воркспейса слева направо, как окна стоят в скроллинге (плавающие — в конце):
    // [{ key, glyph, count, focused, addrs }]; у приложения с несколькими окнами место — по самому левому.
    // Окно, чьё место на этом воркспейсе ещё не известно, пропускаем: иначе значок сначала встал бы в конец,
    // а через миг переезжал, как будто окна поменялись местами
    function wsApps(wsId) {
        const act = Hyprland.activeToplevel;
        const out = [], idx = {}, pos = winPos;
        const at = tl => pos[tlAddr(tl)];
        const tls = Hyprland.toplevels.values.filter(tl => tl.workspace && tl.workspace.id === wsId && at(tl) && at(tl)[3] === wsId)
            .sort((a, b) => { const p = at(a), q = at(b); return (p[0] - q[0]) || (p[1] - q[1]) || (p[2] - q[2]); });
        for (const tl of tls) {
            const name = stName(tl) || "?";
            let a = idx[name];
            if (!a) { a = idx[name] = { key: name, glyph: appGlyph(name), count: 0, focused: false, addrs: [] }; out.push(a); }
            a.count++;
            a.addrs.push(tlAddr(tl));
            if (tl === act) a.focused = true;
        }
        out.forEach(a => a.addrs = a.addrs.join(","));
        return out;
    }
    function focusWindow(addr) {
        Quickshell.execDetached(["hyprctl", "eval",
            `local w = hl.get_window("address:${addr}"); if w then hl.dispatch(hl.dsp.focus({ window = w })); `
            + `local ws = hl.get_active_workspace(); if ws and ws.tiled_layout == "scrolling" then `
            + `hl.dispatch(hl.dsp.layout("fit_into_view")) end end`]);
    }
    Timer {
        interval: 10000; repeat: true; running: true
        onTriggered: {
            if (stIdle.isIdle) return;
            const tl = Hyprland.activeToplevel;
            const name = root.stName(tl);
            if (!name) return;
            const k = root.stDay();
            const day = root.st[k] || (root.st[k] = { t: 0, a: {} });
            day.t += 10;
            day.a[name] = (day.a[name] || 0) + 10;
            root.stDirty = true;
            root.stRev++;
        }
    }
    Timer {   // на диск — раз в минуту и только если что-то набежало
        interval: 60000; repeat: true; running: true
        onTriggered: if (root.stDirty) { root.stDirty = false; stFile.setText(JSON.stringify(root.st)); }
    }
    function stFmt(sec) {
        const m = Math.round(sec / 60);
        return m < 60 ? m + "m" : Math.floor(m / 60) + "h " + String(m % 60).padStart(2, "0") + "m";
    }

    // ---- таймеры из лаунчера ("5m чай"): общий файл, бар считает, уведомляет и даёт отменить ----
    property var timers: []                       // [{ end, secs, label }], по времени окончания
    property real nowMs: Date.now()
    FileView {
        id: timersFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-timers.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.timers = (JSON.parse(text()) || []).sort((a, b) => a.end - b.end); } catch (e) { root.timers = []; } }
    }
    Timer {
        running: root.timers.length > 0
        repeat: true
        interval: 250
        triggeredOnStart: true
        onTriggered: {
            root.nowMs = Date.now();
            const done = root.timers.filter(t => t.end <= root.nowMs);
            if (!done.length) return;
            for (const t of done) {
                Quickshell.execDetached(["notify-send", "-a", "Timer", "-u", "critical",
                                         t.label || "Time is up", root.pomoFmt(t.secs) + " passed"]);
                Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/complete.oga"]);
            }
            root.setTimers(root.timers.filter(t => t.end > root.nowMs));
        }
    }
    function setTimers(list) { timers = list; timersFile.setText(JSON.stringify(list)); }
    readonly property var nextTimer: timers.length ? timers[0] : null
    readonly property int nextTimerSec: nextTimer ? Math.max(0, Math.ceil((nextTimer.end - nowMs) / 1000)) : 0
    property int idleTick: 0    // общий тик для искорок у значков слева (IdleSpark)
    Timer { running: true; repeat: true; interval: 120; onTriggered: root.idleTick = (root.idleTick + 1) % 75 }

    // ---- подробные данные для меню CPU / GPU / RAM ----
    readonly property int histLen: 60          // точек истории (раз в 2 сек = 2 минуты)
    property var cores: []                     // загрузка потоков, 0..100
    property var cpuHist: []
    property var gpuHist: []
    property var ramHist: []
    property var mem: ({})                     // /proc/meminfo, kB
    property var cpuTemps: ({})                // { Tctl, Tccd1, Tccd2 }
    property real cpuMhz: 0
    property string cpuModel: ""
    property var loadAvg: []
    property real uptimeSec: 0
    property var gpuInfo: null
    property var topCpu: []                    // [{ name, val }]
    property var topMem: []
    property bool procWatch: false             // top процессов считаем только при открытом меню
    property var topGpu: []                    // [{ name, load, vram }]
    property bool gpuWatch: false              // и top по видеокарте — только при открытом меню GPU
    property string userHost: ""
    property string kernel: ""

    function pushHist(arr, v) {
        const a = arr.concat([v]);
        return a.length > histLen ? a.slice(a.length - histLen) : a;
    }

    // CPU из /proc/stat: разница между двумя замерами
    property var _cpuPrev: null
    property var _corePrev: []
    FileView { id: statFile; path: "/proc/stat"; blockLoading: true }
    // состояние центра уведомлений (пишет ascii-shell)
    property int notifCount: 0
    property int notifUnread: 0     // пришли после последнего открытия центра
    property bool notifDnd: false
    // «не беспокоить» в баре: волна «zzzz» — буквы по очереди вырастают в Z и светлеют, как храп
    property real dndPhase: 0
    property real notifP: 1
    NumberAnimation { id: notifPAnim; target: root; property: "notifP"; from: 0; to: 1; duration: 350 }
    property int notifWas: 0
    onNotifCountChanged: {   // само число листается (FlipNum), шум — только когда надпись появляется
        if (!notifDnd && !notifWas !== !notifCount) notifPAnim.restart();
        notifWas = notifCount;
    }
    onNotifDndChanged: notifPAnim.restart()
    Timer {
        interval: 90; repeat: true
        running: root.notifDnd
        onTriggered: root.dndPhase += 0.32
    }
    readonly property string dndText: {
        let out = "";
        const word = "zzzz";
        for (let i = 0; i < word.length; i++) {
            const b = (Math.sin(dndPhase - i * 0.9) + 1) / 2;          // 0..1
            const big = b > 0.62;
            const g = Math.round(70 + b * 185);
            const hex = g.toString(16).padStart(2, "0");
            let ch = big ? "Z" : "z";
            if (notifP < 1 && Fx.glitchOn && i / word.length >= notifP) ch = glitchChar().replace("<", "&lt;");   // текст с разметкой
            out += "<font color=\"" + Theme.ink("#" + hex + hex + hex) + "\">" + ch + "</font>";
        }
        return out;
    }
    // ---- окна не перекрывают друг друга: новое сверху, старое съезжает под него (common/PushDown.qml) ----
    property var notifArea: null      // уведомления (из qs-notif-state): {x, y, w, h} в координатах экрана
    property var menuAreas: []        // открытые меню бара (для окна текста)
    // клик по уведомлению сразу его убирает — для проверки клика помним, где оно было только что
    property var notifAreaLast: null
    property bool notifCenterOpen: false   // у центра уведомлений свой grab — пока он открыт, бар свой не держит
    // лаунчер — другой процесс с эксклюзивной клавиатурой: пока он открыт, grab бара её бы отбирал
    property bool launcherOpen: false
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-launcher-state"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.launcherOpen = !!JSON.parse(text()).open; } catch (e) {} }
    }
    // что бар сейчас занимает на экране (меню + окно текста) — лаунчер встаёт ниже, а не поверх
    FileView { id: barAreasFile; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-bar-areas.json"; printErrors: false }
    property string barAreasJson: ""
    function publishAreas() {
        const out = root.menuAreas.map(a => ({ x: Math.round(a.x), y: Math.round(a.y), w: Math.round(a.w), h: Math.round(a.h) }));
        if (lyricsWin.visible) {
            const top = root.barHeight + root.popupGap;
            out.push({ x: Math.round((lyricsWin.screen.width - lyricsWin.implicitWidth) / 2), y: Math.round(top + lyrPush.target),
                       w: lyricsWin.implicitWidth, h: Math.round(lyricsWin.drawH) });
        }
        const j = JSON.stringify(out);
        if (j !== barAreasJson) { barAreasJson = j; barAreasFile.setText(j); }
    }
    Timer { id: publishDelay; interval: 60; onTriggered: root.publishAreas() }
    onMenuAreasChanged: publishDelay.restart()
    property real notifAreaGoneAt: 0
    function notifAreaRecent() {
        return notifArea || (Date.now() - notifAreaGoneAt < 1500 ? notifAreaLast : null);
    }
    // на сколько окну [x, x+w) с верхом top съехать вниз, чтобы оказаться под областью a
    function pushBelow(a, x, w, top) {
        if (!a || !(a.h > 0) || x + w <= a.x || x >= a.x + a.w) return 0;
        return Math.max(0, a.y + a.h + popupGap - top);
    }
    function glitchChar() { if (!Fx.glitchOn) return ""; const g = "#%&@$*+=/<>01"; return g[Math.floor(Math.random() * g.length)]; }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-notif-state"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const o = JSON.parse(text());
                root.notifCount = o.count || 0;
                root.notifUnread = o.unread || 0;
                root.notifDnd = !!o.dnd;
                root.notifCenterOpen = !!o.center;
                const a = o.area;
                if (!a || !(a.h > 0)) {
                    if (root.notifArea) { root.notifAreaLast = root.notifArea; root.notifAreaGoneAt = Date.now(); }
                    root.notifArea = null;
                }
                else if (!root.notifArea || root.notifArea.x !== a.x || root.notifArea.w !== a.w || root.notifArea.h !== a.h || root.notifArea.y !== a.y) root.notifArea = a;
            } catch (e) {}
        }
    }
    // ================= помидор =================
    // work -> short -> work -> ... каждая 4-я пауза длинная. Состояние в XDG_RUNTIME_DIR — переживает перезапуск бара.
    readonly property var pomoPresets: [[25, 5, 15], [50, 10, 20]]
    property int pomoPreset: 0
    property string pomoPhase: "idle"     // idle | work | short | long
    property real pomoEnd: 0              // когда кончится фаза (мс), если идёт
    property int pomoLeft: 0              // сколько осталось на паузе (с)
    property bool pomoPaused: false
    property int pomoDone: 0              // законченные рабочие сессии
    property int pomoSec: 0               // для отображения
    readonly property bool pomoOn: pomoPhase !== "idle"
    function pomoLen(ph) { const p = pomoPresets[pomoPreset]; return 60 * (ph === "work" ? p[0] : ph === "short" ? p[1] : p[2]); }
    function pomoFmt(sec) { return String(Math.floor(sec / 60)).padStart(2, "0") + ":" + String(sec % 60).padStart(2, "0"); }
    FileView {
        id: pomoFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-pomo.json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(text());
                root.pomoPreset = o.preset || 0; root.pomoPhase = o.phase || "idle"; root.pomoEnd = o.end || 0;
                root.pomoLeft = o.left || 0; root.pomoPaused = !!o.paused; root.pomoDone = o.done || 0;
                root.pomoTick();
            } catch (e) {}
        }
    }
    function pomoSave() {
        pomoFile.setText(JSON.stringify({ preset: pomoPreset, phase: pomoPhase, end: pomoEnd, left: pomoLeft, paused: pomoPaused, done: pomoDone }));
    }
    function pomoStart(ph) {
        pomoPhase = ph; pomoPaused = false;
        pomoEnd = Date.now() + pomoLen(ph) * 1000;
        pomoTick(); pomoSave();
    }
    function pomoToggle() {
        if (!pomoOn) pomoStart("work");
        else if (pomoPaused) { pomoPaused = false; pomoEnd = Date.now() + pomoLeft * 1000; pomoSave(); }
        else { pomoLeft = Math.max(0, Math.ceil((pomoEnd - Date.now()) / 1000)); pomoPaused = true; pomoSave(); }
        pomoTick();
    }
    function pomoReset() { pomoPhase = "idle"; pomoPaused = false; pomoDone = 0; pomoSec = 0; pomoSave(); }
    function pomoNext(natural) {
        let next;
        if (pomoPhase === "work") { pomoDone++; next = pomoDone % 4 === 0 ? "long" : "short"; }
        else next = "work";
        if (natural) {
            const m = Math.round(pomoLen(next) / 60);
            const msg = next === "work" ? ["Back to work", m + " min focus"]
                      : [next === "long" ? "Long break" : "Break", m + " min  ·  sessions: " + pomoDone];
            Quickshell.execDetached(["notify-send", "-a", "Pomodoro", msg[0], msg[1]]);
            Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/complete.oga"]);
        }
        pomoStart(next);
    }
    function pomoTick() {
        if (!pomoOn) { pomoSec = 0; return; }
        if (pomoPaused) { pomoSec = pomoLeft; return; }
        const rem = Math.ceil((pomoEnd - Date.now()) / 1000);
        if (rem <= 0) pomoNext(true); else pomoSec = rem;
    }
    Timer { running: root.pomoOn && !root.pomoPaused; repeat: true; interval: 1000; onTriggered: root.pomoTick() }

    // ---- порядок модулей справа (настройки) ----
    readonly property var barOrder: Settings.order
    readonly property bool cavaCenter: Settings.get("bar", "cavaPos") === "center"
    // левая часть: порядок и видимость из настроек; у заголовка окна две колонки (иконка + текст)
    readonly property var leftOrder: Settings.leftOrder
    function lcol(k) { return 2 * leftOrder.indexOf(k); }
    function col(k) { return 2 + 2 * barOrder.indexOf(k); }
    // группы: между соседями из одной группы разделителя нет (звук — одним блоком, погода с часами — тоже)
    readonly property var barGroup: ({ net: "snd", bluetooth: "snd", mic: "snd", volume: "snd", cava: "snd", weather: "time", clock: "time", bell: "time" })
    function unitShown(k) {
        if (!Settings.bar(k)) return false;
        if (k === "bluetooth") return root.btAdapter !== null;
        if (k === "tray") return SystemTray.items.values.length > 0;
        if (k === "cava") return !cavaCenter;
        return true;
    }
    function gapAfter(i) {
        const k = barOrder[i];
        if (!unitShown(k)) return 0;
        for (let j = i + 1; j < barOrder.length; j++) {
            const n = barOrder[j];
            if (!unitShown(n)) continue;
            return (barGroup[k] || k) !== (barGroup[n] || n) ? 2 : 1;
        }
        return 0;
    }

    // приватность (модуль desktop пишет, кто держит микрофон / камеру / экран)
    property var priv: ({ mic: [], cam: [], screen: [] })
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-privacy.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { const o = JSON.parse(text()); root.priv = { mic: o.mic || [], cam: o.cam || [], screen: o.screen || [] }; }
            catch (e) { root.priv = { mic: [], cam: [], screen: [] }; }
        }
    }

    // запись экрана (модуль screenshot пишет состояние): ● REC 0:42
    property bool recOn: false
    property real recStart: 0
    property bool recAudio: false
    property int recSec: 0
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-rec.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { const o = JSON.parse(text()); root.recOn = !!o.rec; root.recStart = o.start || 0; root.recAudio = !!o.audio; }
            catch (e) { root.recOn = false; }
        }
    }
    Timer { running: root.recOn; repeat: true; interval: 500; triggeredOnStart: true
            onTriggered: root.recSec = Math.max(0, Math.floor((Date.now() - root.recStart) / 1000)) }
    FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true }
    FileView { id: cpuinfoFile; path: "/proc/cpuinfo"; blockLoading: true }
    FileView { id: loadFile; path: "/proc/loadavg"; blockLoading: true }
    FileView { id: uptimeFile; path: "/proc/uptime"; blockLoading: true }

    // температуры k10temp (номер hwmon меняется между загрузками, ищем по имени)
    Process {
        id: tempProc
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do [ \"$(cat $h/name)\" = k10temp ] || continue; "
                  + "for l in $h/temp*_label; do echo \"$(cat $l) $(cat ${l%_label}_input)\"; done; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = {};
                for (const l of this.text.trim().split("\n")) {
                    const p = l.split(" ");
                    if (p.length === 2) t[p[0]] = parseInt(p[1]) / 1000;
                }
                root.cpuTemps = t;
            }
        }
    }

    // топ процессов: CPU из второго замера top (первый считает с момента запуска), память по RSS
    Process {
        id: procsProc
        command: ["sh", "-c", "top -b -n2 -d0.7 -o %CPU -w 300 | awk '/^ *PID/{n++; next} n==2 && NF>=12 {print $9, $12}' | head -6; "
                  + "echo ---; ps -eo rss=,comm= --sort=-rss | head -6"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split("---");
                const parse = (txt, cpuFirst) => txt.trim().split("\n").filter(l => l.trim()).map(l => {
                    const p = l.trim().split(/\s+/);
                    return cpuFirst ? { val: parseFloat(p[0].replace(",", ".")), name: p.slice(1).join(" ") }
                                    : { val: parseInt(p[0]), name: p.slice(1).join(" ") };
                });
                root.topCpu = parse(parts[0] || "", true);
                root.topMem = parse(parts[1] || "", false);
            }
        }
    }
    Timer { interval: 2000; running: root.procWatch; repeat: true; triggeredOnStart: true; onTriggered: procsProc.running = true }

    // кто грузит видеокарту: bar/gpuprocs.py — «load vram name» на строку
    Process {
        id: gpuProcs
        command: ["python3", Quickshell.shellDir + "/bar/gpuprocs.py"]
        stdout: StdioCollector {
            onStreamFinished: root.topGpu = this.text.trim().split("\n").filter(l => l.trim()).map(l => {
                const p = l.trim().split(/\s+/);
                return { load: parseFloat(p[0]) || 0, vram: parseFloat(p[1]) || 0, name: p.slice(2).join(" ") };
            })
        }
    }
    Timer { interval: 2000; running: root.gpuWatch; repeat: true; triggeredOnStart: true; onTriggered: gpuProcs.running = true }

    Process {
        running: true
        command: ["sh", "-c", "echo \"$USER@$(cat /etc/hostname)\"; uname -r"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = this.text.trim().split("\n");
                root.userHost = l[0] || "";
                root.kernel = l[1] || "";
            }
        }
    }

    Timer {
        interval: 2000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            statFile.reload();
            const lines = statFile.text().split("\n").filter(l => /^cpu\d* /.test(l));
            const nums = lines.map(l => l.trim().split(/\s+/).slice(1).map(Number))
                              .map(f => ({ idle: f[3] + f[4], total: f.reduce((a, b) => a + b, 0) }));
            const usage = (cur, prev) => {
                if (!prev) return 0;
                const dt = cur.total - prev.total;
                return dt > 0 ? Math.round(100 * (1 - (cur.idle - prev.idle) / dt)) : 0;
            };
            root.cpu = usage(nums[0], root._cpuPrev);
            root.cores = nums.slice(1).map((c, i) => usage(c, root._corePrev[i]));
            root._cpuPrev = nums[0];
            root._corePrev = nums.slice(1);
            root.cpuHist = root.pushHist(root.cpuHist, root.cpu / 100);

            cpuinfoFile.reload();
            const ci = cpuinfoFile.text();
            const mhz = [];
            const re = /cpu MHz\s*:\s*([\d.]+)/g;
            let mt;
            while ((mt = re.exec(ci)) !== null) mhz.push(parseFloat(mt[1]));
            root.cpuMhz = mhz.length ? mhz.reduce((a, b) => a + b, 0) / mhz.length : 0;
            if (!root.cpuModel) {
                const mm = ci.match(/model name\s*:\s*(.+)/);
                root.cpuModel = mm ? mm[1].trim() : "";
            }
            loadFile.reload();
            root.loadAvg = loadFile.text().trim().split(/\s+/).slice(0, 3);
            uptimeFile.reload();
            root.uptimeSec = parseFloat(uptimeFile.text());
            tempProc.running = true;

            memFile.reload();
            const m = {};
            for (const l of memFile.text().split("\n")) {
                const p = l.split(/:\s+/);
                if (p.length === 2) m[p[0]] = parseInt(p[1]);
            }
            const used = m.MemTotal - m.MemAvailable;
            root.ramPct = Math.round(100 * used / m.MemTotal);
            root.ramUsedGb = used / 1048576;
            root.mem = m;
            root.ramHist = root.pushHist(root.ramHist, used / m.MemTotal);
        }
    }

    // GPU: bar/gpu.sh раз в 2 сек — nvidia-smi на NVIDIA, sysfs на AMD; нет карты — кнопка прячется
    Process {
        running: true
        command: ["sh", Quickshell.shellDir + "/bar/gpu.sh"]
        stdout: SplitParser {
            onRead: data => {
                const f = data.split(",").map(x => x.trim());
                const n = x => { const v = parseFloat(x); return isNaN(v) ? null : v; };
                root.gpu = n(f[0]) || 0;
                root.gpuInfo = { util: n(f[0]), memUtil: n(f[1]), memUsed: n(f[2]), memTotal: n(f[3]), temp: n(f[4]),
                                 power: n(f[5]), powerLimit: n(f[6]), clock: n(f[7]), fan: n(f[8]), name: f[9] || "" };
                root.gpuHist = root.pushHist(root.gpuHist, root.gpu / 100);
            }
        }
    }

    // Сеть: есть ли любое подключение (wifi или провод)
    Process {
        id: netProc
        command: ["nmcli", "-t", "-f", "TYPE,STATE", "device"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.netUp = this.text.split("\n").some(l => /^(wifi|ethernet):connected$/.test(l));
                root.netChecked = true;
            }
        }
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: netProc.running = true }

    // Cava: одна строка на кадр, числа 0..100 через ';'
    // после suspend/resume (или если стартовала раньше PipeWire) cava умирает либо зависает:
    // умерла — гасим столбики и перезапускаем через 2 с; молчит дольше 5 с (кадры идут даже в тишине) — убиваем
    property real cavaLast: 0
    property string cavaRaw: ""
    // конфиг cava собирается из настроек (Settings > Visualizer) в $XDG_RUNTIME_DIR; поменял — cava перезапускается
    function cavaNum(k, lo, hi) { return Math.round(Math.max(lo, Math.min(hi, Number(Settings.get("cava", k))))); }
    readonly property string cavaConf: {
        const bars = cavaNum("bars", 8, 200) & ~1;   // чётное: два столбика на одну брайль-клетку
        const lo = cavaNum("lowCut", 20, 1000), hi = Math.max(lo + 100, cavaNum("highCut", 1000, 20000));
        return "[general]\nbars = " + bars + "\nframerate = " + cavaNum("framerate", 10, 144)
             + "\nautosens = " + (Settings.get("cava", "autosens") !== false ? 1 : 0)
             + "\nsensitivity = " + cavaNum("sensitivity", 10, 400)
             + "\nlower_cutoff_freq = " + lo + "\nhigher_cutoff_freq = " + hi
             + "\n[input]\nmethod = pipewire\nsource = auto"
             + "\n[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\nascii_max_range = 100\nbar_delimiter = 59\nframe_delimiter = 10"
             + "\n[smoothing]\nnoise_reduction = " + cavaNum("noise", 0, 100)
             + "\nmonstercat = " + (Settings.get("cava", "monstercat") === true ? 1 : 0) + "\n";
    }
    FileView { id: cavaCfg; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/glyph-cava.conf"; printErrors: false }   // при первом запуске файла ещё нет — его пишем мы
    onCavaConfChanged: cavaApply.restart()
    Timer {   // пишем конфиг и (пере)запускаем cava; при перетаскивании ползунка — не на каждый шаг
        id: cavaApply
        interval: 400; running: true
        onTriggered: { cavaCfg.setText(root.cavaConf); if (cavaProc.running) cavaProc.running = false; else cavaRestart.restart(); }
    }
    Process {
        id: cavaProc
        running: false
        command: ["cava", "-p", cavaCfg.path]
        stdout: SplitParser {
            onRead: data => {
                root.cavaLast = Date.now();
                // тот же кадр (в тишине cava шлёт нули 60 раз в секунду) — не перерисовываем
                if (data === root.cavaRaw) return;
                root.cavaRaw = data;
                root.cava = data.split(";").filter(s => s !== "").map(Number);
                if (root.cavaStyle === "peaks") root.cavaPeakStep();
                if (/[1-9]/.test(data)) root.soundLast = Date.now();
            }
        }
        onRunningChanged: if (running) root.cavaLast = Date.now()
        onExited: (exitCode, exitStatus) => { root.cavaRaw = ""; root.cava = root.cava.map(() => 0);
                                              if (root.cavaStyle === "peaks") root.cavaPeakStep(); cavaRestart.restart(); }
    }
    Timer { id: cavaRestart; interval: 300; onTriggered: cavaProc.running = true }
    Timer {
        interval: 3000; running: true; repeat: true
        onTriggered: if (cavaProc.running && Date.now() - root.cavaLast > 5000) {
            cavaProc.running = false;
            cavaRestart.restart();
        }
    }

    // ---- погода: Open-Meteo, место по IP (как в waybar) ----
    property var wLoc: null      // { lat, lon, city }
    property var wData: null     // ответ Open-Meteo
    property bool wError: false
    // проверка фона погоды: qs ipc call bar weatherFx <код WMO> <1 день|0 ночь>; -1 — настоящая погода
    property int wFxCode: -1
    property bool wFxDay: true
    property string wFxSnap: ""

    // у XMLHttpRequest в QML нет timeout: через ms обрываем сами, обработчик получит DONE со статусом 0
    function xhrLimit(x, ms) {
        const t = Qt.createQmlObject("import QtQuick; Timer { running: true }", root);
        t.interval = ms;
        t.triggered.connect(() => { if (x.readyState !== XMLHttpRequest.DONE) x.abort(); t.destroy(); });
    }
    // fail() — если запрос не удался (нет сети, таймаут, не 200, не JSON); без него — просто wError
    function getJson(url, cb, fail) {
        const x = new XMLHttpRequest();
        let done = false;
        const bad = () => { if (done) return; done = true; if (fail) fail(); else root.wError = true; };
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || done) return;
            if (x.status === 200) {
                let d;
                try { d = JSON.parse(x.responseText); } catch (e) { bad(); return; }
                done = true; cb(d); return;
            }
            bad();
        };
        x.open("GET", url);
        x.send();
        xhrLimit(x, 15000);
        wTimeout.restart();
    }
    // страховка: погода не висит на «...» дольше 20 с
    Timer { id: wTimeout; interval: 20000; onTriggered: if (!root.wData) root.wError = true }

    // ---- где мы: город из настроек (геокодер open-meteo) или по IP — несколько сервисов по очереди,
    // их режут провайдеры/VPN по-разному. Найденное место запоминается: геосервисы легли — прогноз всё равно есть.
    property string wStage: ""        // что не получилось: "location" | "forecast"
    readonly property var geoProviders: [
        { url: "http://ip-api.com/json/?fields=status,lat,lon,city", map: d => d.status === "success" ? { lat: d.lat, lon: d.lon, city: d.city } : null },
        { url: "https://ipapi.co/json/", map: d => ({ lat: d.latitude, lon: d.longitude, city: d.city }) },
        { url: "https://get.geojs.io/v1/ip/geo.json", map: d => ({ lat: parseFloat(d.latitude), lon: parseFloat(d.longitude), city: d.city }) },
        { url: "https://ipwho.is/", map: d => d.success ? { lat: d.latitude, lon: d.longitude, city: d.city } : null }
    ]
    function wLocOk(l) { return !!l && isFinite(l.lat) && isFinite(l.lon) && !(l.lat === 0 && l.lon === 0); }
    function locateIp(i, cb, fail) {
        if (i >= geoProviders.length) { fail(); return; }
        const p = geoProviders[i];
        getJson(p.url, d => { let l = null; try { l = p.map(d); } catch (e) {} if (wLocOk(l)) cb(l); else locateIp(i + 1, cb, fail); },
                () => locateIp(i + 1, cb, fail));
    }
    function locate(cb, fail) {
        const city = root.wCity;   // только в режиме manual
        if (city) {
            getJson("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(city),
                d => { const r = (d.results || [])[0]; if (r) cb({ lat: r.latitude, lon: r.longitude, city: r.name, manual: city }); else fail(); },
                fail);
        } else locateIp(0, cb, fail);
    }
    FileView {
        id: wLocFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-weather-loc.json"
        printErrors: false
    }
    function wLocSaved() { try { const l = JSON.parse(wLocFile.text()); return root.wLocOk(l) ? l : null; } catch (e) { return null; } }
    // город в настройках поменяли — искать место заново
    readonly property string wCity: Settings.get("weather", "mode") === "manual" ? String(Settings.get("weather", "city") || "").trim() : ""
    onWCityChanged: { wLoc = null; fetchWeather(); }
    function fetchWeather() {
        const go = loc => getJson("https://api.open-meteo.com/v1/forecast?latitude=" + loc.lat + "&longitude=" + loc.lon
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m"
            + "&hourly=temperature_2m,weather_code,precipitation_probability"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            + "&timezone=auto&forecast_days=7",
            d => { root.wData = d; root.wError = false; root.wStage = ""; },
            () => { root.wError = true; root.wStage = "forecast"; });
        // место ищем при каждом запуске (переехал — погода переедет), город из настроек — точно
        if (wLoc && (wLoc.manual || "") === wCity) { go(wLoc); return; }
        locate(l => { root.wLoc = l; wLocFile.setText(JSON.stringify(l)); go(l); },
               () => {
                   const saved = root.wLocSaved();
                   if (saved && !wCity) { root.wLoc = saved; go(saved); }
                   else { root.wError = true; root.wStage = "location"; }
               });
    }
    Timer { interval: 900000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.fetchWeather() }
    // не вышло (сеть при входе ещё не поднялась и т.п.) — повтор через 30 с, а не через 15 мин
    Timer { interval: 30000; running: root.wError && !root.wData; repeat: true; onTriggered: root.fetchWeather() }
    onNetUpChanged: if (netUp && !wData) fetchWeather()

    readonly property var wmo: ({
        0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast", 45: "Fog", 48: "Rime fog",
        51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle", 56: "Freezing drizzle", 57: "Freezing drizzle",
        61: "Light rain", 63: "Rain", 65: "Heavy rain", 66: "Freezing rain", 67: "Freezing rain",
        71: "Light snow", 73: "Snow", 75: "Heavy snow", 77: "Snow grains", 80: "Showers", 81: "Showers",
        82: "Heavy showers", 85: "Snow showers", 86: "Snow showers", 95: "Thunderstorm", 96: "Thunder+hail", 99: "Thunder+hail"
    })
    function wDesc(code) { return wmo[code] || "?"; }
    // залитые значки (Font Awesome в Nerd Font): контурные рядом со значками воркспейсов выглядели тонкими
    function wGlyph(code, day) {
        const c = code <= 1 ? (day ? 0xF05A8 : 0xF0F65)            // ясно
            : code === 2 ? (day ? 0xEEF0 : 0xEEEF)                 // переменная облачность
            : code === 3 ? 0xF0C2                                  // пасмурно
            : code === 45 || code === 48 ? 0xEF29                  // туман
            : [56, 57, 66, 67].includes(code) ? 0xEF1A             // ледяной дождь
            : code >= 51 && code <= 61 ? (day ? 0xEF1E : 0xEF1B)   // морось, слабый дождь
            : code === 63 ? 0xEF1C
            : code === 65 || code >= 80 && code <= 82 ? 0xEF1D     // сильный дождь, ливни
            : code >= 71 && code <= 77 || code === 85 || code === 86 ? 0xF2DC   // снег
            : code >= 95 ? 0xEF2C : 0;                             // гроза
        return c ? String.fromCodePoint(c) : "";
    }
    function deg(t) { return Math.round(t) + "°C"; }
    readonly property string weatherText: wData ? deg(wData.current.temperature_2m) : (wError ? "N/A" : "...")
    readonly property string weatherGlyph: wData ? wGlyph(wData.current.weather_code, wData.current.is_day) : ""

    // ---- раскладка клавиатуры ----
    readonly property var layoutShort: ({ "English (US)": "EN", "Russian": "RU", "Serbian": "SR" })
    property string mainKb: ""
    property string layout: ""
    function setLayout(name) { root.layout = layoutShort[name] || name.slice(0, 2).toUpperCase(); }
    Process {
        id: kbProc
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const kb = JSON.parse(this.text).keyboards.find(k => k.main);
                if (!kb) return;
                root.mainKb = kb.name;
                root.setLayout(kb.active_keymap);
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activelayout") return;
            // data: "имя-клавиатуры,Название раскладки". Клавиатура ROYUAN — несколько устройств, и «главное» для
            // Hyprland (…-1) не то, на котором переключается язык, — поэтому слушаем любое
            const i = event.data.indexOf(",");
            root.setLayout(event.data.slice(i + 1));
        }
    }

    // ---- звук ----
    readonly property var sink: Pipewire.defaultAudioSink
    // выбранный в системе микрофон важнее: Pipewire.defaultAudioSource в Quickshell иногда застревает на
    // старом устройстве (например, наушники переподключились), и кнопка глушила не тот микрофон
    // Не биндингом, а через callLater: когда микрофон пропадает (например, комп ушёл в простой), Quickshell
    // сначала сообщает «выбранного больше нет», а defaultAudioSource ещё указывает на удаляемый узел —
    // чтение прямо в этот момент роняло всю оболочку (segfault)
    property var source: null
    function pickSource() { source = Pipewire.preferredDefaultAudioSource || Pipewire.defaultAudioSource; }
    Connections {
        target: Pipewire
        function onDefaultConfiguredAudioSourceChanged() { Qt.callLater(root.pickSource); }
        function onDefaultAudioSourceChanged() { Qt.callLater(root.pickSource); }
    }
    PwObjectTracker { objects: [root.sink, root.source].filter(n => n) }
    readonly property int volume: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: (sink && sink.audio) ? sink.audio.muted : false
    readonly property bool micMuted: (source && source.audio) ? source.audio.muted : false
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    function nodeName(n) {
        const s = n.description || n.nickname || n.name || "?";
        return s.length > 44 ? s.slice(0, 42) + ".." : s;
    }
    // анимации звука не запускаются при старте и сразу после смены устройства
    property bool audioArmed: false
    onSinkChanged: { audioArmed = false; armTimer.restart(); }
    onSourceChanged: { audioArmed = false; armTimer.restart(); }
    Timer { id: armTimer; interval: 800; running: true; onTriggered: root.audioArmed = true }

    // потоки приложений (для микшера): то, что сейчас играет
    // у потоков воспроизведения isSink = true; служебные петли vesktop (venmic) не показываем
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio
        && !(n.name || "").startsWith("venmic"))
    PwObjectTracker { objects: root.streams }
    function streamName(n) {
        const p = n.properties || {};
        return p["application.name"] || n.description || n.nickname || n.name || "?";
    }
    function streamMedia(n) { return (n.properties || {})["media.name"] || ""; }

    function setVol(node, v) { if (node && node.audio) node.audio.volume = Math.max(0, Math.min(1.5, v)); }
    function toggleMute(node) { if (node && node.audio) node.audio.muted = !node.audio.muted; }

    SystemClock { id: clock; precision: SystemClock.Seconds }

    // ---- словарь / переводчик: Google Translate (client=gtx), без ключа ----
    // авто: русское -> EN, остальное -> RU; Tab по кругу меняет язык перевода
    // языки (коды Google); китайский — упрощённый. Выбор "из" и "в" сохраняется между запусками
    readonly property var dictLangList: ["en", "ru", "zh-CN", "ja", "ko", "de", "fr", "es", "it", "pt", "uk", "sr", "tr", "ar"]
    readonly property var dictTargets: ["auto"].concat(dictLangList)
    function dictLangLabel(c) { return c === "zh-CN" ? "zh" : c; }
    function dictLangCode(c) {   // "ZH-CN" / "zh" -> "zh-CN"
        const l = String(c || "").toLowerCase();
        if (l === "zh" || l === "zh-cn") return "zh-CN";
        return dictLangList.find(x => x.toLowerCase() === l) || l;
    }
    property string dictSource: "auto"
    property string dictTarget: "auto"
    property string dictQuery: ""
    property var dictData: null
    property string dictState: ""        // "" | loading | ok | none | error
    property bool dictHold: false        // открытие словаря ждёт выделенный текст и ответ на него (до 250 мс)
    onDictArrived: dictHold = false
    Timer { id: dictHoldMax; interval: 250; onTriggered: root.dictHold = false }
    property string dictPair: ""         // "EN>RU"
    property string dictNote: ""
    property int dictSeq: 0              // отбрасываем ответы на устаревшие запросы
    signal dictArrived()
    function dictUrl(q, tl, sl) {
        return "https://translate.googleapis.com/translate_a/single?client=gtx&sl=" + (sl || "auto") + "&tl=" + tl
            + "&hl=en&dt=t&dt=at&dt=bd&dt=md&dt=ex&dt=rm&dt=ss&q=" + encodeURIComponent(q);
    }
    // Google (неофициальный gtx) иногда режет IP: отвечает переадресацией на google.com/sorry («подозрительный
    // трафик»). Тогда — MyMemory (бесплатный, язык определяет сам), а Google не трогаем 10 минут,
    // чтобы частыми запросами не продлевать блокировку
    property real dictGoogleOffUntil: 0
    function dictFetch(url, cb) {
        if (Date.now() < dictGoogleOffUntil) { dictMyMemory(url, cb); return; }
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return;
            let d = null;
            try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
            if (d) { cb(d); return; }
            if (x.status !== 0 || /google\.com\/sorry/.test(String(x.responseURL || ""))) {   // ответ есть, но не перевод — блок
                dictGoogleOffUntil = Date.now() + 600000;
                console.warn("dict: Google Translate refused (" + x.status + "), using MyMemory for 10 min");
            }
            dictMyMemory(url, cb);
        };
        x.open("GET", url);
        x.send();
        xhrLimit(x, 12000);
    }
    // тот же запрос через MyMemory; ответ — в виде Google ([[[перевод, оригинал]], null, язык]), чтобы дальше всё как было
    function dictMyMemory(gurl, cb) {
        const arg = k => { const m = String(gurl).match(new RegExp("[?&]" + k + "=([^&]*)")); return m ? decodeURIComponent(m[1]) : ""; };
        const q = arg("q"), tl = arg("tl") || "ru", sl = arg("sl") || "auto";
        if (!q || q.length > 480) { cb(null); return; }
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return;
            let r = null;
            try { r = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
            const rd = r && r.responseData;
            // «тот же язык» (русское слово в русский) — не ошибка: язык известен, словарь сам повернёт в EN
            if (r && /DISTINCT LANGUAGES/i.test(String(r.responseDetails || rd && rd.translatedText || ""))) { cb([[[q, q]], null, tl]); return; }
            if (!rd || r.responseStatus !== 200 || !rd.translatedText) { cb(null); return; }
            const det = String(rd.detectedLanguage || (sl !== "auto" ? sl : "")).toLowerCase().split("-")[0];
            cb([[[String(rd.translatedText), q]], null, det || null]);
        };
        x.open("GET", "https://api.mymemory.translated.net/get?q=" + encodeURIComponent(q) + "&langpair="
               + (sl === "auto" ? "autodetect" : sl) + "|" + tl);
        x.send();
        xhrLimit(x, 12000);
    }
    // язык слова по раскладке, на которой его набрали: одно слово Google часто путает
    // (кириллица — русский/болгарский/сербский…). Вставленный из выделения текст — без подсказки.
    property bool dictPasted: false
    // переход по ссылке: язык слова известен заранее (варианты — язык перевода, синонимы — язык оригинала)
    property string dictForceSl: ""
    property string dictForceQ: ""
    // история законченных запросов (то, что было на экране при закрытии, по Enter или по клику)
    readonly property string dictHistPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-dict-history.json"
    property var dictHistory: []
    FileView {
        id: dictHistFile
        path: root.dictHistPath
        printErrors: false
        onLoaded: { try { root.dictHistory = JSON.parse(text()); } catch (e) {} }
    }
    function dictRemember(q) {
        q = (q || "").trim();
        if (!q || q.length > 60) return;
        dictHistory = [q].concat(dictHistory.filter(x => x.toLowerCase() !== q.toLowerCase())).slice(0, 30);
        dictHistFile.setText(JSON.stringify(dictHistory));
    }
    function dictHintLang(q) {
        if (dictForceSl && q === dictForceQ) return dictForceSl;
        if (dictSource !== "auto") return dictSource;   // язык оригинала выбран вручную
        if (dictPasted) return "";
        const cyr = /[а-яёђјљњћџ]/i.test(q);
        if (layout === "RU" && cyr) return "ru";
        if (layout === "SR") return "sr";
        return "";   // EN-раскладка: латиницей пишут на многих языках — пусть определяет Google
    }
    function dictLookup(q) {
        q = q.trim();
        const seq = ++dictSeq;
        dictNote = "";
        if (!q) { dictQuery = ""; dictData = null; dictState = ""; dictPair = ""; dictArrived(); return; }
        dictQuery = q;
        dictState = "loading";
        const finish = (d, sl, tl) => {
            if (seq !== dictSeq) return;
            if (!d) { dictState = "error"; dictData = null; dictArrived(); return; }
            d.asked = q;   // слово ответа — вместе с ответом: dictQuery меняется уже при отправке следующего
            dictData = d;
            dictPair = String(sl || d[2] || "?").toUpperCase() + ">" + tl.toUpperCase();
            dictState = "ok";
            dictArrived();
        };
        // ответ Google есть (он же определил язык) — уточняем: слова на английский — Викисловарь,
        // фразы — DeepL (если в настройках есть ключ); не вышло — остаётся Google
        const done = (d, sl, tl) => {
            if (seq !== dictSeq) return;
            if (!d) { finish(d, sl, tl); return; }
            const src = String(sl || d[2] || "").toLowerCase(), n = q.split(/\s+/).length;
            const viaDeepl = () => {
                if (!dictDeeplOk(src, tl)) { finish(d, sl, tl); return; }
                dictDeepl(q, src, tl, (txt, err) => {
                    if (seq !== dictSeq) return;
                    if (err) dictNote = "DeepL: " + err + " · showing Google";
                    finish(txt ? dictWithDeepl(d, txt, q) : d, sl, tl);
                });
            };
            if (n <= 2 && tl === "en" && dictWiktKey(src)) {
                dictWikt(q, src, senses => {
                    if (seq !== dictSeq) return;
                    if (senses) finish(dictWithWikt(d, senses, q), sl, tl);
                    else if (n > 1) viaDeepl();
                    else finish(d, sl, tl);
                });
            } else if (n > 1) viaDeepl();
            else finish(d, sl, tl);
        };
        // куда переводить: авто — русское в EN, остальное в RU; в тот же язык не переводим
        const pickTl = src => {
            let tl = dictTarget === "auto" ? (src === "ru" ? "en" : "ru") : dictTarget;
            if (tl === src) tl = src === "ru" ? "en" : "ru";
            return tl;
        };
        const hint = dictHintLang(q);
        if (hint) {
            const tl = pickTl(hint);
            dictFetch(dictUrl(q, tl, hint), d => done(d, hint, tl));
            return;
        }
        const first = dictTarget === "auto" ? "ru" : dictTarget;
        dictFetch(dictUrl(q, first), d => {
            if (seq !== dictSeq) return;
            const src = d ? String(d[2] || "") : "";
            const tl = pickTl(src);
            if (d && tl !== first) dictFetch(dictUrl(q, tl, src || "auto"), d2 => done(d2, src, tl));
            else done(d, src, first);
        });
    }
    // ---- Викисловарь (en.wiktionary): толкует слова любых языков по-английски — для перевода НА английский
    // это лучший словарь: все значения, разговорные тоже («прикол» — joke, punch line; не «Funny», как у Google)
    function dictWiktKey(c) { return ({ sr: "sh", "zh-cn": "zh" })[c] || (/^[a-z]{2,3}$/.test(c) && c !== "en" ? c : ""); }
    function dictWiktClean(h) {
        // <style>/<script> — вместе с содержимым (Викисловарь вставляет CSS прямо в толкование), потом теги
        return String(h || "").replace(/<(style|script)\b[\s\S]*?<\/\1>/gi, "").replace(/<[^>]+>/g, "")
            .replace(/(\.mw-[\w-]+[^{}]*)?\{[^{}]*\}/g, "")   // CSS, если тег уже срезан
            .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&quot;/g, "\"")
            .replace(/&#0?39;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/\s+/g, " ").trim();
    }
    // короткий вариант из толкования: без помет в скобках, до «;» («(colloquial) joke, gag; prank» -> «joke, gag»)
    function dictWiktGloss(t) {
        let g = String(t).replace(/^(\([^)]*\)\s*)+/, "").replace(/\s*\[[^\]]*\]/g, "").split(/;|:/)[0].trim();   // и без «[with над …]»
        if (g.length > 32) g = g.split(",")[0].trim();
        return g.replace(/[.]$/, "");
    }
    function dictWikt(q, src, cb) {
        const key = dictWiktKey(src);
        const tryWord = (w, next, depth) => {
            const x = new XMLHttpRequest();
            x.onreadystatechange = () => {
                if (x.readyState !== XMLHttpRequest.DONE) return;
                let d = null;
                try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
                const ents = d && d[key] ? d[key] : [];
                // части речи по порядку важности; формы слова («genitive of …») не считаем значениями
                const order = ["Noun", "Verb", "Adjective", "Adverb", "Pronoun", "Phrase", "Idiom", "Interjection"];
                const senses = ents.map(e => ({
                    pos: e.partOfSpeech,
                    defs: (e.definitions || []).filter(df => !/form-of-definition/.test(df.definition))
                        .map(df => {
                            const ex = (df.parsedExamples || [])[0];
                            return { text: root.dictWiktClean(df.definition),
                                     ex: ex ? root.dictWiktClean(ex.example) + (ex.translation ? " — " + root.dictWiktClean(ex.translation) : "") : "" };
                        }).filter(df => df.text)
                })).filter(sn => sn.defs.length)
                   .sort((a, b) => { const i = v => { const k = order.indexOf(v); return k < 0 ? 99 : k; }; return i(a.pos) - i(b.pos); });
                if (senses.length) { cb(senses); return; }
                // только формы слова («plural of прико́л»): идём к начальной форме по ссылке из толкования
                if (!depth) {
                    for (const e of ents) for (const df of (e.definitions || [])) {
                        const m = /form-of-definition-link[\s\S]*?href="\/wiki\/([^"#]+)/.exec(df.definition);   // ссылка на само слово, не на глоссарий
                        if (m) { tryWord(decodeURIComponent(m[1]).replace(/_/g, " "), next, 1); return; }
                    }
                }
                next();
            };
            x.open("GET", "https://en.wiktionary.org/api/rest_v1/page/definition/" + encodeURIComponent(w));
            x.setRequestHeader("Api-User-Agent", "Glyph/1.0 (https://github.com/jopajoe/glyph)");
            x.send();
            xhrLimit(x, 12000);
        };
        const low = q.toLowerCase();
        tryWord(low, () => low !== q ? tryWord(q, () => cb(null)) : cb(null));
    }
    // ответ Викисловаря — в форме ответа Google (её и рисует окно): d[0] перевод, d[1] варианты, d[12] толкования
    function dictWithWikt(d, senses, q) {
        const nd = d.slice();
        const uniq = a => a.filter((v, i) => v && a.findIndex(w => w.toLowerCase() === v.toLowerCase()) === i);
        nd[0] = [[dictWiktGloss(senses[0].defs[0].text), q]].concat((d[0] || []).filter(x => x && x[3]));   // транскрипцию Google оставляем
        nd[1] = senses.slice(0, 3).map(sn => [sn.pos.toLowerCase(), uniq(sn.defs.map(df => dictWiktGloss(df.text))).slice(0, 5)]);
        nd[12] = senses.slice(0, 2).map(sn => [sn.pos.toLowerCase(), sn.defs.slice(0, 2).map(df => [df.text, "", df.ex || null])]);
        nd[11] = null;
        nd.via = "wiktionary";
        return nd;
    }
    // ---- DeepL: фразы переводит лучше всех; ключ — Settings → Apps → dictionary (secrets/deepl.json) ----
    property string deeplKey: ""
    FileView {
        path: Quickshell.shellDir + "/secrets/deepl.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.deeplKey = String(JSON.parse(text()).key || "").trim(); } catch (e) { root.deeplKey = ""; } }
        onLoadFailed: root.deeplKey = ""
    }
    readonly property var deeplLangs: ["ar", "bg", "cs", "da", "de", "el", "en", "es", "et", "fi", "fr", "hu", "id", "it", "ja", "ko",
                                       "lt", "lv", "nb", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "tr", "uk", "zh-cn", "zh"]
    function dictDeeplOk(src, tl) { return !!deeplKey && deeplLangs.includes(String(tl).toLowerCase()) && (!src || deeplLangs.includes(src)); }
    function dictDeepl(q, src, tl, cb) {
        const t = String(tl).toLowerCase();
        const target = t === "en" ? "EN-US" : t === "pt" ? "PT-BR" : t.startsWith("zh") ? "ZH-HANS" : t.toUpperCase();
        const body = { text: [q], target_lang: target };
        if (src) body.source_lang = src.startsWith("zh") ? "ZH" : src.toUpperCase();
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return;
            let d = null;
            try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
            if (d && d.translations && d.translations[0]) cb(d.translations[0].text, "");
            else cb("", x.status === 403 ? "wrong key" : x.status === 456 ? "monthly limit reached" : x.status ? "error " + x.status : "no connection");
        };
        x.open("POST", deeplKey.endsWith(":fx") ? "https://api-free.deepl.com/v2/translate" : "https://api.deepl.com/v2/translate");
        x.setRequestHeader("Authorization", "DeepL-Auth-Key " + deeplKey);
        x.setRequestHeader("Content-Type", "application/json");
        x.send(JSON.stringify(body));
        xhrLimit(x, 12000);
    }
    // перевод DeepL — главным, вариант Google — в «or:» (если другой)
    function dictWithDeepl(d, txt, q) {
        const nd = d.slice(), g = dictMain(d).trim();
        nd[0] = [[txt, q]].concat((d[0] || []).filter(x => x && x[3]));
        const alts = d[5] && d[5].length === 1 && d[5][0] && d[5][0][2] ? d[5][0][2] : [];
        nd[5] = [[q, null, (g && g.toLowerCase() !== txt.trim().toLowerCase() ? [[g]] : []).concat(alts)]];
        nd.via = "deepl";
        return nd;
    }
    function dictCycleTarget() { dictSetTarget(dictTargets[(dictTargets.indexOf(dictTarget) + 1) % dictTargets.length]); }
    function dictCycleSource() { dictSetSource(dictTargets[(dictTargets.indexOf(dictSource) + 1) % dictTargets.length]); }
    function dictSetSource(c) { dictSource = c; dictForceSl = ""; dictSaveLangs(); if (dictQuery) dictLookup(dictQuery); }
    function dictSetTarget(c) { dictTarget = c; dictSaveLangs(); if (dictQuery) dictLookup(dictQuery); }
    // поменять направление: то, что сейчас перевелось "из X в Y", станет "из Y в X"
    function dictSwap() {
        const pr = dictPair.split(">");
        const from = dictSource !== "auto" ? dictSource : (pr[0] ? dictLangCode(pr[0]) : "auto");
        const to = pr[1] ? dictLangCode(pr[1]) : dictTarget;
        dictSource = to || "auto";
        dictTarget = from || "auto";
        dictForceSl = "";
        dictSaveLangs();
        if (dictQuery) dictLookup(dictQuery);
    }
    FileView {
        id: dictLangFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-dict-langs.json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(text());
                if (root.dictTargets.includes(o.sl)) root.dictSource = o.sl;
                if (root.dictTargets.includes(o.tl)) root.dictTarget = o.tl;
            } catch (e) {}
        }
    }
    function dictSaveLangs() { dictLangFile.setText(JSON.stringify({ sl: dictSource, tl: dictTarget })); }
    function dictMain(d) {
        return d && d[0] ? d[0].filter(x => typeof x[0] === "string").map(x => x[0]).join("") : "";
    }

    // ---- сеть (NetworkManager через nmcli): провод, Wi-Fi, VPN ----
    property var netDevs: []          // [{ dev, type, state, conn }]
    property var wifiList: []         // [{ ssid, signal, secure, inUse }], одна строка на сеть
    property var netCons: []          // сохранённые подключения [{ name, type, active, dev }]
    property bool wifiRadio: true
    property string netIp: ""
    property string netBusy: ""       // что сейчас делается: «connecting Home...»
    property string netErr: ""
    property string netPwFor: ""      // сеть, для которой вводится пароль
    property bool wifiScanning: false
    property real netRx: 0            // байт/с для активного устройства
    property real netTx: 0
    property var netPrev: null
    readonly property var wifiDev: netDevs.find(d => d.type === "wifi") || null
    readonly property var netMain: netDevs.find(d => d.type === "ethernet" && d.state === "connected")
                                   || netDevs.find(d => d.type === "wifi" && d.state === "connected") || null
    readonly property var wifiCur: wifiList.find(w => w.inUse) || null
    // nmcli -t: поля через «:», внутри значения «:» и «\» экранированы обратной чертой
    function nmSplit(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue; }
            if (c === ":") { out.push(cur); cur = ""; continue; }
            cur += c;
        }
        out.push(cur);
        return out;
    }
    Process {
        id: nmProc
        command: ["sh", "-c", 'echo "#dev"; nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device; echo "#radio"; nmcli radio wifi; '
            + 'echo "#wifi"; nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no; '
            + 'echo "#con"; nmcli -t -f NAME,TYPE,ACTIVE,DEVICE connection show; '
            + 'echo "#ip"; ip -4 route get 1.1.1.1 2>/dev/null | sed -n "s/.* src \\([0-9.]*\\).*/\\1/p"']
        stdout: StdioCollector {
            onStreamFinished: {
                let sect = "";
                const devs = [], wifi = {}, cons = [];
                for (const l of this.text.split("\n")) {
                    if (l.startsWith("#")) { sect = l.slice(1); continue; }
                    if (!l.trim()) continue;
                    if (sect === "dev") { const f = root.nmSplit(l); devs.push({ dev: f[0], type: f[1], state: f[2], conn: f[3] || "" }); }
                    else if (sect === "radio") root.wifiRadio = l.trim() === "enabled";
                    else if (sect === "wifi") {
                        const f = root.nmSplit(l), ssid = f[1];
                        if (!ssid) continue;
                        const w = { ssid: ssid, signal: +f[2] || 0, secure: !!f[3] && f[3] !== "--", inUse: f[0] === "*" };
                        const o = wifi[ssid];
                        if (!o || w.inUse || (!o.inUse && w.signal > o.signal)) wifi[ssid] = w;
                    }
                    else if (sect === "con") { const f = root.nmSplit(l); cons.push({ name: f[0], type: f[1], active: f[2] === "yes", dev: f[3] || "" }); }
                    else if (sect === "ip") root.netIp = l.trim();
                }
                root.netDevs = devs.filter(d => d.type !== "loopback");
                root.wifiList = Object.values(wifi).sort((a, b) => (b.inUse - a.inUse) || (b.signal - a.signal));
                root.netCons = cons;
            }
        }
    }
    function netRefresh() { if (nmProc.running) netAgain.restart(); else nmProc.running = true; }
    Timer { id: netAgain; interval: 400; onTriggered: root.netRefresh() }
    // события NetworkManager (подключилось, отвалилось, радио) — пересчёт с небольшой паузой
    Process {
        id: nmMonitor
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: _ => netDebounce.restart() }
        onExited: nmMonitorRestart.restart()
    }
    Timer { id: nmMonitorRestart; interval: 5000; onTriggered: nmMonitor.running = true }
    Timer { id: netDebounce; interval: 500; onTriggered: root.netRefresh() }
    Component.onCompleted: { netRefresh(); pickSource(); }
    // действие nmcli: пока идёт — подпись в меню, ошибка — тоже в меню
    Process {
        id: nmAct
        property string ssid: ""
        stderr: StdioCollector { id: nmActErr }
        onExited: code => {
            const err = nmActErr.text.trim().split("\n").pop().replace(/^Error:\s*/, "");
            root.netBusy = "";
            if (code !== 0) {
                // защищённая сеть без сохранённого пароля — спрашиваем его
                if (ssid && /secrets were required|password|802-11-wireless-security/i.test(err)) root.netPwFor = ssid;
                else root.netErr = err || "failed";
            }
            root.netRefresh();
        }
    }
    function netRun(args, busy, ssid) {
        if (nmAct.running) return;
        netErr = ""; netBusy = busy || ""; nmAct.ssid = ssid || "";
        nmAct.command = ["nmcli"].concat(args);
        nmAct.running = true;
    }
    function wifiToggle() { netRun(["radio", "wifi", wifiRadio ? "off" : "on"], ""); }
    function wifiRescan() {
        wifiScanning = true;
        Quickshell.execDetached(["nmcli", "device", "wifi", "rescan"]);
        wifiScanDone.restart();
    }
    Timer { id: wifiScanDone; interval: 4000; onTriggered: { root.wifiScanning = false; root.netRefresh(); } }
    function wifiConnect(w) {
        netPwFor = "";
        if (w.inUse) { if (wifiDev) netRun(["device", "disconnect", wifiDev.dev], "disconnecting..."); return; }
        const saved = netCons.find(c => c.type === "802-11-wireless" && c.name === w.ssid);
        if (saved) netRun(["connection", "up", "id", saved.name], "connecting " + w.ssid + "...", w.ssid);
        // открытая сеть или уже знакомая NetworkManager — без пароля; не вышло — nmAct спросит пароль
        else if (!w.secure) netRun(["device", "wifi", "connect", w.ssid], "connecting " + w.ssid + "...", w.ssid);
        else netPwFor = w.ssid;
    }
    function wifiConnectPw(ssid, pw) {
        netPwFor = "";
        netRun(["device", "wifi", "connect", ssid, "password", pw], "connecting " + ssid + "...", "");
    }
    function netSettings() {
        Quickshell.execDetached(["sh", "-c", 'command -v nm-connection-editor >/dev/null && exec nm-connection-editor; '
            + 'exec sh "$1" nmtui', "sh", Quickshell.shellDir + "/common/term.sh"]);
    }
    // скорость: раз в 2 с (заодно история для графика)
    Process {
        id: netDevStat
        command: ["cat", "/proc/net/dev"]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = root.netMain;
                if (!d) { root.netRx = 0; root.netTx = 0; root.netPrev = null; return; }
                const l = this.text.split("\n").find(x => x.trim().startsWith(d.dev + ":"));
                if (!l) return;
                const f = l.split(":")[1].trim().split(/\s+/), now = Date.now(), rx = +f[0], tx = +f[8];
                const p = root.netPrev;
                if (p && p.dev === d.dev && now > p.t) {
                    root.netRx = Math.max(0, (rx - p.rx) * 1000 / (now - p.t));
                    root.netTx = Math.max(0, (tx - p.tx) * 1000 / (now - p.t));
                    root.netRxHist = root.pushHist(root.netRxHist, root.netRx);
                    root.netTxHist = root.pushHist(root.netTxHist, root.netTx);
                }
                root.netPrev = { dev: d.dev, t: now, rx: rx, tx: tx };
            }
        }
    }
    property var netRxHist: []        // байт/с, раз в 2 с (2 мин — как у CPU)
    property var netTxHist: []
    Timer {
        interval: 2000; repeat: true; triggeredOnStart: true
        running: Settings.bar("net")
        onTriggered: netDevStat.running = true
    }
    // пинг — пока открыто меню сети. Куда: Settings net.ping (1.1.1.1 / 8.8.8.8 / gateway — роутер / custom)
    property int netPing: -1          // мс; -1 — нет ответа / ещё не мерили
    readonly property var pingOpts: ["1.1.1.1", "8.8.8.8", "gateway", "custom"]
    readonly property string pingMode: Settings.get("net", "ping") || "1.1.1.1"
    readonly property string pingHost: pingMode === "custom" ? (Settings.get("net", "pingCustom") || "").trim() : pingMode
    readonly property string pingLabel: pingMode === "gateway" ? "router" : pingHost || "custom (not set)"
    onPingHostChanged: { netPing = -1; if (jit && !jit.running) jit = null; }
    function pingNext() {   // клик в меню: следующий адрес по кругу (custom — только если задан)
        let i = pingOpts.indexOf(pingMode);
        do i = (i + 1) % pingOpts.length;
        while (pingOpts[i] === "custom" && !(Settings.get("net", "pingCustom") || "").trim());
        Settings.set("net", "ping", pingOpts[i]);
    }
    Process {
        id: pingProc
        command: ["sh", "-c", 'h=$1; [ "$h" = gateway ] && h=$(ip -4 route show default | awk "{print \\$3; exit}"); '
            + '[ -n "$h" ] && exec ping -n -c 1 -W 1 -- "$h"', "sh", root.pingHost]
        stdout: StdioCollector {
            onStreamFinished: { const m = this.text.match(/time[=<]([\d.]+)/); root.netPing = m ? Math.round(+m[1]) : -1; }
        }
    }
    // джиттер-тест из меню сети: 40 пингов раз в 0.2 с туда же, куда обычный пинг.
    // jitter — средний разброс соседних задержек (как в RFC 3550, без сглаживания): для игр и звонков важнее среднего
    readonly property int jitN: 40
    property var jit: null            // { running, rtt: [мс], lost, host }
    function jitStart() {
        if (jit && jit.running) return;
        jit = { running: true, rtt: [], lost: 0, lostSeq: [], host: pingLabel };
        jitProc.running = true;
    }
    function jitStats(j) {
        const r = j.rtt, n = r.length;
        if (!n) return null;
        let d = 0;
        for (let i = 1; i < n; i++) d += Math.abs(r[i] - r[i - 1]);
        const sent = n + j.lost;
        return { jitter: n > 1 ? d / (n - 1) : 0, avg: r.reduce((a, b) => a + b, 0) / n,
                 min: Math.min(...r), max: Math.max(...r), loss: sent ? 100 * j.lost / sent : 0 };
    }
    Process {
        id: jitProc
        // -O: о потерянном пакете ping пишет сразу («no answer yet»), не дожидаясь конца
        command: ["sh", "-c", 'h=$1; [ "$h" = gateway ] && h=$(ip -4 route show default | awk "{print \\$3; exit}"); '
            + '[ -n "$h" ] && exec ping -n -O -c ' + root.jitN + ' -i 0.2 -W 1 -- "$h"', "sh", root.pingHost]
        stdout: SplitParser {
            onRead: line => {
                const j = root.jit;
                if (!j) return;
                // «no answer yet» приходит и на медленный (дольше 0.2 с) ответ — если он потом всё же пришёл, это не потеря
                const sq = (line.match(/icmp_seq=(\d+)/) || [])[1];
                const m = line.match(/time[=<]([\d.]+)/);
                if (m) {
                    const late = sq && j.lostSeq.indexOf(sq) >= 0;
                    root.jit = Object.assign({}, j, { rtt: j.rtt.concat([+m[1]]), lost: j.lost - (late ? 1 : 0),
                                                      lostSeq: late ? j.lostSeq.filter(x => x !== sq) : j.lostSeq });
                } else if (/no answer yet/.test(line))
                    root.jit = Object.assign({}, j, { lost: j.lost + 1, lostSeq: j.lostSeq.concat([sq]) });
            }
        }
        onExited: if (root.jit) root.jit = Object.assign({}, root.jit, { running: false })
    }
    // внешний IP и страна: видно, включён ли VPN. Спрашиваем при открытии меню и при смене подключения
    property var netPub: null         // { ip, country }
    property string netPubKey: ""
    property real netPubAt: 0
    readonly property string netKey: (netMain ? netMain.conn : "") + "|" + netCons.filter(c => c.active && (c.type === "vpn" || c.type === "wireguard")).map(c => c.name).join(",")
    function netPubFetch() {
        if (!netMain) { netPub = null; return; }
        if (netPub && netPubKey === netKey && Date.now() - netPubAt < 300000) return;
        const key = netKey;
        netPubKey = key; netPubAt = Date.now();
        getJson("https://ipwho.is/", d => { root.netPub = d.success ? { ip: d.ip, country: d.country } : null; },
            () => getJson("https://get.geojs.io/v1/ip/geo.json", d => { root.netPub = { ip: d.ip, country: d.country || "" }; },
                          () => { root.netPub = null; root.netPubAt = 0; }));
    }
    function fmtRate(b) {
        return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB/s" : b >= 1024 ? Math.round(b / 1024) + " KB/s" : Math.round(b) + " B/s";
    }
    function wifiBars(sig) { const n = Math.max(1, Math.ceil(sig / 25)); return "▂▄▆█".slice(0, n) + "·".repeat(4 - n); }

    // ---- bluetooth (BlueZ) ----
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter !== null && btAdapter.enabled
    readonly property var btDevices: btAdapter ? btAdapter.devices.values : []
    readonly property var btConnected: btDevices.filter(d => d.connected)
    property bool btScanOwned: false          // поиск включили мы из меню: выключим при закрытии
    property var btPairTarget: null           // после сопряжения: доверять и подключить
    function btToggle() { if (btAdapter) btAdapter.enabled = !btAdapter.enabled; }
    function btScan(on) {
        if (!btAdapter) return;
        btAdapter.discovering = on;
        btScanOwned = on;
    }
    function btLabel(d) {
        let s = d.deviceName || d.name || d.address;
        if (s.length > 30) s = s.slice(0, 28) + "..";
        if (d.pairing) return s + "  pairing...";
        if (d.state === BluetoothDeviceState.Connecting) return s + "  connecting...";
        if (d.state === BluetoothDeviceState.Disconnecting) return s + "  disconnecting...";
        if (d.connected && d.batteryAvailable) return s + "  " + Math.round(d.battery * 100) + "%";
        return s;
    }
    Connections {
        target: root.btPairTarget
        ignoreUnknownSignals: true
        function onPairedChanged() {
            const d = root.btPairTarget;
            if (!d || !d.paired) return;
            if (!d.trusted) d.trusted = true;
            d.connect();
            root.btPairTarget = null;
        }
    }

    // ---- цветные строки для меню: сегменты { t: текст, c: цвет } ----
    function gray(v) {   // 0..1 -> от тёмно-серого к белому
        const g = Math.round(0x48 + (0xff - 0x48) * Math.max(0, Math.min(1, v))).toString(16).padStart(2, "0");
        return Theme.ink("#" + g + g + g);
    }
    function tempColor(t) { return t >= 80 ? root.warnColor : t >= 65 ? "#ffd27a" : root.fgColor; }
    function seg(t, c) { return { t: String(t), c: c || "" }; }
    // горизонтальная шкала из точек: заливка с градиентом от тёмного к белому
    function meter(v, w) {
        const out = [], n = Math.round(Math.max(0, Math.min(1, v)) * w * 2);
        for (let i = 0; i < w; i++) {
            const l = 2 * i < n, rr = 2 * i + 1 < n;
            const bits = (l ? 0x47 : 0x40) | (rr ? 0xB8 : 0x80);
            out.push(seg(String.fromCharCode(0x2800 + bits), l ? gray(0.15 + 0.85 * (i + 1) / w) : Theme.ink("#3a3a3a")));
        }
        return out;
    }
    // график истории точками: строка r (0 = нижняя) из rows, w символов = 2w последних значений
    function graph(vals, w, r, rows) {
        const need = 2 * w, v = vals.slice(-need);
        while (v.length < need) v.unshift(0);
        const L = [0, 0x40, 0x44, 0x46, 0x47], R = [0, 0x80, 0xA0, 0xB0, 0xB8];
        const out = [];
        for (let i = 0; i < need; i += 2) {
            const na = Math.max(0, Math.min(4, Math.round(v[i] * 4 * rows) - r * 4));
            const nb = Math.max(0, Math.min(4, Math.round(v[i + 1] * 4 * rows) - r * 4));
            let bits = L[na] | R[nb];
            if (r === 0) bits |= (na ? 0 : 0x40) | (nb ? 0 : 0x80);
            out.push(seg(String.fromCharCode(0x2800 + bits), gray(Math.max(v[i], v[i + 1]) * 1.2)));
        }
        return out;
    }
    function gb(kb) { return (kb / 1048576).toFixed(1) + "G"; }
    function fmtUptime(sec) {
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        return (d ? d + "d " : "") + h + "h " + m + "m";
    }

    // "шум" символами: первые p*длины символов настоящие, остальные случайные
    readonly property string glitch: "#%&@$*+=/\\<>01"
    function scramble(str, p) {
        return Fx.scramble(str, p, "bar");   // общий пресет: common/Fx.qml
    }
    readonly property var en: Qt.locale("en_US")

    // ================= плеер (MPRIS) =================
    property var pinnedPlayer: null
    readonly property var players: Mpris.players.values
    readonly property var player: {
        const ps = players;
        if (pinnedPlayer && ps.includes(pinnedPlayer)) return pinnedPlayer;
        return ps.find(p => p.isPlaying) || ps.find(p => (p.identity || "").toLowerCase().includes("spotify")) || ps[0] || null;
    }
    readonly property bool hasTrack: player !== null && (player.trackTitle || "") !== ""
    // длина трека. Браузеры (Zen/Firefox) после перемотки теряют её из MPRIS — тогда Quickshell отдаёт
    // длину = позиции, как у эфира. Помним последнюю настоящую длину этого трека и берём её
    readonly property string lenKey: player ? (player.identity || "") + "|" + (player.trackTitle || "") : ""
    readonly property real rawLen: player && player.lengthSupported && player.length > 0
                                   && player.length > player.position + 0.5 ? player.length : 0
    property real lenCache: 0
    property string lenCacheKey: ""
    onRawLenChanged: if (rawLen > 0) { lenCache = rawLen; lenCacheKey = lenKey; }
    readonly property real playerLen: rawLen > 0 ? rawLen : (lenCacheKey === lenKey ? lenCache : 0)
    readonly property string trackLabel: {
        if (!hasTrack) return "";
        const a = trackArtistShown;
        const t = (a ? a + " - " : "") + trackTitleShown;
        return t.length > 34 ? t.slice(0, 31) + "..." : t;
    }

    // ================= распознавание трека =================
    // браузер / YouTube отдают в MPRIS канал вместо артиста и название с мусором:
    // "(106) Song - Artist (Official Video)", "Artist - Topic", "ArtistVEVO"...
    // 1) чистим и строим кандидатов (артист/название в обе стороны);
    // 2) lrclib ищет по каждому, берём совпадение по длительности;
    // 3) не нашлось — iTunes узнаёт песню по грязной строке, и снова lrclib.
    // Подтверждённое источником имя (trackCanon) показывается в баре и плеере.
    readonly property bool trackIsWeb: player !== null
        && (/firefox|zen|chrom|brave|vivaldi|edge|opera|librewolf|floorp|mozilla/i.test(player.identity || "")
            || /youtu/i.test(String((player.metadata || {})["xesam:url"] || "")))
    readonly property var trackParsed: hasTrack ? parseTrack(player.trackArtist || "", player.trackTitle || "", trackIsWeb) : null
    property var trackCanon: null
    readonly property string trackArtistShown: trackCanon ? trackCanon.artist : trackParsed ? trackParsed.artist : ""
    readonly property string trackTitleShown: trackCanon ? trackCanon.title : trackParsed ? trackParsed.title : ""

    function stripNoise(s) {
        s = String(s).replace(/^\(\d+\)\s*/, "").replace(/\s*[-–—|]\s*YouTube(\s+Music)?\s*$/i, "");
        const kw = "official|video|audio|lyric|visuali[sz]er|m/?v\\b|\\bhd\\b|\\bhq\\b|4k|8k|remaster|explicit|extended|full album|color coded"
                 + "|letra|legendad|перевод|клип|премьера|караоке|live session";
        const br = new RegExp("\\s*[\\(\\[【「](?=[^\\)\\]】」]*(?:" + kw + "))[^\\)\\]】」]*[\\)\\]】」]", "gi");
        s = s.replace(br, "");
        s = s.replace(/\s*[|｜]\s*(?=.*(official|video|audio|lyric|prod|mv)).*$/i, "");
        s = s.replace(/\s+(official\s+(music\s+)?video|official\s+audio|lyric\s+video|lyrics)\s*$/i, "");
        return s.replace(/\s{2,}/g, " ").trim();
    }
    function dropFeat(s) { return String(s).replace(/\s*[\(\[]?\s*\b(?:feat\.?|ft\.?|featuring)\s+[^\)\]]*[\)\]]?/i, "").trim(); }
    function cleanChannel(a) {
        let x = String(a).replace(/\s*-\s*Topic$/i, "").trim();
        if (/VEVO$/.test(x)) {
            x = x.replace(/VEVO$/, "");
            if (!/\s/.test(x)) x = x.replace(/([a-z])([A-Z])/g, "$1 $2");
        }
        x = x.replace(/\s*(?:official(?:\s+channel)?|music)\s*$/i, "").trim();
        return x || a;
    }
    function parseTrack(a, t, web) {
        if (!web) {
            const title = String(t).replace(/\s+-\s+(\d{4}\s+)?remaster(ed)?(\s+\d{4})?(\s+version)?$/i, "").trim();
            return { artist: a, title: title, cands: [{ artist: a, title: dropFeat(title) }], q: dropFeat(a + " " + title) };
        }
        const topic = /\s-\sTopic$/i.test(a);
        const ch = cleanChannel(a);
        let artist = ch, title = stripNoise(t);
        const cands = [];
        if (!topic) {
            const m = title.match(/^(.+?)\s+[-–—~]\s+(.+)$/) || title.match(/^(.+?)\s*[「『"“](.+?)[」』"”]/);
            if (m) {
                const l = m[1].trim(), r = stripNoise(m[2]);
                artist = l; title = r;
                cands.push({ artist: l, title: r });
                cands.push({ artist: r, title: l });          // бывает "Песня - Альбом/Игра"
                cands.push({ artist: ch, title: l });         // артист — сам канал
            }
        } else {
            const m = title.match(/^(.+?)\s+[-–—]\s+(.+)$/);  // у Topic-канала хвост через " - " — обычно версия/альбом
            if (m) cands.push({ artist: ch, title: m[1].trim() });
        }
        cands.unshift({ artist: artist, title: title });
        const seen = {}, uniq = [];
        for (const c of cands) {
            const x = { artist: dropFeat(c.artist), title: dropFeat(c.title) };
            const k = (x.artist + "|" + x.title).toLowerCase();
            if (!seen[k] && x.title && x.artist.toLowerCase() !== x.title.toLowerCase()) { seen[k] = true; uniq.push(x); }
        }
        return { artist: artist, title: title, cands: uniq.slice(0, 4), q: dropFeat(stripNoise(t)) + (topic ? " " + ch : "") };
    }
    // похожесть названий по словам (0..1) — отсекает случайные результаты поиска
    function titleSim(x, y) {
        const w = s => String(s).toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim().split(" ").filter(z => z);
        const A = w(x), B = w(y);
        if (!A.length || !B.length) return 0;
        const hit = A.filter(z => B.includes(z)).length;
        return hit / Math.min(A.length, B.length);
    }
    // позицию MPRIS надо опрашивать самим
    Timer {
        interval: 250; repeat: true
        running: root.player !== null && root.player.isPlaying
        onTriggered: root.player.positionChanged()
    }
    // пауза/играть: по плееру в баре пробегает шум, на пике цвет меняется (пауза — красный)
    readonly property bool playPaused: player !== null && !player.isPlaying
    property real pauseK: playPaused ? 1 : 0     // 0 обычный цвет .. 1 цвет паузы
    // как выглядит пауза (Settings > Visualizer > paused): dim — тускнеет (по умолчанию), red — красным, none — никак
    readonly property string pauseLook: { const v = String(Settings.get("cava", "paused") ?? "dim"); return ["dim", "red", "none"].includes(v) ? v : "dim"; }
    readonly property real pauseKr: pauseLook === "red" ? pauseK : 0     // доля красного
    readonly property real pauseKd: pauseLook === "dim" ? pauseK : 0     // доля тусклости
    readonly property color pauseColor: pauseLook === "red" ? warnColor : pauseLook === "dim" ? dimColor : fgColor
    property real pauseNoise: 0                  // 0 чисто .. 1 весь в шуме
    Behavior on pauseK { NumberAnimation { duration: 140 } }
    onPlayPausedChanged: pauseDelay.restart()
    // при смене трека плеер на миг встаёт на паузу — это не настоящая пауза, глитч не играем.
    // ждём, пока состояние устоится; если рядом была смена трека — цвет меняем тихо
    property real lastTrackChange: 0
    Timer {
        id: pauseDelay; interval: 300
        onTriggered: {
            const want = root.playPaused ? 1 : 0;
            if (want === root.pauseK && !pauseFx.running) return;          // мигнуло и вернулось
            if (Date.now() - root.lastTrackChange < 1200) { pauseFx.stop(); root.pauseNoise = 0; root.pauseK = want; }
            else pauseFx.restart();
        }
    }
    SequentialAnimation {
        id: pauseFx
        NumberAnimation { target: root; property: "pauseNoise"; to: 1; duration: 200; easing.type: Easing.OutQuad }
        ScriptAction { script: root.pauseK = root.playPaused ? 1 : 0 }
        NumberAnimation { target: root; property: "pauseNoise"; to: 0; duration: 380; easing.type: Easing.InQuad }
    }
    function mixColor(a, b, k) {
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }
    function fmtTime(sec) {
        sec = Math.max(0, Math.floor(sec || 0));
        return Math.floor(sec / 60) + ":" + String(sec % 60).padStart(2, "0");
    }

    // ================= текст песни (lrclib.net → NetEase → lyrics.ovh) =================
    property bool lyricsOpen: false
    property var lyrics: []          // [{ t: секунды, s: строка }]
    property string lyricsState: ""  // loading | ok | plain | none
    property string lyricsKey: ""
    readonly property string trackKey: hasTrack ? (player.trackArtist || "") + "|" + player.trackTitle : ""
    // трек распознаём всегда (не только при открытом тексте): название сменилось — через паузу ищем
    onTrackKeyChanged: { lastTrackChange = Date.now(); trackCanon = null; trackIdTimer.restart(); }
    Timer { id: trackIdTimer; interval: 700; onTriggered: root.fetchLyrics() }
    onLyricsOpenChanged: if (lyricsOpen) fetchLyrics()
    function parseLrc(txt) {
        const out = [];
        for (const line of (txt || "").split("\n")) {
            const re = /\[(\d+):(\d+(?:\.\d+)?)\]/g;
            let m, times = [], last = 0;
            while ((m = re.exec(line)) !== null) { times.push(parseInt(m[1]) * 60 + parseFloat(m[2])); last = re.lastIndex; }
            // теги слов: "<00:12.34>слово" -> метки { t, c } (время -> позиция символа)
            let rest = line.slice(last), text = "", marks = [];
            const wr = /<(\d+):(\d+(?:\.\d+)?)>/g;
            let pos = 0;
            while ((m = wr.exec(rest)) !== null) {
                text += rest.slice(pos, m.index);
                marks.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), c: -1, at: text.length });
                pos = wr.lastIndex;
            }
            text += rest.slice(pos);
            const lead = text.length - text.replace(/^\s+/, "").length;   // trimStart в движке QML нет
            text = text.trim();
            for (const mk of marks) mk.c = Math.max(0, Math.min(text.length, mk.at - lead));
            for (const t of times) out.push({ t: t, s: text, marks: marks });
        }
        out.sort((a, b) => a.t - b.t);
        return out;
    }
    // метки караоке для строки i: свои теги слов или время строки, разложенное по словам пропорционально длине
    function lineMarks(i) {
        const l = lyrics[i];
        if (!l) return [];
        const next = lyrics[i + 1];
        const end = next ? next.t : l.t + Math.max(2, l.s.length * 0.09);
        if (l.marks && l.marks.length) return l.marks.concat([{ t: end, c: l.s.length }]);
        const s = l.s, marks = [];
        // поём не всю паузу до следующей строки: на длинные хвосты тишины не растягиваем
        const sing = Math.min((end - l.t) * 0.9, 0.6 + s.length * 0.11);
        const re = /\S+/g;
        let m, words = [];
        while ((m = re.exec(s)) !== null) words.push({ c0: m.index, c1: m.index + m[0].length });
        const total = words.reduce((a, w) => a + (w.c1 - w.c0) + 1, 0) || 1;
        let t = l.t;
        for (const w of words) {
            marks.push({ t: t, c: w.c0 });
            t += sing * ((w.c1 - w.c0) + 1) / total;
            marks.push({ t: t - 0.001, c: w.c1 });
        }
        marks.push({ t: l.t + sing, c: s.length });
        return marks;
    }
    // сколько символов строки уже «спето» к моменту pos (дробное)
    function karaokeChars(marks, pos) {
        if (!marks.length) return 0;
        if (pos <= marks[0].t) return marks[0].c;
        for (let k = 0; k + 1 < marks.length; k++) {
            const a = marks[k], b = marks[k + 1];
            if (pos < b.t) return a.c + (b.c - a.c) * Math.max(0, Math.min(1, (pos - a.t) / Math.max(0.001, b.t - a.t)));
        }
        return marks[marks.length - 1].c;
    }
    // GET + JSON; через 9 с сдаёмся (cb(null)), чтобы медленный источник не вешал поиск
    function lrcGet(url, cb) {
        const x = new XMLHttpRequest();
        let done = false;
        const t = Qt.createQmlObject("import QtQuick; Timer { interval: 9000 }", root);
        const host = String(url).replace(/^https?:\/\/([^\/]+).*$/, "$1");
        t.triggered.connect(() => { if (done) return; done = true; t.destroy(); x.abort();
                                    console.warn("lyrics: " + host + " не ответил за 9 с"); cb(null); });
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || done) return;
            done = true;
            t.destroy();
            let d = null;
            try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
            if (x.status !== 200 && x.status !== 404) console.warn("lyrics: " + host + " → " + (x.status || "нет связи"));
            cb(d);
        };
        x.open("GET", url);
        x.send();
        t.start();
    }
    // NetEase: в начале LRC идут титры "作曲 : ...", "吉他：..." — выкидываем
    function neteaseClean(lrc) {
        return String(lrc || "").split("\n")
            .filter(l => !/^(\[[^\]]*\])*\s*[\u3400-\u9fff\s]{1,8}[:：]/.test(l) && !/纯音乐/.test(l)
                         && !/^\[00:00[.:]0+\][^\n]* - /.test(l))   // "Песня - Артист" на 0:00
            .join("\n");
    }
    property string lyricsNote: ""   // пометка в окне (например, другая версия трека)
    property real lyricsOffset: 0    // ручная подстройка таймингов, с (колесо над окном)
    function fetchLyrics() {
        if (!hasTrack || trackKey === lyricsKey) return;
        const key = trackKey;
        lyricsKey = key;
        lyrics = [];
        lyricsNote = "";
        lyricsOffset = 0;
        lyricsState = "loading";
        const P = trackParsed;
        const enc = encodeURIComponent;
        // имя от источника; если оно лишь добавляет хвост к нашему ("Molotov (Paused)") — оставляем наше
        const canonOf = (ar, ti) => ({ artist: ar || P.artist,
                                       title: titleSim(ti, P.title) >= 1 && P.title.length <= String(ti).length ? P.title : ti });
        const len = player.length > 0 ? player.length : 0;
        const diff = x => len > 0 && x.duration ? Math.abs(x.duration - len) : 999;
        // результат относится к нашему треку: название похоже на одного из кандидатов
        const relevant = x => P.cands.some(c => titleSim(x.trackName, c.title) >= 0.6) || titleSim(x.trackName, P.q) >= 0.6;
        let all = [], pending = 0;
        const search = (urls, then) => {
            pending += urls.length;
            for (const u of urls) lrcGet(u, d => {
                if (key !== lyricsKey) return;
                for (const x of (d || [])) if (!all.some(y => y.id === x.id)) all.push(x);
                if (--pending === 0) then();
            });
        };
        // last — источники кончились: соглашаемся на текст без таймингов
        const finish = last => {
            const synced = all.filter(x => x.syncedLyrics && relevant(x));
            synced.sort((x, y) => diff(x) - diff(y));
            const best = synced[0];
            if (best && (len === 0 || diff(best) <= 8)) {
                lyrics = parseLrc(best.syncedLyrics);
                lyricsState = "ok";
                trackCanon = canonOf(best.artistName, best.trackName);
                return true;
            }
            if (!last) return false;
            const any = best || all.find(x => x.plainLyrics && relevant(x));
            const txt = any ? (any.plainLyrics || (any.syncedLyrics || "").replace(/\[[^\]]*\]/g, "").replace(/<[^>]*>/g, "")) : "";
            if (txt.trim()) {
                lyrics = txt.split("\n").map(s => ({ t: -1, s: s.trim() }));
                lyricsState = "plain";
                if (!trackCanon) trackCanon = canonOf(any.artistName, any.trackName);
                if (best) lyricsNote = "no timings for this version (" + fmtTime(best.duration) + " vs " + fmtTime(len) + ")";
                return true;
            }
            return false;
        };
        // NetEase Cloud Music: поиск по кандидатам, тексты лучших совпадений кладём в all в формате lrclib
        const netease = then => {
            const qs = [], seenQ = {};
            const addQ = q => { const k = q.toLowerCase().trim(); if (k && !seenQ[k]) { seenQ[k] = true; qs.push(q); } };
            if (trackCanon) addQ(trackCanon.artist + " " + trackCanon.title);
            for (const c of P.cands.slice(0, 2)) addQ(c.artist + " " + c.title);
            addQ(P.q);
            if (!qs.length) { then(); return; }
            const songs = [];
            let pend = Math.min(qs.length, 3);
            const pick = () => {
                let res = songs.filter(x => relevant(x));
                res.sort((x, y) => diff(x) - diff(y));
                res = res.slice(0, 3);
                if (!res.length) { then(); return; }
                let left = res.length;
                for (const x of res) lrcGet("https://music.163.com/api/song/lyric?id=" + x.neId + "&lv=1&tv=-1", d => {
                    if (key !== lyricsKey) return;
                    const lrc = neteaseClean(d && d.lrc && d.lrc.lyric);
                    if (lrc.trim()) {
                        if (/\[\d+:\d+/.test(lrc)) x.syncedLyrics = lrc; else x.plainLyrics = lrc;
                        if (!all.some(y => y.id === x.id)) all.push(x);
                    }
                    if (--left === 0) then();
                });
            };
            for (const q of qs.slice(0, 3)) lrcGet("https://music.163.com/api/search/get?type=1&limit=5&s=" + enc(q), d => {
                if (key !== lyricsKey) return;
                for (const r of ((d && d.result && d.result.songs) || [])) {
                    if (songs.some(y => y.neId === r.id)) continue;
                    songs.push({ id: "ne" + r.id, neId: r.id, trackName: r.name,
                                 artistName: ((r.artists || [])[0] || {}).name || "",
                                 duration: (r.duration || 0) / 1000, syncedLyrics: null, plainLyrics: null });
                }
                if (--pend === 0) pick();
            });
        };
        // lyrics.ovh: только текст без таймингов, последний шанс
        const ovh = () => {
            const c = trackCanon ? { artist: trackCanon.artist, title: trackCanon.title } : P.cands[0];
            if (!c) { lyricsState = "none"; return; }
            lrcGet("https://api.lyrics.ovh/v1/" + enc(c.artist) + "/" + enc(c.title), d => {
                if (key !== lyricsKey) return;
                const txt = String((d && d.lyrics) || "").replace(/\r/g, "").replace(/^Paroles de la chanson[^\n]*\n/i, "");
                if (txt.trim()) {
                    lyrics = txt.split("\n").map(s => ({ t: -1, s: s.trim() }));
                    lyricsState = "plain";
                } else lyricsState = "none";
            });
        };
        // всё перепробовали: тексты с таймингами из NetEase, потом любой текст, потом lyrics.ovh
        const step3 = () => {
            if (finish(false)) return;
            netease(() => {
                if (key !== lyricsKey) return;
                if (finish(true)) return;
                ovh();
            });
        };
        const first = P.cands.map(c => "https://lrclib.net/api/search?artist_name=" + enc(c.artist) + "&track_name=" + enc(c.title))
                       .concat(["https://lrclib.net/api/search?q=" + enc(P.q)]);
        search(first, () => {
            if (finish(false)) return;
            // второй источник: iTunes узнаёт песню по грязной строке
            lrcGet("https://itunes.apple.com/search?media=music&entity=song&limit=5&term=" + enc(P.q), d => {
                if (key !== lyricsKey) return;
                let res = ((d && d.results) || []).filter(r => P.cands.some(c => titleSim(r.trackName, c.title) >= 0.6)
                                                         || titleSim(r.trackName, P.q) >= 0.6);
                if (len > 0) res = res.filter(r => !r.trackTimeMillis || Math.abs(r.trackTimeMillis / 1000 - len) <= 12);
                if (res.length) trackCanon = canonOf(res[0].artistName, dropFeat(res[0].trackName));
                const urls = res.slice(0, 3).map(r => "https://lrclib.net/api/search?artist_name=" + enc(r.artistName)
                                                      + "&track_name=" + enc(dropFeat(r.trackName)));
                if (!urls.length) { step3(); return; }
                search(urls, step3);
            });
        });
    }
    // ================= перевод текста песни =================
    // Google Translate (тот же, что в словаре), весь текст одним POST-запросом; строки остаются на своих местах
    property string lyricsTrLang: "off"      // off | код языка
    property string lyricsTrLast: "ru"       // язык, который включается по ЛКМ
    property var lyricsTr: []                // перевод по строкам lyrics
    property string lyricsTrState: ""        // "" | loading | ok | same | error
    property string lyricsTrKey: ""
    FileView {
        id: lyrTrFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-lyrics-tr.json"
        printErrors: false
        onLoaded: { try { const o = JSON.parse(text()); root.lyricsTrLast = o.last || "ru"; root.lyricsTrLang = o.on ? root.lyricsTrLast : "off"; } catch (e) {} }
    }
    function lyricsTrSave() { lyrTrFile.setText(JSON.stringify({ on: lyricsTrLang !== "off", last: lyricsTrLast })); }
    function lyricsTrToggle() { lyricsTrLang = lyricsTrLang === "off" ? lyricsTrLast : "off"; lyricsTrSave(); }
    function lyricsTrCycle() {
        const l = dictLangList, i = l.indexOf(lyricsTrLast);
        lyricsTrLast = l[(i + 1) % l.length];
        lyricsTrLang = lyricsTrLast;
        lyricsTrSave();
    }
    readonly property string lyricsTrWant: lyricsTrLang !== "off" && (lyricsState === "ok" || lyricsState === "plain")
                                           ? lyricsKey + "#" + lyricsTrLang : ""
    onLyricsTrWantChanged: translateLyrics()
    function translateLyrics() {
        const want = lyricsTrWant;
        if (!want) { lyricsTr = []; lyricsTrState = ""; lyricsTrKey = ""; return; }
        if (want === lyricsTrKey) return;
        lyricsTrKey = want;
        lyricsTr = [];
        lyricsTrState = "loading";
        const src = lyrics.map(l => l.s);
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || want !== lyricsTrKey) return;
            let d = null;
            try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
            if (!d || !d[0]) { lyricsTrState = "error"; return; }
            if (String(d[2] || "").toLowerCase() === lyricsTrLang.toLowerCase()) { lyricsTrState = "same"; return; }
            const out = d[0].filter(seg => typeof seg[0] === "string").map(seg => seg[0]).join("").split("\n");
            // пустые строки текста не переводились — раскладываем перевод обратно по непустым
            const res = [];
            let k = 0;
            for (const line of src) res.push(line.trim() ? (out[k++] || "").trim() : "");
            lyricsTr = res;
            lyricsTrState = "ok";
        };
        x.open("POST", "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=" + lyricsTrLang + "&dt=t");
        x.setRequestHeader("Content-Type", "application/x-www-form-urlencoded;charset=UTF-8");
        x.send("q=" + encodeURIComponent(src.filter(l => l.trim()).join("\n")));
        xhrLimit(x, 12000);
    }

    // текущая строка: последняя, чьё время уже наступило (с небольшим опережением)
    readonly property int lyricIdx: {
        if (lyricsState !== "ok" || !player) return -1;
        const pos = player.position + 0.25 + lyricsOffset;
        let i = -1;
        for (let k = 0; k < lyrics.length; k++) { if (lyrics[k].t <= pos) i = k; else break; }
        return i;
    }

    // ---- общие компоненты ----
    component BarText: Text {
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: root.fontSize
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering   // без этого Qt размывает пиксельный шрифт
        Layout.alignment: Qt.AlignVCenter
    }

    component BarButton: Item {
        id: btn
        property string text: ""
        property color color: root.fgColor
        property alias font: btnLabel.font
        signal clicked()
        // minChars: не уже стольких символов — числа без пробела, но бар не дёргается при 9 → 10
        property int minChars: 0
        BarText { id: btnZero; visible: false; text: "0" }
        implicitWidth: Math.max(btnLabel.implicitWidth, minChars * btnZero.implicitWidth)
        implicitHeight: btnLabel.implicitHeight
        Layout.alignment: Qt.AlignVCenter
        // при наведении — только ярче (без увеличения и свечения)
        readonly property bool lit: btnHover.hovered
        HoverHandler { id: btnHover }
        opacity: lit ? 1 : root.restOp
        Behavior on opacity { NumberAnimation { duration: 120 } }
        BarText {
            id: btnLabel; text: btn.text
            x: Math.round((btn.width - implicitWidth) / 2)   // при minChars текст по центру, а не с хвостом справа
            color: btn.lit ? Theme.ink("#ffffff") : btn.color
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        // idle: раз в 9 с у правого верхнего угла мигает ASCII-искорка
        property bool idle: false
        property int idlePhase: 0
        IdleSpark { visible: btn.idle; x: btnLabel.width - 2; y: -4; phase: btn.idlePhase }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }
    // значок с idle-искоркой (для своих кнопок со сложной разметкой)
    component IconGlyph: Item {
        id: ng
        property string glyph: ""
        property color color: root.fgColor
        property int size: root.iconSize
        property int idlePhase: 0        // сдвиг искорки в тиках (см. IdleSpark)
        implicitWidth: ngIcon.implicitWidth
        implicitHeight: ngIcon.implicitHeight
        // при наведении — только ярче
        HoverHandler { id: ngHover }
        readonly property bool lit: ngHover.hovered
        property bool hoverDim: true    // false — яркостью управляет родитель
        opacity: lit || !hoverDim ? 1 : root.restOp
        Behavior on opacity { NumberAnimation { duration: 120 } }
        BarText {
            id: ngIcon
            text: ng.glyph
            color: ng.lit ? Theme.ink("#ffffff") : ng.color
            Behavior on color { ColorAnimation { duration: 120 } }
            font.family: root.iconFont; font.pixelSize: ng.size; font.bold: false
        }
        IdleSpark { x: ngIcon.width - 2; y: -root.sz(4); phase: ng.idlePhase }
    }
    // idle-анимация значков слева: раз в 9 с у правого верхнего угла мигает ASCII-искорка ". + * + ."
    component IdleSpark: Text {
        id: sp
        property int phase: 0                    // сдвиг в тиках, чтобы значки мигали не одновременно
        readonly property int period: 75         // тиков по 120 мс = 9 с
        readonly property var seq: [".", "+", "*", "+", "."]
        readonly property int k: (root.idleTick - phase + period) % period
        text: k < seq.length ? seq[k] : ""
        color: root.dimColor
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: root.sz(9)
        font.bold: true
    }
    // шкала из точек, которая выезжает при изменении value и уезжает через 1.5 сек
    component PopMeter: Item {
        id: pm
        property real value: 0
        property int cells: 10
        property int rightPad: 0
        property bool open: false
        readonly property real fullW: pmText.implicitWidth + rightPad
        width: open ? fullW : 0
        height: pmText.implicitHeight
        clip: true
        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        onValueChanged: {
            if (!root.audioArmed) return;
            open = true;
            pmTimer.restart();
        }
        Timer { id: pmTimer; interval: 1500; onTriggered: pm.open = false }
        BarText {
            id: pmText
            textFormat: Text.StyledText
            text: root.meter(pm.value, pm.cells).map(x => "<font color='" + x.c + "'>" + x.t + "</font>").join("")
                  + "<font color='" + root.dimColor + "'>" + "</font>"
        }
    }
    // значок шрифтом Nerd Font; fat — тонким по рисунку (bluetooth, микрофон): он же ещё раз со сдвигом на 1 px
    component Glyph: BarText {
        id: gl
        property bool fat: false
        font.family: root.iconFont; font.pixelSize: root.iconSize; font.bold: false
        Text { visible: gl.fat; x: 1; text: gl.text; color: gl.color; font: gl.font; renderType: Text.NativeRendering }
    }
    component Sep: BarText { text: root.sep; color: root.dimColor; Layout.leftMargin: root.sepGap / 2; Layout.rightMargin: root.sepGap / 2 }

    // строка ASCII-меню: появляется с "шумом" по мере анимации
    component MenuLine: BarText {
        required property var popup
        font.pixelSize: root.menuFontSize
        property int index: 0
        property string line: ""
        property string rich: ""      // StyledText-версия строки, показывается после проявления
        readonly property real p: popup.progress(index)
        readonly property bool useRich: rich !== "" && p >= 1
        textFormat: useRich ? Text.StyledText : Text.PlainText
        text: useRich ? rich : popup.scramble(line, p)
        height: popup.lh
        verticalAlignment: Text.AlignVCenter
        property bool isBorder: false
        opacity: (p > 0 ? 1 : 0) * (isBorder ? 1 - popup.asciiFade : 1)
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData

            anchors { top: true; left: true; right: true }
            implicitHeight: root.barHeight
            color: "transparent"
            WlrLayershell.namespace: "qs-bar"
            // фон внутри contentItem — чтобы его тоже перекрашивала тема
            // в светлой теме с картинкой фон рисует шейдер (ThemeFx keep), здесь его нет
            readonly property bool keepImg: Theme.fxActive && barImg.visible
            // пока работает шейдер темы, фон рисует он: у каждой стороны волны своя плотность
            Rectangle { anchors.fill: parent; z: -100; color: root.bgColor; visible: !Theme.fxActive }
            // картинка по центру бара (Settings > Bar image): ширина, сдвиг по x, какая часть по высоте, фейд по бокам, прозрачность
            // обёртка: keep-текстура снимается с неё, чтобы в неё попал layer.effect картинки (фейд)
            Item {
                id: barImgBox
                anchors.fill: parent
                z: -99
                Item {
                    id: barImg
                    readonly property string src: String(Settings.get("barImg", "path") || "").trim()
                    visible: src !== "" && bi.status === Image.Ready
                    // размер (zoom) — ширина картинки; полоса в баре ровно по картинке
                    readonly property real zoom: Math.max(0.2, Math.min(8, Number(Settings.get("barImg", "zoom")) || 1))
                    width: Math.round(Math.min(parent.width, 600 * zoom))
                    height: parent.height
                    x: Math.round((parent.width - width) / 2 + (Number(Settings.get("barImg", "x")) || 0) * (parent.width - width) / 2)
                    clip: true
                    Image {
                        id: bi
                        source: barImg.src === "" ? "" : "file://" + barImg.src.replace(/^~(?=\/|$)/, Quickshell.env("HOME"))
                        asynchronous: true
                        sourceSize.width: Math.min(4096, Math.round(barImg.width * 2))
                        smooth: true
                        mipmap: true
                        width: barImg.width
                        height: implicitWidth > 0 ? Math.round(width * implicitHeight / implicitWidth) : parent.height
                        // 0 — верх картинки, 1 — низ: какую полосу видно в баре
                        y: -Math.round(Math.max(0, height - barImg.height) * Math.max(0, Math.min(1, Number(Settings.get("barImg", "y") ?? 0.5))))
                    }
                    // прозрачность — uniform-ом: в keep-текстуре (ShaderEffectSource) opacity самого элемента теряется
                    layer.enabled: true
                    layer.effect: ShaderEffect {
                        property real fade: Math.max(0, Math.min(0.5, Number(Settings.get("barImg", "fade") ?? 0.3)))
                        property real op: Math.max(0, Math.min(1, Number(Settings.get("barImg", "opacity") ?? 0.6)))
                        fragmentShader: Qt.resolvedUrl("../common/barimg.frag.qsb")
                    }
                }
            }
            // светлая тема: картинка не инвертируется — её текстура идёт в шейдер окна отдельно
            // без картинки шейдеру всё равно нужна текстура — пустая 1×1 (keepRect за окном, не читается)
            Item { id: keepDummy; width: 1; height: 1; opacity: 0.001 }
            ShaderEffectSource {
                id: barImgKeep
                visible: false
                sourceItem: bar.keepImg ? barImgBox : keepDummy
                hideSource: bar.keepImg
                live: bar.keepImg
            }
            // светлая тема / переход: шейдер на всё содержимое окна (common/Theme.qml)
            Component {
                id: barFx
                ThemeFx {
                    itemX: 0; screenW: bar.width
                    keep: barImgKeep
                    ownBg: true
                    bgA: Theme.barAlphaAt(Theme.fromL)
                    bgATo: Theme.barAlphaAt(Theme.toL)
                    bgRgb: Theme.tintRgbAt("bar", Theme.fromL)
                    bgRgbTo: Theme.tintRgbAt("bar", Theme.toL)
                    keepRect: bar.keepImg ? Qt.rect(0, 0, barImgBox.width, barImgBox.height) : Qt.rect(-10, -10, 1, 1)
                }
            }
            // авто-прозрачность (common/Theme.qml): где бар, спрятан ли, где картинка — её яркость не считается
            Binding { target: Theme; property: "barPx"; value: bar.height }
            Binding { target: Theme; property: "barHidden"; value: bar.hideP > 0.5 }
            Binding { target: Theme; property: "barSkip"; value: barImg.visible && bar.width > 0 ? [barImg.x / bar.width, (barImg.x + barImg.width) / bar.width] : null }
            Binding { target: bar.contentItem.layer; property: "effect"; value: barFx }
            Binding { target: bar.contentItem.layer; property: "enabled"; value: Theme.fxActive }
            // клавиатуру бар берёт только пока открыт словарь
            WlrLayershell.keyboardFocus: (dictOpen || netPwActive) && !root.launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            // что сейчас открыто — пересчитывает refreshMenus()
            property bool menuOpen: false
            property bool dictOpen: false
            property bool btMenuOpen: false
            property bool netMenuOpen: false
            property bool procOpen: false
            property bool gpuOpen: false
            property bool pomoOpen: false
            property bool screenOpen: false
            property bool trayOpen: false
            property var grabWindows: [bar]

            readonly property var monitor: Hyprland.monitorFor(modelData)
            // цветной значок в светлой теме остаётся своего цвета (Theme.keep); пересчёт на каждом шаге перехода
            function keepCol(c, it) {
                if (!Theme.fxActive || !it) return c;
                return Theme.keep(c, (Theme.wipe, it.mapToItem(null, it.width / 2, 0).x), bar.width);
            }

            // ---- автохайд: на пустом воркспейсе бар уезжает вверх (там рабочий стол с виджетами) ----
            // место под бар (exclusive zone) не трогаем, чтобы окна не прыгали; вернуть — подвести мышь к верхнему краю
            readonly property bool wsEmpty: {
                const ws = monitor ? monitor.activeWorkspace : null;
                return !!ws && !Hyprland.toplevels.values.some(t => t.workspace && t.workspace.id === ws.id);
            }
            property bool peek: false
            // режим на пустом воркспейсе (настройки → Empty workspace): compact | hide | full
            readonly property string emptyMode: Settings.get("empty", "mode")
            readonly property string barAnim: Settings.get("empty", "anim")
            property bool foldTest: false     // проверка через IPC: qs ipc call bar foldTest true
            readonly property bool idleState: (wsEmpty || foldTest) && !peek && !menuOpen && !root.launcherOpen
            readonly property bool autoHidden: idleState && emptyMode === "hide"
            readonly property bool compact: idleState && emptyMode === "compact"
            readonly property bool folded: autoHidden || compact
            property real hideP: 0
            Behavior on hideP { NumberAnimation { duration: bar.folded ? Fx.closeMs + 60 : Fx.morphMs + 80; easing.type: bar.folded ? Easing.InCubic : Easing.OutCubic } }
            onFoldedChanged: hideP = folded ? 1 : 0
            // анимации появления: expand — раздвигается от центра, slide — съезжает сверху, fade — проявляется
            Scale { id: barFold; origin.x: bar.width / 2; origin.y: 0; xScale: bar.barAnim === "expand" ? 1 - 0.92 * bar.hideP : 1 }
            Binding { target: bar.contentItem; property: "transform"; value: [barFold] }
            Binding { target: bar.contentItem; property: "y"; value: bar.barAnim === "slide" ? -bar.height * bar.hideP : 0 }
            Binding { target: bar.contentItem; property: "opacity"; value: 1 - bar.hideP }
            Binding { target: bar.contentItem; property: "enabled"; value: bar.hideP < 0.5 }

            // ---- компактный режим: плашка по центру поверх (отдельное окно), наведение — раздвинуть бар ----
            readonly property var wsSorted: Hyprland.workspaces.values.filter(w => w.id > 0).map(w => w.id).sort((a, b) => a - b)
            readonly property string pillText: {
                const parts = [];
                const ws = bar.monitor ? bar.monitor.activeWorkspace : null;
                if (Settings.get("empty", "pillWs") !== false && ws)
                    parts.push((bar.wsSorted.indexOf(ws.id) + 1) + "/" + bar.wsSorted.length);
                if (Settings.get("empty", "pillDate")) parts.push(root.en.toString(clock.date, "ddd dd MMM"));
                if (Settings.get("empty", "pillTime") !== false) parts.push(Qt.formatTime(clock.date, "HH:mm"));
                return parts.join("   ");
            }
            readonly property bool pillWx: Settings.get("empty", "pillWeather") !== false && root.weatherText !== ""
            PanelWindow {
                id: pillWin
                screen: bar.screen
                anchors { top: true; left: true; right: true }
                implicitHeight: root.barHeight
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "qs-bar-pill"
                color: "transparent"
                visible: bar.emptyMode === "compact" && bar.hideP > 0.001
                mask: Region { item: pillBox }
                // светлая тема: тот же шейдер, что у бара (окно своё — без него плашка всегда тёмная)
                Component { id: pillFx; ThemeFx { bgKind: "bar"; itemX: 0; screenW: pillWin.width } }
                Binding { target: pillWin.contentItem.layer; property: "effect"; value: pillFx }
                Binding { target: pillWin.contentItem.layer; property: "enabled"; value: Theme.fxActive && pillWin.visible && pillWin.width > 0 }
                // плашка: при раскрытии фон раздвигается на всю ширину и тает, содержимое бара проявляется под ним
                Rectangle {
                    readonly property real k: bar.hideP
                    readonly property real w0: pillBox.width
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: w0 + (parent.width - w0) * (1 - k)
                    height: parent.height
                    color: root.bgColor
                    opacity: k
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.dimColor; opacity: 0.35 }
                }
                Item {
                    id: pillBox
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: pillRow.implicitWidth + 36
                    height: parent.height
                    opacity: Math.max(0, bar.hideP * 2 - 1)
                    // уголки-скобки, как у окон
                    // скобки по краям плашки — только при квадратных окнах (decoration:rounding = 0)
                    Rectangle { visible: Theme.hyprRounding <= 0; x: 0; y: 4; width: 2; height: 6; color: root.fgColor; opacity: 0.6 }
                    Rectangle { visible: Theme.hyprRounding <= 0; x: parent.width - 2; y: 4; width: 2; height: 6; color: root.fgColor; opacity: 0.6 }
                    Rectangle { visible: Theme.hyprRounding <= 0; x: 0; y: parent.height - 10; width: 2; height: 6; color: root.fgColor; opacity: 0.6 }
                    Rectangle { visible: Theme.hyprRounding <= 0; x: parent.width - 2; y: parent.height - 10; width: 2; height: 6; color: root.fgColor; opacity: 0.6 }
                    Row {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: root.sz(10)
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: bar.pillText }
                        Glyph { anchors.verticalCenter: parent.verticalCenter; visible: bar.pillWx && text !== ""; text: root.weatherGlyph }
                        BarText { anchors.verticalCenter: parent.verticalCenter; visible: bar.pillWx; text: root.weatherText }
                    }
                    HoverHandler { onHoveredChanged: if (hovered) { bar.peek = true; peekOff.stop(); } }
                }
            }
            HoverHandler { id: barHover; onHoveredChanged: if (!hovered) peekOff.restart(); else peekOff.stop() }
            Timer { id: peekOff; interval: 700; onTriggered: if (!barHover.hovered) bar.peek = false }
            onWsEmptyChanged: if (!wsEmpty) peek = false
            // полоска 2px у верхнего края: ловит мышь, пока бар спрятан
            PanelWindow {
                screen: bar.screen
                anchors { top: true; left: true; right: true }
                implicitHeight: 2
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "qs-bar-edge"
                color: "transparent"
                visible: bar.autoHidden && bar.hideP > 0.5
                HoverHandler { onHoveredChanged: if (hovered) { bar.peek = true; peekOff.stop(); } }
            }

            // свой список воркспейсов: удалённый в Hyprland сначала доигрывает анимацию схлопывания
            ListModel { id: wsModel }
            readonly property var wsVals: Hyprland.workspaces.values.filter(w => w.id > 0).map(w => ({ id: w.id, name: w.name }))
            onWsValsChanged: syncWs()
            Component.onCompleted: { syncWs(); hideP = folded ? 1 : 0; }
            function syncWs() {
                const want = {};
                for (const w of wsVals) want[w.id] = w;
                for (let i = 0; i < wsModel.count; i++) {
                    const e = wsModel.get(i);
                    if (!want[e.wsId] && !e.dying) wsModel.setProperty(i, "dying", true);
                    else if (want[e.wsId]) {
                        if (e.dying) wsModel.setProperty(i, "dying", false);
                        if (e.wsName !== want[e.wsId].name) wsModel.setProperty(i, "wsName", want[e.wsId].name);
                        delete want[e.wsId];
                    }
                }
                for (const id in want) {
                    const w = want[id];
                    let pos = 0;
                    while (pos < wsModel.count && wsModel.get(pos).wsId < w.id) pos++;
                    wsModel.insert(pos, { wsId: w.id, wsName: w.name, dying: false });
                }
            }
            function dropWs(id) {
                for (let i = 0; i < wsModel.count; i++)
                    if (wsModel.get(i).wsId === id && wsModel.get(i).dying) { wsModel.remove(i); return; }
            }

            function focusWs(ws) { Hyprland.dispatch("hl.dsp.focus({ workspace = " + JSON.stringify(ws) + " })"); }

            // ================= ASCII-меню =================
            property var menuTray: null     // элемент трея, чьё меню открыто (меню трея одно)
            property var menuStack: []      // путь по подменю трея

            Binding { target: root; property: "procWatch"; value: bar.procOpen }
            Binding { target: root; property: "gpuWatch"; value: bar.gpuOpen }

            // все окна меню (и открытые, и доигрывающие закрытие)
            function menuList() {
                const out = [];
                for (let i = 0; i < menuInst.count; i++) { const m = menuInst.objectAt(i); if (m) out.push(m); }
                return out;
            }
            function menuOf(kind) { return menuList().find(m => m.menuKind === kind) || null; }
            function closeAllMenus() { for (const m of menuList()) m.hide(); }
            // Esc закрывает всё открытое из бара, как и клик мимо. Пока открыто меню, клавиатуру держит grab (ниже):
            // она у бара или у того меню, над которым мышь, — поэтому Esc ловят и бар, и сами меню.
            // Ввод пароля Wi-Fi: первый Esc отменяет ввод, второй закрывает
            function escMenus() { if (netPwActive) root.netPwFor = ""; else closeAllMenus(); }
            Item { id: escKeys; focus: true; Keys.onEscapePressed: bar.escMenus() }
            function dropMenu(uid) {
                for (let i = 0; i < menuModel.count; i++) {
                    if (menuModel.get(i).uid !== uid) continue;
                    const m = menuInst.objectAt(i);
                    if (!m || !m.visible) menuModel.remove(i);   // успели открыть заново — не трогаем
                    return;
                }
            }
            // открыть меню; повторный вызов для того же меню — закрыть только его, остальные не трогаем
            function openPopup(kind, item, x) {
                // audio и mixer — одно окно, переключаются на месте
                const fam = k => (k === "audio" || k === "mixer") ? "audio" : k === "sleep" ? "power" : k;
                const ex = menuList().find(m => fam(m.menuKind) === fam(kind)) || null;
                if (ex && ex.visible && !ex.closing && ex.menuKind !== kind) { ex.switchKind(kind); return; }
                if (ex && ex.visible && !ex.closing && (kind !== "tray" || menuTray === item)) { ex.hide(); return; }
                if (kind === "tray") {
                    menuTray = item;
                    menuStack = [];
                    opener.menu = item.menu;
                }
                if (kind === "weather" && !root.wData) root.fetchWeather();
                // словарь: развёртка ждёт, пока станет ясно, что в нём будет (выделенный текст / ответ, до 250 мс) —
                // ставим ожидание до появления окна, иначе анимация успевает стартовать раньше
                if (kind === "dict") { root.dictHold = true; dictHoldMax.restart(); }
                grabReady = false;   // новое окно попадёт в grab, когда появится его поверхность
                if (ex) {
                    ex.menuKind = kind;
                    ex.menuX = x;
                    ex.order = ++menuSeq;
                    ex.reopen();
                    return;
                }
                menuSeq++;
                menuModel.append({ uid: menuSeq, kind: kind, x: x });
            }
            // пересчёт: что открыто, кто кого перекрывает (новое меню сверху, старые под ним)
            function menusChanged() { Qt.callLater(bar.refreshMenus); }
            function refreshMenus() {
                const vis = menuList().filter(m => m.visible);
                const has = k => vis.some(m => m.menuKind === k && !m.closing);
                menuOpen = vis.length > 0;
                dictOpen = has("dict");
                btMenuOpen = has("bluetooth");
                netMenuOpen = has("net");
                procOpen = has("cpu") || has("ram");
                gpuOpen = has("gpu");
                pomoOpen = has("pomo");
                screenOpen = has("screen");
                trayOpen = has("tray");
                grabWindows = [bar].concat(vis, lyricsWin.visible ? [lyricsWin] : []);
                const top0 = bar.height + root.popupGap;
                const placed = [];
                for (const m of vis.slice().sort((a, b) => b.order - a.order)) {
                    const x = m.anchor.rect.x, w = m.implicitWidth;
                    let push = root.pushBelow(root.notifArea, x, w, top0);
                    for (const a of placed) push = Math.max(push, root.pushBelow(a, x, w, top0));
                    m.pushY = push;
                    placed.push({ x: x, y: top0 + push, w: w, h: m.contentH });
                }
                if (bar.screen === Quickshell.screens[0]) root.menuAreas = placed;
            }
            Connections {
                target: root
                function onNotifAreaChanged() { bar.menusChanged(); }
            }
            Connections {
                target: lyricsWin
                function onVisibleChanged() { bar.menusChanged(); }
            }
            function popupAt(kind, item, anchorItem) {
                openPopup(kind, item, anchorItem.mapToItem(null, 0, 0).x);
            }
            function enterSub(entry) {
                menuStack = menuStack.concat([entry]);
                opener.menu = entry;
                const m = menuOf("tray"); if (m) m.play();
            }
            function leaveSub() {
                menuStack = menuStack.slice(0, -1);
                opener.menu = menuStack.length ? menuStack[menuStack.length - 1] : menuTray.menu;
                const m = menuOf("tray"); if (m) m.play();
            }

            QsMenuOpener { id: opener }

            // ---- словарь: ввод в невидимое поле бара, отображение — строкой ASCII-меню ----
            TextInput {
                id: dictInput
                width: 1; height: 1
                opacity: 0
                activeFocusOnTab: false
                onTextChanged: { dictDebounce.restart(); dictBlink.restart(); bar.blinkOn = true; }
                // вставка (Ctrl+V, Shift+Insert) — язык определяет Google; набор руками — подсказка по раскладке
                Keys.onPressed: ev => {
                    if (ev.key === Qt.Key_Left && (ev.modifiers & Qt.AltModifier)) { bar.dictGoBack(); ev.accepted = true; return; }
                    if (ev.key === Qt.Key_S && (ev.modifiers & Qt.AltModifier)) { root.dictSwap(); ev.accepted = true; return; }
                    if (ev.key === Qt.Key_Up) { if (bar.histIdx < 0) bar.histStart = dictInput.text; bar.dictHist(1); ev.accepted = true; return; }
                    if (ev.key === Qt.Key_Down) { bar.dictHist(-1); ev.accepted = true; return; }
                    if (ev.matches(StandardKey.Paste)) root.dictPasted = true;
                    else if (ev.text && ev.text >= " " && !(ev.modifiers & Qt.ControlModifier)) { root.dictPasted = false; bar.histIdx = -1; }
                    ev.accepted = false;   // клавишу пропускаем в поле
                }
                onCursorPositionChanged: { dictBlink.restart(); bar.blinkOn = true; }
                Keys.onEscapePressed: bar.escMenus()
                Keys.onTabPressed: root.dictCycleTarget()
                Keys.onBacktabPressed: root.dictCycleSource()
                Keys.onReturnPressed: bar.dictCopy()
                Keys.onEnterPressed: bar.dictCopy()
            }
            Timer { id: dictDebounce; interval: 300; onTriggered: root.dictLookup(dictInput.text) }   // пауза после набора
            property bool blinkOn: true
            Timer { id: dictBlink; interval: 530; repeat: true; running: bar.dictOpen; onTriggered: bar.blinkOn = !bar.blinkOn }
            property var dictBack: []      // стек статей для Alt+←
            property int histIdx: -1       // позиция в истории для ↑/↓
            property var histList: []      // снимок истории на момент первого ↑
            property string histStart: ""  // что было в поле до листания
            // статья простояла на экране 0.7 с — слово в историю (промежуточные буквы при наборе не попадут)
            Timer {
                id: dictSettle
                interval: 700
                onTriggered: if (root.dictState === "ok" && root.dictQuery === dictInput.text.trim()) root.dictRemember(root.dictQuery)
            }
            function setDictText(t) {
                dictInput.text = t;
                dictInput.cursorPosition = t.length;
                dictDebounce.stop();
                root.dictLookup(t);
            }
            // ссылка "w:<язык>:<слово>"
            function dictFollow(link) {
                const L = String(link);
                if (L.startsWith("sl:")) { root.dictSetSource(L.slice(3)); return; }
                if (L.startsWith("tl:")) { root.dictSetTarget(L.slice(3)); return; }
                if (L === "swap") { root.dictSwap(); return; }
                const m = L.match(/^w:([^:]*):(.*)$/);
                if (!m) return;
                const word = decodeURIComponent(m[2]);
                if (root.dictQuery) { root.dictRemember(root.dictQuery); dictBack = dictBack.concat([root.dictQuery]); }
                root.dictForceSl = m[1];
                root.dictForceQ = word;
                root.dictPasted = !m[1];
                histIdx = -1;
                setDictText(word);
            }
            function dictGoBack() {
                if (!dictBack.length) return;
                const w = dictBack[dictBack.length - 1];
                dictBack = dictBack.slice(0, -1);
                root.dictForceSl = "";
                root.dictPasted = true;
                setDictText(w);
            }
            function dictHist(step) {
                // текущее слово из списка выкидываем, иначе первое нажатие ↑ ничего не меняет
                if (histIdx < 0 && step < 0) return;
                const cur = histIdx < 0 ? dictInput.text.trim().toLowerCase() : "";
                const h = root.dictHistory.filter(x => x.toLowerCase() !== cur);
                if (histIdx < 0) histList = h;
                if (!histList.length) return;
                histIdx = Math.max(-1, Math.min(histList.length - 1, histIdx + step));
                root.dictForceSl = "";
                root.dictPasted = true;
                setDictText(histIdx < 0 ? histStart : histList[histIdx]);
            }
            function dictCopy() {
                dictDebounce.stop();
                root.dictRemember(dictInput.text);
                if (dictInput.text.trim() !== root.dictQuery) { root.dictLookup(dictInput.text); return; }
                const t = root.dictMain(root.dictData);
                if (!t) return;
                Quickshell.execDetached(["wl-copy", t]);
                root.dictNote = "copied: " + t;
            }
            // новый ответ: строки результата заново проявляются из шума (поле ввода не трогаем)
            Connections {
                target: root
                function onDictArrived() {
                    dictSettle.restart();
                    const m = bar.menuOf("dict");
                    if (m && m.visible && m.opening) m.shown = Math.min(m.shown, 2 + m.scrambleRows);
                }
            }
            // выделенный текст (primary selection) подставляется в поле, если он новый
            property string lastPrimary: ""
            Process {
                id: primaryProc
                command: ["wl-paste", "-p", "-n"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const t = this.text.trim();
                        if (t && t.length <= 60 && !t.includes("\n") && t !== bar.lastPrimary) {
                            bar.lastPrimary = t;
                            dictInput.text = t;
                            root.dictPasted = true;
                            dictDebounce.stop();
                            root.dictLookup(t);   // развёртка ждёт ответа (dictHold снимет dictArrived или таймер)
                        } else root.dictHold = false;
                        dictInput.selectAll();
                    }
                }
            }
            onDictOpenChanged: {
                if (!dictOpen) {
                    escKeys.forceActiveFocus();   // иначе набранное при других меню уходит в невидимое поле словаря
                    if (root.dictState === "ok") root.dictRemember(root.dictQuery);
                    return;
                }
                dictBack = [];
                histIdx = -1;
                // окно разворачивается, когда уже ясно, что в нём будет: иначе статья меняется прямо в развёртке
                // (старая → выделенный текст → ответ) и рамка прыгает по высоте
                root.dictHold = true;
                dictHoldMax.restart();
                dictInput.forceActiveFocus();
                dictInput.selectAll();
                primaryProc.running = true;
            }

            // ---- бегущая строка плеера поверх cava: при наведении и на 4 с при смене трека ----
            readonly property bool npRaw: cavaHover.hovered
            property bool npHover: false
            onNpRawChanged: {
                if (npRaw) { npLeave.stop(); npEnter.restart(); }
                else { npEnter.stop(); npLeave.restart(); }
            }
            Timer { id: npEnter; interval: 120; onTriggered: bar.npHover = true }    // мимолётный пролёт мыши не считается
            Timer { id: npLeave; interval: 400; onTriggered: bar.npHover = false }
            property bool npPeek: false   // при смене трека плашка показывается сама
            Timer { id: npPeekTimer; interval: 4000; onTriggered: bar.npPeek = false }
            Connections {
                target: root
                function onTrackKeyChanged() { if (root.hasTrack) { bar.npPeek = true; npPeekTimer.restart(); } }
            }
            readonly property bool npShow: root.hasTrack && (npHover || npPeek)

            // поиск, включённый из меню, гасим при его закрытии
            onBtMenuOpenChanged: if (!btMenuOpen && root.btScanOwned) root.btScan(false)
            // меню сети: при открытии — свежее состояние, скорость раз в секунду; закрыли — пароль забываем
            onNetMenuOpenChanged: {
                if (netMenuOpen) { root.netErr = ""; root.netPing = -1; root.netRefresh(); root.netPubFetch(); }
                else root.netPwFor = "";
            }
            Timer { interval: 2000; repeat: true; triggeredOnStart: true; running: bar.netMenuOpen; onTriggered: pingProc.running = true }
            Connections { target: root; function onNetKeyChanged() { if (bar.netMenuOpen) root.netPubFetch(); } }
            // пароль Wi-Fi: невидимое поле, как у словаря; в меню — точками
            readonly property bool netPwActive: netMenuOpen && root.netPwFor !== ""
            property int netPwLen: 0
            onNetPwActiveChanged: { netPwInput.text = ""; (netPwActive ? netPwInput : escKeys).forceActiveFocus(); }
            function netPwSubmit() { const pw = netPwInput.text; netPwInput.text = ""; if (pw) root.wifiConnectPw(root.netPwFor, pw); }
            TextInput {
                id: netPwInput
                width: 1; height: 1
                opacity: 0
                activeFocusOnTab: false
                echoMode: TextInput.Password
                onTextChanged: bar.netPwLen = text.length
                Keys.onReturnPressed: bar.netPwSubmit()
                Keys.onEnterPressed: bar.netPwSubmit()
                Keys.onEscapePressed: bar.escMenus()
            }

            GlobalShortcut { appid: "qs"; name: "dict"; onPressed: bar.popupAt("dict", null, dictBtn) }

            IpcHandler {
                target: "bar"
                function trayMenu(i: int): void {
                    const it = SystemTray.items.values[i];
                    if (it && it.hasMenu) bar.openPopup("tray", it, bar.width - 420);
                }
                function open(kind: string): void { bar.openPopup(kind, null, bar.width - 420); }
                function foldTest(on: bool): void { bar.foldTest = on; }
                // открыть, не переключая: если уже открыто — ничего не делать
                function reveal(kind: string): void { const m = bar.menuOf(kind); if (!m || !m.visible || m.closing) bar.openPopup(kind, null, bar.width - 420); }
                function mixer(): void { bar.openPopup("mixer", null, bar.width - 420); }
                // что распознано: сырое из MPRIS -> разбор -> подтверждено источником
                function trackInfo(): string {
                    const p = root.player;
                    if (!p) return "no player";
                    return "raw:    " + (p.trackArtist || "") + " | " + (p.trackTitle || "")
                        + "\nparsed: " + (root.trackParsed ? root.trackParsed.artist + " | " + root.trackParsed.title : "-")
                        + "\ncanon:  " + (root.trackCanon ? root.trackCanon.artist + " | " + root.trackCanon.title : "-")
                        + "\nlyrics: " + root.lyricsState;
                }

                function lyrics(): void { root.lyricsOpen = !root.lyricsOpen; }
                // проверка словаря без окна: dictTest «слово», через секунду dictResult
                function dictTest(q: string): void { root.dictLookup(q); }
                function dictResult(): string { return root.dictState + " " + root.dictPair + " " + JSON.stringify(root.dictData ? root.dictData[0] : null) + (root.dictGoogleOffUntil > Date.now() ? " (via MyMemory)" : ""); }
        function lyricsTr(): void { root.lyricsTrToggle(); }
        function lyricsScroll(rows: int): void { lyricsWin.browseBy(rows); }
        function lyricsHover(style: string): void { lyricsWin.hoverStyle = style; }
        function lyricsHoverPreview(row: int): void { lyricsWin.hoverPreview = row < 0 ? -1 : Math.max(0, root.lyricIdx) + row; }
        function lyricsTrState(): string { return root.lyricsTrLang + " " + root.lyricsTrState + " " + root.lyricsTr.filter(x => x).length + "/" + root.lyrics.length; }
                function trayDrawer(): void { trayBox.open = !trayBox.open; }
                function weatherFx(code: int, day: int): void { root.wFxCode = code; root.wFxDay = day !== 0; }
                function weatherFxSnap(path: string): void { root.wFxSnap = ""; root.wFxSnap = path; }
                function dict(): void { bar.popupAt("dict", null, dictBtn); }
                function pomo(): void { root.pomoToggle(); }
                function pomoMenu(): void { bar.popupAt("pomo", null, pomoBtn); }
                function pomoReset(): void { root.pomoReset(); }
                function screenTime(): void { bar.popupAt("screen", null, screenBtn); }
                // какой микрофон видит оболочка (только чтение)
                function micInfo(): string {
                    const d = n => n ? n.id + " " + n.name + " ready=" + n.ready + " audio=" + !!n.audio + " muted=" + (n.audio ? n.audio.muted : "?") : "null";
                    return "used: " + d(root.source) + "\ndefault: " + d(Pipewire.defaultAudioSource) + "\npreferred: " + d(Pipewire.preferredDefaultAudioSource)
                         + "\n" + root.sources.map(d).join("\n");
                }
                function dictLookup(q: string): void { dictInput.text = q; }
                function kbShow(name: string): void { root.setLayout(name); }   // проверка анимации раскладки, саму раскладку не меняет
                function peek(): void { bar.npPeek = true; npPeekTimer.restart(); }
                function trayIds(): string { return SystemTray.items.values.map(i => i.id + " / " + i.title).join("\n"); }
                // где сейчас открытые меню: kind x y w h (для проверки анимаций записью экрана)
                function menuGeom(): string {
                    const out = [];
                    for (let i = 0; i < menuInst.count; i++) {
                        const m = menuInst.objectAt(i);
                        if (m && m.visible) out.push(m.menuKind + " " + Math.round(m.menuX) + " " + Math.round(bar.height + root.popupGap + m.pushY) + " " + Math.round(m.implicitWidth) + " " + Math.round(m.implicitHeight));
                    }
                    return out.join("\n");
                }
                function trayIcons(): string { return SystemTray.items.values.map(i => i.id + " -> " + i.icon).join("\n"); }
                function dbg(): string {
                    const p = root.player;
                    if (!p) return "no player";
                    return p.identity + " pos=" + p.position.toFixed(2) + " len=" + p.length.toFixed(1) + " state=" + root.lyricsState
                        + " n=" + root.lyrics.length + " idx=" + root.lyricIdx
                        + " line=" + (root.lyrics[root.lyricIdx] ? root.lyrics[root.lyricIdx].t.toFixed(2) + " " + root.lyrics[root.lyricIdx].s.slice(0, 40) : "-");
                }
            }

            BarText { id: cwProbe; visible: false; text: "M".repeat(100); font.pixelSize: root.menuFontSize }   // клетка меню

            // клик мимо меню закрывает его. Grab включаем с задержкой: если включить в момент
            // показа, поверхности popup ещё нет, и Hyprland считает клик по меню кликом "мимо"
            property bool grabReady: false
            onMenuOpenChanged: if (!menuOpen) grabReady = false
            Timer {
                running: bar.menuOpen && !bar.grabReady
                interval: 120
                onTriggered: bar.grabReady = true
            }
            // клики по бару, меню и окну текста меню не закрывают — только клик в другое место
            HyprlandFocusGrab {
                windows: bar.grabWindows
                active: bar.menuOpen && bar.grabReady && !root.notifCenterOpen && !root.launcherOpen
                // уведомления — другой процесс, grab считает клик по ним кликом "мимо":
                // сначала смотрим, где курсор, и если на уведомлениях — меню не закрываем
                // проверяем чуть позже: если grab сняло открытие центра уведомлений, бар успеет об этом узнать
                onCleared: grabCheckDelay.restart()
            }
            Timer { id: grabCheckDelay; interval: 150; onTriggered: grabCheck.running = true }
            Process {
                id: grabCheck
                command: ["hyprctl", "cursorpos"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const m = this.text.match(/(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)/);
                        const a = root.notifAreaRecent();
                        if (!bar.menuOpen) return;
                        // открыт центр уведомлений — меню не закрываем, они уже съехали под него
                        let keep = root.notifCenterOpen;
                        if (m) {
                            const x = Number(m[1]) - bar.screen.x, y = Number(m[2]) - bar.screen.y;
                            if (y >= 0 && y < bar.height) keep = true;                                   // клик по бару
                            // курсор над самим меню — grab сняла не мышь: Hyprland сбрасывает его, когда бар берёт клавиатуру (пароль Wi-Fi)
                            if (bar.menuList().some(q => q.visible && !q.closing && x >= q.anchor.rect.x && x < q.anchor.rect.x + q.implicitWidth
                                                         && y >= q.anchor.rect.y + q.pushY && y < q.anchor.rect.y + q.pushY + q.contentH)) keep = true;
                            if (a && x >= a.x && x < a.x + a.w && y >= a.y && y < a.y + a.h) keep = true;   // по уведомлениям
                        }
                        if (keep) {
                            bar.grabReady = false;   // таймер выше снова включит grab
                            return;
                        }
                        bar.closeAllMenus();
                    }
                }
            }

            // ---- окна меню: по одному на каждое открытое меню ----
            ListModel { id: menuModel }            // { uid, kind, x }
            property int menuSeq: 0
            Instantiator {
                id: menuInst
                model: menuModel
                delegate:
                PopupWindow {
                    id: menuPopup
                    // своё состояние у каждого меню: несколько меню открыты одновременно
                    property int uid: model.uid
                    property int order: model.uid              // кто новее — тот выше; старые съезжают под новые
                    property string menuKind: model.kind
                    property real menuX: model.x
                    property int calOffset: 0                  // смещение месяца в календаре
                    property string armed: ""                  // опасный пункт меню питания, ждущий подтверждения
                    property real pushY: 0                     // насколько съехать вниз (считает bar.layoutMenus)
                    readonly property bool closing: closeAnim.running
                    visible: false
                    color: "transparent"
                    Component.onCompleted: reopen()
                    function reopen() {
                        closeAnim.stop();
                        if (menuKind === "calendar") calOffset = 0;
                        armed = "";
                        visible = true;
                        play();
                        bar.menusChanged();
                    }
                    // переход внутри этого же окна (audio <-> mixer)
                    function switchKind(k) { menuKind = k; armed = ""; play(); }
                    onVisibleChanged: bar.menusChanged()
                    onMenuKindChanged: bar.menusChanged()
                    onContentHChanged: bar.menusChanged()
                    onImplicitWidthChanged: bar.menusChanged()
                    onMenuXChanged: bar.menusChanged()
                    Component.onDestruction: bar.menusChanged()
                    // авто-прозрачность (common/SpotDens.qml): где меню, раскрытое до конца
                    SpotDens {
                        id: menuSpot
                        key: "menu" + menuPopup.uid; screen: bar.screen
                        on: menuPopup.visible && !menuPopup.closing
                        rect: [menuPopup.anchor.rect.x, menuPopup.anchor.rect.y + menuPopup.pushY, menuPopup.implicitWidth, menuPopup.contentH]
                    }
                    readonly property color bgColor: Theme.bg(0.6, menuSpot)
                    Component { id: menuFx; ThemeFx { spot: menuSpot; itemX: menuPopup.anchor.rect.x; screenW: bar.width } }
                    Binding { target: menuPopup.contentItem.layer; property: "effect"; value: menuFx }
                    // слой включаем только у показанного меню: на ещё не показанном окне эффект ломает первый показ
                    Binding { target: menuPopup.contentItem.layer; property: "enabled"; value: Theme.fxActive && menuPopup.visible && menuPopup.width > 0 }
                    anchor.window: bar
                    anchor.rect.x: Math.max(4, Math.min(menuPopup.menuX - 8, bar.width - implicitWidth - 6))
                    anchor.rect.y: bar.height + root.popupGap
                    // уведомление или более новое меню над этим — плавно съезжаем под них
                    PushDown {
                        id: menuPush
                        window: menuPopup
                        target: menuPopup.pushY
                    }
                    // клики ловит только само меню, пустое место над ним — насквозь
                    mask: Region { y: Math.round(menuPush.value); width: menuPopup.implicitWidth; height: menuH.value }

                    // при наведении мыши Hyprland отдаёт клавиатуру поверхности popup, а поля словаря и пароля Wi-Fi
                    // живут в окне бара — пересылаем клавиши туда, иначе ввод "умирает"
                    Item {
                        focus: true
                        enabled: menuPopup.visible
                        Keys.forwardTo: menuPopup.menuKind === "dict" ? [dictInput] : menuPopup.menuKind === "net" && bar.netPwActive ? [netPwInput] : []
                        Keys.onEscapePressed: bar.escMenus()
                    }

                    // ширина символа: меряем реально отрисованный текст, метрики шрифта врут при нативном рендере
                    readonly property real cw: cwProbe.implicitWidth / 100
                    readonly property int lh: cwProbe.implicitHeight + 3

                    function clean(t) {   // убрать мнемоники "_Open" / "&Open"
                        return (t || "").replace(/__/g, "\u0001").replace(/[_&]/g, "").replace(/\u0001/g, "_");
                    }
                    function mark(e) {
                        if (e.buttonType === QsMenuButtonType.CheckBox) return e.checkState === Qt.Checked ? "[x] " : "[ ] ";
                        if (e.buttonType === QsMenuButtonType.RadioButton) return e.checkState === Qt.Checked ? "(*) " : "( ) ";
                        return "";
                    }

                    // ---- содержимое по типу меню ----
                    // строка: { kind: entry|back|text|sep|slider|nav, label, mark, sub, enabled, dim, hl:{start,len},
                    //          act(), keep (не закрывать), value, set(v), prev(), next() }
                    readonly property string title: {
                        switch (menuPopup.menuKind) {
                        case "tray":
                            return (bar.menuStack.length ? clean(bar.menuStack[bar.menuStack.length - 1].text)
                                    : (bar.menuTray ? (bar.menuTray.title || bar.menuTray.id) : "")).toUpperCase();
                        case "audio": return "AUDIO";
                        case "mixer": return "MIXER";
                        case "calendar": return "CALENDAR";
                        case "weather": return root.wLoc && root.wLoc.city ? root.wLoc.city.toUpperCase() : "WEATHER";
                        case "cpu": return "CPU";
                        case "gpu": return "GPU";
                        case "ram": return "MEMORY";
                        case "power": return "SYSTEM";
                        case "sleep": return "SLEEP";
                        case "player": return root.player ? (root.player.identity || "PLAYER").toUpperCase() : "PLAYER";
                        case "bluetooth": return "BLUETOOTH";
                        case "net": return "NETWORK";
                        case "pomo": return "POMODORO";
                        case "screen": return "SCREEN TIME";
                        case "privacy": return "PRIVACY";
                        case "theme": return "THEME";
                        case "dict": return "DICTIONARY  " + (root.dictPair
                            || (root.dictSource === "auto" ? "AUTO" : root.dictLangLabel(root.dictSource).toUpperCase())
                               + ">" + (root.dictTarget === "auto" ? "AUTO" : root.dictLangLabel(root.dictTarget).toUpperCase()));
                        }
                        return "";
                    }

                    readonly property var rows: {
                        switch (menuPopup.menuKind) {
                        case "tray": return trayRows();
                        case "audio": return audioRows();
                        case "mixer": return mixerRows();
                        case "calendar": return calendarRows();
                        case "weather": return weatherRows();
                        case "cpu": return cpuRows();
                        case "gpu": return gpuRows();
                        case "ram": return ramRows();
                        case "power": return powerRows();
                        case "sleep": return sleepRows();
                        case "player": return playerRows();
                        case "bluetooth": return btRows();
                        case "net": return netRows();
                        case "pomo": return pomoRows();
                        case "screen": return screenRows();
                        case "privacy": return privacyRows();
                        case "theme": return themeRows();
                        case "dict": return dictRows();
                        }
                        return [];
                    }

                    function trayRows() {
                        const out = [];
                        if (bar.menuStack.length) out.push({ kind: "back", label: ".." });
                        for (const e of (opener.children ? opener.children.values : [])) {
                            if (e.isSeparator) { out.push({ kind: "sep" }); continue; }
                            out.push({ kind: "entry", label: clean(e.text), mark: mark(e), sub: e.hasChildren,
                                       enabled: e.enabled, entry: e, act: () => e.triggered() });
                        }
                        return out;
                    }

                    function audioRows() {
                        const out = [];
                        const s = root.sink, m = root.source;
                        out.push({ kind: "text", label: "OUTPUT", dim: true });
                        out.push({ kind: "slider", label: root.muted ? "MUTE" : "VOL",
                                   value: s && s.audio ? s.audio.volume : 0, set: v => root.setVol(s, v) });
                        for (const n of root.sinks) {
                            const node = n;
                            out.push({ kind: "entry", mark: node === s ? "(*) " : "( ) ", label: root.nodeName(node), keep: true,
                                       act: () => Pipewire.preferredDefaultAudioSink = node });
                        }
                        out.push({ kind: "entry", mark: root.muted ? "[x] " : "[ ] ", label: "mute output", keep: true,
                                   act: () => root.toggleMute(s) });
                        out.push({ kind: "sep" });
                        out.push({ kind: "text", label: "INPUT", dim: true });
                        out.push({ kind: "slider", label: root.micMuted ? "MUTE" : "MIC",
                                   value: m && m.audio ? m.audio.volume : 0, set: v => root.setVol(m, v) });
                        out.push({ kind: "level", label: "LVL" });   // живой уровень голоса (micPeakMon ниже)
                        for (const n of root.sources) {
                            const node = n;
                            out.push({ kind: "entry", mark: node === m ? "(*) " : "( ) ", label: root.nodeName(node), keep: true,
                                       act: () => Pipewire.preferredDefaultAudioSource = node });
                        }
                        out.push({ kind: "entry", mark: root.micMuted ? "[x] " : "[ ] ", label: "mute microphone", keep: true,
                                   act: () => root.toggleMute(m) });
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: "mixer  >", keep: true, act: () => menuPopup.switchKind("mixer") });
                        return out;
                    }

                    // микшер: общая громкость + по секции на каждое играющее приложение.
                    // ЛКМ/колесо по полоске — громкость, ПКМ — mute
                    function mixerRows() {
                        const out = [];
                        const s = root.sink;
                        out.push({ kind: "slider", label: root.muted ? "MUTE" : "OUT",
                                   value: s && s.audio ? s.audio.volume : 0, set: v => root.setVol(s, v), mute: () => root.toggleMute(s) });
                        if (s) out.push({ kind: "text", label: clip(root.nodeName(s), 40), dim: true });
                        // потоки одного приложения (у vesktop их несколько) — одной секцией, ползунок двигает все
                        const groups = {};
                        for (const n of root.streams) {
                            const k = root.streamName(n);
                            (groups[k] = groups[k] || []).push(n);
                        }
                        const names = Object.keys(groups).sort((a, b) => a.localeCompare(b));
                        if (!names.length) {
                            out.push({ kind: "head", label: "apps" });
                            out.push({ kind: "text", label: "nothing is playing", dim: true });
                        }
                        for (const name of names) {
                            const g = groups[name], first = g[0];
                            const muted = g.every(n => n.audio && n.audio.muted);
                            out.push({ kind: "head", label: clip(name.toLowerCase(), 28) + (g.length > 1 ? " ×" + g.length : "") });
                            out.push({ kind: "slider", label: muted ? "MUTE" : "VOL",
                                       value: first.audio ? first.audio.volume : 0,
                                       set: v => { for (const n of g) root.setVol(n, v); },
                                       mute: () => { const m = !muted; for (const n of g) if (n.audio) n.audio.muted = m; } });
                            const media = g.map(n => root.streamMedia(n)).find(t => t && !/^(playback|recordstream)$/i.test(t));
                            if (media) out.push({ kind: "text", label: clip(media, 40), dim: true });
                        }
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: "back", keep: true, act: () => menuPopup.switchKind("audio") });
                        out.push({ kind: "text", label: "rmb: mute   wheel: volume", dim: true });
                        return out;
                    }

                    // словарь: рамка — обычные пустые строки меню, текст рисует слой dictLayer шрифтом Times
                    // высота: растёт сразу, сжимается после паузы — при наборе статьи меняются на каждой букве,
                    // и рамка скакала бы туда-сюда
                    readonly property int dictWantN: {
                        if (menuKind !== "dict") return 2;
                        const scrH = bar.screen ? bar.screen.height : 1080;
                        const maxN = Math.max(2, Math.floor((scrH - bar.height - root.popupGap - 24) / lh) - 2);
                        return Math.min(maxN, Math.max(2, Math.ceil((dictLayer.implicitHeight + 6) / lh)));
                    }
                    property int dictN: 2
                    onDictWantNChanged: {
                        if (dictWantN >= dictN || dRv <= 0) { dictShrink.stop(); dictN = dictWantN; }
                        else dictShrink.restart();
                    }
                    Timer { id: dictShrink; interval: 450; onTriggered: menuPopup.dictN = menuPopup.dictWantN }
                    function dictRows() {
                        const out = [];
                        for (let k = 0; k < dictN; k++) out.push({ kind: "text", label: "" });
                        return out;
                    }
                    // словарная статья (укороченная): заголовок — само поле ввода, под ним транскрипция и языки,
                    // вводный абзац с переводом, разделы по частям речи, «См. также». Noto Serif; подсказки — Terminus.
                    // блок: { t (plain) | html (StyledText), plain, f: serif|mono, size, color, italic, caps, justify, sep, gap, indent, top }
                    readonly property var posEn: ({ noun: ["n.", "noun"], verb: ["v.", "verb"],
                        adjective: ["adj.", "adjective"], adverb: ["adv.", "adverb"], pronoun: ["pron.", "pronoun"],
                        preposition: ["prep.", "preposition"], conjunction: ["conj.", "conjunction"], interjection: ["interj.", "interjection"],
                        abbreviation: ["abbr.", "abbreviation"], phrase: ["phr.", "phrase"], particle: ["part.", "particle"],
                        numeral: ["num.", "numeral"], prefix: ["pref.", "prefix"], suffix: ["suff.", "suffix"] })
                    function posShort(p) { return (posEn[p] || [p])[0]; }
                    function posLong(p) { return (posEn[p] || [p, p])[1]; }
                    // шум прямо по размеченному тексту: теги и шрифты остаются, шумят только буквы —
                    // переносы строк те же, что у готового текста, и в конце проявления ничего не перескакивает
                    function scrambleRich(h, p) {
                        if (p >= 1) return h;
                        return String(h).split(/(<[^>]*>|&[#a-zA-Z0-9]+;)/).map((part, i) => {
                            if (i % 2 === 1) return part.startsWith("&") && p < 0.5 ? " " : part;
                            return hesc(menuPopup.scramble(part, p));
                        }).join("");
                    }
                    // жадный перенос слов по ширине (шрифт словаря, 32 px): [[слово, ...], ...]
                    FontMetrics { id: dictFm; font.family: Settings.serif; font.pixelSize: 32 }
                    function wrapWords(words, w) {
                        const sep = dictFm.advanceWidth(" · ");
                        const lines = [];
                        let cur = [], cw = 0;
                        for (const x of words) {
                            const ww = dictFm.advanceWidth(x);
                            if (cur.length && cw + sep + ww > w) { lines.push(cur); cur = []; cw = 0; }
                            cw += (cur.length ? sep : 0) + ww;
                            cur.push(x);
                        }
                        if (cur.length) lines.push(cur);
                        return lines;
                    }
                    function hesc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
                    // в примере искомое слово — полужирным
                    function markWord(ex, w) {
                        const e = hesc(ex);
                        if (!w) return e;
                        const re = new RegExp("(" + w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "[A-Za-zА-Яа-яЁё'-]*)", "ig");
                        return e.replace(re, "<b>$1</b>");   // \w в JS — только латиница, поэтому окончание ниже задано явно
                    }
                    // ответ устарел: печатаешь или ждёшь запрос — прошлая статья остаётся, но приглушается
                    property string dictHover: ""   // ссылка под мышью — ярче (без подчёркивания)
                    // слово-ссылка; RichText, чтобы убрать стандартное подчёркивание
                    function lk(w, lang, color) {
                        const href = "w:" + (lang || "") + ":" + encodeURIComponent(w);
                        // слова-ссылки тусклее обычного текста; под мышью — белые
                        const c = color, d = root.dimColor;   // оба — color (fgColor/dimColor)
                        const mid = Qt.rgba((c.r + d.r) / 2, (c.g + d.g) / 2, (c.b + d.b) / 2, 1).toString();
                        return "<a href=\"" + href + "\" style=\"color:" + (dictHover === href ? Theme.ink("#ffffff") : mid)
                             + "; text-decoration:none\">" + hesc(w) + "</a>";
                    }
                    readonly property bool dictStale: root.dictState === "loading" || root.dictQuery !== dictInput.text.trim()
                    readonly property var dictBlocks: {
                        const out = [], dim = root.dimColor, fg = root.fgColor;
                        const txt = dictInput.text, q = txt.trim();
                        const hint = { t: "tab/shift+tab: language   alt+s: ↔ direction   alt+←: back   enter: copy   esc: close", f: "mono", color: dim, top: 6, keep: true };
                        // строки выбора языка: клик по коду; текущий — в [скобках]
                        const langs = (kind, cur) => ["auto"].concat(root.dictLangList).map(c => {
                            const lab = c === "auto" ? "auto" : root.dictLangLabel(c), on = c === cur;
                            return "<a href=\"" + kind + ":" + c + "\" style=\"color:" + (on ? fg : dim) + "; text-decoration:none\">"
                                 + (on ? "[" + lab + "]" : "&nbsp;" + lab + "&nbsp;") + "</a>";
                        }).join("");
                        const plainLangs = cur => ["auto"].concat(root.dictLangList).map(c => {
                            const lab = c === "auto" ? "auto" : root.dictLangLabel(c);
                            return c === cur ? "[" + lab + "]" : " " + lab + " ";
                        }).join("");
                        const langRows = [
                            { html: "from&nbsp;&nbsp;" + langs("sl", root.dictSource) + "&nbsp;&nbsp;<a href=\"swap\" style=\"color:" + fg + "; text-decoration:none\">↔</a>",
                              plain: "from  " + plainLangs(root.dictSource) + "  ↔", f: "mono", color: dim, top: 4, keep: true },
                            { html: "to&nbsp;&nbsp;&nbsp;&nbsp;" + langs("tl", root.dictTarget), plain: "to    " + plainLangs(root.dictTarget), f: "mono", color: dim, gap: 4, keep: true }
                        ];
                        for (const r of langRows) out.push(r);
                        // поле стёрто: прошлая статья ещё секунду видна приглушённой, сброс — по таймеру набора
                        // первый запрос: ответа ещё нет — тоже она, приглушённая: окно не схлопывается в «...» и обратно
                        const waiting = !!(q || root.dictQuery) && !root.dictData && root.dictState !== "error";
                        if (!q && !root.dictQuery || waiting && root.dictHistory.length) {
                            out.push({ sep: true });
                            const h = root.dictHistory.slice(0, 12);
                            if (h.length) {
                                out.push({ t: "Recent", caps: true, size: 12, color: dim, top: 2, gap: 2 });
                                // строки разбиты заранее по ширине окна: при проявлении шум уже другой ширины
                                // и при обычном переносе слова перескакивали бы со строки на строку
                                const sepH = "<font color='" + dim + "'>&nbsp;· </font>";
                                out.push({ html: wrapWords(h, dictLayer.width - 6).map(l => l.map(w => lk(w, "", fg)).join(sepH)).join("<br>"),
                                           plain: h.join(" · "), size: 16, color: fg, gap: 6, nowrap: true });
                                out.push({ sep: true });
                            }
                            out.push({ t: "tab/shift+tab: language   alt+s: ↔ direction   ↑↓: history   enter: copy   esc: close", f: "mono", color: dim, top: 6, keep: true });
                            return out;
                        }
                        const d = root.dictData;
                                                if (root.dictState === "error") { out.push({ sep: true }); out.push({ t: "no connection", f: "mono", color: root.warnColor }); return out; }
                        if (!d) { out.push({ sep: true }); out.push({ t: "...", f: "mono", color: dim }); return out; }
                        const aq = d.asked || root.dictQuery;   // слово, на которое пришёл ответ

                        // подзаголовок: транскрипция · языки
                        const tr = (d[0] || []).find(x => x[3]);
                        const src = String(d[2] || "?").toUpperCase(), dst = root.dictPair.split(">")[1] || "";
                        const sub = (tr && tr[3] && src !== "RU" ? "[" + tr[3] + "]   ·   " : "") + src + " → " + dst + "   ·   " + (d.via || "google");
                        out.push({ t: sub, size: 14, color: dim, italic: true, gap: 6 });
                        out.push({ sep: true });

                        // вводный абзац: перевод крупно, затем варианты с пометами частей речи
                        const main = root.dictMain(d);
                        if (main.trim().toLowerCase() !== aq.toLowerCase())
                            out.push({ html: "<b>" + hesc(main) + "</b>", plain: main, size: 24, color: Theme.ink("#ffffff"), top: -3, gap: 7 });   // 64 px сидит низко в строке 46 — поднимаем, высота блока та же
                        // фразы: Google часто ставит первым дословный вариант ("stretch the wire"),
                        // а нормальный ("pull the wire") — в альтернативах; показываем их строкой "или:"
                        if (/\s/.test(aq.trim()) && d[5] && d[5].length === 1 && d[5][0] && d[5][0][2]) {
                            const seen = main.trim().toLowerCase();
                            const alts = d[5][0][2].map(x => String(x[0] || "").trim())
                                .filter((w, i, a) => w && w.toLowerCase() !== seen && a.findIndex(v => v.toLowerCase() === w.toLowerCase()) === i).slice(0, 4);
                            if (alts.length)
                                out.push({ html: "<i>or:</i>&nbsp;" + alts.map(hesc).join(", "), plain: "or: " + alts.join(", "), size: 16, color: Theme.ink("#ffffff"), gap: 6 });
                        }
                        const pr = root.dictPair.toLowerCase().split(">");
                        const srcL = pr[0] || "", dstL = pr[1] || "";
                        if (d[1] && d[1].length) {
                            const parts = d[1].slice(0, 3).map(g => "<i>" + posShort(g[0]) + "</i>&nbsp;" + g[1].slice(0, 5).map(w => lk(w, dstL, fg)).join(", "));
                            const plain = d[1].slice(0, 3).map(g => posShort(g[0]) + " " + g[1].slice(0, 5).join(", ")).join("; ");
                            out.push({ html: parts.join("; ") + ".", plain: plain, size: 16, color: fg, gap: 8 });
                        }

                        // разделы: часть речи разрядкой, толкования абзацами, пример курсивом в конце абзаца
                        if (d[12] && d[12].length) {
                            for (const g of d[12].slice(0, 2)) {
                                out.push({ t: posLong(g[0]), caps: true, size: 12, color: dim, top: 4, gap: 2 });
                                g[1].slice(0, 2).forEach((df, i) => {
                                    const end = t => /[.!?…]$/.test(t.trim()) ? "" : ".";
                                    let h = hesc(df[0]) + end(df[0]);
                                    let pl = df[0];
                                    if (df[2]) { h += " <font color='" + dim + "'><i>" + markWord(df[2], aq) + end(df[2]) + "</i></font>"; pl += " " + df[2]; }
                                    out.push({ html: h, plain: pl, num: (i + 1) + ".", size: 15, color: fg, gap: 4 });
                                });
                            }
                        }
                        // см. также
                        if (d[11] && d[11].length && d[11][0][1] && d[11][0][1][0]) {
                            const sw = d[11][0][1][0][0].slice(0, 6);
                            out.push({ html: "<i>See also:</i> " + sw.map(w => lk(w, srcL, dim)).join(", "),
                                       plain: "See also: " + sw.join(", "), size: 14, color: dim, top: 2, gap: 2 });
                        }
                        out.push({ sep: true });
                        out.push(root.dictNote ? { t: root.dictNote, f: "mono", color: dim, keep: true } : hint);
                        return out;
                    }

                    function privacyRows() {
                        const out = [];
                        const add = (tag, list) => { for (const a of list) out.push({ kind: "text", label: "● " + tag.padEnd(7) + a }); };
                        add("MIC", root.priv.mic); add("CAM", root.priv.cam); add("SCREEN", root.priv.screen);
                        if (!out.length) out.push({ kind: "text", label: "nothing is recording", dim: true });
                        return out;
                    }
                    function pomoRows() {
                        const out = [];
                        const names = { idle: "READY", work: "FOCUS", short: "BREAK", long: "LONG BREAK" };
                        const sec = root.pomoOn ? root.pomoSec : root.pomoLen("work");
                        const total = root.pomoLen(root.pomoOn ? root.pomoPhase : "work");
                        out.push({ kind: "text", label: names[root.pomoPhase] + (root.pomoPaused ? "  (paused)" : "") + "   " + root.pomoFmt(sec) });
                        // прогресс фазы точками
                        const cells = 20, done = root.pomoOn ? Math.max(0, Math.min(cells, Math.round(cells * (1 - sec / Math.max(1, total))))) : 0;
                        out.push({ kind: "text", label: "⣿".repeat(done) + "⣀".repeat(cells - done), dim: !root.pomoOn });
                        // сессии в цикле из 4
                        const inCycle = root.pomoDone % 4;
                        out.push({ kind: "text", label: "sessions  " + "●".repeat(inCycle) + "○".repeat(4 - inCycle) + "   total " + root.pomoDone, dim: true });
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: !root.pomoOn ? "start" : root.pomoPaused ? "resume" : "pause", keep: true, act: () => root.pomoToggle() });
                        if (root.pomoOn) {
                            out.push({ kind: "entry", label: root.pomoPhase === "work" ? "skip to break" : "skip to work", keep: true, act: () => root.pomoNext(false) });
                            out.push({ kind: "entry", label: "reset", keep: true, act: () => root.pomoReset() });
                        }
                        out.push({ kind: "sep" });
                        root.pomoPresets.forEach((p, i) => {
                            out.push({ kind: "entry", mark: root.pomoPreset === i ? "(*) " : "( ) ", label: p[0] + " / " + p[1] + " min", keep: true,
                                       act: () => { root.pomoPreset = i; if (!root.pomoOn) root.pomoSave(); else root.pomoStart(root.pomoPhase); } });
                        });
                        return out;
                    }

                    // экранное время: сегодня по приложениям, карта дней как на GitHub (20 недель), топ за неделю
                    function screenRows() {
                        root.stRev;   // зависимость: данные меняются на месте
                        const out = [], st = root.st, now = new Date();
                        const today = st[root.stDay(now)] || { t: 0, a: {} };
                        const appRows = (a, n) => {
                            const list = Object.keys(a).map(k => [k, a[k]]).sort((x, y) => y[1] - x[1]).slice(0, n);
                            const max = list.length ? list[0][1] : 1;
                            for (const [k, v] of list)
                                out.push(rich([root.seg(clip(k, 12).padEnd(13), root.dimColor)].concat(root.meter(v / max, 16)),
                                              false, [root.seg(root.stFmt(v))]));
                            if (!list.length) out.push({ kind: "text", label: "nothing yet", dim: true });
                        };
                        out.push({ kind: "head", label: "today · " + root.stFmt(today.t) });
                        appRows(today.a, 6);

                        // карта: колонки — недели (последняя — текущая), строки — пн..вс
                        const weeks = 20;
                        const dow = (now.getDay() + 6) % 7;
                        const start = new Date(now.getFullYear(), now.getMonth(), now.getDate() - dow - (weeks - 1) * 7);
                        let total = 0, days = 0;
                        const lvl = t => t <= 0 ? Theme.ink("#2e2e2e") : t < 3600 ? root.gray(0.2) : t < 3 * 3600 ? root.gray(0.45) : t < 6 * 3600 ? root.gray(0.72) : Theme.ink("#ffffff");
                        out.push({ kind: "head", label: "last " + weeks + " weeks" });
                        const names = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"];
                        for (let r = 0; r < 7; r++) {
                            const segs = [root.seg(names[r] + " ", root.dimColor)];
                            for (let w = 0; w < weeks; w++) {
                                const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + r);
                                if (d > now) { segs.push(root.seg("  ")); continue; }
                                const t = (st[root.stDay(d)] || { t: 0 }).t;
                                if (t > 0) { total += t; days++; }
                                const isToday = w === weeks - 1 && r === dow;
                                segs.push(root.seg(isToday ? "▣" : "■", lvl(t)), root.seg(" "));
                            }
                            out.push(rich(segs));
                        }
                        out.push(rich([root.seg("   less ", root.dimColor), root.seg("■ ", lvl(0)), root.seg("■ ", lvl(1)), root.seg("■ ", lvl(4000)),
                                       root.seg("■ ", lvl(4 * 3600)), root.seg("■", lvl(7 * 3600)), root.seg(" more", root.dimColor)],
                                      false, [root.seg("avg " + root.stFmt(days ? total / days : 0), root.dimColor)]));

                        // неделя: сумма по приложениям за 7 дней
                        const week = {};
                        let wt = 0;
                        for (let i = 0; i < 7; i++) {
                            const day = st[root.stDay(new Date(now.getFullYear(), now.getMonth(), now.getDate() - i))];
                            if (!day) continue;
                            wt += day.t;
                            for (const k in day.a) week[k] = (week[k] || 0) + day.a[k];
                        }
                        out.push({ kind: "head", label: "7 days · " + root.stFmt(wt) });
                        appRows(week, 5);
                        return out;
                    }

                    // тема: режим + расписание авто-режима (шаг 30 мин: клик по < > или колесо)
                    function themeRows() {
                        const out = [];
                        for (const m of [["auto", "auto  (by schedule)"], ["light", "light"], ["dark", "dark"], ["wallpaper", "by wallpaper"]]) {
                            const mode = m[0];
                            out.push({ kind: "entry", mark: Theme.mode === mode ? "(*) " : "( ) ", label: m[1], keep: true,
                                       act: () => Theme.setMode(mode) });
                        }
                        out.push({ kind: "head", label: "schedule" });
                        const f = Theme.lightFrom, t = Theme.lightTo;
                        out.push({ kind: "nav", wheel: true, label: "light at  " + Theme.fmtHour(f),
                                   prev: () => Theme.setHours(f - 0.5, t), next: () => Theme.setHours(f + 0.5, t) });
                        out.push({ kind: "nav", wheel: true, label: "dark at   " + Theme.fmtHour(t),
                                   prev: () => Theme.setHours(f, t - 0.5), next: () => Theme.setHours(f, t + 0.5) });
                        out.push({ kind: "sep" });
                        out.push({ kind: "text", dim: true, label: Theme.mode === "wallpaper"
                            ? (Theme.wall.ok && Theme.wall.light !== undefined ? "wallpaper " + Math.round(Theme.wall.light * 100) + "% bright → " + (Theme.light ? "light" : "dark")
                                                                               : "looking at the wallpaper…")
                            : Theme.mode === "auto"
                            ? "now " + (Theme.day ? "light" : "dark") + ", " + (Theme.day ? "dark" : "light") + " at " + Theme.fmtHour(Theme.day ? t : f)
                            : "schedule works in auto mode" });
                        if (Theme.mode === "wallpaper") out.push({ kind: "text", dim: true, label: "light above 55%, dark below 45%" });
                        out.push({ kind: "text", dim: true, label: "< > or wheel: 30 min" });
                        return out;
                    }

                    // история скорости: 3 строки точек, масштаб — «круглый» пик: 1, 2, 5, 10… KB/s, потом MB/s
                    function netHistory(vals, what) {
                        const w = 34, rows = 3;
                        const peak = Math.max(1024, ...vals.slice(-2 * w));
                        const steps = [];
                        for (const u of [1024, 1048576]) for (const k of [1, 2, 5, 10, 20, 50, 100, 200, 500]) steps.push(k * u);
                        const scale = steps.find(x => x >= peak) || peak;
                        const v = vals.map(x => Math.min(1, x / scale));
                        const out = [{ kind: "head", label: what + " · 2 min · max " + root.fmtRate(scale) }];
                        for (let r = rows - 1; r >= 0; r--) out.push(rich(root.graph(v, w, r, rows)));
                        return out;
                    }
                    // джиттер-тест: кнопка, пока идёт — прогресс, потом цифры, график задержек и вывод
                    function jitRows() {
                        const j = root.jit, out = [];
                        const got = j ? j.rtt.length + j.lost : 0;
                        if (j && j.running) {
                            const spin = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"[got % 10];
                            out.push(rich([root.seg("jitter test  " + spin + " ")].concat(root.meter(got / root.jitN, 14),
                                          [root.seg("  " + got + "/" + root.jitN, root.dimColor)])));
                        } else {
                            out.push({ kind: "entry", label: j ? "jitter test  again" : "jitter test", keep: true, act: () => root.jitStart() });
                        }
                        const st = j ? root.jitStats(j) : null;
                        if (!st) { if (j && !j.running) out.push({ kind: "text", label: "no answer from " + j.host, dim: true }); return out; }
                        const f = v => v < 10 ? v.toFixed(1) : String(Math.round(v));
                        out.push(rich([root.seg("jitter "), root.seg(f(st.jitter) + " ms", root.gray(Math.min(1, st.jitter / 30) * 0.4 + 0.6)),
                                       root.seg("   avg " + f(st.avg) + "   " + f(st.min) + "-" + f(st.max) + " ms", root.dimColor)],
                                      false, [root.seg("loss " + Math.round(st.loss) + "%", st.loss > 0 ? root.fgColor : root.dimColor)]));
                        // задержки по порядку, масштаб — от нуля до максимума
                        const top = Math.max(1, st.max), w = Math.ceil(root.jitN / 2);
                        const v = j.rtt.map(x => x / top);
                        while (v.length < 2 * w) v.push(0);   // график заполняется слева направо
                        for (let r = 1; r >= 0; r--) out.push(rich(root.graph(v, w, r, 2)));
                        if (!j.running)
                            out.push({ kind: "text", dim: true, label: st.loss >= 2 || st.jitter >= 15 ? "poor: expect lag spikes and choppy calls"
                                                                       : st.loss > 0 || st.jitter >= 5 ? "ok: calls fine, fast games may stutter"
                                                                       : "good: steady enough for games and calls" });
                        return out;
                    }
                    function netRows() {
                        const out = [];
                        const m = root.netMain;
                        if (m) {
                            const name = m.type === "wifi" ? m.conn : "ethernet";
                            out.push({ kind: "text", label: name + (root.netIp ? "  " + root.netIp : "") });
                            out.push({ kind: "text", label: root.netPub ? "public  " + root.netPub.ip + (root.netPub.country ? "  " + root.netPub.country : "")
                                                                         : "public  ...", dim: true });
                            out.push({ kind: "text", label: "↓ " + root.fmtRate(root.netRx).padEnd(11) + "↑ " + root.fmtRate(root.netTx) });
                            // клик — следующий адрес для пинга (выбор и свой адрес — в настройках, раздел Network)
                            out.push({ kind: "entry", label: "ping " + (root.netPing >= 0 ? root.netPing + " ms" : "-").padEnd(8) + root.pingLabel,
                                       keep: true, act: () => root.pingNext() });
                            for (const x of jitRows()) out.push(x);
                            for (const x of netHistory(root.netRxHist, "download")) out.push(x);
                            for (const x of netHistory(root.netTxHist, "upload")) out.push(x);
                        } else out.push({ kind: "text", label: "not connected", dim: true });
                        if (root.netBusy) out.push({ kind: "text", label: root.netBusy, dim: true });
                        if (root.netErr) out.push({ kind: "text", label: "! " + root.netErr });
                        if (root.wifiDev) {
                            out.push({ kind: "head", label: "wi-fi" });
                            out.push({ kind: "entry", mark: root.wifiRadio ? "[x] " : "[ ] ", label: "power", keep: true, act: () => root.wifiToggle() });
                            if (root.wifiRadio) {
                                out.push({ kind: "entry", mark: root.wifiScanning ? "[x] " : "[ ] ", label: root.wifiScanning ? "scan  searching..." : "scan",
                                           keep: true, enabled: !root.wifiScanning, act: () => root.wifiRescan() });
                                if (root.netPwFor) {
                                    out.push({ kind: "text", label: "password for " + root.netPwFor + ":" });
                                    out.push({ kind: "text", label: "> " + "•".repeat(bar.netPwLen) + "_" });
                                    out.push({ kind: "entry", label: "connect", keep: true, enabled: bar.netPwLen > 0, act: () => bar.netPwSubmit() });
                                    out.push({ kind: "entry", label: "cancel", keep: true, act: () => root.netPwFor = "" });
                                }
                                if (!root.wifiList.length) out.push({ kind: "text", label: "no networks found", dim: true });
                                for (const w0 of root.wifiList.slice(0, 12)) {
                                    const w = w0;
                                    let s = w.ssid.length > 22 ? w.ssid.slice(0, 21) + "…" : w.ssid;
                                    out.push({ kind: "entry", mark: w.inUse ? "(*) " : "( ) ",
                                               label: s.padEnd(23) + root.wifiBars(w.signal) + (w.secure ? "" : "  open"),
                                               keep: true, enabled: !root.netBusy, act: () => root.wifiConnect(w) });
                                }
                            }
                        }
                        const vpns = root.netCons.filter(c => c.type === "vpn" || c.type === "wireguard");
                        if (vpns.length) {
                            out.push({ kind: "head", label: "vpn" });
                            for (const c0 of vpns) {
                                const c = c0;
                                out.push({ kind: "entry", mark: c.active ? "(*) " : "( ) ", label: c.name, keep: true, enabled: !root.netBusy,
                                           act: () => root.netRun(["connection", c.active ? "down" : "up", "id", c.name],
                                                                  (c.active ? "disconnecting " : "connecting ") + c.name + "...") });
                            }
                        }
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: "network settings...", act: () => root.netSettings() });
                        return out;
                    }

                    function btRows() {
                        const a = root.btAdapter;
                        if (!a) return [{ kind: "text", label: "no adapter", dim: true }];
                        const out = [];
                        out.push({ kind: "entry", mark: a.enabled ? "[x] " : "[ ] ", label: "power", keep: true, act: () => root.btToggle() });
                        if (!a.enabled) return out;
                        out.push({ kind: "entry", mark: a.discovering ? "[x] " : "[ ] ", label: a.discovering ? "scan  searching..." : "scan",
                                   keep: true, act: () => root.btScan(!a.discovering) });
                        const byName = (x, y) => (y.connected - x.connected) || root.btLabel(x).localeCompare(root.btLabel(y));
                        const paired = root.btDevices.filter(d => d.paired).sort(byName);
                        out.push({ kind: "head", label: "devices" });
                        if (!paired.length) out.push({ kind: "text", label: "no paired devices", dim: true });
                        for (const d of paired) {
                            const dev = d;
                            const busy = dev.state === BluetoothDeviceState.Connecting || dev.state === BluetoothDeviceState.Disconnecting;
                            out.push({ kind: "entry", mark: dev.connected ? "(*) " : "( ) ", label: root.btLabel(dev), keep: true,
                                       enabled: !busy, act: () => dev.connected ? dev.disconnect() : dev.connect() });
                        }
                        if (a.discovering) {
                            const found = root.btDevices.filter(d => !d.paired && d.deviceName).sort(byName);
                            out.push({ kind: "head", label: "found" });
                            if (!found.length) out.push({ kind: "text", label: "...", dim: true });
                            for (const d of found) {
                                const dev = d;
                                out.push({ kind: "entry", mark: "+ ", label: root.btLabel(dev), keep: true, enabled: !dev.pairing,
                                           act: () => { root.btPairTarget = dev; dev.trusted = true; dev.pair(); } });   // сначала trust, потом pair
                            }
                        }
                        return out;
                    }

                    function playerRows() {
                        const p = root.player;
                        if (!p) return [{ kind: "text", label: "nothing is playing", dim: true }];
                        const out = [];
                        out.push({ kind: "text", label: root.trackTitleShown || p.trackTitle || "-" });
                        if (root.trackArtistShown) out.push({ kind: "text", label: root.trackArtistShown, dim: true });
                        if (p.trackAlbum) out.push({ kind: "text", label: p.trackAlbum, dim: true });
                        if (p.length > 0)
                            out.push({ kind: "slider", label: root.fmtTime(p.position), suffix: root.fmtTime(p.length),
                                       value: p.position / p.length,
                                       set: v => { if (p.canSeek) p.position = Math.max(0, Math.min(1, v)) * p.length; } });
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: "|<   previous", keep: true, enabled: p.canGoPrevious, act: () => p.previous() });
                        out.push({ kind: "entry", label: p.isPlaying ? "||   pause" : ">    play", keep: true, act: () => p.togglePlaying() });
                        out.push({ kind: "entry", label: ">|   next", keep: true, enabled: p.canGoNext, act: () => p.next() });
                        if (p.shuffleSupported)
                            out.push({ kind: "entry", mark: p.shuffle ? "[x] " : "[ ] ", label: "shuffle", keep: true, act: () => p.shuffle = !p.shuffle });
                        if (p.loopSupported) {
                            const names = ["off", "track", "playlist"];
                            out.push({ kind: "entry", label: "loop: " + (names[p.loopState] || "off"), keep: true,
                                       act: () => p.loopState = (p.loopState + 1) % 3 });
                        }
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", mark: root.lyricsOpen ? "[x] " : "[ ] ", label: "lyrics", keep: true,
                                   act: () => root.lyricsOpen = !root.lyricsOpen });
                        if (root.players.length > 1) {
                            out.push({ kind: "head", label: "players" });
                            for (const q of root.players) {
                                const pl = q;
                                out.push({ kind: "entry", mark: pl === p ? "(*) " : "( ) ", label: pl.identity || pl.dbusName, keep: true,
                                           act: () => root.pinnedPlayer = pl });
                            }
                        }
                        return out;
                    }

                    function calendarRows() {
                        const now = clock.date;
                        const first = new Date(now.getFullYear(), now.getMonth() + menuPopup.calOffset, 1);
                        const y = first.getFullYear(), mo = first.getMonth();
                        const days = new Date(y, mo + 1, 0).getDate();
                        const lead = (first.getDay() + 6) % 7;   // неделя с понедельника
                        const isCur = y === now.getFullYear() && mo === now.getMonth();
                        const out = [];
                        out.push({ kind: "nav", label: root.en.toString(first, "MMMM yyyy").toUpperCase(),
                                   prev: () => menuPopup.calOffset--, next: () => menuPopup.calOffset++ });
                        out.push({ kind: "text", label: "Mo Tu We Th Fr Sa Su", dim: true });
                        let line = "   ".repeat(lead), col = lead, hl = null;
                        for (let d = 1; d <= days; d++) {
                            if (isCur && d === now.getDate()) hl = { start: 2 + col * 3, len: 2 };
                            line += String(d).padStart(2, " ") + (col < 6 ? " " : "");
                            if (++col === 7 || d === days) {
                                out.push({ kind: "text", label: line, hl: hl });
                                line = ""; col = 0; hl = null;
                            }
                        }
                        out.push({ kind: "sep" });
                        out.push({ kind: "text", label: root.en.toString(now, "dddd, dd MMMM yyyy") });
                        out.push({ kind: "text", label: Qt.formatTime(now, "HH:mm:ss"), dim: true });
                        if (menuPopup.calOffset !== 0)
                            out.push({ kind: "entry", label: "back to today", keep: true, act: () => menuPopup.calOffset = 0 });
                        return out;
                    }

                    function weatherRows() {
                        const d = root.wData;
                        if (!d) return [{ kind: "text", label: !root.wError ? "loading..."
                                              : root.wStage === "location" ? (root.wCity ? "city not found: " + root.wCity : "can't detect location, set weather.city in settings.json")
                                              : "no forecast from open-meteo.com" },
                                        { kind: "sep" },
                                        { kind: "entry", label: "refresh", keep: true, act: () => root.fetchWeather() }];
                        const c = d.current, out = [];
                        out.push({ kind: "text", label: "NOW   " + root.deg(c.temperature_2m) + "  " + root.wDesc(c.weather_code) });
                        out.push({ kind: "text", label: "feels " + root.deg(c.apparent_temperature) + "   hum " + c.relative_humidity_2m
                                   + "%   wind " + Math.round(c.wind_speed_10m) + " km/h", dim: true });
                        out.push({ kind: "sep" });
                        const h = d.hourly;
                        let i0 = h.time.findIndex(t => t.slice(0, 13) === c.time.slice(0, 13));
                        if (i0 < 0) i0 = 0;
                        for (let i = i0 + 1; i <= i0 + 12 && i < h.time.length; i += 2)
                            out.push({ kind: "text", label: h.time[i].slice(11, 16) + "  " + root.deg(h.temperature_2m[i]).padStart(5)
                                       + "  " + String(h.precipitation_probability[i]).padStart(3) + "%  " + root.wDesc(h.weather_code[i]) });
                        out.push({ kind: "sep" });
                        const dl = d.daily;
                        for (let i = 0; i < dl.time.length; i++) {
                            const dt = new Date(dl.time[i] + "T12:00:00");
                            out.push({ kind: "text", label: root.en.toString(dt, "ddd dd") + "  "
                                       + (Math.round(dl.temperature_2m_min[i]) + ".." + root.deg(dl.temperature_2m_max[i])).padStart(9)
                                       + "  " + String(dl.precipitation_probability_max[i]).padStart(3) + "%  " + root.wDesc(dl.weather_code[i]),
                                       hl: i === 0 ? { start: 2, len: 6 } : null });
                        }
                        return out;
                    }

                    // строка из цветных сегментов
                    // tail — сегменты, прижатые к правому краю (значения выстраиваются в одну колонку)
                    function rich(segs, dim, tail) {
                        const l = segs.map(x => x.t).join(""), t = tail ? tail.map(x => x.t).join("") : "";
                        return { kind: "rich", segs: segs, tail: tail || null, left: l, right: t,
                                 label: t ? l + "  " + t : l, dim: dim };
                    }
                    function clip(n, w) { return n.length > w ? n.slice(0, w - 1) + "…" : n; }
                    function esc(t) {
                        return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/ /g, "&nbsp;");
                    }
                    function richOf(d) {
                        let o = "&nbsp;&nbsp;";
                        const put = x => "<font color='" + (x.c || (d.dim ? root.dimColor : root.fgColor)) + "'>" + esc(x.t) + "</font>";
                        for (const x of d.segs) o += put(x);
                        if (d.tail) {
                            o += "&nbsp;".repeat(Math.max(2, mid - 2 - d.left.length - d.right.length));
                            for (const x of d.tail) o += put(x);
                            return o;
                        }
                        return o + "&nbsp;".repeat(Math.max(0, mid - 2 - d.label.length));
                    }
                    function bar2(name, v, tail) {   // "NAME ⣿⣿⣿⣀⣀        tail"
                        return rich([root.seg(name.padEnd(6), root.dimColor)].concat(root.meter(v, 20)), false, [root.seg(tail)]);
                    }
                    // история: 4 строки точек, масштаб по пику (кратно 25%), чтобы была видна форма нагрузки
                    function history(vals) {
                        const w = 34, rows = 4;
                        const peak = Math.max(0.01, ...vals.slice(-2 * w));
                        const scale = Math.min(1, Math.ceil(peak * 4 + 0.001) / 4);
                        const v = vals.map(x => Math.min(1, x / scale));
                        const out = [{ kind: "head", label: "history · 2 min · max " + Math.round(scale * 100) + "%" }];
                        for (let r = rows - 1; r >= 0; r--) out.push(rich(root.graph(v, w, r, rows)));
                        return out;
                    }
                    function pct(v) { return (Math.round(v) + "%").padStart(4); }

                    function cpuRows() {
                        const out = [];
                        const t = root.cpuTemps;
                        out.push(bar2("LOAD", root.cpu / 100, pct(root.cpu)));
                        out.push({ kind: "text", label: root.cpuModel, dim: true });
                        out.push({ kind: "text", label: root.cores.length + " threads   " + (root.cpuMhz / 1000).toFixed(2) + " GHz   load "
                                   + root.loadAvg.join(" ") });
                        if (t.Tctl !== undefined) {
                            const segs = [root.seg("temp  "), root.seg("Tctl " + Math.round(t.Tctl) + "°C", root.tempColor(t.Tctl))];
                            for (const k of ["Tccd1", "Tccd2"])
                                if (t[k] !== undefined) segs.push(root.seg("   " + k.slice(1) + " " + Math.round(t[k]) + "°C", root.tempColor(t[k])));
                            out.push(rich(segs));
                        }
                        out.push({ kind: "head", label: "threads" });
                        const c = root.cores, half = Math.ceil(c.length / 2);
                        const cell = i => [root.seg(String(i).padStart(2, "0") + " ", root.dimColor)]
                                         .concat(root.meter(c[i] / 100, 8), [root.seg(pct(c[i]), root.gray(c[i] / 100 + 0.3))]);
                        for (let i = 0; i < half; i++) {
                            let segs = cell(i);
                            if (i + half < c.length) segs = segs.concat([root.seg("    ")], cell(i + half));
                            out.push(rich(segs));
                        }
                        for (const x of history(root.cpuHist)) out.push(x);
                        out.push({ kind: "head", label: "top" });
                        for (const pr of root.topCpu)
                            out.push(rich([root.seg(clip(pr.name, 24))], false, [root.seg(pr.val.toFixed(1) + "%", root.gray(pr.val / 100 + 0.3))]));
                        return out;
                    }

                    function gpuRows() {
                        const g = root.gpuInfo;
                        if (!g) return [{ kind: "text", label: "no GPU data" }];
                        const out = [];
                        out.push(bar2("LOAD", g.util / 100, pct(g.util)));
                        if (g.memTotal) out.push(bar2("VRAM", g.memUsed / g.memTotal, (g.memUsed / 1024).toFixed(1) + "/" + (g.memTotal / 1024).toFixed(1) + "G"));
                        if (g.powerLimit) out.push(bar2("POWER", g.power / g.powerLimit, Math.round(g.power) + "/" + Math.round(g.powerLimit) + "W"));
                        out.push({ kind: "text", label: g.name, dim: true });
                        const segs = [];
                        if (g.temp !== null) segs.push(root.seg("temp "), root.seg(Math.round(g.temp) + "°C", root.tempColor(g.temp)));
                        if (g.fan !== null) segs.push(root.seg("   fan " + Math.round(g.fan) + "%"));
                        if (g.clock !== null) segs.push(root.seg("   core " + Math.round(g.clock) + " MHz"));
                        if (segs.length) out.push(rich(segs));
                        if (g.memUtil !== null) out.push({ kind: "text", label: "memory bus " + Math.round(g.memUtil) + "%", dim: true });
                        for (const x of history(root.gpuHist)) out.push(x);
                        if (root.topGpu.length) {
                            out.push({ kind: "head", label: "top · core · vram" });
                            for (const pr of root.topGpu) {
                                const vr = pr.vram >= 1024 ? (pr.vram / 1024).toFixed(1) + "G" : Math.round(pr.vram) + "M";
                                out.push(rich([root.seg(clip(pr.name, 22))], false,
                                              [root.seg((Math.round(pr.load) + "%").padStart(4), root.gray(pr.load / 100 + 0.3)),
                                               root.seg(vr.padStart(7), root.gray(pr.vram / Math.max(1, g.memTotal || 8192) * 4 + 0.3))]));
                            }
                        }
                        return out;
                    }

                    function ramRows() {
                        const m = root.mem;
                        if (!m.MemTotal) return [{ kind: "text", label: "..." }];
                        const used = m.MemTotal - m.MemAvailable, out = [];
                        out.push(bar2("USED", used / m.MemTotal, root.gb(used) + "/" + root.gb(m.MemTotal)));
                        if (m.SwapTotal) out.push(bar2("SWAP", (m.SwapTotal - m.SwapFree) / m.SwapTotal,
                                                        root.gb(m.SwapTotal - m.SwapFree) + "/" + root.gb(m.SwapTotal)));
                        out.push({ kind: "text", label: "available " + root.gb(m.MemAvailable) + "   cached " + root.gb(m.Cached)
                                   + "   buffers " + root.gb(m.Buffers), dim: true });
                        for (const x of history(root.ramHist)) out.push(x);
                        out.push({ kind: "head", label: "top" });
                        for (const pr of root.topMem)
                            out.push(rich([root.seg(clip(pr.name, 24))], false, [root.seg(root.gb(pr.val), root.gray(pr.val / 4194304 + 0.3))]));
                        return out;
                    }

                    // слип мод: когда гасить экран / усыплять, медиа держит, кофеин
                    function sleepRows() {
                        const out = [];
                        const so = root.screenOffSec, su = root.suspendSec;
                        out.push({ kind: "nav", wheel: true, label: "screen off  " + root.sleepFmt(so),
                                   prev: () => { root.screenOffSec = root.sleepStep(root.screenOffSteps, so, -1); root.sleepSave(); },
                                   next: () => { root.screenOffSec = root.sleepStep(root.screenOffSteps, so, 1); root.sleepSave(); } });
                        out.push({ kind: "nav", wheel: true, label: "suspend     " + root.sleepFmt(su),
                                   prev: () => { root.suspendSec = root.sleepStep(root.suspendSteps, su, -1); root.sleepSave(); },
                                   next: () => { root.suspendSec = root.sleepStep(root.suspendSteps, su, 1); root.sleepSave(); } });
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", mark: root.sleepMedia ? "[x] " : "[ ] ", label: "awake while media plays", keep: true,
                                   act: () => { root.sleepMedia = !root.sleepMedia; root.sleepSave(); } });
                        out.push({ kind: "entry", mark: root.caffeine ? "[x] " : "[ ] ", label: "caffeine  (never sleep)", keep: true,
                                   act: () => { root.caffeine = !root.caffeine; root.sleepSave(); } });
                        out.push({ kind: "sep" });
                        out.push({ kind: "text", dim: true, label: root.caffeine ? "now: caffeine, timers off"
                                   : root.sleepMedia && root.mediaActive ? "now: media playing, timers paused"
                                   : "now: counting idle time" });
                        out.push({ kind: "text", dim: true, label: "< > or wheel: change" });
                        out.push({ kind: "entry", label: "back", keep: true, act: () => menuPopup.switchKind("power") });
                        return out;
                    }

                    function powerRows() {
                        const out = [];
                        out.push({ kind: "text", label: root.userHost });
                        out.push({ kind: "text", label: "linux " + root.kernel + "   up " + root.fmtUptime(root.uptimeSec), dim: true });
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: "glyph settings", act: () => Quickshell.execDetached(["qs", "ipc", "call", "settings", "open"]) });
                        out.push({ kind: "sep" });
                        out.push({ kind: "entry", label: "suspend", act: () => Quickshell.execDetached(["systemctl", "suspend"]) });
                        out.push({ kind: "entry", label: "sleep  >", keep: true, act: () => menuPopup.switchKind("sleep") });
                        const risky = [
                            ["reboot", ["systemctl", "reboot"]],
                            ["poweroff", ["systemctl", "poweroff"]],
                            ["logout", ["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"]]
                        ];
                        for (const [name, cmd] of risky) {
                            const armed = menuPopup.armed === name;
                            out.push({ kind: "entry", label: armed ? name + "?  click again" : name, keep: true,
                                       mark: armed ? "[!] " : "",
                                       act: () => {
                                           if (menuPopup.armed !== name) { menuPopup.armed = name; return; }
                                           menuPopup.armed = "";
                                           menuPopup.hide();
                                           Quickshell.execDetached(cmd);
                                       } });
                        }
                        return out;
                    }

                    // ---- геометрия ----
                    readonly property int cols: {
                        if (menuPopup.menuKind === "dict") return 96;
                        let need = title.length + 9;
                        for (const r of rows) {
                            if (r.kind === "entry" || r.kind === "back") need = Math.max(need, (r.mark || "").length + r.label.length + 8);
                            else if (r.kind === "text" || r.kind === "rich") need = Math.max(need, r.label.length + 6);
                            else if (r.kind === "nav") need = Math.max(need, r.label.length + 12);
                            else if (r.kind === "head") need = Math.max(need, r.label.length + 10);
                            else if (r.kind === "slider" || r.kind === "level") need = Math.max(need, 38);
                        }
                        return Math.max(need, 20);
                    }
                    readonly property int mid: cols - 4          // ширина середины строки между "| " и " |"
                    readonly property int sliderW: mid - 13       // длина полоски слайдера
                    readonly property int lineCount: rows.length + 2

                    function middleOf(r, hot) {
                        switch (r.kind) {
                        case "entry": case "back":
                            return (hot ? "> " : "  ") + ((r.mark || "") + r.label).padEnd(mid - 4) + (r.sub ? " >" : "  ");
                        case "rich":
                            if (r.tail) return "  " + r.left + " ".repeat(Math.max(2, mid - 2 - r.left.length - r.right.length)) + r.right;
                            return ("  " + r.label).padEnd(mid);
                        case "text":
                            return ("  " + r.label).padEnd(mid);
                        case "slider": {
                            // ширины могут на кадр отстать от строк (смена меню) — repeat с отрицательным числом падает
                            const sw = Math.max(0, sliderW), n = Math.max(0, Math.round(Math.min(1, r.value) * sw));
                            if (r.suffix !== undefined) {   // плеер: "1:23 [####----] 3:45"
                                const w = Math.max(0, sw - 2), m = Math.max(0, Math.round(Math.min(1, r.value) * w));
                                return "  " + r.label.padEnd(5).slice(0, 5) + "[" + "#".repeat(m) + "-".repeat(w - m) + "] "
                                       + r.suffix.padStart(5).slice(-5);
                            }
                            return "  " + r.label.padEnd(4).slice(0, 4) + "[" + "#".repeat(n) + "-".repeat(Math.max(0, sw - n)) + "] "
                                   + (Math.round(r.value * 100) + "%").padStart(4);
                        }
                        case "level": {   // уровень микрофона: [####|----] -18dB, | — недавний пик
                            const sw = Math.max(0, sliderW);
                            const n = Math.round(menuPopup.micLvl * sw), hk = Math.round(menuPopup.micHold * sw);
                            let b = "";
                            for (let i = 0; i < sw; i++) b += i < n ? "#" : (i === hk - 1 && hk > n ? "|" : "-");
                            const db = menuPopup.micPeak > 0.001 ? Math.round(20 * Math.log10(menuPopup.micPeak)) + "" : "-∞";
                            return "  " + r.label.padEnd(4).slice(0, 4) + "[" + b + "] " + (root.micMuted ? "mute" : db.padStart(4));
                        }
                        case "nav": {
                            const w = mid - 6, l = r.label;
                            const left = Math.max(0, Math.floor((w - l.length) / 2));
                            return "  <" + " ".repeat(left) + l + " ".repeat(Math.max(0, w - left - l.length)) + ">  ";
                        }
                        }
                        return "";
                    }

                    // разделители и заголовки секций выше обычной строки — воздух вокруг (Fx.sepPad)
                    readonly property bool airy: lineMode && menuPopup.menuKind !== "dict"
                    function rowH(r) { return airy && r && (r.kind === "sep" || r.kind === "head") ? Math.round(lh * (1 + Fx.sepPad)) : lh; }
                    readonly property var rowY: {   // верх каждой строки; последний элемент — верх нижней рамки
                        const a = []; let y = lh;
                        for (const r of rows) { a.push(y); y += rowH(r); }
                        a.push(y);
                        return a;
                    }
                    readonly property real contentH: rowY[rowY.length - 1] + lh
                    function lineY(k) { return k <= 0 ? 0 : k > rows.length ? contentH : rowY[k - 1]; }
                    function sepLine(r) {
                        if (r.kind === "head") {
                            const l = r.label || "";
                            return "|-- " + l + " " + "-".repeat(Math.max(0, cols - 6 - l.length)) + "|";
                        }
                        return "|" + "-".repeat(cols - 2) + "|";
                    }

                    implicitWidth: Math.ceil(cols * cw)
                    // высота: в словаре, после полного раскрытия, рамка плавно растёт/сжимается под ответ.
                    // Анимируется только рисунок (visH); само окно сразу берёт max(цель, visH) — без ресайза
                    // поверхности на каждом кадре, иначе Wayland дёргается
                    property real visH: contentH
                    Behavior on visH {
                        // с начала выезда и до конца: ответ может прийти, пока окно едет или рамка ещё
                        // дорисовывается, — высота всегда тянется, а не прыгает
                        enabled: menuPopup.menuKind === "dict" && menuPopup.dRv > 0
                        NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing }
                    }
                    // рост — сразу, сжатие поверхности — один раз после анимации (common/HeldSize.qml)
                    HeldSize { id: menuH; target: Math.ceil(Math.max(menuPopup.contentH, menuPopup.visH)) }
                    // рисуем по реальному окну: поверхность может отстать от цели (ресайз — через раунд-трип
                    // к Hyprland) или упереться в край экрана — тогда рамка не уходит за окно, а замыкается по нему
                    readonly property real drawH: Math.max(0, Math.min(visH, height - menuPush.room))
                    implicitHeight: menuH.value + menuPush.room

                    // ---- анимация: строки разворачиваются сверху вниз, каждая сначала "шумит" символами ----
                    property real shown: 0
                    // уровень микрофона для строки «LVL» в меню звука: монитор пиков PipeWire включён, только пока меню открыто
                    PwNodePeakMonitor {
                        id: micPeakMon
                        node: root.source
                        enabled: menuPopup.visible && menuPopup.menuKind === "audio" && !root.micMuted
                    }
                    property real micPeak: 0
                    property real micLvl: 0      // 0..1 по шкале -60..0 дБ, быстро растёт, плавно спадает
                    property real micHold: 0     // пик, держится и медленно опускается
                    Timer {
                        interval: 33; repeat: true
                        running: micPeakMon.enabled
                        onTriggered: {
                            const p = micPeakMon.peak || 0;
                            menuPopup.micPeak = p;
                            const v = p > 0.001 ? Math.max(0, Math.min(1, (20 * Math.log10(p) + 60) / 60)) : 0;
                            menuPopup.micLvl = Math.max(v, menuPopup.micLvl * 0.82);
                            menuPopup.micHold = Math.max(v, menuPopup.micHold - 0.012);
                        }
                        onRunningChanged: if (!running) { menuPopup.micPeak = 0; menuPopup.micLvl = 0; menuPopup.micHold = 0; }
                    }
                    readonly property int scrambleRows: 4
                    property int hovered: -1
                    // таймер, а не NumberAnimation: пункты трея приходят от приложения с задержкой,
                    // и развёртка должна дотянуться до актуальной длины меню
                    property bool opening: false
                    readonly property real target: lineCount + scrambleRows
                    // ---- словарь: анимация как у лаунчера (launcher/ModLauncher.qml, showAnim):
                    // окно выезжает целиком (dRoll), строки проявляются одной волной (dRv), под конец — белая рамка
                    readonly property bool launcherStyle: menuKind === "dict"
                    property real dRoll: 0
                    property real dRv: 0
                    ParallelAnimation {
                        id: dShow
                        NumberAnimation { target: menuPopup; property: "dRoll"; from: 0; to: 1; duration: Fx.revealMs }
                        NumberAnimation { target: menuPopup; property: "dRv"; from: 0; to: 1; duration: Fx.revealMs }
                        SequentialAnimation {
                            PauseAnimation { duration: Math.round(Fx.revealMs * 0.8) }
                            ScriptAction { script: if (menuPopup.lineMode && menuPopup.opening) morphAnim.start() }
                        }
                        onFinished: menuPopup.shown = menuPopup.target
                    }
                    // ждём, пока станет ясно, что будет в словаре (выделенный текст и ответ на него)
                    function dStart() { if (launcherStyle && opening && !root.dictHold && !dShow.running && dRv === 0) dShow.start(); }
                    Connections { target: root; function onDictHoldChanged() { menuPopup.dStart(); } }
                    Timer {
                        interval: 16; repeat: true
                        running: menuPopup.opening && menuPopup.shown < menuPopup.target && !menuPopup.launcherStyle
                        onTriggered: menuPopup.shown = Math.min(menuPopup.target,
                            menuPopup.shown + Fx.revealStep(menuPopup.target))
                    }
                    // закрытие: линия сматывается и строки уходят в шум одновременно
                    SequentialAnimation {
                        id: closeAnim
                        ParallelAnimation {
                            NumberAnimation { target: menuPopup; property: "shown"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                            NumberAnimation { target: menuPopup; property: "borderMorph"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                            NumberAnimation { target: menuPopup; property: "dRoll"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                            NumberAnimation { target: menuPopup; property: "dRv"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                        }
                        ScriptAction { script: { menuPopup.visible = false; const u = menuPopup.uid; Qt.callLater(() => bar.dropMenu(u)); } }
                    }
                    function play() { hovered = -1; closeAnim.stop(); morphAnim.stop(); dShow.stop(); borderMorph = 0; shown = 0; dRoll = 0; dRv = 0; opening = true; dStart(); }

                    // ---- ASCII-рамка -> белая линия (для меню из root.lineBorderKinds) ----
                    readonly property bool lineMode: root.lineBorderKinds.includes(menuPopup.menuKind)
                    property real borderMorph: 0                 // 0 ASCII .. 1 линия
                    readonly property real borderFade: lineMode ? borderMorph : 0
                    // ASCII-рамка гаснет с задержкой: линия уже бежит, а шум успевает доиграть
                    readonly property real asciiFade: lineMode ? Fx.asciiFade(borderMorph) : 0
                    onShownChanged: {
                        // линия стартует под самый конец шума — без паузы между фазами
                        if (!launcherStyle && lineMode && opening && shown >= target - Fx.morphLead && borderMorph === 0 && !morphAnim.running) morphAnim.start();
                    }
                    NumberAnimation {
                        id: morphAnim
                        target: menuPopup; property: "borderMorph"
                        from: 0; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing
                    }
                    function hide() {
                        if (!visible || closeAnim.running) return;
                        opening = false;
                        morphAnim.stop();
                        closeAnim.start();
                    }

                    function progress(i) {
                        if (launcherStyle && (opening || closing)) return Math.max(0, Math.min(1, dRv * 1.8 - Math.min(i, 8) * 0.1));
                        return Math.max(0, Math.min(1, (shown - i) / scrambleRows));
                    }
                    // высота видимой части при выезде (словарь); остальным меню — без ограничения
                    readonly property real rollH: launcherStyle && (opening || closing) && dRoll < 1 ? dRoll * drawH : 1e9
                    function scramble(str, p) { return Fx.scramble(str, p, "barMenu"); }

                    // белая линия по периметру. Пять прямоугольников, а не Shape: Shape иногда оставлял
                    // линию на старой высоте, когда окно словаря вырастало после ответа
                    Item {
                        id: frameLine
                        opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                        anchors.fill: parent
                        visible: menuPopup.lineMode && menuPopup.borderMorph > 0
                        z: 5
                        readonly property real x0: Math.round(menuPopup.cw / 2) + 0.5
                        readonly property real y0: Math.round(menuPopup.lh / 2) + 0.5
                        readonly property real x1: menuPopup.implicitWidth - x0
                        readonly property real y1: Math.round(menuPopup.drawH) - y0
                        // разрыв в верхней линии под заголовок
                        readonly property real tx0: 2 * menuPopup.cw - 3
                        readonly property real tx1: tx0 + titleText.implicitWidth + 6
                        // линия «бежит» от правого края заголовка по часовой стрелке: сегменты по очереди
                        readonly property real sa: Math.max(0, x1 - tx1)
                        readonly property real sb: Math.max(0, y1 - y0)
                        readonly property real sc: Math.max(0, x1 - x0)
                        readonly property real se: Math.max(0, tx0 - x0)
                        readonly property real per: sa + 2 * sb + sc + se
                        readonly property real done: menuPopup.borderMorph >= 1 ? 1e9 : per * menuPopup.borderMorph
                        function seg(before, len) { return Math.max(0, Math.min(len, done - before)); }
                        readonly property real pl: Math.floor(x0)
                        readonly property real pt: Math.floor(y0)
                        readonly property real pr: Math.floor(x1)
                        readonly property real pb: Math.floor(y1)
                        // верх справа от заголовка: слева направо
                        Rectangle { visible: frameLine.rr <= 0; color: root.fgColor; height: 1; y: frameLine.pt
                                    x: Math.floor(frameLine.tx1); width: frameLine.seg(0, frameLine.sa) }
                        // правая сторона: сверху вниз
                        Rectangle { visible: frameLine.rr <= 0; color: root.fgColor; width: 1; x: frameLine.pr; y: frameLine.pt
                                    height: frameLine.seg(frameLine.sa, frameLine.sb) + 1 }
                        // низ: справа налево
                        Rectangle { visible: frameLine.rr <= 0; color: root.fgColor; height: 1; y: frameLine.pb
                                    width: frameLine.seg(frameLine.sa + frameLine.sb, frameLine.sc) + 1; x: frameLine.pr + 1 - width }
                        // левая сторона: снизу вверх
                        Rectangle { visible: frameLine.rr <= 0; color: root.fgColor; width: 1; x: frameLine.pl
                                    height: frameLine.seg(frameLine.sa + frameLine.sb + frameLine.sc, frameLine.sb) + 1; y: frameLine.pb + 1 - height }
                        // верх слева от заголовка
                        Rectangle { visible: frameLine.rr <= 0; color: root.fgColor; height: 1; y: frameLine.pt; x: frameLine.pl
                                    width: frameLine.seg(frameLine.sa + 2 * frameLine.sb + frameLine.sc, frameLine.se) }
                        // скругление как у окон Hyprland (decoration:rounding / rounding_power): есть — линия Shape по скруглённому
                        // контуру, бежит так же по часовой; нет (0) — прямые углы, пять прямоугольников выше
                        readonly property real rr: Math.min(Theme.hyprRounding, (y1 - y0) / 2, (x1 - x0) / 2)
                        Shape {
                            visible: frameLine.rr > 0
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                                strokeStyle: menuPopup.borderMorph >= 1 ? ShapePath.SolidLine : ShapePath.DashLine
                                dashPattern: [frameLine.per + 2, frameLine.per + 2]
                                dashOffset: (frameLine.per + 2) * (1 - menuPopup.borderMorph)
                                startX: frameLine.tx1; startY: frameLine.y0
                                PathPolyline { path: Theme.roundRectPath(frameLine.x0, frameLine.y0, frameLine.x1, frameLine.y1, frameLine.rr, frameLine.tx0, frameLine.tx1) }
                            }
                        }
                    }
                    // уголки-скобки у словаря
                    Repeater {
                        model: menuPopup.menuKind === "dict" && frameLine.visible && Theme.hyprRounding <= 0 ? 4 : 0   // уголки-скобки — только у квадратных окон: при скруглении Hyprland их нет
                        Item {
                            required property int index
                            readonly property bool r: index % 2 === 1
                            readonly property bool b: index > 1
                            z: 6
                            x: (r ? frameLine.x1 : frameLine.x0) - (r ? 12.5 : 2.5)
                            y: (b ? frameLine.y1 : frameLine.y0) - (b ? 12.5 : 2.5)
                            width: 14; height: 14
                            opacity: menuPopup.borderMorph
                            Rectangle { x: parent.r ? 12 : 0; y: 0; width: 2; height: 14; color: Theme.ink("#ffffff"); opacity: Fx.frameOpacity }
                            Rectangle { x: 0; y: parent.b ? 12 : 0; width: 14; height: 2; color: Theme.ink("#ffffff"); opacity: Fx.frameOpacity }
                        }
                    }
                    // заголовок на линии
                    Rectangle {
                        z: 6
                        visible: frameLine.visible
                        opacity: menuPopup.borderMorph * frameLine.opacity
                        x: 2 * menuPopup.cw
                        width: titleText.implicitWidth
                        height: menuPopup.lh
                        color: menuPopup.bgColor   // та же полупрозрачная заливка, что у меню
                        BarText {
                            id: titleText
                            x: 0
                            height: menuPopup.lh
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: root.menuFontSize
                            text: "[ " + menuPopup.title + " ]"
                        }
                    }
                    // разделители — тонкие линии, вырастают от центра
                    Repeater {
                        model: menuPopup.lineMode ? menuPopup.rows.length : 0
                        Item {
                            id: sepItem
                            required property int index
                            readonly property var r: menuPopup.rows[index] || {}
                            readonly property bool isHead: r.kind === "head"
                            z: 5
                            visible: frameLine.visible && (r.kind === "sep" || isHead)
                            opacity: frameLine.opacity
                            readonly property real inset: Math.round(Fx.sepInset * menuPopup.cw)
                            readonly property real l0: frameLine.x0 + inset
                            readonly property real l1: frameLine.x1 - inset
                            // заголовок секции стоит в разрыве линии, с того же места, что и в ASCII ("|-- name ---")
                            readonly property real tx0: 4 * menuPopup.cw - 4
                            readonly property real tx1: 4 * menuPopup.cw + headText.implicitWidth + 4
                            y: (menuPopup.rowY[index] || 0) + Math.round(menuPopup.rowH(r) / 2)
                            // обычный разделитель — вырастает от центра
                            Rectangle {
                                visible: !sepItem.isHead
                                readonly property real full: sepItem.l1 - sepItem.l0
                                width: full * menuPopup.borderMorph
                                x: sepItem.l0 + (full - width) / 2
                                height: 1
                                color: root.dimColor
                            }
                            // заголовок: линия по обе стороны тянется от подписи к краям
                            Rectangle {
                                visible: sepItem.isHead
                                width: Math.max(0, sepItem.tx0 - sepItem.l0) * menuPopup.borderMorph
                                x: sepItem.tx0 - width
                                height: 1
                                color: root.dimColor
                            }
                            Rectangle {
                                visible: sepItem.isHead
                                x: sepItem.tx1
                                width: Math.max(0, sepItem.l1 - sepItem.tx1) * menuPopup.borderMorph
                                height: 1
                                color: root.dimColor
                            }
                            BarText {
                                id: headText
                                visible: sepItem.isHead
                                font.pixelSize: root.menuFontSize
                                x: 4 * menuPopup.cw
                                y: -Math.round(menuPopup.lh / 2)
                                height: menuPopup.lh
                                verticalAlignment: Text.AlignVCenter
                                text: sepItem.r.label || ""
                                color: root.dimColor
                                opacity: menuPopup.borderMorph
                            }
                        }
                    }

                    // фон разворачивается вместе со строками
                    // в режиме линии фон (а с ним и блюр) ужимается ровно до белой рамки
                    Rectangle {
                        readonly property real m: menuPopup.borderFade
                        x: (frameLine.x0 - 0.5) * m
                        y: (frameLine.y0 - 0.5) * m
                        width: parent.width - 2 * x
                        // в раскрытом словаре фон идёт за анимированной высотой, а не за проявлением строк
                        height: (menuPopup.launcherStyle ? Math.min(menuPopup.drawH, menuPopup.rollH)
                                 : Math.min(menuPopup.drawH, menuPopup.lineY(Math.ceil(menuPopup.shown)))) - 2 * y
                        color: menuPopup.bgColor
                        radius: frameLine.rr * m   // фон скругляется вместе с рамкой
                        clip: wxLoader.active

                        // погода: ASCII-анимация под строками (bar/WeatherFx.qml).
                        // Холст создаётся только в меню погоды: раньше он жил (невидимым) в каждом меню бара
                        // и на каждом кадре раскрытия пересоздавал буфер под новый размер — меню лагали.
                        // Размер — от всего меню и не меняется, пока рамка ужимается: фон просто обрезает его.
                        Loader {
                            id: wxLoader
                            active: menuPopup.menuKind === "weather" && !!root.wData && Settings.fx("weatherMenu") !== false
                            x: -parent.x; y: -parent.y
                            width: menuPopup.implicitWidth
                            height: Math.ceil(menuPopup.contentH)
                            sourceComponent: WeatherFx {
                                gain: Settings.fx("weatherMenuGain")
                                running: menuPopup.visible
                                opacity: menuPopup.closing ? 0 : 1
                                Behavior on opacity { NumberAnimation { duration: Fx.closeMs } }
                                code: root.wFxCode >= 0 ? root.wFxCode : (root.wData ? root.wData.current.weather_code : 0)
                                day: root.wFxCode >= 0 ? root.wFxDay : (root.wData ? !!root.wData.current.is_day : true)
                                wind: root.wData ? root.wData.current.wind_speed_10m : 0
                                fg: root.fgColor
                                font: root.fontName
                                snapPath: root.wFxSnap
                            }
                        }
                    }

                    // колесо в календаре листает месяцы
                    WheelHandler {
                        enabled: menuPopup.menuKind === "calendar"
                        onWheel: ev => menuPopup.calOffset += ev.angleDelta.y > 0 ? -1 : 1
                    }

                    Column {
                        // словарь выезжает, как лаунчер: ниже края выезда ничего не видно
                        height: menuPopup.launcherStyle ? Math.min(implicitHeight, menuPopup.rollH) : implicitHeight
                        clip: menuPopup.launcherStyle && menuPopup.rollH < implicitHeight
                        // верхняя рамка с заголовком
                        MenuLine {
                            popup: menuPopup
                            isBorder: true
                            index: 0
                            line: "+-[ " + menuPopup.title + " ]" + "-".repeat(Math.max(0, menuPopup.cols - menuPopup.title.length - 7)) + "+"
                        }

                        Repeater {
                            // модель = число строк: делегаты не пересоздаются при каждом изменении данных
                            // (иначе ломается перетаскивание слайдера)
                            model: menuPopup.rows.length
                            Item {
                                id: row
                                required property int index
                                readonly property var d: menuPopup.rows[index] || { kind: "sep" }
                                readonly property int line: index + 1
                                readonly property bool isSep: d.kind === "sep" || d.kind === "head"
                                readonly property bool clickable: d.kind === "back" || (d.kind === "entry" && d.enabled !== false)
                                readonly property bool hot: menuPopup.hovered === index && clickable
                                readonly property string middle: menuPopup.middleOf(d, hot)
                                width: menuPopup.implicitWidth
                                height: menuPopup.rowH(d)
                                visible: menuPopup.progress(line) > 0

                                // разделитель / заголовок секции; если строка выше обычной —
                                // боковые "|" дорисовываются сверху и снизу, чтобы ASCII-рамка не рвалась
                                Item {
                                    visible: row.isSep
                                    width: parent.width
                                    height: parent.height
                                    MenuLine {
                                        popup: menuPopup; isBorder: true; index: row.line
                                        visible: parent.height > menuPopup.lh
                                        y: 0
                                        line: "|" + " ".repeat(menuPopup.cols - 2) + "|"
                                    }
                                    MenuLine {
                                        popup: menuPopup; isBorder: true; index: row.line
                                        visible: parent.height > menuPopup.lh
                                        y: parent.height - menuPopup.lh
                                        line: "|" + " ".repeat(menuPopup.cols - 2) + "|"
                                    }
                                    MenuLine {
                                        popup: menuPopup; isBorder: true; index: row.line
                                        y: Math.round((parent.height - menuPopup.lh) / 2)
                                        line: menuPopup.sepLine(row.d)
                                        color: root.dimColor
                                    }
                                }
                                Row {
                                    visible: !row.isSep
                                    MenuLine { popup: menuPopup; isBorder: true; index: row.line; line: "| " }
                                    Rectangle {
                                        width: menuPopup.mid * menuPopup.cw
                                        height: menuPopup.lh
                                        // инфо-строка под курсором — лёгкая подсветка
                                        color: (menuPopup.hovered === row.index && menuPopup.menuKind !== "dict" && (row.d.kind === "text" || row.d.kind === "rich")
                                                && menuPopup.progress(row.line) >= 1) ? "#16ffffff" : "transparent"
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        // пункт под курсором: белая плашка заезжает слева направо, под ней текст инвертируется
                                        property real hp: row.hot ? 1 : 0
                                        Behavior on hp { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        Rectangle {
                                            id: hotPlate
                                            visible: parent.hp > 0
                                            width: parent.width * parent.hp
                                            height: parent.height
                                            color: root.fgColor
                                        }
                                        MenuLine {
                                            popup: menuPopup
                                            index: row.line
                                            line: row.middle
                                            rich: row.d.kind === "rich" ? menuPopup.richOf(row.d) : ""
                                            color: (row.d.dim || (row.d.kind === "entry" && row.d.enabled === false)) ? root.dimColor
                                                 : root.fgColor
                                        }
                                        Item {
                                            visible: hotPlate.visible
                                            width: hotPlate.width
                                            height: parent.height
                                            clip: true
                                            MenuLine {
                                                popup: menuPopup
                                                index: row.line
                                                line: row.middle
                                                color: "#000000"
                                            }
                                        }
                                        // подсветка куска строки (сегодняшний день)
                                        Rectangle {
                                            visible: !!row.d.hl && menuPopup.progress(row.line) >= 1
                                            x: row.d.hl ? row.d.hl.start * menuPopup.cw : 0
                                            width: row.d.hl ? row.d.hl.len * menuPopup.cw : 0
                                            height: menuPopup.lh
                                            color: root.fgColor
                                            BarText {
                                                height: menuPopup.lh
                                                verticalAlignment: Text.AlignVCenter
                                                font.pixelSize: root.menuFontSize
                                                color: "#000000"
                                                text: row.d.hl ? row.middle.substr(row.d.hl.start, row.d.hl.len) : ""
                                            }
                                        }
                                    }
                                    MenuLine { popup: menuPopup; isBorder: true; index: row.line; line: " |" }
                                }
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    enabled: !row.isSep
                                    hoverEnabled: true
                                    cursorShape: row.clickable || row.d.kind === "slider" || row.d.kind === "nav"
                                                 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onEntered: menuPopup.hovered = row.index
                                    onExited: if (menuPopup.hovered === row.index) menuPopup.hovered = -1

                                    function sliderAt(mx) {
                                        const pl = row.d.suffix !== undefined;   // у плеера метка на символ шире, полоска на 2 короче
                                        const c = mx / menuPopup.cw - 2 - (pl ? 8 : 7);   // "| " + "  LBL_["
                                        row.d.set(Math.max(0, Math.min(1, c / (menuPopup.sliderW - (pl ? 2 : 0)))));
                                    }
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onPressed: mouse => {
                                        if (row.d.kind !== "slider") return;
                                        if (mouse.button === Qt.RightButton) { if (row.d.mute) row.d.mute(); return; }
                                        sliderAt(mouse.x);
                                    }
                                    onPositionChanged: mouse => { if (pressed && row.d.kind === "slider" && (pressedButtons & Qt.LeftButton)) sliderAt(mouse.x); }
                                    onWheel: wheel => {
                                        if (row.d.kind === "slider") row.d.set(row.d.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05));
                                        else if (row.d.kind === "nav" && row.d.wheel) (wheel.angleDelta.y > 0 ? row.d.next : row.d.prev)();
                                        else wheel.accepted = false;
                                    }
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) return;
                                        const d = row.d;
                                        if (d.kind === "nav") { (mouse.x < width / 2 ? d.prev : d.next)(); return; }
                                        if (d.kind === "back") { bar.leaveSub(); return; }
                                        if (!row.clickable) return;
                                        if (d.sub) { bar.enterSub(d.entry); return; }
                                        d.act();
                                        if (!d.keep) menuPopup.hide();
                                    }
                                }
                            }
                        }

                        // нижняя рамка
                        MenuLine {
                            popup: menuPopup
                            isBorder: true
                            index: menuPopup.lineCount - 1
                            line: "+" + "-".repeat(menuPopup.cols - 2) + "+"
                        }
                    }

                    // ---- словарь: текст шрифтом Times внутри ASCII-рамки ----
                    // каждый блок проявляется из шума, когда до его строки доходит развёртка рамки
                    Item {   // текст словаря не вылезает за анимированную рамку
                        z: 7
                        visible: menuPopup.menuKind === "dict"
                        width: parent.width
                        height: Math.max(0, Math.min(menuPopup.drawH, menuPopup.rollH) - menuPopup.lh)
                        clip: true
                    Column {
                        id: dictLayer
                        x: Math.round(2 * menuPopup.cw + 4)
                        y: Math.round(menuPopup.lh + 2)
                        width: Math.round((menuPopup.cols - 4) * menuPopup.cw - 8)
                        spacing: 0
                        readonly property string serif: Settings.serif
                        // пиксельный шрифт чёткий только на кратных 32 px
                        function px(sz) { return sz >= 20 ? 64 : 32; }   // переведённое слово (заголовок) — 64, остальное 32
                        // подписи (размер до 14: «СУЩЕСТВИТЕЛЬНОЕ», «RU → EN», «Недавние») — Terminus, как интерфейс
                        function small(b) { return b.f !== "mono" && (b.size || 15) <= 14; }
                        // жирного начертания у шрифта нет (синтетический размазывается) — выделение ярким цветом
                        function unbold(h) {
                            // курсив (примеры, пометки) — ещё и приглушённым цветом
                            return h.replace(/<(b|strong)(\s[^>]*)?>/gi, "<font color='" + Theme.ink("#ffffff") + "'>").replace(/<\/(b|strong)>/gi, "</font>")
                                    .replace(/<(i|em)(\s[^>]*)?>/gi, "<i><font color='" + Theme.ink("#8c8c8c") + "'>").replace(/<\/(i|em)>/gi, "</font></i>");
                        }
                        function pAt(yy) { return menuPopup.progress(1 + Math.floor(yy / menuPopup.lh)); }

                        // поле ввода
                        Item {
                            width: parent.width
                            height: dictFullW.implicitHeight + 4
                            readonly property real p: dictLayer.pAt(y)
                            opacity: p > 0 ? 1 : 0
                            Text {
                                id: dictPrompt
                                text: ">"
                                color: root.dimColor
                                font.family: root.fontName
                                font.bold: true
                                font.pixelSize: 24
                                renderType: Text.NativeRendering
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            // вводимое слово — Terminus. Длинный текст уменьшается ступеньками по размерам,
                            // где у Terminus есть растровые глифы (иначе мылится), не меньше 14 px;
                            // если не влезает и так — обрезается начало, конец с курсором виден
                            Text { id: dictFullW; visible: false; font.family: root.fontName; font.bold: true; font.pixelSize: 24; text: dictInput.text }
                            Text {
                                id: dictField
                                x: dictPrompt.implicitWidth + 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x
                                text: menuPopup.scramble(dictInput.text, parent.p)
                                color: Theme.ink("#ffffff")
                                font.family: root.fontName
                                font.bold: true
                                renderType: Text.NativeRendering
                                readonly property real fit: 24 * (width - 6) / Math.max(1, dictFullW.implicitWidth)
                                font.pixelSize: [24, 22, 20, 18, 16, 14].find(sz => sz <= fit) ?? 14
                                elide: Text.ElideLeft
                                // выделение
                                Rectangle {
                                    z: -1
                                    readonly property bool on: dictInput.selectionEnd > dictInput.selectionStart
                                    visible: width > 0.5
                                    x: dictMeasureA.implicitWidth
                                    width: on ? dictMeasureB.implicitWidth - dictMeasureA.implicitWidth : 0
                                    // выделение растягивается/сжимается плавно
                                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    height: parent.height
                                    color: "#55ffffff"
                                }
                                // курсор
                                Rectangle {
                                    visible: bar.blinkOn && dictInput.selectionEnd === dictInput.selectionStart
                                    x: dictMeasureC.implicitWidth + 1
                                    Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }   // курсор доезжает, а не прыгает
                                    y: 3
                                    width: 2
                                    height: parent.height - 6
                                    color: root.fgColor
                                }
                                Text { id: dictMeasureA; visible: false; font: dictField.font; text: dictInput.text.slice(0, dictInput.selectionStart) }
                                Text { id: dictMeasureB; visible: false; font: dictField.font; text: dictInput.text.slice(0, dictInput.selectionEnd) }
                                Text { id: dictMeasureC; visible: false; font: dictField.font; text: dictInput.text.slice(0, dictInput.cursorPosition) }
                            }
                        }

                        Repeater {
                            model: menuPopup.dictBlocks.length
                            Item {
                                id: blk
                                required property int index
                                readonly property var b: menuPopup.dictBlocks[index] || {}
                                readonly property real p: dictLayer.pAt(y)
                                width: dictLayer.width
                                // высота — по итоговому тексту (blkFinal), а не по шумящему: при проявлении
                                // шум переносится иначе и рамка дёргалась бы на каждом кадре
                                height: b.sep ? 15 : (b.top || 0) + blkFinal.implicitHeight + (b.gap || 0)
                                property real staleK: menuPopup.dictStale && !b.keep && !b.sep ? 0.4 : 1
                                Behavior on staleK { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                opacity: (p > 0 ? 1 : 0) * staleK
                                Rectangle {   // разделитель: растёт от центра
                                    visible: !!blk.b.sep
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width * blk.p
                                    x: (parent.width - width) / 2
                                    height: 1
                                    color: "#55ffffff"
                                }
                                Text {   // номер толкования — своя колонка, перенос строк встаёт под текст
                                    visible: !!blk.b.num
                                    y: blk.b.top || 0
                                    width: 28
                                    text: blk.b.num || ""
                                    color: blkText.color
                                    font.family: dictLayer.serif
                                    font.pixelSize: dictLayer.px(blk.b.size || 15)
                                    font.hintingPreference: Font.PreferFullHinting
                                    renderType: Text.NativeRendering
                                    lineHeightMode: Text.FixedHeight
                                    lineHeight: font.pixelSize === 64 ? 46 : 24
                                }
                                Text {   // невидимый двойник с итоговым текстом — меряет высоту
                                    id: blkFinal
                                    visible: false
                                    width: blkText.width
                                    wrapMode: blk.b.nowrap ? Text.NoWrap : Text.Wrap
                                    textFormat: (!!blk.b.html || !blkText.mono && !blkText.small) ? Text.RichText : Text.PlainText
                                    text: blk.b.sep ? "" : textFormat === Text.RichText ? Px.wrap(dictLayer.unbold(blk.b.html || Px.esc(blk.b.t || "")), root.fontName, 16) : (blk.b.t || "")
                                    font: blkText.font
                                    lineHeightMode: blkText.lineHeightMode
                                    lineHeight: blkText.lineHeight
                                }
                                Text {
                                    id: blkText
                                    visible: !blk.b.sep
                                    height: blkFinal.implicitHeight
                                    clip: blk.p < 1
                                    x: Math.round((blk.b.indent || 0) + (blk.b.num ? 28 : 0))
                                    y: blk.b.top || 0
                                    width: parent.width - x
                                    wrapMode: blk.b.nowrap ? Text.NoWrap : Text.Wrap
                                    readonly property bool mono: blk.b.f === "mono"
                                    readonly property bool small: dictLayer.small(blk.b)
                                    // html-блоки шумят прямо в разметке (scrambleRich): шрифты и переносы — как у готового текста
                                    readonly property bool asHtml: !!blk.b.html || !mono && !small
                                    textFormat: asHtml ? Text.RichText : Text.PlainText
                                    onLinkActivated: link => bar.dictFollow(link)
                                    onLinkHovered: link => menuPopup.dictHover = link
                                    HoverHandler { cursorShape: blkText.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                    horizontalAlignment: blk.b.justify ? Text.AlignJustify : Text.AlignLeft
                                    font.capitalization: blk.b.caps ? Font.AllUppercase : Font.MixedCase
                                    text: blk.b.sep ? "" : asHtml ? menuPopup.scrambleRich(Px.wrap(dictLayer.unbold(blk.b.html || Px.esc(blk.b.t || "")), root.fontName, 16), blk.p)
                                                                 : menuPopup.scramble(blk.b.t || "", blk.p)
                                    color: Qt.colorEqual(blk.b.color || "#000000", Theme.ink("#ffffff")) || mono || small ? (blk.b.color || root.fgColor) : (blk.b.color && blk.b.color !== root.fgColor ? blk.b.color : Theme.ink("#c4c4c4"))
                                    font.family: mono || small ? root.fontName : dictLayer.serif
                                    font.pixelSize: mono ? root.menuFontSize : small ? ((blk.b.size || 15) <= 12 ? 12 : 14) : dictLayer.px(blk.b.size || 15)
                                    font.italic: !!blk.b.italic && !small
                                    // заголовок слова — с разрядкой
                                    font.letterSpacing: blk.b.caps ? 1.5 : 0
                                    font.bold: mono
                                    font.hintingPreference: Font.PreferFullHinting   // и пиксельному Times тоже: без хинтинга мылится
                                    renderType: Text.NativeRendering   // нативно чётко и Terminus, и пиксельный Times
                                    // строки — на целых пикселях, иначе пиксельный шрифт мылится (21 px × 1.12 = 23.52)
                                    lineHeightMode: mono || small ? Text.ProportionalHeight : Text.FixedHeight
                                    lineHeight: mono || small ? 1 : (font.pixelSize === 64 ? 46 : 24)
                                }
                            }
                        }
                    }
                    }
                }
            }

            // ================= слева =================
            GridLayout {
                id: left
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                rows: 1
                columnSpacing: 0

                BarButton {
                    id: archBtn
                    Layout.row: 0; Layout.column: root.lcol("arch")
                    visible: Settings.shown("left", "arch")
                    idle: true
                    text: ""
                    font.family: root.iconFont
                    font.pixelSize: root.sz(16)
                    Layout.rightMargin: root.sz(11)
                    onClicked: bar.popupAt("power", null, archBtn)
                }
                // словарь / переводчик (Super+D)
                BarButton {
                    id: dictBtn
                    Layout.row: 0; Layout.column: root.lcol("dict")
                    visible: Settings.shown("left", "dict")
                    idle: true
                    idlePhase: 19
                    text: String.fromCodePoint(0xF05DA)
                    font.family: root.iconFont
                    font.pixelSize: root.iconSize
                    font.bold: false
                    color: bar.dictOpen ? Theme.ink("#ffffff") : root.fgColor
                    Layout.rightMargin: root.sz(13)
                    onClicked: bar.popupAt("dict", null, dictBtn)
                }

                // помидор: ЛКМ — меню, ПКМ — старт/пауза, СКМ — сброс
                Item {
                    id: pomoBtn
                    Layout.row: 0; Layout.column: root.lcol("pomo")
                    visible: Settings.shown("left", "pomo")
                    HoverHandler { id: pomoBtn_hv }
                    opacity: pomoBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: root.sz(12)
                    implicitWidth: pomoRow.implicitWidth
                    implicitHeight: pomoRow.implicitHeight
                    readonly property bool brk: root.pomoPhase === "short" || root.pomoPhase === "long"
                    Row {
                        id: pomoRow
                        spacing: 0
                        IconGlyph {
                            hoverDim: false
                            anchors.verticalCenter: parent.verticalCenter
                            idlePhase: 37
                            // таймер, на перерыве — кружка
                            glyph: String.fromCodePoint(pomoBtn.brk ? 0xF0176 : 0xF13AB)
                            color: bar.pomoOpen ? Theme.ink("#ffffff") : root.fgColor
                        }
                        Item {   // время выезжает, когда таймер запущен
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.pomoOn ? pomoTime.implicitWidth + root.sz(6) : 0
                            height: pomoTime.implicitHeight
                            clip: true
                            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            BarText {
                                id: pomoTime
                                x: root.sz(6)
                                text: root.pomoFmt(root.pomoSec)
                                color: pomoBtn.brk ? root.dimColor : root.fgColor
                                // на паузе мигает
                                opacity: root.pomoPaused ? (pomoBlink.on ? 1 : 0.25) : 1
                                Behavior on opacity { NumberAnimation { duration: 180 } }
                            }
                        }
                    }
                    Timer { id: pomoBlink; property bool on: true; running: root.pomoPaused; repeat: true; interval: 600
                            onTriggered: on = !on; onRunningChanged: on = true }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) root.pomoToggle();
                            else if (mouse.button === Qt.MiddleButton) root.pomoReset();
                            else bar.popupAt("pomo", null, pomoBtn);
                        }
                    }
                }

                // экранное время: столбики; клик — меню с картой дней
                Item {
                    id: screenBtn
                    Layout.row: 0; Layout.column: root.lcol("screen")
                    visible: Settings.shown("left", "screen")
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: root.sz(12)
                    implicitWidth: stGlyph.implicitWidth
                    implicitHeight: stGlyph.implicitHeight
                    IconGlyph {
                        id: stGlyph
                        idlePhase: 47
                        glyph: String.fromCodePoint(0xF041F)
                        color: bar.screenOpen ? Theme.ink("#ffffff") : root.fgColor
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.popupAt("screen", null, screenBtn)
                    }
                }

                // тема: ЛКМ — по кругу авто → день → ночь; ПКМ — меню с расписанием авто-режима
                // иконка: солнце / луна / солнце с часами (авто)
                Item {
                    id: themeBtn
                    Layout.row: 0; Layout.column: root.lcol("theme")
                    visible: Settings.shown("left", "theme")
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: root.sz(12)
                    implicitWidth: themeRow.implicitWidth
                    implicitHeight: themeRow.implicitHeight
                    Row {
                        id: themeRow
                        spacing: 2
                        IconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            idlePhase: 56
                            glyph: String.fromCodePoint(Theme.mode === "light" ? 0xF05A8
                                                      : Theme.mode === "dark" ? 0xF0F65 : Theme.mode === "wallpaper" ? 0xF02E9 : 0xF1396)
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => mouse.button === Qt.RightButton ? bar.popupAt("theme", null, themeBtn) : Theme.cycle()
                    }
                }

                RowLayout {
                    Layout.row: 0; Layout.column: root.lcol("ws")
                    // поля под плашку активного (по 4 px) и хвост 2 px не считаем промежутком до соседей
                    Layout.leftMargin: -2; Layout.rightMargin: -6
                    visible: Settings.shown("left", "ws")
                    spacing: 0
                    Repeater {
                        model: wsModel

                        Item {
                            id: ws
                            required property int wsId
                            required property string wsName
                            required property bool dying
                            readonly property bool active: !dying && !!bar.monitor && !!bar.monitor.activeWorkspace
                                                           && bar.monitor.activeWorkspace.id === wsId
                            Layout.preferredHeight: root.barHeight - 8
                            // grow: 0..1 ширина (раздвигается при появлении, схлопывается при удалении)
                            property real grow: 0
                            Layout.preferredWidth: (wsMain.implicitWidth + 8) * grow
                            Layout.rightMargin: 2 * grow
                            clip: true

                            // p: 0..1 проявление текста (плавно, без шума); fill: 0..1 заливка активного
                            property real p: 0
                            property real fill: active ? 1 : 0
                            Behavior on fill { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            NumberAnimation { id: wsReveal; target: ws; property: "p"; from: 0; to: 1; duration: 320 }
                            NumberAnimation { id: wsGrow; target: ws; property: "grow"; to: 1; duration: 260; easing.type: Easing.OutCubic }
                            SequentialAnimation {
                                id: wsShrink
                                ParallelAnimation {
                                    NumberAnimation { target: ws; property: "grow"; to: 0; duration: 260; easing.type: Easing.InOutCubic }
                                    NumberAnimation { target: ws; property: "p"; to: 0; duration: 200 }
                                }
                                ScriptAction { script: bar.dropWs(ws.wsId) }
                            }
                            Component.onCompleted: { wsGrow.start(); wsReveal.start(); syncApps(); }
                            onDyingChanged: {
                                if (dying) { wsGrow.stop(); wsShrink.start(); }
                                else { wsShrink.stop(); wsGrow.start(); wsReveal.restart(); }
                            }

                            // ---- значки приложений: свой список, закрытое приложение доигрывает рассыпание ----
                            ListModel { id: appModel }
                            readonly property var apps: root.wsApps(wsId)
                            property real movedAt: 0     // когда значки переставили: их сдвиг в Row — переезд, а не рост соседа
                            property bool swapped: true  // поменялись местами старые значки (дуга) или встал на место новый (просто сдвиг)
                            property var born: ({})      // когда значок появился
                            onAppsChanged: syncApps()
                            function syncApps() {
                                const want = {};
                                apps.forEach((a, i) => { want[a.key] = a; a.order = i; });
                                for (let i = 0; i < appModel.count; i++) {
                                    const e = appModel.get(i);
                                    const w = want[e.key];
                                    if (!w) { if (!e.dying) appModel.setProperty(i, "dying", true); continue; }
                                    if (e.dying) appModel.setProperty(i, "dying", false);
                                    if (e.count !== w.count) appModel.setProperty(i, "count", w.count);
                                    if (e.focused !== w.focused) appModel.setProperty(i, "focused", w.focused);
                                    if (e.addrs !== w.addrs) appModel.setProperty(i, "addrs", w.addrs);
                                    delete want[e.key];
                                }
                                // новый значок — сразу за своим левым соседом: остальные раздвигаются, а не меняются местами
                                const now = Date.now(), find = key => {
                                    for (let i = 0; i < appModel.count; i++)
                                        if (appModel.get(i).key === key && !appModel.get(i).dying) return i;
                                    return -1;
                                };
                                apps.forEach((a, i) => {
                                    if (!want[a.key]) return;
                                    ws.born[a.key] = now;
                                    appModel.insert(i > 0 ? find(apps[i - 1].key) + 1 : 0,
                                        { key: a.key, glyph: a.glyph, count: a.count, focused: a.focused, addrs: a.addrs, dying: false });
                                });
                                // только что появившиеся не в счёт: поменялся ли порядок у остальных
                                const old = key => now - (ws.born[key] || 0) > 600;
                                const was = [];
                                for (let i = 0; i < appModel.count; i++) { const e = appModel.get(i); if (!e.dying && old(e.key)) was.push(e.key); }
                                const swap = was.join() !== apps.filter(a => old(a.key)).map(a => a.key).join();
                                // порядок как в скроллинге: окна переставили — значки встают так же (рассыпающиеся не трогаем)
                                let pos = 0;
                                for (const a of apps) {
                                    while (pos < appModel.count && appModel.get(pos).dying) pos++;
                                    let j = -1;
                                    for (let i = pos; i < appModel.count; i++)
                                        if (appModel.get(i).key === a.key && !appModel.get(i).dying) { j = i; break; }
                                    if (j < 0) continue;
                                    if (j !== pos) { ws.movedAt = now; ws.swapped = swap; appModel.move(j, pos, 1); }
                                    pos++;
                                }
                            }
                            function dropApp(key) {
                                for (let i = 0; i < appModel.count; i++)
                                    if (appModel.get(i).key === key && appModel.get(i).dying) { appModel.remove(i); return; }
                            }

                            // наведение: та же плашка, что у пунктов меню — заезжает слева направо, но приглушённая
                            property real hp: wsMouse.containsMouse && !ws.active ? 1 : 0
                            Behavior on hp { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Loader { id: wsMain; property color col: root.fgColor; property bool master: true; height: parent.height; sourceComponent: wsRowComp }
                            Rectangle {   // заливка активного: едет слева направо, текст над ней чёрный
                                width: parent.width * ws.fill
                                height: parent.height
                                color: root.fgColor
                                clip: true
                                Loader { property color col: "#000000"; property bool master: false; height: parent.height; sourceComponent: wsRowComp }
                            }
                            Rectangle {   // плашка наведения: под ней текст чёрный
                                visible: ws.hp > 0
                                width: parent.width * ws.hp
                                height: parent.height
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                                clip: true
                                Loader { property color col: "#000000"; property bool master: false; height: parent.height; sourceComponent: wsRowComp }
                            }

                            Component {
                                id: wsRowComp
                                Row {
                                    id: wr
                                    readonly property color col: parent ? parent.col : "white"
                                    readonly property bool master: parent ? parent.master : false
                                    readonly property var w: ws
                                    x: 4
                                    height: parent.height
                                    opacity: wr.w.p
                                    // номер воркспейса (без "WS:"), вид — в настройках (bar/WsNum.qml)
                                    WsNum {
                                        height: parent.height
                                        text: wr.w.wsName; col: wr.col
                                        style: String(Settings.get("bar", "wsNum") || "arcade")
                                        mono: root.fontName; fontSize: root.fontSize
                                    }
                                    Repeater {
                                        model: appModel
                                        Item {
                                            id: ai
                                            required property string key
                                            required property string glyph
                                            required property int count
                                            required property bool focused
                                            required property string addrs
                                            required property bool dying
                                            property real g: 0      // ширина
                                            property real r: 0      // 0 шум -> 1 значок
                                            readonly property int pad: root.sz(6)
                                            readonly property real fullW: pad + aiGlyph.implicitWidth + (count > 1 ? aiCount.implicitWidth + 1 : 0)
                                            width: fullW * g
                                            // переезд при перестановке окон: значок едет со старого места на новое по дуге —
                                            // кто вправо, тот поверх (вверх), кто влево — понизу, как перекладывают карты
                                            property real lastX: 0
                                            property real off: 0        // px до нового места
                                            property real mt: 1         // 0..1 — ход дуги
                                            property int dir: 0
                                            transform: Translate { x: ai.off; y: ai.dir * 4 * Math.sin(Math.PI * ai.mt) }
                                            onXChanged: {
                                                if (Date.now() - wr.w.movedAt < 250 && Math.abs(x - lastX) > 1 && g >= 1) {
                                                    off += lastX - x;
                                                    dir = !wr.w.swapped ? 0 : x > lastX ? -1 : 1;
                                                    moveAnim.restart();
                                                }
                                                lastX = x;
                                            }
                                            ParallelAnimation {
                                                id: moveAnim
                                                NumberAnimation { target: ai; property: "off"; to: 0; duration: Fx.ms(380); easing.type: Easing.InOutCubic }
                                                NumberAnimation { target: ai; property: "mt"; from: 0; to: 1; duration: Fx.ms(380); easing.type: Easing.InOutSine }
                                            }
                                            height: parent.height
                                            clip: true
                                            property string noise: root.glitchChar()
                                            Timer {
                                                interval: 45; repeat: true; running: ai.r > 0 && ai.r < 1
                                                onTriggered: ai.noise = root.glitchChar()
                                            }
                                            BarText {   // шум, пока значок не проявился
                                                x: ai.pad
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: ai.r < 1
                                                opacity: Math.min(1, ai.r * 4)
                                                text: ai.noise
                                                color: wr.col
                                            }
                                            Text {
                                                id: aiGlyph
                                                x: ai.pad
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: ai.r >= 1
                                                text: ai.glyph
                                                color: wr.col
                                                font.family: root.iconFont
                                                font.pixelSize: root.iconSize
                                                renderType: Text.NativeRendering
                                            }
                                            PixNum {   // несколько окон одного приложения: пиксельные цифры 3×5 (bar/PixNum.qml)
                                                id: aiCount
                                                visible: ai.count > 1 && ai.r >= 1
                                                x: aiGlyph.x + aiGlyph.implicitWidth + 1
                                                y: root.sz(2)
                                                // «пиксель» целый: 4×7 → 3×5 вдвое крупнее → 4×7 вдвое крупнее
                                                font: root.fontSize >= 18 && root.fontSize < 24 ? "3x5" : "4x7"
                                                px: root.fontSize >= 18 ? 2 : 1
                                                value: ai.count
                                                col: wr.col
                                                opacity: 0.85
                                            }
                                            Rectangle {   // окно в фокусе: черта под значком
                                                x: ai.pad
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 1
                                                height: root.sz(1)
                                                color: wr.col
                                                width: ai.focused && ai.r >= 1 ? aiGlyph.implicitWidth : 0
                                                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                            }
                                            ParallelAnimation {
                                                id: aiIn
                                                NumberAnimation { target: ai; property: "g"; to: 1; duration: 260; easing.type: Easing.OutCubic }
                                                NumberAnimation { target: ai; property: "r"; from: 0.01; to: 1; duration: root.fxReveal }
                                            }
                                            SequentialAnimation {
                                                id: aiOut
                                                NumberAnimation { target: ai; property: "r"; to: 0.01; duration: 0 }
                                                ParallelAnimation {
                                                    NumberAnimation { target: ai; property: "g"; to: 0; duration: root.fxClose; easing.type: root.fxCloseEasing }
                                                    NumberAnimation { target: ai; property: "r"; to: 0; duration: root.fxClose }
                                                }
                                                ScriptAction { script: { if (wr.master) wr.w.dropApp(ai.key); } }
                                            }
                                            Component.onCompleted: { lastX = x; aiIn.start(); }
                                            onDyingChanged: {
                                                if (dying) { aiIn.stop(); aiOut.start(); }
                                                else { aiOut.stop(); aiIn.start(); }
                                            }
                                        }
                                    }
                                    BarText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: " " + root.sep
                                        color: wr.col
                                    }
                                }
                            }
                            MouseArea {
                                id: wsMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    // клик по значку — фокус окна этого приложения (повторный — следующее окно)
                                    const it = wsMain.item ? wsMain.item.childAt(mouse.x - wsMain.item.x, wsMain.height / 2) : null;
                                    if (it && it.addrs !== undefined && it.addrs && !it.dying) {
                                        const list = it.addrs.split(",");
                                        const cur = Hyprland.activeToplevel ? root.tlAddr(Hyprland.activeToplevel) : "";
                                        const i = list.indexOf(cur);
                                        root.focusWindow(list[(i + 1) % list.length]);
                                    } else bar.focusWs(ws.wsId);
                                }
                            }
                        }
                    }
                    // колесо над воркспейсами листает их
                    WheelHandler {
                        onWheel: ev => bar.focusWs(ev.angleDelta.y > 0 ? "e-1" : "e+1")
                    }
                }

                // активное окно: иконка и заголовок, анимация смены — Settings > Look > bar > window title
                WinTitle {
                    Layout.row: 0; Layout.column: root.lcol("title")
                    Layout.leftMargin: root.sz(15)
                    Layout.alignment: Qt.AlignVCenter
                    visible: Settings.shown("left", "title")
                    implicitHeight: root.barHeight - 8
                    fg: root.fgColor
                    fontName: root.fontName
                    fontSize: root.fontSize
                    screenW: bar.width
                    style: String(Settings.get("bar", "titleAnim") || "roll")
                }
            }

            // ================= cava: по центру бара =================
            // наведение: cava тускнеет, поверх бегущая строка с треком; клики — как у плеера:
            // ЛКМ полное меню, ПКМ пауза/играть, СКМ текст песни
            Item {
                id: cavaBox
                HoverHandler { id: cavaBox_hv }
                opacity: cavaBox_hv.hovered ? 1 : root.restOp
                Behavior on opacity { NumberAnimation { duration: 120 } }
                visible: Settings.bar("cava")
                // cava прижата к правой группе; временные значки встают между ними и выезжают — cava плавно
                // отъезжает влево на их ширину (ширина значков сама анимируется, зазор растёт вместе с ней)
                // стоит в правой группе рядом со звуком: место под неё держит cavaSlot
                x: root.cavaCenter ? Math.round((parent.width - width) / 2) : right.x + cavaSlot.x + cavaSlot.padL
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -2   // вместе с рамкой снизу блок стоит по центру высоты бара
                implicitWidth: cavaCol.implicitWidth
                implicitHeight: cavaCol.implicitHeight
                // точки шрифта Брайля: символ = 2 столбика x 4 точки, две строки = 8 уровней.
                // яркость растёт с громкостью (тёмно-серый -> белый)
                readonly property var leftDots: [0, 0x40, 0x44, 0x46, 0x47]    // точки снизу вверх, левая колонка
                readonly property var rightDots: [0, 0x80, 0xA0, 0xB0, 0xB8]   // правая колонка
                // соседние символы одного цвета идут одним <font> (меньше разметки на 60 кадров в секунду);
                // яркость округляется до шага 6 из 255 — глазом не отличить, а одинаковых соседей больше
                readonly property var hexTab: { const t = []; for (let i = 0; i < 256; i++) t.push(i.toString(16).padStart(2, "0")); return t; }
                function rowText(r) {
                    let o = "", run = "", runCol = "";
                    const c = root.cava, H = hexTab, tinted = Theme.inkKey !== "";
                    const hx = x => H[Math.max(0, Math.min(255, Math.round(x / 6) * 6))];
                    for (let i = 0; i + 1 < c.length; i += 2) {
                        const a = c[i] / 100 * root.cavaHeadroom, b = c[i + 1] / 100 * root.cavaHeadroom;
                        const na = Math.max(0, Math.min(4, Math.round(a * 8) - r * 4));
                        const nb = Math.max(0, Math.min(4, Math.round(b * 8) - r * 4));
                        let bits = leftDots[na] | rightDots[nb];
                        if (r === 0) bits |= (na ? 0 : 0x40) | (nb ? 0 : 0x80);   // тишина: нижняя точка
                        if (root.pauseNoise > 0 && Fx.glitchOn && Math.random() < root.pauseNoise) bits = Math.floor(Math.random() * 256);   // шум паузы
                        const v = 0x90 + (0xff - 0x90) * Math.min(1, Math.max(a, b) * 1.8);   // ярче: тихие точки уже светло-серые
                        // пауза: серый -> красный (как warnColor), тишину подсвечиваем ярче, чтобы красный читался
                        // пауза «dim» — серый темнеет вдвое
                        const k = root.pauseKr, rv = Math.max(v, 0xc0), dv = v * (1 - 0.5 * root.pauseKd);
                        let col;
                        if (tinted) {   // «text tint»: вместо серого — тот же серый в тоне текста
                            const q = hx(dv), t = Theme.ink("#" + q + q + q);
                            const m = (at, to) => { const x = parseInt(t.substr(at, 2), 16); return hx(x + (to - x) * k); };
                            col = k > 0 ? m(1, rv) + m(3, rv * 0.48) + m(5, rv * 0.48) : t.slice(1);
                        } else col = hx(dv + (rv - dv) * k) + hx(dv + (rv * 0.48 - dv) * k) + hx(dv + (rv * 0.48 - dv) * k);
                        if (col !== runCol) {
                            if (run) o += "<font color=\"#" + runCol + "\">" + run + "</font>";
                            run = ""; runCol = col;
                        }
                        run += String.fromCharCode(0x2800 + bits);
                    }
                    if (run) o += "<font color=\"#" + runCol + "\">" + run + "</font>";
                    return o;
                }
                // рамка-скобка └──┘ под кавой — убрана (оставлена выключенной)
                Item {
                    id: cavaFrame
                    visible: false
                    readonly property int pad: 4      // отступ от кавы по бокам
                    readonly property int side: 7     // высота боковых засечек
                    readonly property int t: 2        // толщина
                    readonly property color c: root.dimColor
                    x: -pad
                    y: parent.height + 2 - height
                    width: parent.width + 2 * pad
                    height: side
                    opacity: 0.3
                    Rectangle { x: 0; y: 0; width: cavaFrame.t; height: parent.height; color: cavaFrame.c }
                    Rectangle { x: parent.width - cavaFrame.t; y: 0; width: cavaFrame.t; height: parent.height; color: cavaFrame.c }
                    Rectangle { x: 0; y: parent.height - cavaFrame.t; width: parent.width; height: cavaFrame.t; color: cavaFrame.c }
                }
                Column {
                    id: cavaCol
                    spacing: 0
                    opacity: 1 - 0.82 * marquee.p   // cava тускнеет синхронно с появлением строки
                    // брайль — только в стиле dots; в остальных строки пустые, место держит пробел той же ширины
                    BarText { textFormat: Text.StyledText; font.pixelSize: cavaBox.dotFont; text: root.cavaStyle === "dots" ? cavaBox.rowText(1) : cavaBox.blank; height: cavaBox.rowH; verticalAlignment: Text.AlignBottom }
                    BarText { textFormat: Text.StyledText; font.pixelSize: cavaBox.dotFont; text: root.cavaStyle === "dots" ? cavaBox.rowText(0) : cavaBox.blank; height: cavaBox.rowH; verticalAlignment: Text.AlignBottom }
                }
                // две строки — по высоте бара; брайлю нужен шрифт, у которого четыре точки влезают в строку
                readonly property int rowH: Math.floor((root.barHeight - 6) / 2)
                readonly property int dotFont: root.cavaStyle === "dots" ? Math.min(root.fontSize, 2 * Math.floor(rowH * 6 / 11)) : root.fontSize
                readonly property string blank: "\u2800".repeat(Math.floor(root.cava.length / 2))
                // ---- стили из прямоугольников: та же ширина, что у брайля; яркость — от громкости, пауза — красным ----
                function barColor(v) {
                    const g = (0.56 + 0.44 * Math.min(1, v * 1.8)) * (1 - 0.5 * root.pauseKd), k = root.pauseKr, r = Math.max(g, 0.75);
                    const q = Theme.inkKey ? cavaBox.hexTab[Math.round(g * 255 / 6) * 6] || "ff" : "";
                    const b = q ? Qt.color(Theme.ink("#" + q + q + q)) : { r: g, g: g, b: g };   // «text tint» красит и каву
                    return Qt.rgba(b.r + (r - b.r) * k, b.g + (r * 0.48 - b.g) * k, b.b + (r * 0.48 - b.b) * k, 1);
                }
                Item {
                    id: cavaGfx
                    visible: root.cavaStyle !== "dots"
                    width: cavaCol.width; height: cavaCol.height
                    opacity: cavaCol.opacity
                    readonly property int n: root.cava.length
                    readonly property real bw: n ? width / n : 1
                    readonly property bool solid: root.cavaStyle === "blocks"
                    readonly property bool mirror: root.cavaStyle === "mirror"
                    readonly property bool curve: root.cavaStyle === "wave" || root.cavaStyle === "line"
                    Repeater {
                        model: cavaGfx.visible && !cavaGfx.curve ? cavaGfx.n : 0
                        Item {
                            required property int index
                            readonly property real v: Math.max(0, Math.min(1, (root.cava[index] || 0) / 100 * root.cavaHeadroom))
                            readonly property real h: Math.max(cavaGfx.mirror ? 2 : 1, Math.round(v * cavaGfx.height))
                            x: Math.floor(index * cavaGfx.bw)
                            width: Math.max(1, Math.floor((index + 1) * cavaGfx.bw) - x - (cavaGfx.solid ? 0 : 1))
                            height: cavaGfx.height
                            Rectangle {
                                width: parent.width; height: parent.h
                                y: cavaGfx.mirror ? Math.round((cavaGfx.height - height) / 2) : cavaGfx.height - height
                                color: cavaBox.barColor(parent.v)
                                opacity: root.cavaStyle === "peaks" ? 0.55 : 1
                            }
                            Rectangle {   // шапка пика
                                visible: root.cavaStyle === "peaks"
                                readonly property real pv: Math.max(0, Math.min(1, ((root.cavaPeaks[parent.index] || { v: 0 }).v) / 100 * root.cavaHeadroom))
                                width: parent.width; height: 2
                                y: Math.min(cavaGfx.height - 2, cavaGfx.height - Math.round(pv * cavaGfx.height) - 2)
                                color: Theme.ink("#ffffff")
                            }
                        }
                    }
                    Shape {   // wave / line: кривая по вершинам
                        visible: cavaGfx.curve
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: cavaBox.barColor(0.6); strokeWidth: root.cavaStyle === "line" ? 1.5 : 1
                            fillColor: root.cavaStyle === "wave" ? Qt.alpha(Theme.ink("#ffffff"), 0.35) : "transparent"
                            startX: 0; startY: cavaGfx.height
                            PathPolyline {
                                path: {
                                    const c = root.cava, n = c.length, H = cavaGfx.height, W = cavaGfx.width, pts = [Qt.point(0, H)];
                                    if (!cavaGfx.curve || !n) return pts;
                                    for (let i = 0; i < n; i++)
                                        pts.push(Qt.point((i + 0.5) * W / n, H - 1 - Math.max(0, Math.min(1, c[i] / 100 * root.cavaHeadroom)) * (H - 2)));
                                    pts.push(Qt.point(W, H));
                                    return pts;
                                }
                            }
                        }
                    }
                }
                // бегущая строка: проявляется из шума, едет справа налево; короткое название стоит по центру
                Item {
                    id: marquee
                    anchors.fill: parent
                    clip: true
                    readonly property string label: !root.hasTrack ? ""
                        : (root.trackArtistShown ? root.trackArtistShown + " - " : "") + root.trackTitleShown
                    readonly property real gapW: 48
                    readonly property bool fits: mqA.implicitWidth <= width - 8
                    readonly property real loopW: mqA.implicitWidth + gapW
                    property real p: 0
                    property real off: 0
                    visible: p > 0
                    // при наведении текст проявляется общим эффектом (Fx, стиль "bar");
                    // при автопоказе на смене трека — просто мягкий фейд, без эффекта
                    property bool reveal: false
                    NumberAnimation { id: mqIn; target: marquee; property: "p"; to: 1; duration: 450; easing.type: Easing.OutSine }
                    NumberAnimation { id: mqOut; target: marquee; property: "p"; to: 0; duration: 700; easing.type: Easing.InOutSine }
                    opacity: reveal ? Math.min(1, p * 4) : p
                    readonly property string shownLabel: reveal ? root.scramble(label, p) : label
                    Connections {
                        target: bar
                        function onNpShowChanged() {
                            // строка ещё видна (не успела исчезнуть) — продолжаем с того же места
                            if (bar.npShow) { if (marquee.p === 0) marquee.reveal = bar.npHover; mqOut.stop(); mqIn.restart(); }
                            else { mqIn.stop(); mqOut.restart(); }
                        }
                    }
                    Connections {
                        target: root
                        function onTrackKeyChanged() { if (bar.npShow) mqScroll.restart(); }
                    }
                    // прокрутка ~40 px/с без остановок: едет и пока проявляется, и пока рассыпается в шум
                    NumberAnimation {
                        id: mqScroll
                        running: marquee.visible && !marquee.fits
                        loops: Animation.Infinite
                        target: marquee; property: "off"
                        from: 0; to: marquee.loopW
                        duration: Math.max(1, marquee.loopW / 40 * 1000)
                    }
                    BarText {
                        id: mqA
                        anchors.verticalCenter: parent.verticalCenter
                        x: marquee.fits ? Math.round((marquee.width - implicitWidth) / 2) : Math.round(4 - marquee.off)
                        text: root.scramble(marquee.shownLabel, 1 - root.pauseNoise)
                        color: root.mixColor(root.fgColor, root.pauseColor, root.pauseK)
                    }
                    BarText {   // вторая копия для бесшовного круга
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !marquee.fits
                        x: mqA.x + marquee.loopW
                        text: mqA.text
                        color: mqA.color
                    }
                }
                HoverHandler { id: cavaHover }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        // без плеера ЛКМ всё равно открывает меню («nothing is playing»)
                        if (!root.player) { if (mouse.button === Qt.LeftButton) bar.popupAt("player", null, cavaBox); return; }
                        if (mouse.button === Qt.RightButton) root.player.togglePlaying();
                        else if (mouse.button === Qt.MiddleButton) root.lyricsOpen = !root.lyricsOpen;
                        else bar.popupAt("player", null, cavaBox);
                    }
                }
            }

            // приватность: кто-то пишет микрофон / камеру / экран; клик — список. Стоит слева от cava
            Item {
                id: privBox
                HoverHandler { id: privBox_hv }
                opacity: privBox_hv.hovered ? 1 : root.restOp
                Behavior on opacity { NumberAnimation { duration: 120 } }
                visible: width > 0.5
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: liveChips.left
                anchors.rightMargin: liveChips.width > 0.5 ? root.sz(14) : 0
                implicitHeight: privRow.implicitHeight
                implicitWidth: privRow.implicitWidth   // слоты сами анимируют ширину
                clip: true
                // пиксельные значки 7×7 (микрофон / камера / экран): один — посередине, два — столбиком,
                // три — треугольником (один сверху, два снизу); значки плавно переезжают, ушедший гаснет
                Item {
                    id: privRow
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int px1: Math.max(1, Math.floor((root.barHeight - 4) / 16))   // два ряда влезают в бар
                    readonly property int px: n === 1 ? 2 * px1 : px1   // один значок — крупно, как остальные значки бара
                    readonly property int sz: 7 * px
                    readonly property int gap: 2
                    readonly property var ons: [root.priv.mic.length > 0, root.priv.cam.length > 0, root.priv.screen.length > 0]
                    readonly property var lit: [0, 1, 2].filter(i => ons[i])
                    readonly property int n: lit.length
                    // место под значок с номером r (среди горящих) при n горящих
                    function slot(r) {
                        if (n === 3) return r === 0 ? Qt.point(Math.round((sz + gap) / 2), 0) : Qt.point((r - 1) * (sz + gap), sz + gap);
                        if (n === 2) return Qt.point(0, r * (sz + gap));
                        return Qt.point(0, 0);
                    }
                    property real w: n === 0 ? 0 : n === 3 ? 2 * sz + gap : sz
                    Behavior on w { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    implicitWidth: w
                    implicitHeight: n >= 2 ? 2 * sz + gap : sz
                    width: w; height: implicitHeight
                    Repeater {
                        model: [
                            ["..XXX..", "..XXX..", "..XXX..", "X.XXX.X", "X.....X", ".XXXXX.", "...X..."],   // микрофон
                            ["..XXX..", ".X...X.", ".X.X.X.", ".X...X.", "..XXX..", "...X...", ".XXXXX."],   // камера (веб-камера на подставке)
                            ["XXXXXXX", "X.....X", "X.....X", "X.....X", "XXXXXXX", "...X...", "..XXX.."]    // экран
                        ]
                        Canvas {
                            id: pc
                            required property var modelData
                            required property int index
                            readonly property bool on: privRow.ons[index]
                            readonly property point at: privRow.slot(Math.max(0, privRow.lit.indexOf(index)))
                            width: privRow.sz; height: privRow.sz
                            x: at.x; y: at.y
                            Behavior on x { enabled: pc.on; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on y { enabled: pc.on; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            opacity: on ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: pc.on ? 260 : Fx.closeMs } }
                            // крупные (один значок): контур в 1 px, ножки / основания по 2 px — как у монитора
                            readonly property var big: index === 0 ? [
                                ".....XXXX.....",
                                "....X....X....",
                                "....X....X....",
                                "....X....X....",
                                "..X.X....X.X..",
                                "..X.X....X.X..",
                                "..X..XXXX..X..",
                                "...X......X...",
                                "....XXXXXX....",
                                "......XX......",
                                "......XX......",
                                "...XXXXXXXX...",
                                "...XXXXXXXX...",
                                ".............."] : index === 1 ? [
                                "..............",
                                "..............",
                                "..............",
                                ".XXXXXXXXX....",
                                ".X.......X..XX",
                                ".X.......X.X.X",
                                ".X.......XX..X",
                                ".X.......XX..X",
                                ".X.......X.X.X",
                                ".X.......X..XX",
                                ".XXXXXXXXX....",
                                "..............",
                                "..............",
                                ".............."] : index === 2 ? [
                                "..............",
                                ".XXXXXXXXXXXX.",
                                ".X..........X.",
                                ".X..........X.",
                                ".X..........X.",
                                ".X..........X.",
                                ".X..........X.",
                                ".X..........X.",
                                ".XXXXXXXXXXXX.",
                                "......XX......",
                                "......XX......",
                                "...XXXXXXXX...",
                                "...XXXXXXXX...",
                                ".............."] : null
                            readonly property var bmp: privRow.n === 1 && big ? big : modelData
                            onBmpChanged: requestPaint()
                            readonly property color col: bar.keepCol(root.fgColor, pc)
                            onColChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onPaint: {
                                const c = getContext("2d"), m = bmp.length, k = privRow.sz / m;
                                c.reset(); c.fillStyle = col;
                                for (let y = 0; y < m; y++) for (let x = 0; x < m; x++)
                                    if (bmp[y][x] === "X") c.fillRect(x * k, y * k, k, k);
                            }
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.popupAt("privacy", null, privBox)
                }
            }
            // таймеры из лаунчера: песочные часы + остаток ближайшего; ПКМ — отменить ближайший, СКМ — все.
            // Стоит левее значков приватности
            Item {
                id: timerBtn
                visible: width > 0.5
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: privBox.left
                anchors.rightMargin: privBox.width > 0.5 || liveChips.width > 0.5 ? root.sz(14) : 0
                implicitWidth: root.nextTimer ? timerRow.implicitWidth : 0
                implicitHeight: timerRow.implicitHeight
                clip: true
                Behavior on implicitWidth { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Row {
                    id: timerRow
                    spacing: root.sz(6)
                    BarText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String.fromCodePoint(0xF051F)
                        font.family: root.iconFont; font.pixelSize: root.iconSize; font.bold: false
                    }
                    BarText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.pomoFmt(root.nextTimerSec) + (root.timers.length > 1 ? " +" + (root.timers.length - 1) : "")
                        // последние 10 секунд мигает
                        opacity: root.nextTimerSec <= 10 && root.nextTimerSec % 2 ? 0.35 : 1
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.RightButton | Qt.MiddleButton
                    onClicked: mouse => root.setTimers(mouse.button === Qt.MiddleButton ? [] : root.timers.slice(1))
                }
            }

            // ================= временные значки справа от cava: запись экрана, таймеры =================
            Row {
                id: liveChips
                readonly property int gap: 18
                anchors.right: right.left
                anchors.rightMargin: root.sep ? root.sz(24) : root.sepGap
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.sz(14)
                // идёт запись: мигающая точка и время, клик — остановить
                Item {
                    id: recBox
                    visible: width > 0.5     // схлопнутый значок не занимает зазор в Row
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: recBtn.implicitHeight
                    implicitWidth: root.recOn ? recRow.implicitWidth : 0
                    clip: true
                    opacity: root.recOn ? 1 : 0
                    Behavior on implicitWidth { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 260 } }
                    Row {
                        id: recRow
                        BarButton {
                            id: recBtn
                            text: (root.recSec % 2 ? " " : "●") + " REC " + Math.floor(root.recSec / 60) + ":"
                                  + String(root.recSec % 60).padStart(2, "0") + (root.recAudio ? " +A" : "")
                            onClicked: Quickshell.execDetached(["qs", "ipc", "call", "screenshot", "stopRec"])
                        }
                    }
                }
            }

            // значки приватности / записи отделены от правой группы разделителем (только когда они есть)
            BarText {
                text: root.sep; color: root.dimColor
                anchors.verticalCenter: parent.verticalCenter
                x: right.x - 12 - Math.round(width / 2)
                opacity: privBox.width > 0.5 || liveChips.width > 0.5 || timerBtn.width > 0.5 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            // ================= справа =================
            // порядок модулей задаётся в настройках (Settings.order): у каждого модуля своя колонка,
            // разделители между колонками рисуются там, где соседние модули из разных групп
            GridLayout {
                id: right
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                rows: 1
                columnSpacing: 0
                rowSpacing: 0

                // промежутки: между группами "|" с отступами по 8, внутри группы — ровно 12 px
                Repeater {
                    model: root.barOrder.length
                    Item {
                        required property int index
                        readonly property int kind: root.gapAfter(index)    // 0 нет, 1 зазор, 2 разделитель
                        Layout.row: 0; Layout.column: 3 + 2 * index
                        visible: kind > 0
                        implicitWidth: kind === 2 ? (root.sep ? gapSep.implicitWidth : 0) + root.sepGap : root.sz(10)
                        implicitHeight: gapSep.implicitHeight
                        Layout.alignment: Qt.AlignVCenter
                        BarText { id: gapSep; x: root.sepGap / 2; visible: parent.kind === 2; text: root.sep; color: root.dimColor }
                    }
                }

                BarButton { id: cpuBtn; minChars: 7; Layout.row: 0; Layout.column: root.col("cpu"); visible: Settings.bar("cpu"); text: "CPU:" + root.cpu + "%"; onClicked: bar.popupAt("cpu", null, cpuBtn) }
                BarButton { id: gpuBtn; minChars: 7; Layout.row: 0; Layout.column: root.col("gpu"); visible: Settings.bar("gpu") && root.gpuInfo !== null; text: "GPU:" + root.gpu + "%"; onClicked: bar.popupAt("gpu", null, gpuBtn) }
                BarButton { id: ramBtn; minChars: 9; Layout.row: 0; Layout.column: root.col("ram"); visible: Settings.bar("ram"); text: "RAM:" + root.ramUsedGb.toFixed(1) + "G"; onClicked: bar.popupAt("ram", null, ramBtn) }
                // сеть: видно только когда её нет
                BarText {
                    Layout.row: 0; Layout.column: 0
                    visible: !root.netUp && root.netChecked
                    text: "OFFLINE"
                    color: root.warnColor
                }
                Sep { Layout.row: 0; Layout.column: 1; visible: !root.netUp && root.netChecked }

                // раскладка: при смене старая уезжает вверх, новая въезжает снизу из шума. Клик: следующая
                Item {
                    id: kbBox
                    HoverHandler { id: kbBox_hv }
                    opacity: kbBox_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("layout")
                    visible: Settings.bar("layout")
                    // ширина с запасом под плашку (3 px с каждой стороны текста), не прыгает от «шума»
                    implicitWidth: kbZero.implicitWidth + 8
                    // запас под плашку (по 4 px) не считаем промежутком — иначе вокруг раскладки дыры шире, чем у соседей
                    Layout.leftMargin: -4; Layout.rightMargin: -4
                    implicitHeight: root.barHeight
                    clip: true
                    BarText { id: kbZero; visible: false; text: "WW" }
                    property string shown: root.layout
                    property string prev: ""
                    property real t: 1            // 0..1 прогресс смены
                    readonly property real dy: 0   // без въезда снизу: смена на месте, сквозь шум, под плашкой
                    // первая раскладка (при старте была пустой) — просто запоминается, без анимации
                    onShownChanged: { if (prev !== "") { kbAnim.restart(); plateAnim.restart(); } else prev = shown; }

                    // белая плашка: заезжает слева, держится, уезжает вправо
                    property real plateL: 0       // левый край 0..1
                    property real plateR: 0       // правый край 0..1
                    SequentialAnimation {
                        id: plateAnim
                        ScriptAction { script: { kbBox.plateL = 0; kbBox.plateR = 0; } }
                        NumberAnimation { target: kbBox; property: "plateR"; to: 1; duration: 200; easing.type: Easing.OutCubic }
                        PauseAnimation { duration: 550 }
                        NumberAnimation { target: kbBox; property: "plateL"; to: 1; duration: 220; easing.type: Easing.InCubic }
                        ScriptAction { script: { kbBox.plateL = 0; kbBox.plateR = 0; } }
                    }
                    Component.onCompleted: prev = shown
                    NumberAnimation {
                        id: kbAnim
                        target: kbBox; property: "t"; from: 0; to: 1; duration: 320; easing.type: Easing.OutCubic
                        onFinished: kbBox.prev = kbBox.shown
                    }
                    BarText {   // старая раскладка уезжает вверх
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: (parent.height - height) / 2 - kbBox.t * kbBox.dy
                        text: kbBox.prev
                        opacity: kbAnim.running && kbBox.t < 0.3 ? 1 : 0   // старая — пока её не накроет плашка
                        color: root.dimColor
                    }
                    BarText {   // новая въезжает снизу
                        id: kbText
                        x: Math.round((parent.width - implicitWidth) / 2)
                        y: Math.round((parent.height - height) / 2)
                        text: root.scramble(kbBox.shown, kbBox.t)
                    }
                    Rectangle {
                        // плашка ровно вокруг текста: 3 px со всех сторон, по целым пикселям
                        readonly property real x0: Math.round(kbText.x) - 3
                        readonly property real w0: Math.round(kbText.width) + 6
                        x: x0 + Math.round(kbBox.plateL * w0)
                        width: Math.round((kbBox.plateR - kbBox.plateL) * w0)
                        y: Math.round((parent.height - kbText.height) / 2) - 3
                        height: Math.round(kbText.height) + 6
                        color: root.fgColor
                        clip: true
                        visible: width > 0
                        BarText {   // тот же текст чёрным, ровно на месте белого
                            x: kbText.x - parent.x
                            y: kbText.y - parent.y
                            text: kbText.text
                            color: "#000000"
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.mainKb) Quickshell.execDetached(["hyprctl", "switchxkblayout", root.mainKb, "next"])
                    }
                }

                // сеть: ЛКМ меню, ПКМ Wi-Fi вкл/выкл. Значок — провод, сила сигнала Wi-Fi или «нет сети» (серый)
                Item {
                    id: netBtn
                    HoverHandler { id: netBtn_hv }
                    opacity: netBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("net")
                    visible: Settings.bar("net")
                    implicitWidth: root.sz(14)
                    implicitHeight: root.barHeight - 6
                    Glyph {
                        readonly property var m: root.netMain
                        readonly property int sig: root.wifiCur ? root.wifiCur.signal : 0
                        readonly property int cp: m && m.type === "ethernet" ? 0xF0200
                            : m ? (sig > 75 ? 0xF0928 : sig > 50 ? 0xF0925 : sig > 25 ? 0xF0922 : 0xF091F)
                            : root.wifiDev && !root.wifiRadio ? 0xF05AA : 0xF092E
                        anchors.centerIn: parent
                        font.pixelSize: root.sz(14)
                        text: String.fromCodePoint(cp)
                        color: !m ? root.dimColor : netMouse.containsMouse ? Theme.ink("#ffffff") : root.fgColor
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                    MouseArea {
                        id: netMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) { if (root.wifiDev) root.wifiToggle(); }
                            else bar.popupAt("net", null, netBtn);
                        }
                    }
                }

                // bluetooth: ЛКМ меню, ПКМ вкл/выкл. Серый = выключен, белый «connected» = есть подключение,
                // пульсирует во время поиска
                Item {
                    id: btBtn
                    HoverHandler { id: btBtn_hv }
                    opacity: btBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("bluetooth")
                    visible: root.btAdapter !== null && Settings.bar("bluetooth")
                    // ширина постоянная: значки «вкл/выкл/подключено» разной ширины — бар не должен сдвигаться
                    implicitWidth: root.sz(12)
                    implicitHeight: root.barHeight - 6
                    property real pulse: 1
                    SequentialAnimation on pulse {
                        running: root.btAdapter !== null && root.btAdapter.discovering
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) btBtn.pulse = 1
                        NumberAnimation { to: 0.3; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                    }
                    Glyph {
                        id: btGlyph
                        // у значков вкл/выкл/подключено разная ширина рисунка при одной ширине символа:
                        // центрируем по самому рисунку, иначе значок прыгает при переключении
                        readonly property int cp: !root.btOn ? 0xF00B2 : root.btConnected.length ? 0xF00B1 : 0xF00AF
                        readonly property real inkW: (cp === 0xF00B2 ? 11 : cp === 0xF00B1 ? 12 : 9) * root.fontSize / 12
                        fat: true
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.round((parent.width - inkW) / 2)
                        font.pixelSize: root.sz(14)
                        opacity: btBtn.pulse
                        text: String.fromCodePoint(cp)
                        color: !root.btOn ? root.dimColor
                             : (btMouse.containsMouse || root.btConnected.length) ? Theme.ink("#ffffff") : root.fgColor
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                    MouseArea {
                        id: btMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) root.btToggle();
                            else bar.popupAt("bluetooth", null, btBtn);
                        }
                    }
                }

                // микрофон: ЛКМ mute, ПКМ меню звука, колесо громкость микрофона
                // выключен — красный перечёркнутый микрофон (цвет меняется плавно)
                Item {
                    id: micBtn
                    HoverHandler { id: micBtn_hv }
                    opacity: micBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("mic")
                    visible: Settings.bar("mic")
                    implicitWidth: micRing.width + micMeter.width + micLine.width + (micLine.width > 0 ? 4 : 0)
                    implicitHeight: root.barHeight - 6
                    // уровень микрофона одной линией: только пока микрофон пишет кто-то ещё
                    readonly property bool live: root.priv.mic.length > 0 && !root.micMuted && Settings.fx("micLine") !== false
                    property real lvl: 0
                    property real hold: 0
                    PwNodePeakMonitor { id: barMicPeak; node: root.source; enabled: micBtn.live }
                    Timer {
                        interval: 16; repeat: true; running: barMicPeak.enabled
                        // сглаживание: быстрый, но не мгновенный подъём и медленный спад; пик держится и плавно сползает
                        property real tgt: 0
                        property real holdT: 0
                        onTriggered: {
                            const p = barMicPeak.peak || 0;
                            const v = p > 0.001 ? Math.max(0, Math.min(1, (20 * Math.log10(p) + 60) / 60)) : 0;
                            tgt = Math.max(v, tgt * 0.9);
                            micBtn.lvl += (tgt - micBtn.lvl) * (tgt > micBtn.lvl ? 0.22 : 0.08);
                            if (micBtn.lvl >= micBtn.hold) { micBtn.hold = micBtn.lvl; holdT = 40; }
                            else if (holdT > 0) holdT--;
                            else micBtn.hold = Math.max(micBtn.lvl, micBtn.hold - 0.004);
                        }
                        onRunningChanged: if (!running) { micBtn.lvl = 0; micBtn.hold = 0 }
                    }

                    Item { id: micRing; width: root.sz(14); height: root.barHeight - 6; anchors.verticalCenter: parent.verticalCenter }
                    Glyph {
                        id: micGlyph
                        anchors.centerIn: micRing
                        fat: true
                        font.pixelSize: root.sz(14)
                        text: String.fromCodePoint(root.micMuted ? 0xF036D : 0xF036C)
                        color: bar.keepCol(root.micMuted ? root.warnColor : micMouse.containsMouse ? Theme.ink("#ffffff") : root.fgColor, micGlyph)
                    }
                    PopMeter {
                        id: micMeter
                        anchors.left: micRing.right
                        anchors.leftMargin: open ? 6 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        value: root.source && root.source.audio ? root.source.audio.volume : 0
                    }
                    Item {
                        id: micLine
                        anchors.left: micMeter.right
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: micBtn.live ? 28 : 0
                        height: 8
                        clip: true
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 28; height: 1; color: root.dimColor }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28 * micBtn.lvl; height: 2
                            color: micBtn.lvl > 0.92 ? root.warnColor : Theme.ink("#ffffff")
                        }
                        Rectangle {
                            visible: micBtn.hold > 0.02
                            x: Math.min(27, 28 * micBtn.hold); anchors.verticalCenter: parent.verticalCenter
                            width: 1; height: 6; color: root.fgColor
                        }
                    }
                    MouseArea {
                        id: micMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) root.toggleMute(root.source);
                            else bar.popupAt("audio", null, micBtn);
                        }
                        onWheel: wheel => root.setVol(root.source, root.source.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                    }
                }

                // громкость: ЛКМ mute, ПКМ меню звука, колесо громкость (как у микрофона)
                // анимации: выезжающая шкала, докручивающееся число, "шум" при MUTE
                Item {
                    id: volText
                    // у значка микрофона поля в 14-px клетке — на глаз зазор до «Vol» выходил шире соседних
                    Layout.leftMargin: -2
                    HoverHandler { id: volText_hv }
                    opacity: volText_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("volume")
                    visible: Settings.bar("volume")
                    implicitWidth: volRow.implicitWidth
                    implicitHeight: volRow.implicitHeight

                    property real shownVol: root.volume
                    Behavior on shownVol { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    property real p: 1
                    NumberAnimation { id: volScramble; target: volText; property: "p"; from: 0; to: 1; duration: 300 }
                    Connections {
                        target: root
                        function onMutedChanged() { if (root.audioArmed) volScramble.restart(); }
                    }

                    Row {
                        id: volRow
                        BarText {
                            text: "Vol:"
                            color: root.muted ? root.warnColor : root.fgColor
                            Behavior on color { ColorAnimation { duration: 250 } }
                        }
                        PopMeter {
                            id: volMeter
                            anchors.verticalCenter: parent.verticalCenter
                            value: root.volume / 100
                            rightPad: open ? 6 : 0
                        }
                        // число без запаса пробелами: ширина меняется плавно (целыми пикселями), бар не прыгает рывком
                        Item {
                            id: volNumBox
                            property real w: volNum.implicitWidth
                            Behavior on w { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            width: Math.round(w)
                            height: volNum.implicitHeight
                            clip: true
                            BarText {
                                id: volNum
                                text: root.scramble(root.muted ? "MUTE" : Math.round(volText.shownVol) + "%", volText.p)
                                color: root.muted ? root.warnColor : root.fgColor
                                Behavior on color { ColorAnimation { duration: 250 } }
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) root.toggleMute(root.sink);
                            else bar.popupAt("audio", null, volText);
                        }
                        onWheel: wheel => root.setVol(root.sink, root.sink.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                    }
                }
                // место под cava (сама она рисуется поверх, см. cavaBox)
                Item {
                    id: cavaSlot
                    Layout.row: 0; Layout.column: root.col("cava")
                    visible: Settings.bar("cava") && !root.cavaCenter
                    // справа от громкости; рамки-скобки под кавой больше нет — и запаса под неё тоже
                    readonly property int padL: 3   // у «%» нет поля справа — иначе кава липнет к числу
                    readonly property int padR: 0
                    implicitWidth: cavaBox.width + padL + padR
                    implicitHeight: root.barHeight
                }

                // трей: ЛКМ открыть приложение, ПКМ ASCII-меню, СКМ вторичное действие.
                // Закреплённые значки видны всегда, остальные спрятаны в ящик: клик по [+N] выдвигает их,
                // значки появляются по очереди; ящик сам задвигается через 4 с, если мышь ушла с трея.
                Item {
                    id: trayBox
                    HoverHandler { id: trayBox_hv }
                    opacity: trayBox_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("tray")
                    readonly property var all: SystemTray.items.values
                    function pinned(it) { const id = (it.id || "").toLowerCase(); return root.trayPinned.some(k => id.includes(k.toLowerCase())); }
                    readonly property var pinnedItems: all.filter(it => pinned(it))
                    readonly property var hiddenItems: all.filter(it => !pinned(it))
                    property bool open: false
                    property real openP: open ? 1 : 0
                    Behavior on openP { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    implicitWidth: trayRow.implicitWidth
                    implicitHeight: root.pic
                    visible: all.length > 0 && Settings.bar("tray")

                    HoverHandler { id: trayHover }
                    Timer {
                        interval: 4000
                        running: trayBox.open && !trayHover.hovered && !bar.trayOpen
                        onTriggered: trayBox.open = false
                    }

                    component TrayIcon: MouseArea {
                        id: trayItem
                        required property var modelData
                        implicitWidth: root.pic
                        implicitHeight: root.pic
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton && !modelData.onlyMenu) modelData.activate();
                            else if (mouse.button === Qt.MiddleButton) modelData.secondaryActivate();
                            else if (modelData.hasMenu) bar.popupAt("tray", modelData, trayItem);
                        }
                        // иконка по имени ищется в теме иконок; нет её там (на системе без KDE/GNOME тема — голый
                        // hicolor) — пробуем похожие имена и id приложения, потом значок из шрифта вместо
                        // чёрно-розовой клетки. Картинки от приложения (qspixmap) и имена со своим ?path= — как есть.
                        readonly property string src: {
                            const ic = String(modelData.icon || "");
                            const m = /^image:\/\/icon\/([^?]+)$/.exec(ic);
                            if (!m) return ic;
                            const name = decodeURIComponent(m[1]);
                            const id = String(modelData.id || "").toLowerCase();
                            const cands = [name, name.replace(/-symbolic$/, ""),
                                           name.replace(/-(attention|panel|tray|status|notification)(-symbolic)?$/, ""),
                                           id, id.replace(/_status_icon_\d+$/, "")];
                            for (const c of cands) {
                                if (!c) continue;
                                const p = Quickshell.iconPath(c, true);
                                if (p) return p;
                            }
                            return "";
                        }
                        // symbolic-иконки темы (Breeze: классы ColorScheme-Text / -Accent — кружок «непрочитано» и т.п.)
                        // Qt красит палитрой, прочитанной при запуске, и после смены обоев (matugen) цвета были старые.
                        // Перекрашиваем SVG сами по текущей палитре KDE и кладём копию в кэш
                        readonly property string iconName: (m => m ? decodeURIComponent(m[1]) : "")(/^image:\/\/icon\/([^?]+-symbolic)$/.exec(src))
                        readonly property string recolorKey: iconName && root.kdeAccent && root.kdeText
                            ? iconName + "|" + root.kdeAccent + "|" + root.kdeText + "|" + root.kdeIcons : ""
                        property string recolored: ""
                        Component.onCompleted: if (recolorKey) recolorNow()   // начальное значение сигнал не шлёт
                        // палитра при смене темы меняется дважды подряд (matugen ставит BreezeDark, потом свою) — ждём
                        onRecolorKeyChanged: { if (!recolorKey) recolored = ""; recolorWait.restart(); }
                        Timer {
                            id: recolorWait
                            interval: 700
                            onTriggered: if (recolorProc.running) restart(); else trayItem.recolorNow()
                        }
                        function recolorNow() {
                            if (!recolorKey) return;
                            recolorProc.out = root.trayCacheDir + "/" + iconName + "-" + root.kdeAccent.slice(1) + "-" + root.kdeText.slice(1) + ".svg";
                            recolorProc.command = ["python3", "-c", root.trayRecolorPy, iconName, recolorProc.out, root.kdeText, root.kdeAccent, root.kdeIcons];
                            recolorProc.running = true;
                        }
                        Process {
                            id: recolorProc
                            property string out: ""
                            onExited: code => { if (code === 0 && trayItem.recolorKey) trayItem.recolored = "file://" + out; }
                        }
                        IconImage {
                            id: trayIcon
                            anchors.fill: parent
                            visible: trayItem.src !== ""
                            source: trayItem.recolored || trayItem.src
                            layer.enabled: Theme.fxActive
                            layer.effect: ThemeKeep { src: trayIcon; screenW: bar.width }
                        }
                        Glyph {
                            anchors.centerIn: parent
                            visible: trayItem.src === ""
                            text: root.appGlyph(String(trayItem.modelData.id || "").toLowerCase())
                            color: trayItem.containsMouse ? Theme.ink("#ffffff") : root.fgColor
                        }
                    }

                    // промежутки по 6 px — внутри элементов (spacing 0): иначе зазор у ящика появляется рывком
                    Row {
                        id: trayRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0

                        // кнопка ящика: [+N] / [-]
                        BarText {
                            id: trayToggle
                            visible: trayBox.hiddenItems.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            property real p: 1
                            NumberAnimation { id: toggleFx; target: trayToggle; property: "p"; from: 0; to: 1; duration: 260 }
                            text: root.scramble(trayBox.open ? "[-]" : "[+" + trayBox.hiddenItems.length + "]", p)
                            // ширина как у «[+N]»: при смене на «[-]» бар не прыгает на символ
                            BarText { id: toggleProbe; visible: false; text: "[+" + trayBox.hiddenItems.length + "]" }
                            width: toggleProbe.implicitWidth
                            horizontalAlignment: Text.AlignHCenter
                            color: toggleMa.containsMouse ? root.fgColor : root.dimColor
                            MouseArea {
                                id: toggleMa
                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { trayBox.open = !trayBox.open; toggleFx.restart(); }
                            }
                        }

                        // ящик: ширина выезжает, значки появляются по очереди справа налево
                        Item {
                            id: drawer
                            visible: width > 0.5
                            // целые пиксели: дробная ширина двигала весь бар левее трея на полпикселя каждый кадр
                            width: Math.round((drawerRow.implicitWidth + root.sz(6)) * trayBox.openP)
                            height: root.pic
                            clip: true
                            Row {
                                id: drawerRow
                                anchors.right: parent.right
                                spacing: root.sz(6)
                                Repeater {
                                    model: ScriptModel { values: trayBox.hiddenItems }
                                    TrayIcon {
                                        id: hidIcon
                                        required property int index
                                        readonly property real p: {
                                            const n = trayBox.hiddenItems.length;
                                            const k = n - 1 - index;   // ближние к закреплённым — первыми
                                            return Math.max(0, Math.min(1, trayBox.openP * (n + 2) - k - 1));
                                        }
                                        opacity: p
                                        scale: 0.5 + 0.5 * p
                                    }
                                }
                            }
                        }

                        Repeater {
                            model: ScriptModel { values: trayBox.pinnedItems }
                            Item {
                                required property var modelData
                                required property int index
                                readonly property int lead: index > 0 || trayToggle.visible ? root.sz(6) : 0
                                width: lead + root.pic; height: root.pic
                                TrayIcon { x: parent.lead; modelData: parent.modelData }
                            }
                        }
                    }
                }

                // погода: клик открывает прогноз
                Item {
                    id: weatherBtn
                    HoverHandler { id: weatherBtn_hv }
                    opacity: weatherBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("weather")
                    visible: Settings.bar("weather")
                    implicitWidth: weatherRow.implicitWidth
                    implicitHeight: weatherRow.implicitHeight
                    // мини-анимация погоды вдоль всей секции: погода, дата и время (bar/WeatherBarFx.qml)
                    WeatherBarFx {
                        x: -16
                        width: Math.max(0, clockBtn.x + clockBtn.width - weatherBtn.x + 32)
                        height: root.barHeight
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!root.wData && Settings.fx("weatherBar") !== false
                        gain: Settings.fx("weatherBarGain")
                        code: root.wFxCode >= 0 ? root.wFxCode : (root.wData ? root.wData.current.weather_code : 0)
                        day: root.wFxCode >= 0 ? root.wFxDay : (root.wData ? !!root.wData.current.is_day : true)
                        wind: root.wData ? root.wData.current.wind_speed_10m : 0
                        fg: root.fgColor
                        glyphX: 16 + weatherGlyphItem.x + weatherGlyphItem.width / 2
                    }
                    RowLayout {
                        id: weatherRow
                        anchors.fill: parent
                        spacing: root.sz(6)
                        Glyph { id: weatherGlyphItem; text: root.weatherGlyph; visible: text !== ""; font.pixelSize: Math.round(root.iconSize * 0.87) }
                        BarText { text: root.weatherText }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.popupAt("weather", null, weatherBtn)
                    }
                }

                // дата и время: клик открывает календарь
                Item {
                    id: clockBtn
                    HoverHandler { id: clockBtn_hv }
                    opacity: clockBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("clock")
                    visible: Settings.bar("clock")
                    implicitWidth: clockRow.implicitWidth
                    implicitHeight: clockRow.implicitHeight
                    RowLayout {
                        id: clockRow
                        anchors.fill: parent
                        spacing: 0   // отступы — у самих частей: с отрицательным отступом notifBox ширина прыгала на последнем кадре
                        BarText { text: root.en.toString(clock.date, "ddd MMM dd yyyy") }
                        Row {   // HH:mm, каждая цифра перещёлкивается отдельно
                            Layout.leftMargin: root.sz(14)
                            readonly property string hm: Qt.formatTime(clock.date, "HH:mm")
                            Repeater { model: 5; FlipDigit { required property int index; ch: parent.hm[index] || ""; color: root.fgColor; fontFamily: root.fontName; fontSize: root.fontSize } }
                        }
                        // уведомления: [N] или [z] при «не беспокоить»
                        // ширина фиксирована по обычному тексту той же длины: анимация не двигает бар
                        BarText {
                            id: notifProbe
                            visible: false
                            text: root.notifDnd ? "zzzz" + (root.notifCount > 0 ? " " + root.notifCount : "")
                                                : "[" + root.notifCount + "]"
                        }
                        // контейнер плавно меняет ширину: бар съезжает влево, когда индикатор появляется,
                        // и возвращается, когда пропадает. Отступ (14) входит в ширину.
                        Item {
                            id: notifBox
                            readonly property bool on: root.notifDnd || root.notifCount > 0
                            property real w: on ? root.sz(14) + Math.ceil(notifProbe.implicitWidth) + 1 : 0
                            Behavior on w { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
                            // пока место схлопывается, в нём прежняя надпись, а не «[0]»
                            readonly property var live: !on ? null : { dnd: root.notifDnd, n: root.notifCount,
                                pre: root.notifDnd ? root.dndText : root.scramble("[", root.notifP) }
                            property var held: ({ dnd: false, n: 0, pre: "" })
                            onLiveChanged: if (live) held = live
                            Layout.preferredWidth: w
                            Layout.minimumWidth: w
                            Layout.maximumWidth: w
                            Layout.fillHeight: true
                            clip: true
                            Row {
                                x: root.sz(14)
                                anchors.verticalCenter: parent.verticalCenter
                                opacity: Math.min(1, notifBox.w / 30)
                                BarText { textFormat: Text.StyledText; text: notifBox.held.pre }
                                Item { width: notifBox.held.dnd ? notifProbe.implicitWidth / notifProbe.text.length : 0; height: 1 }   // пробел после zzzz
                                FlipNum {
                                    font: notifProbe.font
                                    color: notifBox.held.dnd ? root.dimColor : root.fgColor
                                    text: notifBox.held.n > 0 ? String(notifBox.held.n) : ""
                                }
                                BarText { visible: !notifBox.held.dnd; text: root.scramble("]", root.notifP) }
                            }
                        }
                    }
                    // ЛКМ — календарь, ПКМ — центр уведомлений
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                Quickshell.execDetached(["qs", "ipc", "call", "notifs", "toggleCenter"]);
                            else bar.popupAt("calendar", null, clockBtn);
                        }
                    }
                }

                // колокольчик уведомлений: клик — центр уведомлений.
                // вид и анимации значка — BellIcon.qml
                Item {
                    id: bellBtn
                    HoverHandler { id: bellBtn_hv }
                    opacity: bellBtn_hv.hovered ? 1 : root.restOp
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Layout.row: 0; Layout.column: root.col("bell")
                    Layout.leftMargin: 4   // у колокольчика широкое поле слева в шрифте — иначе дыра после часов
                    visible: Settings.bar("bell")
                    Layout.alignment: Qt.AlignVCenter
                    // место под цифру появляется вместе с ней
                    implicitWidth: bellIcon.implicitWidth + Math.max(0, unreadNum.implicitWidth - 1)
                    implicitHeight: bellIcon.implicitHeight
                    BellIcon {
                        id: bellIcon
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        dnd: root.notifDnd; count: root.notifCount
                        onColor: root.fgColor; offColor: root.dimColor
                        fontFamily: root.iconFont; size: root.iconSize
                    }
                    // непрочитанные: маленькая цифра сверху справа
                    FlipNum {
                        id: unreadNum
                        x: bellIcon.implicitWidth - root.sz(3)
                        y: root.fontSize === 12 ? -3 : 0   // крупный значок почти во всю высоту бара — выше некуда
                        text: root.notifUnread > 99 ? "99+" : root.notifUnread > 0 ? String(root.notifUnread) : ""
                        font.family: root.fontName; font.bold: true; font.hintingPreference: Font.PreferFullHinting
                        font.pixelSize: root.fontSize === 12 ? 11 : Math.max(12, 2 * Math.round(root.fontSize * 0.4))   // чётный: Terminus чёткий
                        color: root.notifDnd ? root.dimColor : root.fgColor
                    }
                    // новое уведомление — колокольчик качается
                    property int lastCount: root.notifCount
                    Connections {
                        target: root
                        function onNotifCountChanged() {
                            if (root.notifCount > bellBtn.lastCount && !root.notifDnd) bellIcon.ring(1);
                            bellBtn.lastCount = root.notifCount;
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "notifs", "toggleCenter"])
                    }
                }
            }
        }
    }

    // тема: qs ipc call theme light|dark|auto|toggle
    IpcHandler {
        target: "theme"
        function light(): void { Theme.setMode("light"); }
        function dark(): void { Theme.setMode("dark"); }
        function auto(): void { Theme.setMode("auto"); }
        function wallpaper(): void { Theme.setMode("wallpaper"); }
        function toggle(): void { Theme.toggle(); }
        function cycle(): void { Theme.cycle(); }
        function state(): string { return Theme.mode + " light=" + Theme.light + " hour=" + Theme.hour.toFixed(2)
            + " opacity=" + (Theme.autoOpacity ? "auto" : "manual") + " autoBar=" + Theme.autoBar.toFixed(2)
            + Object.keys(Theme.spots).map(k => " " + k + "=" + Theme.spots[k].auto.toFixed(2)).join("")
            + " barA=" + Theme.bgBar(0.6).a.toFixed(2) + " barTint=" + Theme.barTintRgb + " winTint=" + Theme.winTintRgb; }
    }

    // ================= окно текста песни =================
    // открыть: СКМ по плееру в баре или пункт lyrics в его меню. Клик по заголовку — закрыть.
    PanelWindow {
        id: lyricsWin
        screen: Quickshell.screens[0]
        anchors.top: true
        margins.top: root.barHeight + root.popupGap
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "qs-bar"
        color: "transparent"
        // фон — как у бара, но плотность — по тому, что под самим окном (common/SpotDens.qml)
        SpotDens {
            id: lyricsSpot
            key: "lyrics"; kind: "bar"; screen: lyricsWin.screen
            on: root.lyricsOpen
            rect: [lyrPush.lx, lyrPush.top + lyrPush.target, lyricsWin.implicitWidth, lyricsWin.visRows * lyricsWin.rowH + 3 * lyricsWin.lh]
        }
        readonly property color bgColor: Theme.bgBar(0.6, lyricsSpot)
        Component { id: lyricsFx; ThemeFx { bgKind: "bar"; spot: lyricsSpot; itemX: (lyricsWin.screen.width - lyricsWin.width) / 2; screenW: lyricsWin.screen.width } }
        Binding { target: lyricsWin.contentItem.layer; property: "effect"; value: lyricsFx }
        Binding { target: lyricsWin.contentItem.layer; property: "enabled"; value: Theme.fxActive && lyricsWin.visible }
        property bool mapped: false
        visible: mapped
        implicitWidth: 720   // строки до ~85 символов
        // окно сразу под максимальный размер (при листании рамка растёт внутри него, без ресайза поверхности);
        // клики ниже нарисованной рамки проходят насквозь
        implicitHeight: maxRows * rowHTr + 3 * lh + lyrPush.room   // всегда под максимум: без ресайза поверхности
        // уведомление или меню бара над окном — окно плавно съезжает под них
        PushDown {
            id: lyrPush
            window: lyricsWin
            readonly property real lx: (lyricsWin.screen.width - lyricsWin.implicitWidth) / 2
            readonly property real top: root.barHeight + root.popupGap
            target: Math.max(root.pushBelow(root.notifArea, lx, lyricsWin.implicitWidth, top),
                             root.menuAreas.reduce((v, a) => Math.max(v, root.pushBelow(a, lx, lyricsWin.implicitWidth, top)), 0))
        }
        mask: Region { y: Math.round(lyrPush.value); width: lyricsWin.implicitWidth; height: lyricsWin.drawH }
        // текст висит рядом с работой, поэтому клавиатуру берёт только под мышью: навёл — Esc закрывает
        WlrLayershell.keyboardFocus: lyrHover.hovered && root.lyricsOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        HoverHandler { id: lyrHover }
        Item { focus: true; Keys.onEscapePressed: root.lyricsOpen = false }
        onVisibleChanged: publishDelay.restart()
        onDrawHChanged: publishDelay.restart()
        Connections { target: lyrPush; function onTargetChanged() { publishDelay.restart(); } }

        BarText { id: lprobe; visible: false; font.pixelSize: 16; text: "M".repeat(50) }
        readonly property real cw: lprobe.implicitWidth / 50
        readonly property int lh: lprobe.implicitHeight + 8
        readonly property int visRows: 7
        readonly property int maxRows: 12
        // шум — только когда приходит текст нового трека (и перевод): волна сверху вниз от текущей строки
        property real reveal: 1
        property real trReveal: 1
        NumberAnimation { id: revealAnim; target: lyricsWin; property: "reveal"; from: 0; to: 1; duration: 700; easing.type: Easing.OutCubic }
        NumberAnimation { id: trRevealAnim; target: lyricsWin; property: "trReveal"; from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }
        Connections {
            target: root
            function onLyricsChanged() { lyricsWin.staticRow = 0; if (root.lyrics.length) revealAnim.restart(); }   // новый трек — с начала
            function onLyricsTrChanged() { if (root.lyricsTr.length) trRevealAnim.restart(); }
        }
        // подсветка строки под курсором: plate | brackets | underline | cursor (ipc: lyricsHover)
        property string hoverStyle: "brackets"
        property int hoverPreview: -1   // для скриншотов: подсветить строку без мыши
        // листание колесом: окно растёт, текст едет за колесом; 4 с без прокрутки — назад к текущей строке
        property bool browsing: false
        property real browseRow: 0
        // текст без таймингов: после листания остаётся там, где остановились (окно только сворачивается)
        property real staticRow: 0
        Timer { id: browseTimer; interval: 4000; onTriggered: {
            lyricsWin.staticRow = Math.max(0, Math.min(Math.max(0, lyricsWin.lines.length - lyricsWin.visRows), lyricsWin.browseRow));
            lyricsWin.browsing = false;
        } }
        property real shownRows: browsing ? maxRows : visRows
        Behavior on shownRows { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        // высота нарисованного: строки текста + строка заголовка + строка подписей + поля
        readonly property real drawH: shownRows * rowH + 3 * lh
        function browseBy(d) {
            if (!browsing) { browseRow = Math.round(scrollRow); browsing = true; }
            browseRow = Math.max(0, Math.min(Math.max(0, lines.length - maxRows), browseRow + d));
            browseTimer.restart();
        }
        // с переводом строка выше: под оригиналом — перевод мелким шрифтом
        readonly property bool trOn: root.lyricsTrState === "ok"
        BarText { id: lprobeTr; visible: false; font.pixelSize: 12; text: "M" }
        // иероглифы/кана рисуются запасным шрифтом и выше Terminus — место под строку берём по самому высокому
        BarText { id: lprobeCjk; visible: false; font.pixelSize: 16; text: "繋あ한" }
        readonly property int textH: Math.max(lprobe.implicitHeight, lprobeCjk.implicitHeight)
        readonly property int rowHTr: textH + 6 + lprobeTr.implicitHeight + 2
        // высота строки плавно растёт при включении перевода; прокрутка считается в строках,
        // поэтому текущая строка остаётся на месте, а текст просто раздвигается
        property real rowH: trOn ? rowHTr : lh
        Behavior on rowH { NumberAnimation { duration: 300; easing.type: Easing.InOutCubic } }
        readonly property int maxChars: Math.floor((implicitWidth - 4 * cw) / cw)

        // открытие: рамка прорисовывается, строки проявляются; закрытие — назад
        property real openP: 0
        NumberAnimation { id: lOpen; target: lyricsWin; property: "openP"; to: 1; duration: 500; easing.type: Easing.OutCubic }
        SequentialAnimation {
            id: lClose
            NumberAnimation { target: lyricsWin; property: "openP"; to: 0; duration: 280; easing.type: Easing.InQuad }
            ScriptAction { script: if (!root.lyricsOpen) lyricsWin.mapped = false }
        }
        Connections {
            target: root
            function onLyricsOpenChanged() {
                if (root.lyricsOpen) { lClose.stop(); lyricsWin.mapped = true; lOpen.restart(); }
                else { lOpen.stop(); lClose.restart(); }
            }
        }

        // строки для показа
        readonly property var lines: {
            if (root.lyricsState === "loading") return [{ s: "loading..." }];
            if (root.lyricsState === "none" || !root.lyrics.length) return [{ s: root.hasTrack ? "no lyrics found" : "nothing is playing" }];
            return root.lyrics.map(l => ({ s: l.s === "" ? "*" : l.s }));
        }
        readonly property int cur: root.lyricsState === "ok" ? root.lyricIdx : -1
        readonly property var curMarks: cur >= 0 ? root.lineMarks(cur) : []

        // позиция плеера приходит раз в 250 мс; между опросами досчитываем время сами, чтобы заливка шла плавно
        property real smoothPos: 0
        property real seenPos: -1
        property real seenAt: 0
        FrameAnimation {
            running: lyricsWin.visible && root.player !== null
            onTriggered: {
                const p = root.player, now = Date.now();
                if (p.position !== lyricsWin.seenPos) { lyricsWin.seenPos = p.position; lyricsWin.seenAt = now; }
                const est = lyricsWin.seenPos + (p.isPlaying ? (now - lyricsWin.seenAt) / 1000 : 0);
                // не убегаем дальше 0.4 с от последнего известного значения
                lyricsWin.smoothPos = Math.min(est, lyricsWin.seenPos + 0.4) + root.lyricsOffset;
            }
        }
        // прокрутка: текущая строка по центру (для текста без таймингов — сверху)
        property real scrollRow: browsing ? browseRow
            : root.lyricsState !== "ok" ? staticRow          // без таймингов — где оставили
            : (Math.max(0, cur) - Math.floor(visRows / 2))   // с таймингами — текущая строка по центру
        Behavior on scrollRow { NumberAnimation { duration: Fx.scrollMs; easing.type: Fx.scrollEasing } }
        readonly property real scrollY: scrollRow * rowH

        Rectangle {
            x: frame.x0 - 0.5
            y: frame.y0 - 0.5
            width: parent.width - 2 * x
            height: (lyricsWin.drawH - 2 * y) * Math.min(1, lyricsWin.openP * 1.4)
            color: lyricsWin.bgColor
            radius: Theme.radiusFor(width, height)    // скругление как у окон Hyprland
        }

        Item {
            id: viewport
            x: 2 * lyricsWin.cw
            y: lyricsWin.lh
            width: parent.width - 4 * lyricsWin.cw
            height: lyricsWin.shownRows * lyricsWin.rowH
            clip: true
            Repeater {
                model: lyricsWin.lines.length
                Item {
                    id: lline
                    required property int index
                    readonly property string txt: {
                        const t = (lyricsWin.lines[index] || { s: "" }).s;
                        return t.length > lyricsWin.maxChars ? t.slice(0, lyricsWin.maxChars - 3) + "..." : t;
                    }
                    readonly property bool active: index === lyricsWin.cur
                    readonly property real dist: Math.abs(index - Math.max(0, lyricsWin.cur))
                    width: viewport.width
                    height: lyricsWin.rowH
                    y: index * lyricsWin.rowH - lyricsWin.scrollY
                    visible: y > -height && y < viewport.height
                    // смена строки — без шума: только черта прогресса заезжает слева направо
                    property real plate: active ? 1 : 0
                    NumberAnimation { id: plateAnim; target: lline; property: "plate"; from: 0; to: 1; duration: 380; easing.type: Easing.OutCubic }
                    onActiveChanged: if (active) plateAnim.restart();
                    // шум: при открытии окна и при новом треке — волной от текущей строки
                    // задержка волны ограничена (не дальше maxRows), иначе далёкие строки так и остаются в шуме
                    readonly property real waveDist: Math.min(lline.dist, lyricsWin.maxRows) * 0.15
                    readonly property real revealP: Math.max(0, Math.min(lyricsWin.openP, lyricsWin.reveal) * 3 - lline.waveDist)
                    readonly property string shownTxt: root.scramble(lline.txt, revealP)
                    // наведение: 0..1 с плавным входом/выходом
                    readonly property bool hov: (lineMouse.containsMouse || index === lyricsWin.hoverPreview) && !lline.active
                    property real hp: hov ? 1 : 0
                    Behavior on hp { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    readonly property string hs: lyricsWin.hoverStyle
                    BarText {
                        id: ltext
                        anchors.horizontalCenter: parent.horizontalCenter
                        // без перевода — по центру строки; с переводом — по центру верхней части (под самый высокий шрифт)
                        y: Math.round(((lyricsWin.trOn ? lyricsWin.textH + 6 : lyricsWin.lh) - implicitHeight) / 2)
                        font.pixelSize: 16
                        text: lline.shownTxt
                        // активная строка: неспетое серым, спетое закрашивается белым слоем сверху
                        // под курсором — белая (на плашке — чёрная)
                        color: lline.active ? Theme.ink("#5a5a5a")
                             : lline.hs === "plate" && lline.hp > 0.5 ? "#000000"
                             : lline.hp > 0.5 || lyricsWin.cur < 0 ? root.fgColor : root.dimColor
                        opacity: lline.active || lyricsWin.cur < 0 ? 1
                               : Math.max(0.3, 1 - lline.dist * 0.18) + (1 - Math.max(0.3, 1 - lline.dist * 0.18)) * lline.hp
                        // "cursor": строка чуть уезжает вправо, слева выезжает ">"
                        transform: Translate { x: lline.hs === "cursor" ? 6 * lline.hp : 0 }
                    }
                    // караоке: белый текст под маской, ширина = спетые символы
                    Item {
                        visible: lline.active
                        x: ltext.x
                        y: ltext.y
                        height: ltext.height
                        // доля спетых символов от ширины строки: верно и для широких иероглифов
                        width: ltext.implicitWidth * Math.min(1, root.karaokeChars(lyricsWin.curMarks, lyricsWin.smoothPos)
                                                                 / Math.max(1, lline.shownTxt.length))
                        clip: true
                        BarText {
                            font.pixelSize: 16
                            text: lline.shownTxt
                            color: Theme.ink("#ffffff")
                        }
                    }
                    // клик по строке — перемотать песню к ней (только для текста с таймингами)
                    readonly property bool seekable: root.lyricsState === "ok" && root.player !== null && root.player.canSeek
                                                     && (root.lyrics[index] || { t: -1 }).t >= 0
                    MouseArea {
                        id: lineMouse
                        anchors.fill: parent
                        enabled: lline.seekable
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            // позиция = время строки с поправкой на ручной сдвиг таймингов (+ чуть вперёд, чтобы строка точно стала текущей)
                            const t = root.lyrics[lline.index].t - root.lyricsOffset + 0.05;
                            root.player.position = Math.max(0, t);
                            lyricsWin.seenPos = -1;
                            lyricsWin.browsing = false;
                        }
                    }
                    // ---- подсветка строки под курсором ----
                    // plate: белая плашка заезжает слева направо, текст чёрный (как пункты меню)
                    Rectangle {
                        z: -1
                        visible: lline.hs === "plate" && lline.hp > 0
                        x: ltext.x - 6
                        y: ltext.y
                        height: ltext.height
                        width: (ltext.implicitWidth + 12) * lline.hp
                        color: root.fgColor
                    }
                    // brackets: [ ] из линий 1px — высота по самой строке, поэтому ровно и для иероглифов
                    Repeater {
                        model: 2
                        Item {
                            required property int index
                            readonly property bool isRight: index === 1
                            visible: lline.hs === "brackets" && lline.hp > 0
                            opacity: lline.hp
                            width: 5
                            height: Math.round(ltext.height * 0.78)
                            y: ltext.y + Math.round((ltext.height - height) / 2)
                            x: isRight ? ltext.x + ltext.implicitWidth + 7 + 28 * (1 - lline.hp)
                                     : ltext.x - width - 7 - 28 * (1 - lline.hp)
                            Rectangle { x: parent.isRight ? parent.width - 1 : 0; width: 1; height: parent.height; color: root.fgColor }
                            Rectangle { width: parent.width; height: 1; color: root.fgColor }
                            Rectangle { y: parent.height - 1; width: parent.width; height: 1; color: root.fgColor }
                        }
                    }
                    // underline: черта вырастает от центра под строкой
                    Rectangle {
                        visible: lline.hs === "underline" && lline.hp > 0
                        anchors.horizontalCenter: ltext.horizontalCenter
                        y: ltext.y + ltext.height
                        height: 1
                        width: ltext.implicitWidth * lline.hp
                        color: root.fgColor
                    }
                    // cursor: ">" выезжает слева, как у пунктов меню
                    BarText {
                        visible: lline.hs === "cursor" && lline.hp > 0
                        font.pixelSize: 16
                        text: ">"
                        x: ltext.x - implicitWidth - 4 - 16 * (1 - lline.hp)
                        y: ltext.y + Math.round((ltext.height - height) / 2)
                        opacity: lline.hp
                    }
                    // перевод под строкой
                    BarText {
                        visible: lyricsWin.trOn
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: ltext.y + ltext.height + 1
                        font.pixelSize: 12
                        readonly property string tr: {
                            const t = root.lyricsTr[lline.index] || "";
                            const max = Math.floor(viewport.width / (lyricsWin.cw * 0.75));
                            return t.length > max ? t.slice(0, max - 3) + "..." : t;
                        }
                        text: root.scramble(tr, Math.min(lline.revealP, Math.max(0, lyricsWin.trReveal * 3 - lline.waveDist)))
                        color: root.dimColor
                        opacity: lline.active || lyricsWin.cur < 0 ? 1 : Math.max(0.25, 0.8 - lline.dist * 0.18)
                    }
                    // тонкая черта под строкой: сколько строки уже спето
                    Rectangle {
                        visible: lline.active
                        x: ltext.x
                        y: ltext.y + ltext.height
                        height: 1
                        width: ltext.implicitWidth * lline.plate
                        color: "#33ffffff"
                    }
                }
            }
        }

        // рамка: белая линия прорисовывается, в разрыве — трек
        Shape {
            id: frame
            opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            readonly property real x0: Math.round(lyricsWin.cw / 2) + 0.5
            readonly property real y0: Math.round(lyricsWin.lh / 2) + 0.5
            readonly property real x1: Math.round(width - lyricsWin.cw / 2) - 0.5
            readonly property real y1: Math.round(lyricsWin.drawH - lyricsWin.lh / 2) - 0.5
            readonly property real tx0: 2 * lyricsWin.cw - 3
            readonly property real tx1: tx0 + ltitle.width + 6
            readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
            ShapePath {
                strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [frame.per + 2, frame.per + 2]
                dashOffset: (frame.per + 2) * (1 - lyricsWin.openP)
                startX: frame.tx1; startY: frame.y0
                // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
            }
        }
        Rectangle {
            id: ltitle
            x: 2 * lyricsWin.cw
            y: frame.y0 - height / 2
            width: lt.implicitWidth
            height: lt.implicitHeight
            color: lyricsWin.bgColor
            opacity: lyricsWin.openP
            BarText {
                id: lt
                text: root.scramble("[ " + (root.hasTrack ? root.trackLabel : "LYRICS") + " ]", lyricsWin.openP)
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.lyricsOpen = false }
        }
        MouseArea {
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.NoButton
            // колесо — листать текст; Ctrl+колесо — подстроить тайминги
            onWheel: wheel => {
                if (wheel.modifiers & Qt.ControlModifier) {
                    if (root.lyricsState !== "ok") return;
                    root.lyricsOffset = Math.round((root.lyricsOffset + (wheel.angleDelta.y > 0 ? 0.25 : -0.25)) * 100) / 100;
                    return;
                }
                lyricsWin.browseBy(wheel.angleDelta.y > 0 ? -2 : 2);
            }
        }
        // ---- низ окна: значок перевода | таймлайн трека | сдвиг таймингов / пометка ----
        Item {
            id: lfoot
            x: 2 * lyricsWin.cw
            y: lyricsWin.lh + lyricsWin.shownRows * lyricsWin.rowH
            width: parent.width - 4 * lyricsWin.cw
            height: lyricsWin.lh
            opacity: lyricsWin.openP

            // перевод: ЛКМ — вкл/выкл, ПКМ — следующий язык; рядом код языка, пока включён
            Row {
                id: trTag
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                readonly property bool on: root.lyricsTrLang !== "off"
                readonly property color col: on ? root.fgColor : root.dimColor
                BarText { anchors.verticalCenter: parent.verticalCenter; text: "["; color: root.dimColor }
                Glyph { anchors.verticalCenter: parent.verticalCenter; text: String.fromCodePoint(0xF05CA); color: trTag.col }
                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: trTag.on
                    color: trTag.col
                    text: root.dictLangLabel(root.lyricsTrLang)
                          + (root.lyricsTrState === "loading" ? "..." : root.lyricsTrState === "same" ? " =" : root.lyricsTrState === "error" ? " !" : "")
                }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: "]"; color: root.dimColor }
            }
            MouseArea {
                x: trTag.x - 3; y: 0
                width: trTag.implicitWidth + 6; height: parent.height
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => mouse.button === Qt.RightButton ? root.lyricsTrCycle() : root.lyricsTrToggle()
            }

            // сдвиг таймингов (Ctrl+колесо) или пометка о версии — только когда есть что сказать
            BarText {
                id: lInfo
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.lyricsNote !== "" ? root.lyricsNote
                      : root.lyricsOffset !== 0 ? (root.lyricsOffset > 0 ? "+" : "") + root.lyricsOffset.toFixed(2) + "s" : ""
                color: root.dimColor
            }

            // таймлайн: 1:23 ━━━━━━━━■┈┈┈┈┈┈ 4:05; клик/перетаскивание — перемотка,
            // при наведении слева показывается время под курсором
            Item {
                id: tl
                anchors.verticalCenter: parent.verticalCenter
                x: trTag.x + trTag.implicitWidth + 2 * lyricsWin.cw
                width: (lInfo.text !== "" ? lInfo.x - 2 * lyricsWin.cw : parent.width) - x
                height: parent.height
                // длина: настоящая или последняя известная для этого трека (root.playerLen); неизвестна — полосу не заливаем
                readonly property real len: root.playerLen
                readonly property real pos: Math.max(0, lyricsWin.smoothPos - root.lyricsOffset)
                property real dragFrac: -1
                readonly property real frac: dragFrac >= 0 ? dragFrac : len > 0 ? Math.min(1, pos / len) : 0
                readonly property bool seekable: len > 0 && root.player !== null && root.player.canSeek
                readonly property real hoverFrac: tlMouse.containsMouse && !tlMouse.pressed ? tlMouse.fracAt(tlMouse.mouseX) : -1
                BarText {
                    id: tlCur
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(implicitWidth, tlLen.implicitWidth)   // не прыгает при 9:59 -> 10:00
                    horizontalAlignment: Text.AlignRight
                    text: tl.len <= 0 ? root.fmtTime(tl.pos) : root.fmtTime((tl.hoverFrac >= 0 ? tl.hoverFrac : tl.frac) * tl.len)
                    color: tl.hoverFrac >= 0 || tl.dragFrac >= 0 ? Theme.ink("#ffffff") : root.fgColor
                }
                BarText {
                    id: tlLen
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: tl.len > 0 ? root.fmtTime(tl.len) : "-:--"
                    color: root.dimColor
                }
                Item {
                    id: tlBar
                    x: tlCur.width + 1.5 * lyricsWin.cw
                    width: tlLen.x - 1.5 * lyricsWin.cw - x
                    height: parent.height
                    readonly property bool hot: tlMouse.containsMouse || tlMouse.pressed
                    readonly property real cy: Math.round(height / 2)
                    readonly property real px: Math.round(width * tl.frac)
                    // оставшееся — пунктир
                    Shape {
                        anchors.fill: parent
                        ShapePath {
                            strokeColor: root.dimColor; strokeWidth: 1; fillColor: "transparent"
                            strokeStyle: ShapePath.DashLine
                            dashPattern: [1, 3]
                            startX: tlBar.px; startY: tlBar.cy + 0.5
                            PathLine { x: tlBar.width; y: tlBar.cy + 0.5 }
                        }
                    }
                    // пройденное — сплошная линия
                    Rectangle {
                        y: tlBar.cy - (tlBar.hot ? 1 : 0)
                        width: tlBar.px; height: tlBar.hot ? 3 : 2
                        color: root.fgColor
                    }
                    // куда перемотаем: тонкая метка под курсором
                    Rectangle {
                        visible: tl.hoverFrac >= 0
                        x: Math.round(tlBar.width * tl.hoverFrac)
                        y: tlBar.cy - 4; width: 1; height: 9
                        color: root.dimColor
                    }
                    // бегунок — квадрат
                    Rectangle {
                        visible: tl.len > 0
                        readonly property int sz: tlBar.hot ? 7 : 5
                        x: tlBar.px - Math.floor(sz / 2)
                        y: tlBar.cy + 1 - Math.ceil(sz / 2)
                        width: sz; height: sz
                        color: root.fgColor
                    }
                    MouseArea {
                        id: tlMouse
                        anchors.fill: parent
                        anchors.topMargin: -4; anchors.bottomMargin: -4
                        enabled: tl.seekable
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        function fracAt(mx) { return Math.max(0, Math.min(1, mx / Math.max(1, width))); }
                        onPressed: mouse => tl.dragFrac = fracAt(mouse.x)
                        onPositionChanged: mouse => { if (pressed) tl.dragFrac = fracAt(mouse.x); }
                        onReleased: mouse => {
                            root.player.position = fracAt(mouse.x) * tl.len;
                            lyricsWin.seenPos = -1;
                            tl.dragFrac = -1;
                        }
                        onCanceled: tl.dragFrac = -1
                    }
                }
            }
        }
    }
}
