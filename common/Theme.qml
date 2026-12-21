pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Светлая/тёмная тема по времени суток + живой переход (шейдер themefx.frag).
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

    // ---- режим: auto | light | dark ----
    property string mode: "auto"
    function setMode(m) { mode = m; modeFile.setText(m + "\n"); }
    function cycle() { setMode(mode === "auto" ? "light" : mode === "light" ? "dark" : "auto"); }
    function toggle() { setMode(light ? "dark" : "light"); }
    FileView {
        id: modeFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-theme"
        watchChanges: true
        blockLoading: true        // режим известен сразу при старте — без лишней анимации
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().trim();
            if (m === "auto" || m === "light" || m === "dark") theme.mode = m;
        }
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
    readonly property bool wantLight: mode === "light" || (mode === "auto" && day)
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
    function dens(key, alpha) {
        const v = Number(Settings.fx(key));
        let base = isFinite(v) ? v : 0.6;
        if (autoOpacity) base = Math.max(base, Math.min(autoMax, key === "barOpacity" ? autoBar : autoWin));
        return Math.max(0, Math.min(1, alpha * base / 0.6));
    }
    function mix(a) { return Qt.rgba(0, 0, 0, a + (1 - a) * 0.55 * k); }
    function bg(alpha) { return mix(dens("winOpacity", alpha)); }
    function bgBar(alpha) { return mix(dens("barOpacity", alpha === undefined ? 0.6 : alpha)); }

    // ---- авто-прозрачность: common/backdrop.py меряет яркость под баром и под окнами ----
    readonly property bool autoOpacity: Settings.fx("opacityMode") !== "manual"
    // предел: плотнее этого авто-режим не делает (ручной ползунок выше предела — главнее)
    readonly property real autoMax: { const v = Number(Settings.fx("autoMax")); return isFinite(v) ? v : 0.85; }
    property real autoBar: 0          // нужная плотность (в единицах ползунка), 0 — хватает ручной
    property real autoWin: 0
    Behavior on autoBar { NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
    Behavior on autoWin { NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
    // бар сообщает: высота, спрятан ли (тогда под ним нет нашего фона), где картинка (её не считать)
    property int barPx: 34
    property bool barHidden: false
    property var barSkip: null
    property bool barMenuOpen: false   // меню бара открыто — середину экрана не мерить (там оно само)
    // пороги в sRGB (как смешивает композитор): 0.28 ≈ линейная 0.06 — серый текст ещё читается
    readonly property real darkMaxL: 0.28   // тёмная тема: фон под белым текстом не светлее
    readonly property real lightMinL: 0.73  // светлая: фон под тёмным текстом не темнее
    // med — медиана яркости в кадре, A — плотность нашего фона там в момент снимка (0 — фона нет)
    function needDens(med, A, cur) {
        if (A > 0.95) return cur;                       // фон почти сплошной — под ним не видно, оставляем
        const kk = toL;
        let need = 0;
        if (kk < 0.5) {
            const B = Math.min(1, med / (1 - A));
            if (B > darkMaxL) need = 1 - darkMaxL / B;
        } else {
            const B = Math.max(0, Math.min(1, (med - A) / (1 - A)));
            if (B < lightMinL) need = (lightMinL - B) / (1 - B);
        }
        const d = (need - 0.55 * kk) / (1 - 0.55 * kk);      // обратно к mix(): плотность до светлой добавки
        return Math.max(0, Math.min(0.97, d));
    }
    function onBackdrop(m) {
        if (wipeAnim.running) return;                   // посреди перекраски кадр смешанный
        if (m.bar !== undefined) {
            const A = barHidden ? 0 : mix(dens("barOpacity", 0.6)).a;
            const d = needDens(m.bar, A, autoBar);
            if (Math.abs(d - autoBar) > 0.03) autoBar = d;
        }
        if (m.win !== undefined) {
            const d = needDens(m.win, 0, autoWin);
            if (Math.abs(d - autoWin) > 0.03) autoWin = d;
        }
    }
    function sendBackdrop() { if (backdrop.running) backdrop.write(JSON.stringify({ barH: barPx, skip: barSkip, pause: barMenuOpen }) + "\n"); }
    onBarPxChanged: sendBackdrop()
    onBarSkipChanged: sendBackdrop()
    onBarMenuOpenChanged: sendBackdrop()
    Timer { id: backdropRestart; interval: 3000; onTriggered: if (theme.autoOpacity) backdrop.running = true }   // упал — поднять
    Process {
        id: backdrop
        running: theme.autoOpacity
        command: ["python3", Quickshell.shellDir + "/common/backdrop.py"]
        stdinEnabled: true
        onStarted: theme.sendBackdrop()
        onRunningChanged: if (!running) { theme.autoBar = 0; theme.autoWin = 0; if (theme.autoOpacity) backdropRestart.restart(); }
        stdout: SplitParser {
            onRead: line => { try { theme.onBackdrop(JSON.parse(line)); } catch (e) {} }
        }
    }

    function tick() { const d = new Date(); hour = d.getHours() + d.getMinutes() / 60; }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: theme.tick() }

    property bool ready: false
    Component.onCompleted: {
        tick();
        const m = modeFile.text().trim();
        if (m === "auto" || m === "light" || m === "dark") mode = m;
        loadHours(hoursFile.text());
        fromL = toL = wantLight ? 1 : 0;   // при старте — без анимации
        ready = true;
    }
    onWantLightChanged: {
        if (!ready) return;
        const t = wantLight ? 1 : 0;
        if (t === toL && !wipeAnim.running) return;
        fromL = toL; toL = t;
        wipeAnim.restart();
    }

    NumberAnimation { id: wipeAnim; target: theme; property: "wipe"; from: 0; to: 1; duration: theme.wipeMs; easing.type: Easing.InOutSine }
    Timer { interval: 33; repeat: true; running: wipeAnim.running; onTriggered: theme.seed = Math.random() * 100 }
}
