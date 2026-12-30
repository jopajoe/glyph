pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "ink.js" as Ink

// Светлая/тёмная тема по времени суток + живой переход (шейдер themewin.frag).
// Светлая = "инверсия яркости" тёмной палитры: оттенки сохраняются.
// Режим общий для всех qs-процессов: хранится в файле ~/.local/state/qs-theme.
Singleton {
    id: theme

    // ---- настройки ----
    // расписание авто-режима (меняется из меню темы в баре, ПКМ по кнопке; хранится в ~/.local/state/qs-theme-hours)
    property real lightFrom: 8            // с какого часа светлая (дробное: 7.5 = 7:30)
    property real lightTo: 20             // с какого часа тёмная
    readonly property int wipeMs: 1400    // длительность перекраски
    readonly property real band: 160      // ширина полосы волны (халфтон-точки растут), px

    // ---- режим: auto | light | dark | wallpaper ----
    // wallpaper — по обоям: светлые обои -> светлая тема, тёмные -> тёмная (средняя яркость из wallcolors.py)
    readonly property var modes: ["auto", "light", "dark", "wallpaper"]
    property string mode: "auto"
    // файл: режим, а для wallpaper ещё и последняя тема по обоям — чтобы при запуске не мигать, пока обои считаются
    function saveMode() { modeFile.setText(mode + (mode === "wallpaper" ? " " + (wallLight ? "light" : "dark") : "") + "\n"); }
    function setMode(m) { mode = m; saveMode(); }
    function cycle() { setMode(modes[(modes.indexOf(mode) + 1) % modes.length]); }
    function readMode(t) {
        const w = String(t).trim().split(/\s+/);
        if (modes.includes(w[0])) mode = w[0];
        if (w[0] === "wallpaper" && (w[1] === "light" || w[1] === "dark")) wallLight = w[1] === "light";
    }
    // светлые ли обои: с запасом (0.45..0.55 — остаётся как было), чтобы средние обои не дёргали тему
    property bool wallLight: false
    function updWallLight() {
        if (!wall.ok || wall.light === undefined) return;
        const v = wall.light > 0.55 ? true : wall.light < 0.45 ? false : wallLight;
        if (v !== wallLight) { wallLight = v; if (mode === "wallpaper") saveMode(); }
    }
    onWallChanged: updWallLight()
    function toggle() { setMode(light ? "dark" : "light"); }
    FileView {
        id: modeFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-theme"
        watchChanges: true
        blockLoading: true        // режим известен сразу при старте — без лишней анимации
        printErrors: false
        onFileChanged: reload()
        onLoaded: theme.readMode(text())
    }

    // часы общие для всех qs-процессов, как и режим: файл "8 20"
    function setHours(from, to) {
        const norm = h => Math.round(((h % 24) + 24) % 24 * 2) / 2;   // 0..23.5, шаг 30 мин
        lightFrom = norm(from); lightTo = norm(to);
        hoursFile.setText(lightFrom + " " + lightTo + "\n");
    }
    function fmtHour(h) { return String(Math.floor(h)).padStart(2, "0") + ":" + (h % 1 ? "30" : "00"); }
    function loadHours(t) {
        const a = String(t).trim().split(/\s+/).map(Number);
        if (a.length === 2 && a.every(x => isFinite(x) && x >= 0 && x < 24)) { lightFrom = a[0]; lightTo = a[1]; }
    }
    FileView {
        id: hoursFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-theme-hours"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: theme.loadHours(text())
    }

    // ---- состояние ----
    property real hour: 0
    // светлая с lightFrom до lightTo; если lightFrom позже lightTo — интервал через полночь
    readonly property bool day: lightFrom === lightTo ? false
        : lightFrom < lightTo ? hour >= lightFrom && hour < lightTo
        : hour >= lightFrom || hour < lightTo
    readonly property bool wantLight: mode === "light" || (mode === "auto" && day) || (mode === "wallpaper" && wallLight)
    readonly property bool light: toL > 0.5          // куда идём / где стоим

    property real fromL: 0
    property real toL: 0
    property real wipe: 1
    property real seed: 0
    readonly property real k: fromL + (toL - fromL) * wipe   // 0 тёмная .. 1 светлая (без учёта позиции)
    // шейдер нужен, только если что-то светлое или идёт переход — в тёмной теме слой выключен
    readonly property bool fxActive: fromL > 0 || toL > 0 || wipeAnim.running

    // где сейчас граница перехода и какая тема в точке gx экрана
    function stateAt(gx, screenW) {
        const edge = wipe * (screenW + 2 * band) - band;
        return gx < edge ? toL : fromL;
    }
    // цветной цвет (красные значки и т.п.) в светлой точке экрана заранее выворачивается так,
    // что после шейдера окна выходит родной оттенок (как ThemeKeep для иконок); серые/белые не трогаем —
    // им положено перевернуться вместе с темой. gx — x элемента на экране.
    function keep(c, gx, screenW) {
        if (!fxActive || stateAt(gx, screenW) < 0.5) return c;
        // оттенок текста — не «цветной значок»: он уже посчитан под светлую тему
        if (inkKey && ["#e6e6e6", "#ffffff", "#8a8a8a"].some(x => Qt.colorEqual(c, ink(x)))) return c;
        c = Qt.lighter(c, 1);                 // строка "#rrggbb" -> объект цвета
        const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b);
        if (mx - mn <= 0.2) return c;
        // на светлом фоне светлый цвет (#ff7a7a) не читается: оттенок тот же, но темнее и сочнее
        const l = Math.min(c.hslLightness, 0.45), sat = Math.max(c.hslSaturation, 0.7);
        return Qt.hsla(c.hslHue, sat, 1 - Math.pow(l, 1 / 1.8), c.a);
    }
    // фон: тёмный полупрозрачный; в светлой теме плотнее (шейдер сделает его белым)
    // плотность из настроек (fx.winOpacity / fx.barOpacity); вызовы пишут bg(0.6) — 0.6 это «по умолчанию»
    // авто-режим (fx.opacityMode = "auto"): ползунок — минимум, плотнее — когда под фоном светло и текст тонет
    // прозрачность — своя у тёмной и светлой темы: в светлой ключи с суффиксом Light (fx.winOpacityLight…).
    // Белый полупрозрачный фон над обоями выглядит серым и грязным — светлой по умолчанию плотнее
    function fxT(key) { return Settings.fx(toL > 0.5 ? key + "Light" : key); }
    // auto — авто-плотность окна (common/SpotDens.qml)
    function dens(key, alpha, auto) {
        const v = Number(fxT(key));
        let base = isFinite(v) ? v : 0.6;
        if (autoOpacity) base = Math.max(base, Math.min(autoMax, auto !== undefined ? auto : key === "barOpacity" ? autoBar : 0));
        return Math.max(0, Math.min(1, alpha * base / 0.6));
    }
    function mix(a) { return Qt.rgba(0, 0, 0, a + (1 - a) * 0.55 * k); }
    // плотность фона (kind: "bar" — бар, иначе окна) в теме L (0 тёмная, 1 светлая) — по её собственным настройкам.
    // Во время перехода шейдер берёт свою для каждой стороны волны: тёмная часть остаётся прозрачной, светлая сразу плотная
    readonly property bool wiping: wipeAnim.running
    property real fromAutoBar: 0      // авто-плотность старой темы на момент переключения: живая уже меряется под новую
    function alphaAt(kind, L, spot) {
        const bar = kind === "bar", f = key => Settings.fx(L > 0.5 ? key + "Light" : key);
        const v = Number(f(bar ? "barOpacity" : "winOpacity"));
        let base = isFinite(v) ? v : 0.6;
        if (f("opacityMode") !== "manual") {
            const mx = Number(f("autoMax")), old = wiping && L !== toL;
            base = Math.max(base, Math.min(isFinite(mx) ? mx : 0.85, spot ? (old ? spot.fromAuto : spot.auto) : bar ? (old ? fromAutoBar : autoBar) : 0));
        }
        const a = Math.max(0, Math.min(1, base));
        return a + (1 - a) * 0.55 * L;
    }
    function barAlphaAt(L) { return alphaAt("bar", L); }
    // с какой плотностью рисовать фон, пока идёт переход: меньшая из двух (по сплошному фону не понять, где текст,
    // а где фон), кратно 1/255 — чтобы шейдер узнал её точно
    function wipeDens(kind, spot) {
        return Math.round(Math.max(0.1, Math.min(0.8, alphaAt(kind, fromL, spot), alphaAt(kind, toL, spot))) * 255) / 255;
    }
    // окна: тот же mix, но в цвете оттенка окон; во время перехода — чёрный, остальное делает themewin.frag
    function bg(alpha, spot) {
        if (wiping) return Qt.rgba(0, 0, 0, wipeDens("win", spot));
        const a = mix(dens("winOpacity", alpha, spot ? spot.auto : undefined)).a, t = winTintRgb; return Qt.rgba(t.r, t.g, t.b, a);
    }
    function bgBar(alpha, spot) {
        if (wiping) return Qt.rgba(0, 0, 0, wipeDens("bar", spot));
        const a = mix(dens("barOpacity", alpha === undefined ? 0.6 : alpha, spot ? spot.auto : undefined)).a, t = barTintRgb;
        return Qt.rgba(t.r, t.g, t.b, a);
    }

    // ---- оттенок фона: бар (fx.barTint...) и окна (fx.winTint..., или "same as bar") ----
    // <p>Tint — none / пресет / custom (<p>TintHue, 0..360°). <p>TintL — яркость 0..1: до 0.5 цвет тёмный
    // (его тема — тёмная), с 0.5 светлый (светлая тема); середину пропускаем (светлота 0.3..0.65), там текст
    // не читается ни белым, ни чёрным. <p>TintSat — насыщенность.
    // Окна рисуются в тёмной гамме, светлую тему делает шейдер: светлота L -> (1-L)^1.8 при том же оттенке.
    // Поэтому светлый цвет заранее выворачиваем обратно: в своей теме он выходит ровно таким, как выбран,
    // в другой теме — его пара того же оттенка (пастельный голубой <-> тёмно-синий).
    readonly property var tintHues: ({ red: 0, orange: 25, yellow: 50, green: 130, teal: 175, blue: 215, violet: 270, pink: 320 })
    function tintOf(p, L0) {
        const lt = L0 > 0.5, fxT = key => Settings.fx(lt ? key + "Light" : key);
        // тинт свой у тёмной и светлой темы (ключи светлой — с суффиксом Light)
        const num = (k, d) => { const v = Number(fxT(p + k)); return isFinite(v) ? v : d; };
        const t = String(fxT(p + "Tint"));
        const fromWall = t === "wallpaper";
        const hue = t === "custom" ? ((num("TintHue", 0) % 360) + 360) % 360
                  : fromWall ? (wall.ok ? wall.hue : -1)
                  : tintHues[t] !== undefined ? tintHues[t] : -1;
        const on = hue >= 0;
        // яркость — своя у тёмной и светлой (…TintL / …TintLLight) и всегда на стороне текущей темы
        const pos0 = Math.max(0, Math.min(1, num("TintL", lt ? 1 : 0.25)));
        const pos = fromWall ? pos0 : lt ? Math.max(0.5, pos0) : Math.min(0.45, pos0);
        const sp = Math.max(0, Math.min(1, num("TintSat", 0.75)));
        // по обоям — сам цвет обоев (оттенок, насыщенность, яркость); 0.5 — как на обоях (или ближайшее, что пускает тема:
        // в тёмной светлота фона 0.02..0.3, в светлой 0.65..0.97), края ползунка — края этого диапазона. Обои посередине,
        // а не «обои + сдвиг»: светлые обои в тёмной теме упирались в 0.3 при любом положении ползунка
        const span = (lo, mid, hi, p) => p < 0.5 ? lo + (mid - lo) * p * 2 : mid + (hi - mid) * (p - 0.5) * 2;
        const wl = wall.l !== undefined ? wall.l : 0.25, lo = lt ? 0.65 : 0.02, hi = lt ? 0.97 : 0.3;
        const sat = fromWall ? span(0, wall.sat, Math.min(1, wall.sat * 2), sp) : sp;
        const L = fromWall ? span(lo, Math.max(lo + (hi - lo) * 0.2, Math.min(hi - (hi - lo) * 0.3, wl)), hi, pos)
                : pos < 0.5 ? pos * 0.6 : 0.65 + (pos - 0.5) * 0.6;
        const light = on && lt;                                           // цвет всегда той же светлоты, что и тема
        const pick = Qt.hsla(Math.max(0, hue) / 360, sat, L, 1);          // как выглядит в своей теме
        // что рисует QML (тёмная сторона пары); без оттенка — чёрный
        const rgb = !on ? Qt.rgba(0, 0, 0, 1) : light ? Qt.hsla(pick.hslHue, pick.hslSaturation, 1 - Math.pow(L, 1 / 1.8), 1) : pick;
        return { on: on, light: light, rgb: rgb, hue: Math.max(0, hue), sat: on ? sat : 0,
                 seen: on ? pick : lt ? Qt.rgba(1, 1, 1, 1) : Qt.rgba(0, 0, 0, 1) };   // seen — каким фон виден на экране
    }

    // ---- оттенок текста (fx.textTint, один на обе темы): все серые цвета текста, значков и рамок идут через ink("#e6e6e6").
    // none — как написано; wallpaper — тон обоев; contrast — цвет обоев, непохожий на фон бара (или противоположный ему);
    // дальше — пресеты и custom (textTintHue). Светлота под каждую тему своя — common/ink.js ----
    readonly property string inkMode: String(Settings.fx("textTint") || "none")
    function inkSpec(L) {
        if (inkMode === "none") return { on: false, h: 0, C: 0 };
        const str = Number(Settings.fx("textTintSat")), k = isFinite(str) ? str : 0.6;
        const okHue = h => Ink.toOk(Qt.hsla((((h % 360) + 360) % 360) / 360, 0.8, 0.5, 1)).h;
        if (inkMode === "custom") return Ink.spec("fixed", k, okHue(Number(Settings.fx("textTintHue")) || 0), null, null, []);
        if (tintHues[inkMode] !== undefined) return Ink.spec("fixed", k, okHue(tintHues[inkMode]), null, null, []);
        const t = tintAt("bar", L), bg = t.on ? Ink.toOk(Qt.hsla(t.hue / 360, t.sat, 0.5, 1)) : null;
        const cols = (wall.ok && wall.colors || []).map((h, i) => Object.assign(Ink.toOk(Qt.color(h)), { share: (wall.shares || [])[i] || 0.05 }));
        const main = wall.ok ? Ink.toOk(Qt.hsla(wall.hue / 360, wall.sat, 0.5, 1)) : null;
        return Ink.spec(inkMode, k, 0, bg, main, cols);
    }
    readonly property var inkDark: inkSpec(0)
    readonly property var inkLight: inkSpec(1)
    // во время перехода цвет перетекает из одного в другой вместе с волной — ступеньками, чтобы не перерисовывать всё каждый кадр
    readonly property real inkStep: wiping ? Math.round(wipe * 16) / 16 : 1
    readonly property string inkKey: inkDark.on || inkLight.on ? JSON.stringify([inkDark, inkLight, fromL, toL, inkStep]) : ""
    property var inkCache: ({ key: "", map: {} })   // меняется на месте, без сигналов
    function inkAt(c, L) {
        const sp = L > 0.5 ? inkLight : inkDark;
        return sp.on ? Ink.source(c, L > 0.5, sp) : [c.r, c.g, c.b];
    }
    // hex — серый "#rrggbb"
    function ink(hex) {
        if (!inkKey) return hex;
        const ch = inkCache;
        if (ch.key !== inkKey) { ch.key = inkKey; ch.map = {}; }
        if (ch.map[hex]) return ch.map[hex];
        const c = Qt.color(hex), b = inkAt(c, toL), a = inkStep < 1 ? inkAt(c, fromL) : b;
        const v = b.map((x, i) => a[i] + (x - a[i]) * inkStep);
        return ch.map[hex] = theme.hex(Qt.rgba(v[0], v[1], v[2], 1));
    }

    // ---- оттенок по обоям: common/wallcolors.py находит обои (awww/swww, hyprpaper, swaybg, mpvpaper,
    // waypaper, wpaperd, waywallen / Wallpaper Engine), у видео берёт кадр, считает преобладающий цвет ----
    property var wall: ({ ok: false, hue: 0, sat: 0, path: "" })
    readonly property bool wallWanted: wallTint || inkMode === "wallpaper" || inkMode === "contrast" || mode === "wallpaper" || matugenOn   // обои нужны тинту, теме по обоям и matugen — каждому сами по себе
    // один процесс, раз в 0.5 с: строка приходит, только когда обои сменились. Цвет у обоев один: сканер снимает живые
    // обои с экрана один раз и запоминает (class Live), иначе акцент менялся бы от каждого открытого и закрытого окна
    function onWall(d) {
        if (!d.ok) { if (theme.wall.ok || theme.wall.error !== d.error) theme.wall = d; return; }
        if (d.path !== theme.wall.path || d.hue !== theme.wall.hue || d.sat !== theme.wall.sat || d.l !== theme.wall.l || d.light !== theme.wall.light
            || String(d.colors) !== String(theme.wall.colors)) theme.wall = d;
    }
    Process {
        id: wallProc
        running: theme.wallWanted
        command: ["python3", Quickshell.shellDir + "/common/wallcolors.py", "watch", "--every", "0.5"]
                 .concat(theme.wallFileSet ? ["--file", theme.wallFileSet] : [])
        stdout: SplitParser { onRead: line => { try { theme.onWall(JSON.parse(line)); } catch (e) {} } }
        onRunningChanged: if (!running && theme.wallWanted) wallRestart.restart()
    }
    Timer { id: wallRestart; interval: 3000; onTriggered: if (theme.wallWanted) wallProc.running = true }   // упал — поднять
    readonly property string wallFileSet: String(Settings.fx("wallFile") || "")
    onWallFileSetChanged: if (wallWanted && wallProc.running) { wallProc.running = false; wallRestart.restart(); }   // свой файл — перезапуск

    // ---- matugen: цвет обоев (и у видео, и у сцен — его считает wallcolors.py) -> matugen color hex,
    // а matugen по своим шаблонам (~/.config/matugen/config.toml) красит приложения; светлая/тёмная — по теме ----
    readonly property bool matugenOn: String(Settings.fx("matugen")) === "on"
    readonly property string wallHex: wall.ok ? hex(Qt.hsla(wall.hue / 360, wall.sat, wall.l !== undefined ? wall.l : 0.5, 1)) : ""
    function hex(c) { const h = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0"); return "#" + h(c.r) + h(c.g) + h(c.b); }
    // плотность фона окон (ползунок windows в Look) -> фон Qt-окон через Kvantum; приложения подхватят при перезапуске
    // auto: ползунок — только минимум, окна обычно плотнее; программы не перекрашиваются на лету — берём 3/4 предела auto
    readonly property real appsOpacity: {
        const num = (k, d) => { const v = Number(fxT(k)); return isFinite(v) ? v : d; };
        const v = autoOpacity ? Math.max(num("winOpacity", 0.6), 0.75 * num("autoMax", 0.85)) : num("winOpacity", 0.6);
        return Math.round(Math.max(0.1, Math.min(1, v)) * 20) / 20;
    }
    // почти серые обои: обычная схема Material You сама добавляет цвета (из серого выходил рыжий / голубой) — монохромная
    // схема matugen (Look -> matugen -> palette): content — ближе всего к цветам обоев; серые обои — монохром
    readonly property string matugenScheme: { const v = String(Settings.fx("matugenScheme") || "content");
        return ["content", "vibrant", "expressive", "fruit-salad", "rainbow", "tonal-spot", "fidelity"].includes(v) ? v : "content"; }
    readonly property string matugenType: wall.ok && wall.sat < 0.12 ? "scheme-monochrome" : "scheme-" + matugenScheme
    // палитра обоев целиком (до 12 цветов) — из неё цвета терминала (matugen/palette.py)
    // + dom=<доля главного цвета> (wallcolors): kittyfix при почти одноцветных обоях строит палитру из одного цвета
    readonly property string wallPalette: wall.ok && wall.colors ? wall.colors.join(",") + (wall.dom !== undefined ? ",dom=" + wall.dom : "") : ""
    // тинт бара/окон по обоям — в любой из двух тем: иначе при смене темы цвет обоев ещё не известен и фон на миг чёрный
    readonly property bool wallTint: ["barTint", "winTint", "barTintLight", "winTintLight"].some(k => String(Settings.fx(k)) === "wallpaper")
    // цвет c, каким его должно быть видно в текущей теме (в светлой шейдер окна вывернет светлоту — выворачиваем заранее)
    function asSeen(c) { return toL > 0.5 ? Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, 1 - Math.pow(c.hslLightness, 1 / 1.8), 1) : c; }
    // что matugen красит (Look -> matugen): выключенное возвращается как было
    readonly property string matugenTargets: [["kitty", "matugenKitty"], ["gtk", "matugenGtk"], ["qt", "matugenQt"]]
        .filter(x => Settings.fx(x[1]) !== false).map(x => x[0]).join(" ")
    // matugen не зависит от тинта: включён — отмеченное всегда в цветах обоев
    readonly property string matugenKey: matugenTargets === "" && matugenOn ? "none"
                                       : matugenOn && wallHex ? matugenType + "|" + matugenTargets + "|" + wallHex + "|" + wallPalette + "|" + (light ? "light" : "dark") + "|" + String(Settings.fx("matugenSkip") || "") + "|" + appsOpacity.toFixed(2) + "|" + hyprRounding : ""
    property string matugenDone: ""
    onMatugenKeyChanged: if (matugenKey) matugenTimer.restart()
    Timer { id: matugenTimer; interval: 300; onTriggered: {
        if (!theme.matugenKey || theme.matugenKey === theme.matugenDone) return;
        if (matugenProc.running) { restart(); return; }
        theme.matugenDone = theme.matugenKey;
        // сначала наш конфиг с шаблонами (если своего у человека нет; бэкап «как было» — один раз), потом matugen
        // программы из «matugen: skip» — без цветов обоев: своя тема Kvantum, только светлая/тёмная
        if (theme.matugenKey === "none") {   // всё выключено — вернуть всё как было, matugen не звать
            matugenProc.command = ["sh", "-c", '"$1" on >/dev/null', "sh", Quickshell.shellDir + "/matugen/glyph-matugen.sh"];
            matugenProc.running = true;
            return;
        }
        matugenProc.command = ["sh", "-c", 'command -v matugen >/dev/null || exit 0; "$1" on >/dev/null; "$1" skip "$3" "$4"; matugen color hex "$2" -m "$3" -t "$7" -q; "$1" opacity "$5" "$6"',
                               "sh", Quickshell.shellDir + "/matugen/glyph-matugen.sh", theme.wallHex, theme.light ? "light" : "dark",
                               String(Settings.fx("matugenSkip") || ""), String(theme.appsOpacity), String(theme.hyprRounding), theme.matugenType];
        matugenProc.running = true;
    } }
    // выключили — вернуть темы приложений как было до matugen (только если конфиг ставил Glyph)
    onMatugenOnChanged: if (ready && !matugenOn) { matugenDone = ""; matugenOff.running = true; }
    Process { id: matugenOff; command: ["sh", Quickshell.shellDir + "/matugen/glyph-matugen.sh", "off"] }
    Process { id: matugenProc; environment: ({ GLYPH_MATUGEN: theme.matugenTargets, GLYPH_PALETTE: theme.wallPalette }); stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("matugen:", text.trim().slice(0, 300)) } }

    function tintAt(kind, L) {
        return kind === "bar" || String(Settings.fx(L > 0.5 ? "winTintLight" : "winTint")) === "same as bar" ? tintOf("bar", L) : tintOf("win", L);
    }
    function tintRgbAt(kind, L) { return tintAt(kind, L).rgb; }
    readonly property var barTint: tintAt("bar", toL)
    readonly property var winTint: tintAt("win", toL)
    readonly property bool barTintLight: barTint.light
    readonly property color barTintRgb: barTint.rgb
    readonly property color winTintRgb: winTint.rgb
    function luma(c) { return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b; }
    // яркость фона в sRGB, как её видит снимок: в светлой теме — после шейдера
    function tintLuma(t, lightTheme) {
        const c = t.rgb;
        if (!lightTheme) return luma(c);
        if (!t.on) return 1;
        return luma(Qt.hsla(c.hslHue, c.hslSaturation, Math.pow(1 - c.hslLightness, 1.8), 1));
    }

    // ---- скругление окон как в Hyprland: decoration:rounding (px) и rounding_power (2 — круг, больше — «сквиркл») ----
    property real hyprRounding: 0
    property real hyprRoundPower: 2
    Process {
        id: roundProc
        running: true
        command: ["sh", "-c", "hyprctl -j getoption decoration:rounding; hyprctl -j getoption decoration:rounding_power"]
        stdout: StdioCollector {
            onStreamFinished: {
                const objs = this.text.split(/\n(?=\{)/).map(t => { try { return JSON.parse(t); } catch (e) { return null; } });
                if (objs[0] && objs[0].int !== undefined) theme.hyprRounding = Math.max(0, Math.min(15, objs[0].int));   // больше 15 ломает края окон и рамок
                if (objs[1] && objs[1].float !== undefined) theme.hyprRoundPower = Math.max(1, objs[1].float);
            }
        }
    }
    // конфиг Hyprland перечитали — скругление могло поменяться
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded") { roundProc.running = false; roundProc.running = true; } }
    }
    // радиус для окна w×h: как в Hyprland, но не больше половины стороны
    function radiusFor(w, h) { return Math.max(0, Math.min(hyprRounding, w / 2, h / 2)); }
    // точки контура прямоугольника (x0,y0)-(x1,y1) со скруглением r по форме Hyprland: |x|^p + |y|^p = 1.
    // Обход по часовой от (gapR, y0) до (gapL, y0) — разрыв в верхней линии под заголовок.
    function roundRectPath(x0, y0, x1, y1, r, gapL, gapR) {
        const pts = [Qt.point(gapR, y0)];
        const p = hyprRoundPower, n = 10;
        // угол с центром (cx, cy): от угла a0 до a1 (радианы), точки суперэллипса
        const corner = (cx, cy, a0, a1) => {
            for (let i = 0; i <= n; i++) {
                const a = a0 + (a1 - a0) * i / n, c = Math.cos(a), s = Math.sin(a);
                pts.push(Qt.point(cx + r * Math.sign(c) * Math.pow(Math.abs(c), 2 / p), cy + r * Math.sign(s) * Math.pow(Math.abs(s), 2 / p)));
            }
        };
        if (r <= 0) {
            pts.push(Qt.point(x1, y0), Qt.point(x1, y1), Qt.point(x0, y1), Qt.point(x0, y0));
        } else {
            corner(x1 - r, y0 + r, -Math.PI / 2, 0);
            corner(x1 - r, y1 - r, 0, Math.PI / 2);
            corner(x0 + r, y1 - r, Math.PI / 2, Math.PI);
            corner(x0 + r, y0 + r, Math.PI, 1.5 * Math.PI);
        }
        pts.push(Qt.point(gapL, y0));
        return pts;
    }

    // ---- авто-прозрачность: common/backdrop.py меряет яркость под баром и под окнами ----
    readonly property bool autoOpacity: fxT("opacityMode") !== "manual"
    // предел: плотнее этого авто-режим не делает (ручной ползунок выше предела — главнее)
    readonly property real autoMax: { const v = Number(fxT("autoMax")); return isFinite(v) ? v : 0.85; }
    property real barWant: 0          // нужная плотность бара (в единицах ползунка), 0 — хватает ручной
    property real autoBar: barWant
    property real barSeen: -1         // яркость под баром по последнему замеру
    property real barMoved: 0         // когда плотность бара менялась: в кадрах этого времени неизвестно, какой она была
    property bool barJump: false
    Behavior on autoBar { enabled: !theme.barJump; NumberAnimation { duration: 260; easing.type: Easing.OutQuad } }
    onAutoBarChanged: barMoved = Date.now()
    // бар сообщает: высота, спрятан ли (тогда под ним нет нашего фона), где картинка (её не считать)
    property int barPx: 34
    property bool barHidden: false
    property var barSkip: null
    // пороги в sRGB (как смешивает композитор): 0.28 ≈ линейная 0.06 — серый текст ещё читается
    readonly property real darkMaxL: 0.28   // тёмная тема: фон под белым текстом не светлее
    readonly property real lightMinL: 0.73  // светлая: фон под тёмным текстом не темнее
    // какая плотность нужна, чтобы над яркостью B читался текст; Lb — яркость самого фона (чёрный 0 / белый 1, с оттенком — между)
    function needDens(B, Lb) {
        const kk = toL;
        let need = 0;
        if (kk < 0.5) {
            const thr = Math.max(darkMaxL, Lb + 0.1);   // цветной фон сам чуть светлее — порог не ниже него
            if (B > thr) need = (B - thr) / (B - Lb);
        } else {
            const thr = Math.min(lightMinL, Lb - 0.1);   // пастельный фон темнее белого — порог не выше него
            if (B < thr) need = (thr - B) / (Lb - B);
        }
        const d = (need - 0.55 * kk) / (1 - 0.55 * kk);      // обратно к mix(): плотность до светлой добавки
        return Math.max(0, Math.min(0.97, d));
    }
    function backLb(kind) { return tintLuma(tintAt(kind, toL), toL > 0.5); }
    function onBackdrop(m) {
        if (wipeAnim.running) return;                   // посреди перекраски кадр смешанный
        for (const k in m.spots || {}) {
            const s = spots[k], [hi, lo, n, how] = m.spots[k];
            if (!s || s.n !== n) continue;
            s.seen = [hi, lo];
            const d = spotNeed(s);
            // замер до появления окна точный; под раскрытым — с погрешностью, и плотность «дышала» сама за собой:
            // только вверх и только заметно, вниз — если на экране правда что-то сменилось
            if (how === 1) s.put(d, 160);
            else if (d > s.want + 0.08 || how === 2 && d < s.want - 0.08) s.put(d, 260);
        }
        if (m.bar !== undefined && Date.now() - barMoved > 100) {
            const A = barHidden ? 0 : mix(dens("barOpacity", 0.6)).a, Lb = backLb("bar");
            if (A > 0.95) return;                       // фон почти сплошной — под ним не видно, оставляем
            barSeen = Math.max(0, Math.min(1, (m.bar - A * Lb) / (1 - A)));
            const d = needDens(barSeen, Lb);
            if (Math.abs(d - barWant) > 0.03) barWant = d;
        }
    }
    // окна оболочки, которые сейчас на экране: ключ -> SpotDens
    property var spots: ({})
    function spotOn(s) { const o = Object.assign({}, spots); o[s.key] = s; spots = o; backdropSend.stop(); sendBackdrop(); }   // сразу: замер до отрисовки
    function spotOff(s) { const o = Object.assign({}, spots); if (o[s.key] === s) delete o[s.key]; spots = o; backdropSend.restart(); }
    function spotMoved() { backdropSend.restart(); }
    function spotAlpha(s) { const a = mix(dens(s.kind === "bar" ? "barOpacity" : "winOpacity", 0.6, s.auto)).a; return isFinite(a) ? a : 0.6; }   // до загрузки настроек — undefined
    function spotNeed(s) { return s.seen ? needDens(s.seen[toL > 0.5 ? 1 : 0], backLb(s.kind)) : s.want; }   // светлые места мешают белому тексту, тёмные — чёрному
    Timer { id: backdropSend; interval: 60; onTriggered: theme.sendBackdrop() }
    property int barPoke: 0
    function sendBackdrop() {
        if (!backdrop.running) return;
        const sp = {};   // A < 0 — окно ещё раскрывается, вычитать его фон рано
        for (const k in spots) { const s = spots[k]; if (s.geo) sp[k] = { r: s.geo, n: s.n, A: s.steady ? s.alpha : -1, Lb: backLb(s.kind) }; }
        backdrop.write(JSON.stringify({ barH: barPx, skip: barSkip, poke: barPoke, spots: sp }) + "\n");
    }
    onBarPxChanged: sendBackdrop()
    onBarSkipChanged: sendBackdrop()
    Timer { id: backdropRestart; interval: 3000; onTriggered: if (theme.autoOpacity) backdrop.running = true }   // упал — поднять
    Process {
        id: backdrop
        running: theme.autoOpacity
        command: ["python3", Quickshell.shellDir + "/common/backdrop.py"]
        stdinEnabled: true
        onStarted: theme.sendBackdrop()
        onRunningChanged: if (!running && theme.autoOpacity) backdropRestart.restart()
        stdout: SplitParser {
            onRead: line => { try { theme.onBackdrop(JSON.parse(line)); } catch (e) {} }
        }
    }

    function tick() { const d = new Date(); hour = d.getHours() + d.getMinutes() / 60; }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: theme.tick() }

    property bool ready: false
    Component.onCompleted: {
        tick();
        readMode(modeFile.text());
        loadHours(hoursFile.text());
        fromL = toL = wantLight ? 1 : 0;   // при старте — без анимации
        ready = true;
        matugenTimer.restart();   // при запуске — по текущим обоям (если matugen включён)
    }
    onWantLightChanged: {
        if (!ready) return;
        const t = wantLight ? 1 : 0;
        if (t === toL && !wipeAnim.running) return;
        fromAutoBar = autoBar;
        for (const k in spots) spots[k].fromAuto = spots[k].auto;
        fromL = toL; toL = t;
        // что под баром и окнами, уже известно — плотность новой темы считаем сразу, не дожидаясь замера после волны
        barJump = true; if (barSeen >= 0) barWant = needDens(barSeen, backLb("bar")); barJump = false;
        for (const k in spots) spots[k].put(spotNeed(spots[k]), 0);
        wipeAnim.restart();
    }

    NumberAnimation { id: wipeAnim; target: theme; property: "wipe"; from: 0; to: 1; duration: theme.wipeMs; easing.type: Easing.InOutSine
        onFinished: { theme.barPoke++; theme.sendBackdrop(); } }
    Timer { interval: 33; repeat: true; running: wipeAnim.running; onTriggered: theme.seed = Math.random() * 100 }
}
