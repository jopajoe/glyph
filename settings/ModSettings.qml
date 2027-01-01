import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../common"
import "../bar/distros.js" as Distros

// Glyph settings: что показывать в баре и как ярко рисовать украшения.
// Пишет ~/.config/quickshell/settings.json (common/Settings.qml) — бар меняется сразу.
// Открыть: qs ipc call settings toggle | лаунчер «Glyph settings» | кнопка Arch в баре.
// Слева разделы, справа их настройки. Клавиши: Tab/1-9 раздел, ↑↓ выбор, Space/Enter вкл/выкл, ←→ значение, Esc закрыть.
Scope {
    id: root
    readonly property string fontName: Settings.mono
    readonly property string serif: Settings.serif
    readonly property int fs: 16
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#6e6e6e")
    readonly property color bgColor: "#f4050505"

    property bool open: false
    property real p: 0          // 0..1 появление окна
    // анимация как у лаунчера: открытие 200 мс OutCubic, закрытие Fx.closeMs / Fx.closeEasing
    // анимация — как у меню бара (образец — bar/ModBar.qml menuPopup): открытие — окно разворачивается
    // сверху вниз, строки проявляются (rv), под конец дорисовывается рамка (p); закрытие — то же обратно
    property real roll: 1
    property real rv: 0
    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: root; property: "roll"; from: 0; to: 1; duration: Fx.revealMs }
        NumberAnimation { target: root; property: "rv"; from: 0; to: 1; duration: Fx.revealMs }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(Fx.revealMs * 0.8) }
            NumberAnimation { target: root; property: "p"; from: 0; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        }
    }
    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "roll"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "rv"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "p"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
        }
        ScriptAction { script: { root.roll = 1; } }
    }
    // каждое открытие и каждый раздел — с самого верха: первая строка, прокрутка 0
    signal resetScroll()
    function toTop() { sel = firstSel(sections[sect].rows); lastMoved = ""; resetScroll(); }
    function show() { if (open) return; open = true; editLight = Theme.light; mouseArmed = false; toTop(); lastMouse = Qt.point(-1, -1); hideAnim.stop(); roll = 0; rv = 0; p = 0; showAnim.restart(); }
    // сначала запускаем анимацию, потом open=false: иначе visible (open || hideAnim.running) на миг
    // становится false — окно снимается с экрана и тут же появляется снова («подмигивание»)
    function hide() { if (!open) return; endEdit(false); showAnim.stop(); hideAnim.restart(); open = false; }

    IpcHandler {
        target: "settings"
        function toggle(): void { root.open ? root.hide() : root.show(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
        function goto(i: int): void { root.show(); root.goSect(i); }   // открыть на разделе (0 — первый)
        function state(): string { return JSON.stringify({ open: root.open, p: root.p, loaded: winLoader.active, hiding: hideAnim.running }); }
    }

    // строки: заголовки разделов, переключатели и ползунки
    readonly property var names: ({ cpu: "CPU", gpu: "GPU", ram: "RAM", layout: "keyboard layout", net: "network", bluetooth: "bluetooth",
        mic: "microphone", volume: "volume", cava: "visualizer (cava)", tray: "tray", weather: "weather",
        clock: "date & time", bell: "notifications",
        arch: "arch menu", dict: "dictionary", pomo: "pomodoro", screen: "screen time", theme: "theme",
        ws: "workspaces", title: "window title" })
    // строки «ord» — места под модули группы (сами строки рисует ordLayer: едут при перестановке)
    function groupRows(g) { return Settings.keysOf(g).map((k, i) => ({ kind: "ord", grp: g, slot: i })); }
    property string lastMoved: ""
    property string dragKey: ""     // модуль, который тащат мышкой
    function ordKey(r) { return Settings.orderOf(r.grp)[r.slot]; }
    // строка «рассыпается» в шум и собирается обратно: k = 0 шум, 1 текст
    function scr(t, k) {
        if (k >= 1 || !Fx.glitchOn) return t;
        const g = "#%&@$*+=/<>01";
        let o = "";
        for (let i = 0; i < t.length; i++)
            o += t[i] === " " || i / t.length < k ? t[i] : g[Math.floor(Math.random() * g.length)];
        return o;
    }
    // разделы: слева список, справа настройки выбранного
    // шрифты для выбора: моноширинные (сетка ASCII держится только на них) и все установленные
    property var monoFonts: [Settings.mono]
    property var allFonts: [Settings.serif]
    // список шрифтов — при первом открытии окна, а не при старте оболочки
    property bool fontsAsked: false
    onOpenChanged: if (open && !fontsAsked) { fontsAsked = true; fontProc.running = true; }
    Process {
        id: fontProc
        command: ["sh", "-c", "fc-list :spacing=mono family | cut -d, -f1 | sort -u; echo '#'; fc-list : family | cut -d, -f1 | sort -u"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\n#\n");
                const clean = t => (t || "").split("\n").map(s => s.trim()).filter(s => s && !s.startsWith("."));
                const m = clean(parts[0]), a = clean(parts[1]);
                if (!m.includes(Settings.mono)) m.unshift(Settings.mono);
                if (!a.includes(Settings.serif)) a.unshift(Settings.serif);
                root.monoFonts = m; root.allFonts = a;
            }
        }
    }
    property bool resetArmed: false
    Timer { id: resetDisarm; interval: 3000; onTriggered: root.resetArmed = false }
    readonly property var barFontOpts: { const o = []; for (let s = 12; s <= Settings.maxBarFont; s += 2) o.push(String(s)); return o; }
    // выбор картинки для бара (zenity; если его нет — путь можно вписать строкой ниже)
    Process {
        id: imgPick
        command: ["zenity", "--file-selection", "--title=Bar image", "--file-filter=Images | *.png *.jpg *.jpeg *.webp *.gif *.bmp"]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p) Settings.set("barImg", "path", p); } }
        onExited: root.show()   // файл выбран или отменён — настройки сразу открываются обратно, на том же разделе
    }
    // подзаголовок внутри раздела: «── fonts ──»; выбрать его нельзя, стрелки его пропускают
    function hd(t) { return { kind: "hd", label: t }; }
    // игрушка лаунчера: в выборе только то, что установлено (launcher/toy.py has)
    property var toyHas: ({ bonsai: false, cow: false })
    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/launcher/toy.py", "has"]
        stdout: StdioCollector { onStreamFinished: { try { root.toyHas = JSON.parse(text); } catch (e) {} } }
    }
    readonly property var toyOpts: ["auto", "off"].concat(toyHas.bonsai ? ["bonsai"] : [], toyHas.cow ? ["cowsay"] : [])
    readonly property var sections: [
        { label: "Bar", hint: "what the bar shows and in what order: drag a row or ←→ to move it",
          rows: [hd("right side")].concat(groupRows("bar"), [hd("left side")], groupRows("left")) },
        { label: "Empty", hint: "the bar on a workspace without windows", rows: [
            { kind: "ch", sect: "empty", key: "mode", label: "mode", opts: ["compact", "hide", "full"],
              tip: "compact = a small pill, hide = bar slides away (hover the top edge), full = nothing changes" },
            { kind: "ch", sect: "empty", key: "anim", label: "appear animation", opts: ["expand", "slide", "fade"] },
            hd("in the pill"),
            { kind: "sw", sect: "empty", key: "pillWs", label: "workspace  2/5", dep: "mode=compact" },
            { kind: "sw", sect: "empty", key: "pillTime", label: "time", dep: "mode=compact" },
            { kind: "sw", sect: "empty", key: "pillWeather", label: "weather", dep: "mode=compact" },
            { kind: "sw", sect: "empty", key: "pillDate", label: "date", dep: "mode=compact" } ] },
        { label: "Bar image", hint: "a picture in the middle of the bar (keeps its colors in the light theme)", rows: [
            { kind: "act", label: "choose image…", act: "barImgPick", tip: "opens a file dialog",
              valueText: () => { const p = String(Settings.get("barImg", "path") || ""); return p ? p.split("/").pop() : "none"; } },
            { kind: "txt", sect: "barImg", key: "path", label: "  path", placeholder: "/path/to/image.png", tip: "or type the path by hand: Enter to edit, Enter to save" },
            { kind: "sl", sect: "barImg", key: "zoom", label: "size", from: 0.2, to: 4.25, step: 0.05, tip: "width of the picture strip" },
            { kind: "sl", sect: "barImg", key: "x", label: "position x", from: -1, to: 1, step: 0.02, tip: "-1 = left edge, 0 = center, 1 = right edge" },
            { kind: "sl", sect: "barImg", key: "y", label: "visible part (top → bottom)", from: 0, to: 1, step: 0.02, tip: "which horizontal strip of the picture the bar shows" },
            { kind: "sl", sect: "barImg", key: "fade", label: "side fade", from: 0, to: 0.5, step: 0.02, tip: "how far the left and right edges melt into the bar" },
            { kind: "sl", sect: "barImg", key: "opacity", label: "opacity", from: 0, to: 1, step: 0.05 },
            { kind: "act", label: "remove image", act: "barImgClear" } ] },
        { label: "Visualizer", hint: "cava: the audio bars in the bar", rows: [
            { kind: "ch", sect: "cava", key: "style", label: "style", opts: ["dots", "bars", "blocks", "mirror", "peaks", "wave", "line"],
              tip: "dots = braille dither · bars = thin bars · blocks = solid · mirror = from the middle · peaks = bars with falling caps · wave = filled curve · line = curve" },
            { kind: "ch", sect: "cava", key: "paused", label: "when paused", opts: ["dim", "red", "none"],
              tip: "how the visualizer and track name look while playback is paused" },
            { kind: "sl", sect: "cava", key: "bars", label: "bars", from: 8, to: 200, step: 2, tip: "more bars = wider visualizer" },
            { kind: "sl", sect: "cava", key: "height", label: "height", from: 0.2, to: 1, step: 0.05, tip: "share of the bar height the peaks may reach" },
            { kind: "sl", sect: "cava", key: "framerate", label: "framerate", from: 10, to: 144, step: 1, tip: "frames per second; lower saves CPU" },
            { kind: "sw", sect: "cava", key: "autosens", label: "auto sensitivity", tip: "cava picks the gain itself so loud and quiet tracks both fit" },
            { kind: "sl", sect: "cava", key: "sensitivity", label: "  sensitivity", from: 10, to: 400, step: 5, dep: "autosens=false", tip: "manual gain, used when auto sensitivity is off" },
            { kind: "sl", sect: "cava", key: "noise", label: "smoothing", from: 0, to: 100, step: 1, tip: "higher = calmer, slower bars; lower = twitchy, fast" },
            { kind: "sw", sect: "cava", key: "monstercat", label: "monstercat smoothing", tip: "bars flow into each other like hills instead of standing alone" },
            { kind: "sl", sect: "cava", key: "lowCut", label: "low cutoff, Hz", from: 20, to: 1000, step: 10, tip: "lowest frequency shown (left edge)" },
            { kind: "sl", sect: "cava", key: "highCut", label: "high cutoff, Hz", from: 1000, to: 20000, step: 100, tip: "highest frequency shown (right edge)" } ] },
        { label: "Look", hint: "transparency, bar, windows, fonts and decorations", rows: [
            { kind: "ch", local: "editTheme", seg: true, label: "settings for", opts: ["dark", "light"],
              tip: "the dark and light themes keep their own transparency and tints: pick which one the rows below change" },
            hd("transparency"),
            { kind: "ch", sect: "fx", key: "opacityMode", perTheme: true, label: "mode", opts: ["auto", "manual"],
              tip: "auto = the shell picks the opacity between your minimum and the limit so text stays readable; manual = exactly the sliders" },
            { kind: "sl", sect: "fx", key: "barOpacity", perTheme: true, label: "bar", labelAuto: "bar, at least", from: 0, to: 1, step: 0.05,
              tip: "0 = fully transparent, 1 = solid (the light theme never goes below about half: thin white looks grey). auto: the bar is never more transparent than this" },
            { kind: "sl", sect: "fx", key: "winOpacity", perTheme: true, label: "windows", labelAuto: "windows, at least", from: 0, to: 1, step: 0.05,
              tip: "launcher, menus, notifications, this window. auto: never more transparent than this" },
            { kind: "sl", sect: "fx", key: "autoMax", perTheme: true, label: "both, at most", from: 0, to: 1, step: 0.05, dep: "opacityMode=auto",
              tip: "auto: on a bright backdrop the background gets denser, but never above this" },
            hd("bar"),
            { kind: "ch", sect: "fx", key: "barTint", perTheme: true, label: "tint", swatch: "bar",
              opts: ["none", "wallpaper", "red", "orange", "yellow", "green", "teal", "blue", "violet", "pink", "custom"],
              tip: "colour of the bar background, so a nearly transparent bar hardly shows it; wallpaper = the main colour of your wallpaper (videos too), follows it when it changes" },
            { kind: "sl", sect: "fx", key: "barTintHue", perTheme: true, label: "  hue", from: 0, to: 360, step: 5, dep: "barTint=custom",
              tip: "0 red · 60 yellow · 120 green · 180 cyan · 240 blue · 300 magenta" },
            { kind: "sl", sect: "fx", key: "barTintL", label: "  brightness", from: 0, to: 1, step: 0.05, dep: "barTint!=none",
              perTheme: true, tintL: "barTint",
              tip: "its own for the dark and the light theme: dark 0..0.45, light 0.5..1; with wallpaper: 0.5 = as on the wallpaper (or as close as the theme allows), 0 = darkest, 1 = brightest for this theme" },
            { kind: "sl", sect: "fx", key: "barTintSat", perTheme: true, label: "  saturation", from: 0, to: 1, step: 0.05, dep: "barTint!=none",
              tip: "0 = grey, 1 = full colour; with wallpaper: 0.5 = exactly as on the wallpaper, 1 = twice as colourful (a grey wallpaper stays almost grey)" },
            { kind: "ch", sect: "bar", key: "fontSize", label: "font size", opts: root.barFontOpts,
              tip: "text size in the bar; the largest size depends on the screen" },
            { kind: "ch", sect: "bar", key: "menuSize", label: "menu size", opts: ["same as bar", "12", "14", "16", "18", "20", "22", "24"],
              tip: "text size in the bar's menus (CPU, GPU, sound, network...); the whole menu grows with it" },
            { kind: "ch", sect: "bar", key: "separator", label: "separator", opts: ["none", "|", "/", "·", "•", ":"],
              tip: "between groups of modules on the right; none = just a gap" },
            { kind: "ch", sect: "bar", key: "wsNum", label: "workspace numbers", opts: ["arcade", "roman", "keycap", "dice", "kanji", "times", "bold"],
              tip: "how workspaces are numbered in the bar: arcade = thick pixels, roman = I II III, keycap = cut out of a key, dice = dots, kanji = 一二三, times = the headings font, bold = the bar's font" },
            { kind: "ch", sect: "bar", key: "titleAnim", label: "window title", opts: ["roll", "typing", "flip", "decode", "none"],
              tip: "how the title changes when you switch windows (each choice is played right in the bar): roll = slides up, typing = erased and typed, flip = departure board, decode = out of noise" },
            { kind: "ch", sect: "bar", key: "distro", label: "distro logo", opts: ["auto"].concat(Distros.list.map(d => d[0])),
              tip: "the logo on the left and the big one in its window; auto = your distribution" },
            { kind: "ch", sect: "bar", key: "cavaPos", label: "visualizer position", opts: ["group", "center"],
              tip: "group = next to the right-side modules, center = in the middle of the bar" },
            hd("windows"),
            { kind: "ch", sect: "launcher", key: "style", label: "launcher style", opts: ["card", "big", "tui", "classic"],
              tip: "card = a list and a card of the chosen result next to it; big = the chosen result is huge on a white plate, the rest in two columns under it; tui = a terminal program with a list; classic = the old look" },
            { kind: "ch", sect: "fx", key: "winTint", perTheme: true, label: "tint", swatch: "win",
              opts: ["none", "same as bar", "wallpaper", "red", "orange", "yellow", "green", "teal", "blue", "violet", "pink", "custom"],
              tip: "launcher, menus, notifications, this window; same as bar = follow the bar's tint; wallpaper = its main colour" },
            { kind: "sl", sect: "fx", key: "winTintHue", perTheme: true, label: "  hue", from: 0, to: 360, step: 5, dep: "winTint=custom",
              tip: "0 red · 60 yellow · 120 green · 180 cyan · 240 blue · 300 magenta" },
            { kind: "sl", sect: "fx", key: "winTintL", label: "  brightness", from: 0, to: 1, step: 0.05,
              dep: () => !["none", "same as bar"].includes(String(root.fxE("winTint"))),
              perTheme: true, tintL: "winTint",
              tip: "its own for the dark and the light theme: dark 0..0.45, light 0.5..1; with wallpaper: 0.5 = as on the wallpaper (or as close as the theme allows), 0 = darkest, 1 = brightest for this theme" },
            { kind: "sl", sect: "fx", key: "winTintSat", perTheme: true, label: "  saturation", from: 0, to: 1, step: 0.05,
              dep: () => !["none", "same as bar"].includes(String(root.fxE("winTint"))),
              tip: "0 = grey, 1 = full colour; with wallpaper: 0.5 = exactly as on the wallpaper, 1 = twice as colourful (a grey wallpaper stays almost grey)" },
            hd("text"),
            { kind: "ch", sect: "fx", key: "textTint", label: "tint", swatch: "text",
              opts: ["none", "wallpaper", "contrast", "red", "orange", "yellow", "green", "teal", "blue", "violet", "pink", "custom"],
              tip: "colour of text, icons and frames in the bar and windows, dark and light theme alike; wallpaper = its main tone, contrast = a wallpaper colour that stands out from the bar" },
            { kind: "sl", sect: "fx", key: "textTintHue", label: "  hue", from: 0, to: 360, step: 5, dep: "textTint=custom",
              tip: "0 red · 60 yellow · 120 green · 180 cyan · 240 blue · 300 magenta" },
            { kind: "sl", sect: "fx", key: "textTintSat", label: "  strength", from: 0.1, to: 1, step: 0.05, dep: "textTint!=none",
              tip: "how colourful the text is; it stays readable at any value. Grey wallpapers give almost grey text" },
            hd("colours from the wallpaper"),
            { kind: "txt", sect: "fx", key: "wallFile", label: "  wallpaper file", placeholder: "auto",
              dep: () => Theme.wallWanted,
              tip: "found by itself (awww, swww, hyprpaper, swaybg, mpvpaper, waypaper, wpaperd, waywallen); type a path if not" },
            { kind: "ch", sect: "fx", key: "matugen", label: "matugen", opts: ["off", "on"],
              tip: "kitty, GTK and Qt/KDE apps in the wallpaper's colours (video too), light/dark like the bar, whatever the tint; off brings back what you had. Needs matugen. Qt apps: only with Kvantum + QT_QPA_PLATFORMTHEME=kde, restart them; GTK3 fully only with adw-gtk3" },
            { kind: "ch", sect: "fx", key: "matugenScheme", label: "  palette", dep: "matugen=on",
              opts: ["content", "vibrant", "expressive", "fruit-salad", "rainbow", "fidelity", "tonal-spot"],
              tip: "content = closest to the wallpaper, vibrant / expressive = bolder, fruit-salad / rainbow = more colours, tonal-spot = calm. Terminal colours come from the wallpaper itself" },
            { kind: "sw", sect: "fx", key: "matugenKitty", label: "  terminal (kitty)", dep: "matugen=on",
              tip: "kitty's colours; off = your own kitty theme" },
            { kind: "sw", sect: "fx", key: "matugenGtk", label: "  GTK apps", dep: "matugen=on",
              tip: "GTK3/GTK4 apps (Nautilus, GNOME apps…); off = your own GTK colours and light/dark" },
            { kind: "sw", sect: "fx", key: "matugenQt", label: "  Qt / KDE apps", dep: "matugen=on",
              tip: "Qt6 / KDE apps through Kvantum and the KDE colour scheme (Dolphin, qBittorrent…); off = your own theme. Restart the apps after changing" },
            { kind: "txt", sect: "fx", key: "matugenSkip", label: "  keep own colours", placeholder: "app names, comma separated", dep: () => Settings.fx("matugen") === "on" && Settings.fx("matugenQt") !== false,
              tip: "Qt apps that keep their own theme (only light/dark changes), e.g. qbittorrent; restart the app after changing" },
            { kind: "sl", sect: "fx", key: "frameOpacity", label: "frames opacity", from: 0, to: 1, step: 0.05, tip: "the white outline and corner marks" },
            { kind: "sw", sect: "fx", key: "corners", label: "corner marks", tip: "thicker corners on every window; only while Hyprland windows have square corners" },
            { kind: "sl", sect: "fx", key: "animSpeed", label: "animation speed", from: 0.5, to: 2, step: 0.1, tip: "2 = twice as fast, 0.5 = twice as slow" },
            hd("fonts"),
            { kind: "ch", sect: "look", key: "mono", label: "main (monospace)", opts: root.monoFonts, tip: "only monospace fonts: the ASCII grid needs equal-width letters" },
            { kind: "ch", sect: "look", key: "serif", label: "headings & dictionary", opts: root.allFonts },
            hd("effects"),
            { kind: "sw", sect: "fx", key: "weatherBar", label: "weather in the bar", tip: "animated ASCII weather behind the bar" },
            { kind: "sl", sect: "fx", key: "weatherBarGain", label: "  brightness", from: 0.1, to: 2, step: 0.05, dep: "weatherBar" },
            { kind: "sw", sect: "fx", key: "weatherMenu", label: "bar windows: moving pictures", tip: "weather, calendar and system windows; off = the same pictures, standing still" },
            { kind: "sw", sect: "fx", key: "micLine", label: "mic level line", tip: "a thin level line next to the microphone while it is in use" },
            { kind: "sw", sect: "fx", key: "glitch", label: "glitch text animation", tip: "text appears out of noise; off = plain fade" } ] },
        { label: "Apps", hint: "launcher and dictionary", rows: [
            hd("launcher"),
            { kind: "ch", sect: "launcher", key: "pos", label: "position", opts: ["center", "top", "bottom", "custom"] },
            { kind: "txt", sect: "launcher", key: "x", label: "  x, px", dep: "pos=custom", placeholder: "from the left edge", num: true },
            { kind: "txt", sect: "launcher", key: "y", label: "  y, px", dep: "pos=custom", placeholder: "from the top edge", num: true },
            { kind: "sw", sect: "launcher", key: "wiki", label: "wikipedia & dictionary", tip: "a card with the article or word meaning next to the results" },
            { kind: "sw", sect: "launcher", key: "calc", label: "calculator (qalc)", tip: "type math or units: 2^10, 5 km to mi" },
            { kind: "sw", sect: "launcher", key: "symbols", label: "emoji & symbols", tip: "start the query with :  to search emoji and symbols" },
            { kind: "ch", sect: "launcher", key: "toy", label: "toy", opts: root.toyOpts, dep: () => root.toyOpts.length > 2,
              tip: "shown on the right while the search is empty: bonsai (cbonsai) grows on its own from the day it was planted, cowsay tells a fortune (cowsay + fortune-mod); auto = whatever is installed" },
            { kind: "ch", sect: "launcher", key: "toyColors", label: "  colours", opts: ["natural", "mono", "matugen"],
              dep: () => root.toyOpts.length > 2 && Settings.launcher("toy") !== "off" && Settings.launcher("toy") !== "cowsay",
              tip: "natural = green leaves and brown wood, mono = greys like the rest of Glyph" },
            { kind: "act", label: "  plant a new bonsai", act: "bonsaiNew", dep: () => root.toyHas.bonsai && Settings.launcher("toy") !== "off" && Settings.launcher("toy") !== "cowsay",
              tip: "a new seed: the tree starts again from a sprout", valueText: () => "" },
            hd("dictionary"),
            { kind: "txt", secret: "deepl", label: "DeepL key", placeholder: "optional: better phrases",
              tip: "free key: deepl.com/pro-api (500k chars a month). Enter, Ctrl+V, Enter. Kept only in secrets/deepl.json. Words: Wiktionary, phrases: DeepL, else Google" } ] },
        { label: "System", hint: "weather, network, reset", rows: [
            hd("weather"),
            { kind: "ch", sect: "weather", key: "mode", label: "location", opts: ["auto", "manual"], tip: "auto = city by IP address" },
            { kind: "txt", sect: "weather", key: "city", label: "  city", dep: "mode=manual", placeholder: "Berlin, Tokyo…" },
            hd("network"),
            { kind: "ch", sect: "net", key: "ping", label: "ping", opts: ["1.1.1.1", "8.8.8.8", "gateway", "custom"], tip: "what the network menu pings; gateway = your router" },
            { kind: "txt", sect: "net", key: "pingCustom", label: "  host", dep: "ping=custom", placeholder: "example.com, 192.168.1.1…" },
            hd("reset"),
            { kind: "act", label: "reset all settings", act: "resetAll", tip: "everything back to defaults; press twice",
              valueText: () => root.resetArmed ? "press again" : "" } ] }
    ]
    property int sect: 0
    // «settings for: dark / light»: строки perTheme пишут в ключи своей темы (светлая — с суффиксом Light)
    property bool editLight: false
    // список строк — те же объекты (новый массив пересоздал бы все строки, и значения проигрывали бы шум заново);
    // ключ под тему подставляется при чтении и записи: keyOf(r)
    readonly property var rows: sections[sect].rows
    function keyOf(r) { return r.perTheme && editLight ? r.key + "Light" : r.key; }
    // яркость тинта: в тёмной теме 0..0.45, в светлой 0.5..1 (у тинта по обоям — сдвиг, весь 0..1)
    // значение fx в той теме, которую сейчас правят («settings for»)
    function fxE(k) { return Settings.fx(editLight ? k + "Light" : k); }
    function fromOf(r) { return r.tintL && String(fxE(r.tintL)) !== "wallpaper" ? (editLight ? 0.5 : 0) : (r.from || 0); }
    function toOf(r) { return r.tintL && String(fxE(r.tintL)) !== "wallpaper" ? (editLight ? 1 : 0.45) : (r.to === undefined ? 1 : r.to); }
    function depOf(r) { return r.perTheme && r.perDep !== false && editLight && typeof r.dep === "string" ? r.dep.replace(/^(\w+)/, "$1Light") : r.dep; }
    function autoFor() { return String(Settings.fx(editLight ? "opacityModeLight" : "opacityMode")) !== "manual"; }
    function sectY(i) { return i * 40; }
    // высоты: строка 30, подзаголовок 34; окно — по разделу (не ниже колонки слева)
    function rowH(r) { return r.kind === "hd" ? 48 : 30; }   // подзаголовок крупный (serif 32) — выше строки
    function bodyH(i) { return sections[i].rows.reduce((a, r) => a + rowH(r), 0); }
    // вид «TUI» (Look → windows → style, общий с лаунчером): моноширинные разделы, заголовок строкой,
    // рамка со скруглением как у окон Hyprland, статусная строка с клавишами внизу
    readonly property bool tui: false   // настройки — всегда классический вид (крупный пиксельный шрифт); TUI-вид только у лаунчера
    readonly property int headH: tui ? 58 : 124      // заголовок раздела над строками
    readonly property int tipH: 64        // пояснение выбранной строки внизу
    readonly property int statusH: tui ? 40 : 0      // статусная строка
    readonly property int sideH: tui ? 24 + sections.length * 32 + 24 + statusH : headH + sections.length * 40 + 150
    function sectH(i) { return Math.max(sideH, headH + bodyH(i) + 16 + tipH + statusH); }
    // первая строка, которую можно выбрать (подзаголовки — нельзя)
    function firstSel(rs) { const i = rs.findIndex(r => r.kind !== "hd"); return i < 0 ? 0 : i; }
    // группы перестановки в разделе: [{ grp, first }] — first: индекс строки 01
    readonly property var ordGroups: rows.map((r, i) => r.kind === "ord" && r.slot === 0 ? { grp: r.grp, first: i } : null).filter(g => g)
    property real sp: 1          // 0..1 смена раздела: строки заезжают заново, заголовок собирается из шума
    NumberAnimation { id: spAnim; target: root; property: "sp"; from: 0; to: 1; duration: Fx.ms(320); easing.type: Easing.OutCubic }
    // мышь выбирает строку, только когда ею двигают: после клавиатуры (цифры, стрелки) строки едут под
    // неподвижным курсором, и Qt шлёт «наведение» — оно не должно перебивать выбор с клавиатуры
    property bool mouseArmed: true
    property point lastMouse: Qt.point(-1, -1)
    function mouseAt(p) {   // p — точка в координатах окна; true — мышь «живая», можно выбирать
        if (Math.abs(p.x - lastMouse.x) + Math.abs(p.y - lastMouse.y) > 2) {
            if (lastMouse.x >= 0) mouseArmed = true;
            lastMouse = p;
        }
        return mouseArmed;
    }
    function goSect(i) {
        mouseArmed = false;
        i = (i + sections.length) % sections.length;
        if (i === sect) { toTop(); return; }
        sect = i; toTop();
        spAnim.restart();
    }
    // появление строки: t доходит до 1 — каждая строка, сколько бы их ни было, становится полностью видна
    function rowP(index) {
        const t = Math.min(rv, sp), n = rows.length;
        return Math.max(0, Math.min(1, t * (1 + 0.06 * n) - 0.06 * index));
    }
    property int sel: firstSel(sections[0].rows)
    function move(d) {
        let i = sel + d;
        while (i >= 0 && i < rows.length && rows[i].kind === "hd") i += d;
        if (i >= 0 && i < rows.length) sel = i;
    }
    function valueOf(r) {
        if (r.local === "editTheme") return editLight ? "light" : "dark";
        if (r.secret) return deeplKey ? deeplKey.slice(0, 4) + "…" + deeplKey.slice(-4) : "";   // ключ целиком не показываем
        return r.sect === "bar" && r.kind === "sw" ? Settings.bar(r.key) : Settings.get(r.sect, keyOf(r));
    }
    // ключ DeepL: только в secrets/deepl.json (папка 700, файл 600), не в settings.json — та публикуется
    property string deeplKey: ""
    FileView {
        id: deeplFile
        path: Quickshell.shellDir + "/secrets/deepl.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.deeplKey = String(JSON.parse(text()).key || "").trim(); } catch (e) { root.deeplKey = ""; } }
        onLoadFailed: root.deeplKey = ""
    }
    Process {
        id: deeplSave
        property string key: ""
        // пустой ключ — удалить файл; иначе записать с правами 600
        command: ["sh", "-c", 'd="$1/secrets"; umask 077; mkdir -p "$d"; if [ -z "$2" ]; then rm -f "$d/deepl.json"; '
                  + 'else printf \'{"key": "%s"}\\n\' "$2" > "$d/deepl.json"; fi', "sh", Quickshell.shellDir, key]
        onExited: deeplFile.reload()
    }
    // Ctrl+V в поле ввода: текст из буфера (wl-paste)
    Process {
        id: pasteProc
        command: ["wl-paste", "-n"]
        stdout: StdioCollector { onStreamFinished: if (root.editing) root.draft = (root.draft + this.text.replace(/[\r\n\t]+/g, " ").trim()).slice(0, 120) }
    }
    function runAct(r) {
        if (r.act === "barImgPick") { hide(); imgPick.running = true; }   // окно настроек поверх всего — прячем на время диалога
        else if (r.act === "resetAll") {   // два нажатия подряд: первое — взвести, второе — сбросить
            if (resetArmed) { resetArmed = false; Settings.reset(); } else { resetArmed = true; resetDisarm.restart(); }
        }
        else if (r.act === "barImgClear") Settings.set("barImg", "path", "");
        else if (r.act === "bonsaiNew") Quickshell.execDetached(["qs", "ipc", "call", "launcher", "bonsaiNew"]);
    }
    function on(r) { return valueOf(r) !== false; }
    function cycle(r, d) {
        if (r.local === "editTheme") { editLight = d === 0 ? !editLight : d > 0; return; }   // ← тёмная, → светлая
        const o = r.opts, i = o.indexOf(String(valueOf(r)));
        Settings.set(r.sect, keyOf(r), o[((i < 0 ? 0 : i) + d + o.length) % o.length]);
        tintTheme(r);
    }
    // оттенок бара сам выбирает тему: светлый цвет — светлая, тёмный — тёмная;
    // в авто-режиме темы (по расписанию) тему не трогаем — оттенок подстроится парой
    function tintTheme(r) {
        const k = String(r.key);
        if (r.sect !== "fx" || !(k.startsWith("barTint") || k.startsWith("winTint"))) return;
        // выбрали «wallpaper» — ползунки сами встают на «как на обоях» (0.5); дальше их можно двигать
        // тему тинт больше не переключает: его яркость сама держится стороны темы (Theme.tintOf)
        if ((k === "barTint" || k === "winTint") && String(fxE(k)) === "wallpaper") {
            const suf = editLight ? "Light" : "";
            for (const x of ["L", "Sat"]) Settings.set("fx", k + x + suf, 0.5);
        }
    }
    // строка с текстом (город): Enter — править, Enter — сохранить, Esc — отменить
    property bool editing: false
    property string draft: ""
    function startEdit(r) { draft = r.secret ? "" : String(valueOf(r) || ""); editing = true; }
    function endEdit(save) {
        if (!editing) return;
        const r = rows[sel];
        if (save && r && r.kind === "txt") {
            if (r.secret) { deeplSave.key = draft.replace(/[^A-Za-z0-9:\-]/g, ""); deeplSave.running = true; }
            else if (!r.num) Settings.set(r.sect, r.key, draft.trim());
            else if (/^-?\d+$/.test(draft.trim())) Settings.set(r.sect, r.key, parseInt(draft.trim(), 10));   // только целые пиксели
        }
        editing = false;
    }
    onSelChanged: endEdit(false)
    onSectChanged: endEdit(false)
    function toggle(r) {
        if (!r || r.kind === "hd") return;
        if (r.kind === "txt") { startEdit(r); return; }
        if (r.kind === "ch") { cycle(r, r.seg ? 0 : 1); return; }
        if (r.kind === "act") { runAct(r); return; }
        if (r.kind === "sw") Settings.set(r.sect, r.key, !on(r));
        else if (r.kind === "ord") Settings.set(r.grp, ordKey(r), !Settings.shown(r.grp, ordKey(r)));
    }
    function moveOrd(r, d) {
        const key = ordKey(r), i = r.slot, j = i + d;
        if (j < 0 || j >= Settings.orderOf(r.grp).length) return;
        lastMoved = key;
        Settings.moveIn(r.grp, key, d);
        sel = rows.findIndex(x => x.kind === "ord" && x.grp === r.grp && x.slot === j);      // выбор едет вместе с модулем
    }
    function nudge(r, d) {
        if (r.kind === "ord") { moveOrd(r, d); return; }
        if (r.kind === "ch") { cycle(r, d); return; }
        if (r.kind === "sw") { Settings.set(r.sect, r.key, d > 0); return; }
        if (r.kind === "act" || r.kind === "txt" || r.kind === "hd") return;
        const v = Math.max(fromOf(r), Math.min(toOf(r), Math.round((Number(valueOf(r)) + d * r.step) * 100) / 100));
        setSlider(r, v);
    }
    // ползунок; у авто-прозрачности минимум и максимум толкают друг друга — коридор не переворачивается
    function setSlider(r, v) {
        Settings.set(r.sect, keyOf(r), v);
        tintTheme(r);
        if (r.sect !== "fx") return;
        const num = k => Number(Settings.fx(k));
        const suf = /Light$/.test(keyOf(r)) ? "Light" : "", base = r.key;
        if (base === "autoMax") {
            for (const k of ["barOpacity", "winOpacity"]) if (num(k + suf) > v) Settings.set("fx", k + suf, v);
        } else if ((base === "barOpacity" || base === "winOpacity") && autoFor() && v > num("autoMax" + suf)) {
            Settings.set("fx", "autoMax" + suf, v);
        }
    }

    // окно существует только пока открыто (и пока доигрывает закрытие) — в остальное время не ест память
    LazyLoader {
        id: winLoader
        active: root.open || hideAnim.running
        PanelWindow {
            id: win
            visible: root.open || hideAnim.running
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-settings"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            Component { id: winFx; ThemeFx { spot: winSpot; itemX: 0; screenW: win.width } }
            Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
            Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }
            color: "transparent"

            MouseArea { anchors.fill: parent; onClicked: root.hide() }

            Item {
                id: keys
                focus: root.open
                Keys.onPressed: e => {
                    if (!root.open) { e.accepted = true; return; }   // закрывается — клавиши (и автоповтор Esc) игнорируем
                    root.mouseArmed = false;
                    const r = root.rows[root.sel];
                    if (root.editing) {   // ввод города
                        if (e.key === Qt.Key_Escape) root.endEdit(false);
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.endEdit(true);
                        else if (e.key === Qt.Key_Backspace) root.draft = root.draft.slice(0, -1);
                        else if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_U) root.draft = "";
                        else if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_V) pasteProc.running = true;
                        else if (e.text && e.text.length === 1 && e.text >= " " && root.draft.length < 120) root.draft += e.text;
                        e.accepted = true;
                        return;
                    }
                    if (e.key === Qt.Key_Escape) root.hide();
                    else if (e.key === Qt.Key_Tab || e.key === Qt.Key_PageDown) root.goSect(root.sect + 1);
                    else if (e.key === Qt.Key_Backtab || e.key === Qt.Key_PageUp) root.goSect(root.sect - 1);
                    else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9 && e.key - Qt.Key_1 < root.sections.length) root.goSect(e.key - Qt.Key_1);
                    else if (e.key === Qt.Key_Down || e.key === Qt.Key_J) root.move(1);
                    else if (e.key === Qt.Key_Up || e.key === Qt.Key_K) root.move(-1);
                    else if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.toggle(r);
                    else if (e.key === Qt.Key_Left || e.key === Qt.Key_H) root.nudge(r, -1);
                    else if (e.key === Qt.Key_Right || e.key === Qt.Key_L) root.nudge(r, 1);
                    else return;
                    e.accepted = true;
                }
            }

            Item {
                id: panel
                width: 900
                // авто-прозрачность (common/SpotDens.qml): где окно, раскрытое до конца
                SpotDens {
                    id: winSpot
                    key: "settings"; screen: win.screen
                    on: root.open
                    rect: [(win.width - panel.width) / 2 + panel.sideW, (win.height - panel.wantH) / 2, panel.width - panel.sideW, panel.wantH]   // без тёмной боковой колонки
                }
                readonly property int sideW: 250
                // высота постоянная (по колонке разделов): окно не растёт и не скачет при смене раздела,
                // длинный раздел проматывается колесом / полосой справа
                readonly property real wantH: Math.min(win.height - 80, root.sideH)
                property real fullH: wantH
                Behavior on fullH { enabled: root.p >= 1; NumberAnimation { duration: Fx.ms(260); easing.type: Easing.OutCubic } }
                height: root.roll >= 1 ? fullH : Math.max(2, Math.round(fullH * root.roll))
                clip: root.roll < 1
                // по центру экрана: при смене раздела окно растёт / сжимается одинаково вверх и вниз
                x: Math.round((parent.width - width) / 2)
                y: Math.round((parent.height - Math.min(win.height - 80, fullH)) / 2)
                MouseArea { anchors.fill: parent }   // клики внутри не закрывают

                // фон разворачивается вместе с рамкой (как у лаунчера)
                Rectangle { width: parent.width; height: parent.height; color: Theme.bg(0.6, winSpot); radius: Theme.radiusFor(width, height) }
                // левая колонка плотнее: серые названия разделов тонут на светлых обоях (левые углы — как у окна)
                Rectangle { width: panel.sideW; height: parent.height; color: Qt.rgba(0, 0, 0, 0.45)
                            topLeftRadius: Theme.radiusFor(panel.width, height); bottomLeftRadius: topLeftRadius }
                // рамка дорисовывается при открытии
                Shape {
                    id: frame
                    visible: !root.tui
                    opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    readonly property real per: 2 * (width + height)
                    ShapePath {
                        strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                        strokeStyle: root.p >= 1 ? ShapePath.SolidLine : ShapePath.DashLine
                        dashPattern: [frame.per + 2, frame.per + 2]
                        dashOffset: (frame.per + 2) * (1 - root.p)
                        startX: 0.5 + Theme.radiusFor(frame.width, frame.height); startY: 0.5
                        PathPolyline { readonly property real rr: Theme.radiusFor(frame.width, frame.height)
                                       path: Theme.roundRectPath(0.5, 0.5, frame.width - 0.5, frame.height - 0.5, rr, 0.5 + rr, 0.5 + rr) }
                    }
                }
                // уголки-скобки
                Repeater {
                    model: root.tui || Theme.hyprRounding > 0 || Settings.fx("corners") !== true ? 0 : 4   // уголки-скобки — только у квадратных окон: при скруглении Hyprland их нет
                    Item {
                        required property int index
                        readonly property bool r: index % 2 === 1
                        readonly property bool b: index > 1
                        x: r ? panel.width - 12 : -2; y: b ? panel.height - 12 : -2
                        width: 14; height: 14
                        Rectangle { x: parent.r ? 12 : 0; y: 0; width: 2; height: 14; color: Theme.ink("#ffffff"); opacity: Fx.frameOpacity }
                        Rectangle { x: 0; y: parent.b ? 12 : 0; width: 14; height: 2; color: Theme.ink("#ffffff"); opacity: Fx.frameOpacity }
                    }
                }

                Item {
                id: inner
                width: panel.width; height: panel.fullH
                y: 0
                // ---- слева: Glyph и разделы ----
                Item {
                    id: side
                    visible: !root.tui
                    x: 28; y: 18
                    width: panel.sideW - 28
                    height: panel.fullH - 36
                    Text {
                        id: brand
                        text: root.scr("Glyph", root.rv)
                        color: Theme.ink("#ffffff")
                        font.family: root.serif; font.pixelSize: 96
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Text {
                        id: brandSub
                        y: brand.height
                        text: "Settings"
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 12
                    }
                    Item {
                        id: sectList
                        y: 124
                        width: parent.width
                        height: root.sectY(root.sections.length - 1) + 40
                        Rectangle {   // плашка выбранного раздела едет за выбором
                            x: -10
                            y: root.sectY(root.sect) + 2
                            width: parent.width + 2; height: 36
                            color: Theme.ink("#ffffff"); opacity: 0.07
                            Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                        }
                        Rectangle {   // белая черта слева от выбранного
                            x: -10
                            y: root.sectY(root.sect) + 2
                            width: 2; height: 36
                            color: Theme.ink("#ffffff")
                            Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                        }
                        Repeater {
                            model: root.sections
                            Item {
                                id: si
                                required property var modelData
                                required property int index
                                readonly property bool cur: root.sect === index
                                readonly property real rp: Math.max(0, Math.min(1, root.rv * (1 + 0.06 * root.sections.length) - 0.06 * index))
                                y: root.sectY(index)
                                width: sectList.width; height: 40
                                opacity: rp
                                transform: Translate { x: Math.round(-12 * (1 - si.rp)) }
                                Text {
                                    id: siLabel
                                    x: si.cur ? 6 : 0
                                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: si.modelData.label
                                    color: si.cur || siMa.containsMouse ? Theme.ink("#ffffff") : root.dimColor
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    font.family: root.serif; font.pixelSize: 32
                                    font.hintingPreference: Font.PreferFullHinting
                                    renderType: Text.NativeRendering
                                }
                                Text {   // клавиша раздела: на линии текста названия, не у самого края
                                    anchors.right: parent.right; anchors.rightMargin: 14
                                    anchors.baseline: siLabel.baseline
                                    text: String(si.index + 1)
                                    color: si.cur ? Theme.ink("#ffffff") : root.dimColor; opacity: si.cur ? 0.9 : 0.45
                                    Behavior on opacity { NumberAnimation { duration: 140 } }
                                    font.family: root.fontName; font.pixelSize: 14
                                    font.hintingPreference: Font.PreferFullHinting
                                    renderType: Text.NativeRendering
                                }
                                MouseArea {
                                    id: siMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.goSect(si.index)
                                }
                            }
                        }
                    }
                    Text {   // подсказка по клавишам — внизу колонки
                        anchors.bottom: parent.bottom
                        text: "tab / 1-" + root.sections.length + "  section\n↑↓  select\nspace  toggle\n←→  adjust / move\nesc  close"
                        color: root.dimColor; opacity: 0.8
                        lineHeight: 1.25
                        font.family: root.fontName; font.pixelSize: 12
                    }
                }
                Rectangle {   // разделитель колонок: дорисовывается сверху вниз (в tui — от рамки до статусной строки)
                    x: panel.sideW; y: root.tui ? 0 : 18
                    width: 1; height: (root.tui ? panel.fullH - root.statusH : panel.fullH - 36) * Math.min(1, root.p * 1.4)
                    color: root.dimColor; opacity: 0.5
                }

                // ================= TUI =================
                // рамка: скругление и его форма — как у окон Hyprland (Theme.roundRectPath), разрыв под заголовок
                Shape {
                    id: tframe
                    visible: root.tui
                    opacity: Fx.frameOpacity
                    width: panel.width; height: panel.fullH
                    preferredRendererType: Shape.CurveRenderer
                    readonly property real tx0: 16
                    readonly property real tx1: tx0 + tTitle.implicitWidth + 6
                    readonly property real per: 2 * (width + height)
                    ShapePath {
                        strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                        strokeStyle: root.p >= 1 ? ShapePath.SolidLine : ShapePath.DashLine
                        dashPattern: [tframe.per + 2, tframe.per + 2]
                        dashOffset: (tframe.per + 2) * (1 - root.p)
                        startX: tframe.tx1; startY: 0.5
                        PathPolyline { path: Theme.roundRectPath(0.5, 0.5, tframe.width - 0.5, tframe.height - 0.5,
                                                                 Math.min(Theme.hyprRounding, tframe.height / 2), tframe.tx0, tframe.tx1) }
                    }
                }
                Rectangle {   // над рамкой фона нет — подложка под верхнюю половину заголовка
                    visible: root.tui
                    x: tTitle.x - 3; y: tTitle.y
                    width: tTitle.width + 6; height: -tTitle.y
                    topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius   // верх — по скруглению Hyprland
                    color: Theme.bg(0.6, winSpot)
                }
                Text {   // заголовок на верхней линии рамки
                    id: tTitle
                    visible: root.tui
                    x: tframe.tx0 + 3
                    y: -Math.round(implicitHeight / 2)
                    text: root.scr("[ GLYPH · SETTINGS ]", root.rv)
                    color: root.fgColor
                    font.family: root.fontName; font.pixelSize: root.fs; font.bold: true
                }
                // разделы слева: номер и имя, выбранный — светлой плашкой во всю колонку (как строка в лаунчере)
                Column {
                    visible: root.tui
                    x: 1; y: 24
                    width: panel.sideW - 1
                    Repeater {
                        model: root.sections
                        Item {
                            id: ts
                            required property var modelData
                            required property int index
                            readonly property bool cur: root.sect === index
                            readonly property real rp: Math.max(0, Math.min(1, root.rv * (1 + 0.06 * root.sections.length) - 0.06 * index))
                            width: parent.width; height: 32
                            opacity: rp
                            property real hp: cur ? 1 : 0
                            Behavior on hp { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            Rectangle { width: parent.width * ts.hp; height: parent.height; color: root.fgColor; visible: ts.hp > 0 }
                            Text {
                                x: 20; anchors.verticalCenter: parent.verticalCenter
                                text: root.scr(String(ts.index + 1), ts.rp)
                                color: ts.hp > 0.5 ? "#000000" : root.dimColor
                                font.family: root.fontName; font.pixelSize: root.fs; font.bold: ts.cur
                            }
                            Text {
                                x: 48; anchors.verticalCenter: parent.verticalCenter
                                text: root.scr(ts.modelData.label, ts.rp)
                                color: ts.hp > 0.5 ? "#000000" : tsMa.containsMouse ? Theme.ink("#ffffff") : root.fgColor
                                font.family: root.fontName; font.pixelSize: root.fs; font.bold: true
                            }
                            MouseArea {
                                id: tsMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.goSect(ts.index)
                            }
                        }
                    }
                }
                // заголовок раздела строкой: имя ярко, пояснение серым, под ними линия до рамки
                Item {
                    visible: root.tui
                    x: panel.sideW; y: 0
                    width: panel.width - panel.sideW; height: root.headH
                    Row {
                        x: 28; y: 22
                        spacing: 16
                        Text {
                            text: root.scr(root.sections[root.sect].label, Math.min(root.rv, root.sp))
                            color: Theme.ink("#ffffff")
                            font.family: root.fontName; font.pixelSize: root.fs; font.bold: true
                        }
                        Text {
                            text: root.scr(root.sections[root.sect].hint, Math.min(root.rv, root.sp))
                            color: root.dimColor
                            font.family: root.fontName; font.pixelSize: root.fs
                        }
                    }
                    Rectangle { y: root.headH - 6; width: parent.width * Math.min(1, root.p * 1.3); height: 1; color: root.dimColor; opacity: 0.6 }
                }
                // статусная строка: [SETTINGS] клавиши ··· раздел и номер
                Item {
                    visible: root.tui
                    y: panel.fullH - root.statusH
                    width: panel.width; height: root.statusH
                    opacity: Math.min(1, root.rv * 1.5)
                    Rectangle { width: parent.width; height: 1; color: root.dimColor; opacity: 0.6 }
                    Row {
                        x: 16; anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            width: tsChip.implicitWidth + 18; height: 24
                            color: root.fgColor
                            Text { id: tsChip; anchors.centerIn: parent; text: "SETTINGS"; color: "#000000"
                                   font.family: root.fontName; font.pixelSize: root.fs; font.bold: true }
                        }
                        Item { width: 18; height: 1 }
                        Repeater {
                            model: root.editing ? [["enter", "save"], ["esc", "cancel"], ["ctrl+v", "paste"], ["ctrl+u", "clear"]]
                                 : [["tab", "section"], ["↑↓", "move"], ["space", "toggle"], ["←→", "adjust"], ["esc", "close"]]
                            Row {
                                required property var modelData
                                anchors.verticalCenter: parent.verticalCenter
                                Text { text: modelData[0]; color: root.fgColor; font.family: root.fontName; font.pixelSize: root.fs; font.bold: true }
                                Text { text: " " + modelData[1] + "   "; color: root.dimColor; font.family: root.fontName; font.pixelSize: root.fs }
                            }
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: tsPos.implicitWidth + 18; height: 24
                        color: root.fgColor
                        Text { id: tsPos; anchors.centerIn: parent; color: "#000000"
                               text: (root.sect + 1) + "/" + root.sections.length
                               font.family: root.fontName; font.pixelSize: root.fs; font.bold: true }
                    }
                }

                // ---- справа: заголовок выбранного раздела ----
                Column {
                    id: head
                    visible: !root.tui
                    x: panel.sideW + 28; y: 18
                    width: panel.width - panel.sideW - 56   // текст не вылезает за рамку
                    Text {
                        text: root.scr(root.sections[root.sect].label, Math.min(root.rv, root.sp))
                        color: Theme.ink("#ffffff")
                        font.family: root.serif; font.pixelSize: 64
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Text {
                        width: parent.width
                        text: root.sections[root.sect].hint
                        color: root.dimColor
                        opacity: root.sp
                        elide: Text.ElideRight
                        font.family: root.fontName; font.pixelSize: 14
                    }
                }

                Flickable {
                    id: flick
                    x: panel.sideW + 28; y: root.headH
                    width: panel.width - panel.sideW - 56
                    height: panel.fullH - y - root.tipH - 8 - root.statusH
                    contentHeight: body.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    // выбранная строка всегда в кадре
                    function ensure(it) { if (it) ensureY(it.y, it.height); }
                    // плавно — только сама подкрутка к выбранной строке; колесо и полоса двигают напрямую
                    // (Behavior на contentY спорил с прокруткой Flickable: полоса и строки расходились)
                    function ensureY(y, h) {
                        const max = Math.max(0, contentHeight - height);
                        let to = contentY;
                        if (y < contentY) to = y;
                        else if (y + h > contentY + height) to = y + h - height;
                        to = Math.max(0, Math.min(max, to));
                        if (to === contentY) return;
                        ensureAnim.stop(); ensureAnim.to = to; ensureAnim.start();
                    }
                    NumberAnimation { id: ensureAnim; target: flick; property: "contentY"; duration: 160; easing.type: Easing.OutCubic }
                    Connections { target: root; function onResetScroll() { ensureAnim.stop(); flick.contentY = 0; } }
                    onMovementStarted: ensureAnim.stop()

                    Column {
                        id: body
                        width: flick.width
                        Repeater {
                            id: rep
                            model: root.rows
                            Item {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property var r: modelData
                                readonly property bool isHead: r.kind === "hd"
                                readonly property bool cur: root.sel === index
                                readonly property bool active: {
                                    const dep = root.depOf(r);   // у строк «по теме» — ключ своей темы
                                    if (!dep) return true;
                                    if (typeof dep === "function") return dep();
                                    const ne = dep.indexOf("!=");
                                    if (ne > 0) return String(Settings.get(r.sect, dep.slice(0, ne))) !== dep.slice(ne + 2);
                                    const eq = dep.indexOf("=");
                                    if (eq > 0) return String(Settings.get(r.sect, dep.slice(0, eq))) === dep.slice(eq + 1);
                                    return Settings.get(r.sect, dep) !== false;
                                }
                                width: body.width
                                height: root.rowH(r)
                                // появление строк лесенкой (и при открытии, и при смене раздела)
                                readonly property real rp: root.rowP(index)
                                opacity: rp * (active ? 1 : 0.4)
                                Behavior on opacity { enabled: root.p >= 1; NumberAnimation { duration: 200 } }
                                transform: Translate { x: Math.round(14 * (1 - row.rp)) }
                                onCurChanged: if (cur && row.r.kind !== "ord") flick.ensure(row)

                                // ---- подзаголовок: «fonts ────» ----
                                Text {
                                    id: hdTag
                                    visible: row.isHead
                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                                    x: 8
                                    text: row.isHead ? root.scr(row.r.label, row.rp) : ""
                                    color: Theme.ink("#ffffff")
                                    // пиксельный serif, как заголовки, но вдвое меньше главного (64): чёткий на кратных 16
                                    font.family: root.serif; font.pixelSize: 32
                                    font.hintingPreference: Font.PreferFullHinting
                                    renderType: Text.NativeRendering
                                }
                                Rectangle {
                                    visible: row.isHead
                                    x: hdTag.x + hdTag.implicitWidth + 10
                                    anchors.verticalCenter: hdTag.verticalCenter
                                    width: Math.max(0, (parent.width - x - 8) * row.rp); height: 1
                                    color: root.dimColor; opacity: 0.35
                                }

                                // ---- строка настройки ----
                                Rectangle {   // подсветка выбранной: выезжает слева
                                    visible: !row.isHead && row.r.kind !== "ord"
                                    y: 2; height: parent.height - 4
                                    width: row.cur ? parent.width : 0
                                    color: Theme.ink("#ffffff"); opacity: 0.07
                                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                                Text {
                                    visible: !row.isHead && row.r.kind !== "ord"
                                    x: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    // labelAuto — подпись в авто-прозрачности (ползунки становятся границами)
                                    text: (row.cur ? "> " : "  ") + ((root.autoFor() && row.r.labelAuto) || row.r.label || "")
                                    color: row.cur ? Theme.ink("#ffffff") : root.fgColor
                                    font.family: root.fontName; font.pixelSize: root.fs
                                }
                                Row {   // выбор из вариантов: ‹ compact › — значение меняется сквозь шум
                                    id: chRow
                                    visible: row.r.kind === "ch" && !row.r.seg
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8
                                    readonly property string val: row.r.kind === "ch" ? String(root.valueOf(row.r)) : ""
                                    property real g: 1
                                    onValChanged: if (root.p >= 1) chAnim.restart()
                                    NumberAnimation { id: chAnim; target: chRow; property: "g"; from: 0; to: 1; duration: 300 }
                                    Rectangle {   // образец цвета (оттенок бара): в светлой теме шейдер окна высветлит его так же, как бар
                                        visible: !!row.r.swatch
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: root.fs * 2; height: Math.round(root.fs * 0.8)
                                        color: row.r.swatch === "text" ? root.fgColor : Theme.asSeen(Theme.tintAt(row.r.swatch, root.editLight ? 1 : 0).seen)   // той темы, которую правят
                                        border.width: 1; border.color: root.dimColor
                                    }
                                    Repeater {
                                        model: [-1, 0, 1]
                                        Text {
                                            required property int modelData
                                            anchors.verticalCenter: parent.verticalCenter
                                            // длинные значения (названия шрифтов) — шире, но не больше 30 символов, дальше «…»
                                            width: modelData === 0 ? Math.min(30 * 9, Math.max(9 * 9, implicitWidth)) : implicitWidth
                                            elide: modelData === 0 ? Text.ElideRight : Text.ElideNone
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData < 0 ? "‹" : modelData > 0 ? "›" : root.scr(chRow.val, chRow.g)
                                            color: modelData === 0 ? (row.cur ? Theme.ink("#ffffff") : root.fgColor) : chMa.containsMouse ? Theme.ink("#ffffff") : row.cur ? root.fgColor : root.dimColor
                                            font.family: root.fontName; font.pixelSize: root.fs
                                            scale: modelData !== 0 && chMa.pressed ? 0.8 : 1
                                            Behavior on scale { NumberAnimation { duration: 120 } }
                                            MouseArea {
                                                id: chMa
                                                anchors.fill: parent; anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { root.sel = row.index; root.cycle(row.r, parent.modelData === 0 ? 1 : parent.modelData); }
                                            }
                                        }
                                    }
                                }
                                Row {   // текст: значение, при правке — черновик с блочным курсором
                                    visible: row.r.kind === "txt"
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    readonly property bool ed: root.editing && row.cur
                                    readonly property string val: row.r.kind === "txt" ? String(root.valueOf(row.r) || "") : ""
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: parent.ed ? "[ " + root.draft : parent.val ? "[ " + parent.val + " ]" : (row.r.placeholder || "") + "  ›"
                                        color: parent.ed || row.cur ? Theme.ink("#ffffff") : parent.val ? root.fgColor : root.dimColor
                                        font.family: root.fontName; font.pixelSize: root.fs
                                    }
                                    Rectangle {
                                        visible: parent.ed
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.round(root.fs * 0.55); height: root.fs
                                        color: Theme.ink("#ffffff")
                                        SequentialAnimation on opacity { running: parent.visible; loops: Animation.Infinite
                                            NumberAnimation { to: 0; duration: 0 } PauseAnimation { duration: 530 }
                                            NumberAnimation { to: 1; duration: 0 } PauseAnimation { duration: 530 } }
                                    }
                                    Text {
                                        visible: parent.ed
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: " ]"
                                        color: Theme.ink("#ffffff")
                                        font.family: root.fontName; font.pixelSize: root.fs
                                    }
                                }
                                Text {   // действие: текущее значение и стрелка
                                    visible: row.r.kind === "act"
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (row.r.valueText ? row.r.valueText() : "") + "  ›"
                                    color: row.cur ? Theme.ink("#ffffff") : root.dimColor
                                    font.family: root.fontName; font.pixelSize: root.fs
                                }
                                // две стороны: «dark [■    ] light» — квадрат переезжает к выбранной, она горит белым
                                Row {
                                    id: segRow
                                    visible: !!row.r.seg
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10
                                    readonly property bool onRight: !!row.r.seg && String(root.valueOf(row.r)) === row.r.opts[1]
                                    Repeater {
                                        model: 3
                                        Item {
                                            id: segIt
                                            required property int index
                                            readonly property bool track: index === 1
                                            readonly property bool picked: !track && (index === 2) === segRow.onRight
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: track ? 52 : segTxt.implicitWidth; height: 18
                                            Text {
                                                id: segTxt
                                                visible: !segIt.track
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: segIt.track || !row.r.seg ? "" : row.r.opts[segIt.index === 2 ? 1 : 0]
                                                color: segIt.picked ? Theme.ink("#ffffff") : segMa.containsMouse ? root.fgColor : root.dimColor
                                                Behavior on color { ColorAnimation { duration: 180 } }
                                                font.family: root.fontName; font.pixelSize: root.fs
                                                font.bold: segIt.picked
                                            }
                                            Rectangle {   // дорожка
                                                visible: segIt.track
                                                anchors.fill: parent
                                                color: "transparent"
                                                border.width: 1
                                                border.color: row.cur || segMa.containsMouse ? root.fgColor : root.dimColor
                                                Behavior on border.color { ColorAnimation { duration: 160 } }
                                                Rectangle {
                                                    id: segKnob
                                                    property real k: segRow.onRight ? 1 : 0
                                                    Behavior on k { NumberAnimation { duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
                                                    width: 12; height: 12; y: 3
                                                    x: 3 + (parent.width - 6 - width) * k
                                                    color: row.cur ? Theme.ink("#ffffff") : root.fgColor
                                                    Behavior on color { ColorAnimation { duration: 160 } }
                                                }
                                            }
                                            MouseArea {
                                                id: segMa
                                                anchors.fill: parent; anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { root.mouseArmed = true; root.sel = row.index; root.cycle(row.r, segIt.track ? 0 : segIt.index === 2 ? 1 : -1); }
                                            }
                                        }
                                    }
                                }
                                SwitchFx {
                                    visible: row.r.kind === "sw"
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    on: row.r.kind === "sw" && root.on(row.r)
                                    hot: row.cur
                                    fg: root.fgColor
                                }
                                SliderFx {
                                    visible: row.r.kind === "sl"
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    from: root.fromOf(row.r); to: root.toOf(row.r); step: row.r.step || 0.05
                                    value: row.r.kind === "sl" ? Number(root.valueOf(row.r)) : 0
                                    hot: row.cur
                                    fg: root.fgColor; fontName: root.fontName; fontSize: root.fs
                                    onMoved: v => { root.sel = row.index; root.setSlider(row.r, v); }
                                }
                                MouseArea {
                                    visible: !row.isHead && (row.r.kind === "sw" || row.r.kind === "ch" || row.r.kind === "act" || row.r.kind === "txt")
                                    anchors.fill: parent
                                    z: -1
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: if (root.mouseArmed) root.sel = row.index
                                    onPositionChanged: m => { if (root.mouseAt(mapToItem(null, m.x, m.y)) && root.sel !== row.index) root.sel = row.index; }
                                    onClicked: { root.mouseArmed = true; root.sel = row.index; root.toggle(row.r); }
                                }
                                HoverHandler {
                                    enabled: row.r.kind === "sl"
                                    onHoveredChanged: if (hovered && root.mouseArmed) root.sel = row.index
                                    onPointChanged: if (hovered && root.mouseAt(point.scenePosition) && root.sel !== row.index) root.sel = row.index
                                }
                            }
                        }
                    }
                    // строки раздела Bar: каждая едет на новое место с пружиной, по пути рассыпается в шум
                    // и собирается обратно, по ней пробегает вспышка; соседняя уступает место так же
                    Repeater {
                    model: root.ordGroups
                    Item {
                        id: ordLayer
                        required property var modelData
                        readonly property string grp: modelData.grp
                        readonly property int firstRow: modelData.first
                        readonly property Item first: rep.count > firstRow ? rep.itemAt(firstRow) : null
                        y: first ? first.y : 0
                        width: body.width
                        height: Settings.keysOf(grp).length * 30
                        Repeater {
                            model: Settings.keysOf(ordLayer.grp)
                            Item {
                                id: od
                                required property string modelData
                                readonly property string key: modelData
                                readonly property int pos: Settings.orderOf(ordLayer.grp).indexOf(key)
                                readonly property var slotRow: ({ kind: "ord", grp: ordLayer.grp, slot: pos })
                                readonly property int rowIndex: ordLayer.firstRow + pos
                                readonly property bool cur: root.sel === rowIndex
                                readonly property bool shown: Settings.shown(ordLayer.grp, key)
                                readonly property real rp: root.rowP(rowIndex)
                                width: ordLayer.width
                                height: 30
                                readonly property bool dragging: root.dragKey === key
                                property real dragY: 0
                                y: dragging ? dragY : pos * 30
                                z: dragging ? 4 : root.lastMoved === key ? 3 : cur ? 2 : 1
                                Behavior on y { enabled: root.p >= 1 && root.sp >= 1 && !od.dragging; NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
                                opacity: rp
                                transform: Translate { x: Math.round(14 * (1 - od.rp)) }
                                property real g: 0          // 1 → 0: шум и вспышка после перестановки
                                NumberAnimation { id: gAnim; target: od; property: "g"; from: 1; to: 0; duration: 460; easing.type: Easing.OutCubic }
                                onPosChanged: if (root.p >= 1 && root.sp >= 1 && !dragging) gAnim.restart()
                                onCurChanged: if (cur) flick.ensureY(ordLayer.y + pos * 30, 30)
                                // тот, кого двигают, слегка «приподнят»: ярче и чуть шире
                                scale: 1 + 0.02 * g * (root.lastMoved === key ? 1 : 0)

                                Rectangle {   // подсветка выбранной (у перетаскиваемой — ярче)
                                    y: 2; height: parent.height - 4
                                    width: od.cur || od.dragging ? parent.width : 0
                                    color: Theme.ink("#ffffff"); opacity: od.dragging ? 0.14 : 0.07
                                    border.width: od.dragging ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.5)
                                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {   // вспышка: пробегает слева направо и гаснет
                                    visible: od.g > 0
                                    y: 2; height: parent.height - 4
                                    x: parent.width * (1 - od.g) * 0.85
                                    width: parent.width * 0.15
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: "transparent" }
                                        GradientStop { position: 1; color: Theme.ink("#ffffff") }
                                    }
                                    opacity: 0.35 * od.g
                                }
                                Text {
                                    x: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (od.cur ? "> " : "  ") + root.scr(root.names[od.key] || od.key, 1 - od.g)
                                    color: od.cur || od.g > 0.3 ? Theme.ink("#ffffff") : od.shown ? root.fgColor : root.dimColor
                                    Behavior on color { ColorAnimation { duration: 160 } }
                                    font.family: root.fontName; font.pixelSize: root.fs
                                }
                                // клик — вкл/выкл; зажать и тащить — переставить (соседи уступают место)
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: od.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    property real grabDy: 0
                                    property real pressY: 0
                                    property bool moved: false
                                    onEntered: if (!root.dragKey && root.mouseArmed) root.sel = od.rowIndex
                                    onPressed: m => { pressY = m.y; grabDy = m.y; moved = false; }
                                    onPositionChanged: m => {
                                        if (!pressed) { if (!root.dragKey && root.mouseAt(mapToItem(null, m.x, m.y)) && root.sel !== od.rowIndex) root.sel = od.rowIndex; return; }
                                        if (!moved && Math.abs(m.y - pressY) < 6) return;
                                        const ly = mapToItem(ordLayer, m.x, m.y).y;
                                        if (!moved) { moved = true; root.sel = od.rowIndex; root.dragKey = od.key; }
                                        const n = Settings.orderOf(ordLayer.grp).length;
                                        od.dragY = Math.max(-6, Math.min((n - 1) * 30 + 6, ly - grabDy));
                                        const target = Math.max(0, Math.min(n - 1, Math.round(od.dragY / 30)));
                                        let guard = n;
                                        while (od.pos !== target && guard-- > 0)
                                            root.moveOrd(od.slotRow, target > od.pos ? 1 : -1);
                                    }
                                    onReleased: if (moved) { root.dragKey = ""; root.lastMoved = od.key; gAnim.restart(); }
                                    onCanceled: root.dragKey = ""
                                    onClicked: if (!moved) { root.sel = od.rowIndex; root.toggle(od.slotRow); }
                                }
                                Row {
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.scr(String(od.pos + 1).padStart(2, "0"), 1 - od.g)
                                        color: root.dimColor
                                        font.family: root.fontName; font.pixelSize: root.fs
                                    }
                                    Repeater {
                                        model: [{ t: "▲", d: -1 }, { t: "▼", d: 1 }]
                                        Text {
                                            required property var modelData
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.t
                                            color: arrowMa.containsMouse ? Theme.ink("#ffffff") : od.cur ? root.fgColor : root.dimColor
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            font.family: root.fontName; font.pixelSize: root.fs
                                            scale: arrowMa.pressed ? 0.8 : arrowMa.containsMouse ? 1.25 : 1
                                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                                            MouseArea {
                                                id: arrowMa
                                                anchors.fill: parent; anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { root.sel = od.rowIndex; root.moveOrd(od.slotRow, parent.modelData.d); }
                                            }
                                        }
                                    }
                                    SwitchFx {
                                        anchors.verticalCenter: parent.verticalCenter
                                        on: od.shown
                                        hot: od.cur
                                        fg: root.fgColor
                                    }
                                }
                            }
                        }
                    }
                    }
                }
                // ---- полоса прокрутки: тонкая линия-дорожка и ползунок с уголками, как у рамок окон ----
                // видна, только когда страница не влезает; тянуть мышью, клик по дорожке — страница вверх/вниз
                Item {
                    id: sbar
                    readonly property real over: flick.contentHeight - flick.height
                    readonly property bool need: over > 1
                    readonly property bool hot: sbMa.containsMouse || sbMa.pressed
                    x: flick.x + flick.width + 8
                    y: flick.y
                    width: 12
                    height: flick.height
                    opacity: need ? (hot || flick.moving || sbFlash.running ? 1 : 0.8) * root.sp : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    visible: opacity > 0.01
                    // крутанули колесом / сменили строку — полоса ненадолго ярче
                    Connections { target: flick; function onContentYChanged() { sbFlash.restart(); } }
                    Timer { id: sbFlash; interval: 700 }
                    readonly property real thumbH: Math.max(24, height * Math.min(1, flick.visibleArea.heightRatio))
                    // доля прокрутки — по самому Flickable: 0 вверху, 1 — упёрлись в низ
                    readonly property real frac: need ? Math.max(0, Math.min(1, flick.contentY / over)) : 0
                    readonly property real thumbY: (height - thumbH) * frac
                    Rectangle {   // дорожка
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 1; height: parent.height
                        color: root.dimColor; opacity: 0.4
                    }
                    Item {   // ползунок
                        id: thumb
                        y: sbar.thumbY
                        width: parent.width; height: sbar.thumbH
                        readonly property color c: sbar.hot ? Theme.ink("#ffffff") : root.fgColor
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: sbar.hot ? 4 : 2; height: parent.height
                            color: thumb.c
                            Behavior on width { NumberAnimation { duration: 120 } }
                        }
                        // уголки сверху и снизу
                        Rectangle { y: 0; width: parent.width; height: 1; color: thumb.c; opacity: 0.7 }
                        Rectangle { y: parent.height - 1; width: parent.width; height: 1; color: thumb.c; opacity: 0.7 }
                    }
                    MouseArea {
                        id: sbMa
                        anchors.fill: parent; anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        property real grab: -1       // где схватили ползунок (px от его верха); -1 — клик мимо
                        function toY(my) {
                            const f = (my - 4 - grab) / Math.max(1, sbar.height - sbar.thumbH);
                            ensureAnim.stop();
                            flick.contentY = Math.max(0, Math.min(1, f)) * sbar.over;
                        }
                        onPressed: m => {
                            const y = m.y - 4;
                            if (y >= sbar.thumbY && y <= sbar.thumbY + sbar.thumbH) grab = y - sbar.thumbY;
                            else {
                                grab = -1;
                                const page = flick.height * 0.9;
                                flick.contentY = Math.max(0, Math.min(sbar.over, flick.contentY + (y < sbar.thumbY ? -page : page)));
                            }
                        }
                        onPositionChanged: m => { if (pressed && grab >= 0) toY(m.y); }
                        onReleased: grab = -1
                        onWheel: w => { flick.contentY = Math.max(0, Math.min(sbar.over, flick.contentY - w.angleDelta.y)); }
                    }
                }
                // ---- пояснение выбранной строки ----
                Item {
                    id: tip
                    x: panel.sideW + 28
                    y: panel.fullH - root.tipH - 4 - root.statusH
                    width: panel.width - panel.sideW - 56
                    height: root.tipH
                    readonly property var cur: root.rows[root.sel] || null
                    readonly property string text: !cur ? ""
                        : cur.kind === "ord" ? "space: show / hide    ←→ or drag: move"
                        : cur.tip || ""
                    Rectangle { width: parent.width * root.p; height: 1; color: root.dimColor; opacity: 0.35 }
                    Text {
                        id: tipText
                        y: 12
                        width: parent.width
                        property string shown: tip.text
                        property real g: 1
                        onShownChanged: if (root.p >= 1) tipAnim.restart()
                        NumberAnimation { id: tipAnim; target: tipText; property: "g"; from: 0; to: 1; duration: Fx.ms(220) }
                        text: root.scr(shown, g)
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: root.dimColor
                        opacity: root.sp
                        font.family: root.fontName; font.pixelSize: 14
                    }
                }
                }   // inner
            }
        }
    }   // LazyLoader
}
