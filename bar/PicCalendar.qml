// Календарь в окне бара: число крупно, луна в настоящей фазе этого дня (moonscene.frag), месяц, полоса года.
// Наводишь на день — наверху он сам и его луна, щелчок закрепляет. Колесо или полоса года листают месяцы,
// лента лет — годы, щелчок по верху возвращает сегодня. Внизу — время в других городах (CityTimes.qml).
import QtQuick
import "../common"

Item {
    id: w
    property var root: null
    property var menu: null
    property bool live: false
    readonly property int fs: root ? root.menuFontSize : 14
    readonly property int fsS: Math.max(10, fs - 2)
    readonly property real u: fs / 14
    function k(v) { return Math.round(v * u); }
    readonly property int m: k(20)
    readonly property int heroH: 2 * k(94)
    readonly property color fg: root ? root.fgColor : "white"
    readonly property color paper: "#000000"
    readonly property string mono: root ? root.fontName : ""
    readonly property var en: root ? root.en : Qt.locale("en_US")
    implicitWidth: 2 * k(170)
    implicitHeight: cities.y + cities.implicitHeight

    // ---- дни ----
    property date now: new Date()
    Timer { interval: 1000; repeat: true; running: w.live; onTriggered: { const d = new Date(); if (d.getDate() !== w.now.getDate()) w.now = d; } }
    property int off: 0                  // месяцев от текущего
    property int over: -1                // клетка под курсором
    property var pin: null               // закреплённый день
    readonly property date first: new Date(now.getFullYear(), now.getMonth() + off, 1, 12)
    readonly property int lead: (first.getDay() + 6) % 7      // неделя с понедельника
    function dayAt(i) { return new Date(first.getFullYear(), first.getMonth(), 1 - lead + i, 12); }
    function same(a, b) { return !!a && !!b && a.getDate() === b.getDate() && a.getMonth() === b.getMonth() && a.getFullYear() === b.getFullYear(); }
    readonly property var sel: over >= 0 ? dayAt(over) : pin ? pin : off === 0 ? now : null     // null — показан месяц целиком
    function go(n) { if (!n) return; off += n; pin = null; fade.restart(); }
    function home() { pin = null; if (off) { off = 0; fade.restart(); } }
    Timer { id: overOff; interval: 90; onTriggered: w.over = -1 }
    onLiveChanged: if (!live) { over = -1; pin = null; } else off = 0;
    property real gp: 1                  // смена месяца: числа проявляются волной по диагонали
    NumberAnimation { id: fade; target: w; property: "gp"; from: 0; to: 1; duration: Fx.ms(320) }
    function week(d) {                   // номер недели по ISO
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12);
        t.setDate(t.getDate() + 3 - (t.getDay() + 6) % 7);
        const j = new Date(t.getFullYear(), 0, 4, 12);
        return 1 + Math.round(((t - j) / 864e5 - 3 + (j.getDay() + 6) % 7) / 7);
    }
    function away(d) {
        const a = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12), b = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 12);
        const n = Math.round((a - b) / 864e5);
        return n === 0 ? "today" : n === 1 ? "tomorrow" : n === -1 ? "yesterday" : n > 0 ? "in " + n + " days" : -n + " days ago";
    }
    // ---- луна: от новолуния 6 января 2000, 18:14 UTC; берём вечер дня ----
    function moon(d) { return (new Date(d.getFullYear(), d.getMonth(), d.getDate(), 21).getTime() / 864e5 - 10962.76) / 29.530588; }
    function moonName(d) {
        const x = moon(d), f = x - Math.floor(x), q = Math.round((0.5 - 0.5 * Math.cos(2 * Math.PI * f)) * 100), e = 0.5 / 29.53;
        const near = c => Math.abs(f - c) <= e;
        if (f <= e || f > 1 - e) return "new moon";
        if (near(0.25)) return "first quarter";
        if (near(0.5)) return "full moon";
        if (near(0.75)) return "last quarter";
        return (f < 0.25 ? "waxing crescent, " : f < 0.5 ? "waxing gibbous, " : f < 0.75 ? "waning gibbous, " : "waning crescent, ") + q + "%";
    }
    readonly property date moonDay: sel || first
    property real ph: moon(now)
    onMoonDayChanged: { let d = moon(moonDay) - ph; d -= Math.round(d); if (!live) { phA.stop(); ph += d; return; } phA.stop(); phA.from = ph; phA.to = ph + d; phA.start(); }
    NumberAnimation { id: phA; target: w; property: "ph"; duration: Fx.ms(420); easing.type: Easing.OutCubic }

    ShaderEffect {
        id: sky
        width: w.width; height: w.heroH
        blending: true
        property real time: 20
        readonly property size size: Qt.size(width, height)
        readonly property color ink: w.fg
        readonly property vector3d at: Qt.vector3d(122, 44, 36)
        readonly property real phase: w.ph - Math.floor(w.ph)
        readonly property real gain: 1
        readonly property real neg: Theme.light ? 1 : 0
        function hole(t) { return t.text ? Qt.vector4d(t.x - 6, t.cap - 6, t.implicitWidth + 12, t.capH + 13) : Qt.vector4d(0, 0, 0, 0); }
        readonly property vector4d hole0: hole(big)
        readonly property vector4d hole1: Qt.vector4d(name.x - 6, name.cap - 6, Math.max(name.implicitWidth, desc.implicitWidth) + 12, desc.cap + desc.capH + 7 - name.cap + 6)
        readonly property vector4d hole2: hole(rel)
        readonly property vector4d hole3: hole(phase0)
        fragmentShader: Qt.resolvedUrl("moonscene.frag.qsb")
        Timer { interval: 100; repeat: true; running: w.live && Settings.fx("weatherMenu") !== false; onTriggered: sky.time += 0.1 }   // мерцают только звёзды
    }
    MouseArea { width: w.width; height: w.heroH; cursorShape: w.off || w.pin ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: w.home() }
    RollText {
        id: big
        x: w.m - 2; cap: w.sel ? w.k(20) : w.k(44)
        text: w.sel ? w.sel.getDate() : w.en.toString(w.first, "MMM")
        font.family: Settings.serif
        font.pixelSize: 32 * Math.max(2, Math.round((w.sel ? 6 : 4) * w.u))
        color: w.fg
    }
    PicText {
        id: name
        x: w.m; cap: w.k(108)
        text: w.sel ? w.en.toString(w.sel, "dddd") : String(w.first.getFullYear())
        font.family: Settings.serif; font.pixelSize: 32 * Math.max(1, Math.round(w.u))
        color: w.fg
    }
    PicText {
        id: desc
        x: w.m; cap: w.k(130)
        text: w.sel ? w.en.toString(w.sel, "MMMM yyyy") : new Date(w.first.getFullYear(), w.first.getMonth() + 1, 0).getDate() + " days"
        font.family: w.mono; font.pixelSize: w.fs; color: w.fg
    }
    PicText {
        id: rel
        x: w.m; cap: w.k(166)
        text: w.sel ? "week " + w.week(w.sel) + ", " + w.away(w.sel) : "click for today"
        font.family: w.mono; font.pixelSize: w.fsS; color: w.fg; opacity: 0.6
    }
    PicText {
        id: phase0
        x: w.width - w.m - implicitWidth; cap: w.k(166)
        text: w.sel ? w.moonName(w.sel) : ""
        font.family: w.mono; font.pixelSize: w.fsS; color: w.fg; opacity: 0.8
    }

    // ---- месяц ----
    readonly property real cw: (width - 2 * m) / 7
    readonly property int rowH: k(25)
    readonly property int gridY: heroH + k(24)
    Repeater {
        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        PicText {
            required property string modelData
            required property int index
            x: Math.round(w.m + (index + 0.5) * w.cw - implicitWidth / 2); y: w.heroH + w.k(6)
            text: modelData
            font.family: w.mono; font.pixelSize: w.fsS; color: w.fg; opacity: 0.55
        }
    }
    Repeater {
        model: 42
        Item {
            id: dayIt
            required property int index
            readonly property date d: w.dayAt(index)
            readonly property bool here: d.getMonth() === w.first.getMonth()
            readonly property bool today: w.same(d, w.now)
            readonly property bool picked: w.over === index || w.over < 0 && !!w.pin && w.same(d, w.pin)
            x: Math.round(w.m + (index % 7) * w.cw); y: w.gridY + Math.floor(index / 7) * w.rowH
            width: Math.round(w.cw); height: w.rowH
            opacity: Math.max(0, Math.min(1, w.gp * 2.2 - (index % 7 + Math.floor(index / 7)) / 9))
            // сегодня залито, выбранный — в рамке: видно и то и другое
            Rectangle { anchors.centerIn: parent; width: w.k(34); height: w.k(22); color: w.fg; visible: dayIt.today }
            Rectangle {
                anchors.centerIn: parent; width: w.k(34) + (dayIt.today ? 6 : 0); height: w.k(22) + (dayIt.today ? 6 : 0)
                color: "transparent"; border.width: 2; border.color: w.fg
                visible: dayIt.picked
            }
            PicText {
                x: Math.round((parent.width - implicitWidth) / 2); y: Math.round((parent.height - implicitHeight) / 2)
                text: dayIt.d.getDate()
                font.family: w.mono; font.pixelSize: w.fs
                color: dayIt.today ? w.paper : w.fg
                opacity: dayIt.today || dayIt.picked ? 1 : !dayIt.here ? 0.28 : dayIt.index % 7 > 4 ? 0.6 : 1
            }
            MouseArea {
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: { if (containsMouse) { overOff.stop(); w.over = dayIt.index; } else if (w.over === dayIt.index) overOff.restart(); }
                onClicked: {
                    const d = dayIt.d;
                    if (!dayIt.here) w.go(d.getMonth() - w.first.getMonth() + 12 * (d.getFullYear() - w.first.getFullYear()));
                    w.pin = w.pin && w.same(w.pin, d) ? null : d;
                }
            }
        }
    }

    // ---- лента лет: выбранный посередине на плашке; щелчок по соседнему или колесо ----
    Item {
        id: years
        x: w.m; y: w.gridY + 6 * w.rowH + w.k(8)
        width: w.width - 2 * w.m; height: w.k(22); clip: true
        readonly property real cell: width / 5
        property real yv: w.first.getFullYear()
        Behavior on yv { enabled: w.live; NumberAnimation { duration: Fx.ms(260); easing.type: Easing.OutCubic } }
        Rectangle { x: Math.round((parent.width - width) / 2); width: w.k(48); height: parent.height; color: w.fg }
        Repeater {
            model: 7
            Item {
                id: yr
                required property int index
                readonly property int n: Math.round(years.yv) - 3 + index
                readonly property bool mid: Math.abs(n - years.yv) < 0.4
                x: Math.round((n - years.yv + 2) * years.cell); width: Math.round(years.cell); height: years.height
                PicText {
                    id: yT
                    x: Math.round((parent.width - implicitWidth) / 2); y: Math.round((parent.height - implicitHeight) / 2)
                    text: yr.n; font.family: w.mono; font.pixelSize: w.fs
                    color: yr.mid ? w.paper : w.fg; opacity: yr.mid || yA.containsMouse ? 1 : 0.5
                }
                Rectangle { visible: !yr.mid && yr.n === w.now.getFullYear(); x: yT.x; y: parent.height - 2; width: yT.implicitWidth; height: 2; color: w.fg; opacity: 0.5 }     // нынешний
                MouseArea {
                    id: yA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: w.go(12 * (yr.n - w.first.getFullYear()))
                    onWheel: e => w.go(e.angleDelta.y > 0 ? -12 : 12)
                }
            }
        }
    }
    // ---- год: сколько прошло; щелчок — месяц ----
    Item {
        id: year
        x: w.m; y: years.y + years.height + w.k(12)
        width: w.width - 2 * w.m; height: w.k(26)
        readonly property real mw: (width + w.k(4)) / 12
        Repeater {
            model: 12
            Item {
                id: mo
                required property int index
                readonly property bool shown: index === w.first.getMonth()
                x: Math.round(index * year.mw); width: Math.round((index + 1) * year.mw) - x; height: year.height
                readonly property int n: index - w.now.getMonth() + 12 * (w.first.getFullYear() - w.now.getFullYear())    // месяцев от текущего
                readonly property real part: n < 0 ? 1 : n > 0 ? 0 : w.now.getDate() / new Date(w.now.getFullYear(), w.now.getMonth() + 1, 0).getDate()
                Rectangle { width: parent.width - w.k(4); height: w.k(6); color: w.fg; opacity: moA.containsMouse ? 0.5 : 0.28 }
                Rectangle { width: Math.round((parent.width - w.k(4)) * mo.part); height: w.k(6); color: w.fg }
                PicText {
                    x: Math.round((parent.width - w.k(4) - implicitWidth) / 2); y: w.k(10)
                    text: "JFMAMJJASOND"[mo.index]
                    font.family: w.mono; font.pixelSize: w.fsS; color: w.fg; opacity: mo.shown || moA.containsMouse ? 1 : 0.5
                }
                Rectangle { visible: mo.shown; width: parent.width - w.k(4); height: 2; y: year.height; color: w.fg }
                MouseArea { id: moA; anchors.fill: parent; anchors.topMargin: -4; anchors.bottomMargin: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.go(mo.index - w.first.getMonth()) }
            }
        }
    }
    CityTimes { id: cities; cal: w; y: year.y + year.height + w.k(16); width: w.width }
    WheelHandler { onWheel: e => w.go(e.angleDelta.y > 0 ? -1 : 1) }
}
