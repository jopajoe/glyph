// Экранное время в окне бара: 20 недель квадратиками, тон квадрата — сколько часов было в этот день.
// Наводишь на день — его сумма и приложения, щелчок закрепляет; внизу — последние 7 дней
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property int weeks: 20
    readonly property var st: { if (!root) return {}; root.stRev; return root.st; }        // stRev: данные меняются на месте
    readonly property date now: new Date()
    readonly property int dow: (now.getDay() + 6) % 7
    function dateAt(i) { return new Date(now.getFullYear(), now.getMonth(), now.getDate() - dow - (weeks - 1) * 7 + i); }
    readonly property int todayI: (weeks - 1) * 7 + dow
    function rec(i) { const r = root ? (root.stRev, st[root.stDay(dateAt(i))]) : null; return r || { t: 0, a: {} }; }
    property int over: -1
    property int pin: -1
    property bool week: false
    readonly property int sel: over >= 0 ? over : pin >= 0 ? pin : todayI
    readonly property var cur: {
        if (!root) return { t: 0, a: {} };
        root.stRev;
        if (!week || over >= 0) return rec(sel);
        const a = {}; let t = 0;
        for (let i = 0; i < 7; i++) { const r = rec(todayI - i); t += r.t; for (const q in r.a) a[q] = (a[q] || 0) + r.a[q]; }
        return { t: t, a: a };
    }
    readonly property var apps: Object.keys(cur.a).map(x => [x, cur.a[x]]).sort((x, y) => y[1] - x[1]).slice(0, 6)
    readonly property real avg: { if (!root) return 0; root.stRev; let t = 0, n = 0; for (let i = 0; i <= todayI; i++) { const v = rec(i).t; if (v > 0) { t += v; n++; } } return n ? t / n : 0; }
    implicitHeight: body.y + body.height
    onLiveChanged: if (!live) { over = -1; pin = -1; }
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }

    RollText { id: big; x: pw.m - 2; cap: pw.k(22); text: pw.root ? pw.root.stFmt(pw.cur.t) : ""; font.family: pw.serif; font.pixelSize: pw.px(4); color: pw.fg }
    PicText {
        x: pw.m; cap: pw.k(78)
        text: pw.week && pw.over < 0 ? "Last 7 days" : pw.sel === pw.todayI ? "Today" : pw.root ? pw.root.en.toString(pw.dateAt(pw.sel), "dddd, MMMM d") : ""
        font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg
    }

    // ---- карта: столбец — неделя, строка — день; клетка одного ровного тона, чем светлее — тем больше часов ----
    readonly property int cs: Math.floor((width - 2 * m + 3) / weeks)       // шаг клетки
    readonly property int cb: cs - 3                                        // сама клетка
    readonly property int mx: Math.round((width - weeks * cs + cs - cb) / 2)
    readonly property int my: k(120)
    readonly property real full: { let v = 28800; if (root) root.stRev; for (let i = 0; i <= todayI; i++) v = Math.max(v, rec(i).t); return v; }   // самый светлый тон: самый долгий день, но не меньше 8 часов
    readonly property var tones: [0.09, 0.26, 0.45, 0.68, 1]
    function tone(t) { return t <= 0 ? tones[0] : tones[Math.max(1, Math.min(4, Math.ceil(t / full * 4)))]; }
    Mono { x: pw.mx; y: legend.y + Math.round((legend.height - height) / 2); text: pw.root ? "average " + pw.root.stFmt(pw.avg) : ""; font.pixelSize: pw.fsS; opacity: 0.6 }
    Row {            // что значит тон
        id: legend
        x: pw.mx + pw.weeks * pw.cs - 3 - width; y: pw.my + map.height + pw.k(7); spacing: 3
        Mono { text: "0 "; font.pixelSize: pw.fsS; opacity: 0.6; anchors.verticalCenter: parent.verticalCenter }
        Repeater { model: pw.tones; Rectangle { required property real modelData; width: pw.cb; height: pw.cb; color: pw.fg; opacity: modelData; anchors.verticalCenter: parent.verticalCenter } }
        Mono { text: " " + Math.round(pw.full / 3600) + "h"; font.pixelSize: pw.fsS; opacity: 0.6; anchors.verticalCenter: parent.verticalCenter }
    }
    Repeater {       // месяцы
        model: pw.weeks
        Mono {
            required property int index
            readonly property date d: pw.dateAt(index * 7)
            visible: index > 0 && index < pw.weeks - 1 && d.getDate() <= 7
            x: pw.mx + index * pw.cs; y: pw.my - implicitHeight - pw.k(3)
            text: pw.root ? pw.root.en.toString(d, "MMM") : ""; font.pixelSize: pw.fsS; opacity: 0.5
        }
    }
    Repeater {
        model: pw.todayI + 1
        Rectangle {
            required property int index
            x: pw.mx + Math.floor(index / 7) * pw.cs; y: pw.my + index % 7 * pw.cs; width: pw.cb; height: pw.cb
            color: pw.fg; opacity: pw.tone(pw.rec(index).t)
            Behavior on opacity { NumberAnimation { duration: Fx.ms(240) } }
        }
    }
    Repeater {       // рамка: выбранный день или последние семь
        model: pw.week && pw.over < 0 ? 7 : 1
        Rectangle {
            required property int index
            readonly property int i: pw.week && pw.over < 0 ? pw.todayI - index : pw.sel
            x: pw.mx + Math.floor(i / 7) * pw.cs - 2; y: pw.my + i % 7 * pw.cs - 2; width: pw.cb + 4; height: width
            color: "transparent"; border.width: 1; border.color: pw.fg
        }
    }
    MouseArea {
        id: map
        x: pw.mx; y: pw.my; width: pw.weeks * pw.cs; height: 7 * pw.cs
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        function at(e) { const i = Math.floor(Math.max(0, Math.min(width - 1, e.x)) / pw.cs) * 7 + Math.floor(Math.max(0, Math.min(height - 1, e.y)) / pw.cs); return i <= pw.todayI ? i : -1; }
        onPositionChanged: e => pw.over = at(e)
        onExited: pw.over = -1
        onClicked: e => { const i = at(e); pw.week = false; pw.pin = i === pw.pin || i === pw.todayI ? -1 : i; }
    }
    Column {
        id: body
        y: legend.y + legend.height + pw.k(8); width: pw.width
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        Row {
            PicRow { w: pw; width: Math.round(pw.width / 2); text: "day"; solid: !pw.week; onClicked: pw.week = false }
            PicRow { w: pw; width: pw.width - Math.round(pw.width / 2); text: "7 days"; solid: pw.week; onClicked: pw.week = true }
        }
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        Item { width: 1; height: pw.k(4) }
        Repeater {
            model: 6         // всегда шесть строк: окно не прыгает, пока водишь по дням
            PicRow {
                required property int index
                readonly property var q: pw.apps[index] || null
                w: pw; plain: true; height: pw.k(24)
                text: q ? q[0] : index === 0 ? (pw.sel === pw.todayI ? "nothing yet" : "no data") : ""; dim: !q; side: q ? pw.root.stFmt(q[1]) : ""; bar: q ? q[1] / Math.max(1, pw.apps[0][1]) : -1
            }
        }
        Item { width: 1; height: pw.k(6) }
    }
}
