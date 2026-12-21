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
    function dens(key, alpha) {
        const v = Number(Settings.fx(key));
        return Math.max(0, Math.min(1, alpha * (isFinite(v) ? v : 0.6) / 0.6));
    }
    function mix(a) { return Qt.rgba(0, 0, 0, a + (1 - a) * 0.55 * k); }
    function bg(alpha) { return mix(dens("winOpacity", alpha)); }
    function bgBar(alpha) { return mix(dens("barOpacity", alpha === undefined ? 0.6 : alpha)); }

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
