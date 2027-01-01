// Экранное время в окне бара: пять недель календарём, клетка закрашена настолько, сколько часов было в этот день.
// Наводишь на день — его сумма и приложения, щелчок закрепляет, колесо листает недели; внизу — последние 7 дней
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property int weeks: 26                     // сколько храним на экране всего
    readonly property int rows: 5                       // видно сразу
    property int back: 0                                // на сколько недель пролистали назад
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
    onLiveChanged: if (!live) { over = -1; pin = -1; back = 0; }
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }

    RollText { id: big; x: pw.m - 2; cap: pw.k(22); text: pw.root ? pw.root.stFmt(pw.cur.t) : ""; font.family: pw.serif; font.pixelSize: pw.px(4); color: pw.fg }
    PicText {
        x: pw.m; cap: pw.k(78)
        text: pw.week && pw.over < 0 ? "Last 7 days" : pw.sel === pw.todayI ? "Today" : pw.root ? pw.root.en.toString(pw.dateAt(pw.sel), "dddd, MMMM d") : ""
        font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg
    }
    Mono { x: pw.width - pw.m - implicitWidth; cap: pw.k(80); text: pw.root ? "average " + pw.root.stFmt(pw.avg) : ""; font.pixelSize: pw.fsS; opacity: 0.6 }
    Mono { x: pw.width - pw.m - implicitWidth; cap: pw.k(22); text: pw.root ? "full cell " + Math.round(pw.full / 3600) + "h" : ""; font.pixelSize: pw.fsS; opacity: 0.6 }

    // ---- календарь: клетка закрашена слева направо — сколько часов из самого долгого дня (но не меньше 8) ----
    readonly property int gx: k(14)
    readonly property real cw: (width - 2 * gx) / 7
    readonly property int ch: k(25)
    readonly property int gy: k(122)
    readonly property int first: (weeks - rows - back) * 7                  // верхняя левая клетка
    readonly property real full: { let v = 28800; if (root) root.stRev; for (let i = 0; i < 7 * rows; i++) v = Math.max(v, rec(first + i).t); return v; }
    Repeater {
        model: 7
        Mono {
            required property int index
            x: Math.round(pw.gx + (index + 0.5) * pw.cw - implicitWidth / 2); y: pw.gy - implicitHeight - pw.k(3)
            text: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"][index]; font.pixelSize: pw.fsS; opacity: 0.5
        }
    }
    Repeater {
        model: 7 * pw.rows
        Item {
            id: cell
            required property int index
            readonly property int i: pw.first + index
            readonly property real t: pw.rec(i).t
            readonly property real v: Math.min(1, t / pw.full)
            readonly property bool future: i > pw.todayI
            readonly property string day: { const d = pw.dateAt(i); return d.getDate() === 1 && pw.root ? pw.root.en.toString(d, "MMM") : String(d.getDate()); }
            x: Math.round(pw.gx + index % 7 * pw.cw) + 1; y: pw.gy + Math.floor(index / 7) * pw.ch + 1
            width: Math.round(pw.cw) - 3; height: pw.ch - 3
            Rectangle { anchors.fill: parent; color: pw.fg; opacity: cell.future ? 0 : 0.10 }
            Mono { id: dn; x: Math.round((parent.width - implicitWidth) / 2); y: Math.round((parent.height - implicitHeight) / 2); text: cell.day; opacity: cell.future ? 0.25 : cell.t > 0 ? 1 : 0.45 }
            Item {      // закрашенная часть: число на ней — негативом
                width: Math.round(parent.width * cell.v); height: parent.height; clip: true
                Behavior on width { NumberAnimation { duration: Fx.ms(260); easing.type: Easing.OutCubic } }
                Rectangle { anchors.fill: parent; color: pw.fg }
                Mono { x: dn.x; y: dn.y; text: cell.day; color: pw.paper }
            }
            Rectangle {
                anchors.fill: parent; anchors.margins: -3; color: "transparent"; border.width: 2; border.color: pw.fg
                visible: cell.i === pw.sel && (!pw.week || pw.over >= 0) || pw.week && pw.over < 0 && cell.i <= pw.todayI && cell.i > pw.todayI - 7
            }
        }
    }
    MouseArea {
        id: map
        x: pw.gx; y: pw.gy; width: pw.width - 2 * x; height: pw.rows * pw.ch
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        function at(e) { const i = pw.first + Math.max(0, Math.min(pw.rows - 1, Math.floor(e.y / pw.ch))) * 7 + Math.max(0, Math.min(6, Math.floor(e.x / pw.cw))); return i <= pw.todayI ? i : -1; }
        onPositionChanged: e => pw.over = at(e)
        onExited: pw.over = -1
        onClicked: e => { const i = at(e); pw.week = false; pw.pin = i === pw.pin || i === pw.todayI ? -1 : i; }
        onWheel: e => { pw.back = Math.max(0, Math.min(pw.weeks - pw.rows, pw.back + (e.angleDelta.y > 0 ? 1 : -1))); pw.over = at(e); }      // колесо — раньше / позже
    }
    Column {
        id: body
        y: pw.gy + map.height + pw.k(10); width: pw.width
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
