// Время в других городах (низ окна календаря): закреплённые города строками, под каждым — его сутки полосой из 24 часов,
// день ярче ночи, выступ — который там час. Ведёшь мышью по полосе — время сдвигается у всех: видно, сколько будет там,
// когда тут столько-то. «+ city» — поиск города или страны, Enter или щелчок закрепляет (Settings: clock.cities).
import QtQuick
import Quickshell.Io
import "../common"
import "../common/tz.js" as Tz

Item {
    id: c
    property var cal: null               // PicCalendar
    readonly property var w: cal
    readonly property var root: w ? w.root : null
    readonly property bool live: w ? w.live : false
    readonly property var pins: Settings.get("clock", "cities") || []
    readonly property bool ask: root ? root.cityAsk : false
    readonly property string typed: root ? root.cityText : ""
    function k(v) { return w ? w.k(v) : v; }
    readonly property int m: w ? w.m : 20
    readonly property int rowH: k(40)
    readonly property int resH: k(24)
    readonly property int resN: ask && typed.trim() ? Math.max(1, found.length) : 0
    implicitHeight: head.height + resN * resH + (resN ? k(8) : 0) + (pins.length ? (pins.length + 1) * rowH : 0) + k(6)

    // ---- время ----
    property real now: Date.now()
    Timer { interval: 1000; repeat: true; running: c.live; triggeredOnStart: true; onTriggered: { const t = Date.now(); if (Math.floor(t / 6e4) !== Math.floor(c.now / 6e4)) c.now = t; } }
    property var offs: ({})              // пояс -> минут от UTC; считает date: у QML своих поясов нет
    readonly property int here: -new Date(now).getTimezoneOffset()
    readonly property var zones: pins.concat(found).map(x => x.zone).filter((z, i, a) => z && a.indexOf(z) === i)
    readonly property string need: zones.join(" ") + " " + Math.floor(now / 36e5)      // новые города или новый час (перевод часов)
    onNeedChanged: if (live) tzProc.go()
    onLiveChanged: if (live) tzProc.go(); else { shift = 0; }
    Process {
        id: tzProc
        property var buf: ({})
        property bool again: false
        function go() {
            if (!c.zones.length) return;
            if (running) { again = true; return; }
            buf = {}; command = ["sh", "-c", 'for z; do printf "%s\\t" "$z"; TZ="$z" date +%z; done', "tz"].concat(c.zones); running = true;
        }
        stdout: SplitParser { onRead: l => { const p = l.split("\t"); if (p.length > 1) tzProc.buf[p[0]] = Tz.offset(p[1]); } }
        onExited: { c.offs = Object.assign({}, c.offs, buf); if (again) { again = false; go(); } }
    }
    property real shift: 0               // насколько сдвинуто время мышью, минут
    property real shown: shift
    Behavior on shown { enabled: c.live; NumberAnimation { duration: Fx.ms(170); easing.type: Easing.OutCubic } }
    function at(off, sh) {               // время при поясе off: минуты суток и день относительно здешнего
        const t = Math.floor(now / 6e4) + Math.round(sh), a = t + off, b = t + here;
        return { m: ((a % 1440) + 1440) % 1440, day: Math.floor(a / 1440) - Math.floor(b / 1440) };
    }
    function hm(m) { const h = Math.floor(m / 60), q = Math.round(m % 60); return (h < 10 ? "0" : "") + h + ":" + (q < 10 ? "0" : "") + q; }
    function dayWord(d) { return d > 0 ? "tomorrow" : d < 0 ? "yesterday" : ""; }
    readonly property string rel: {
        const a = Math.abs(Math.round(shift)), h = Math.floor(a / 60), q = a % 60, t = (h ? h + " h" : "") + (h && q ? " " : "") + (q ? q + " min" : "");
        return a === 0 ? "" : shift > 0 ? "in " + t : t + " ago";
    }

    // ---- поиск ----
    property var list: []
    FileView { id: isoF; path: "/usr/share/zoneinfo/iso3166.tab"; printErrors: false; onLoaded: c.load() }
    FileView { id: tabF; path: "/usr/share/zoneinfo/zone.tab"; printErrors: false; onLoaded: c.load() }
    function load() { list = Tz.parse(tabF.text(), isoF.text()); }
    property var web: ({ q: "", list: [] })
    readonly property var found: {
        const q = typed.trim();
        if (!ask || !q) return [];
        const g = web.q === q ? web.list : [], l = Tz.find(list, q, 5);
        return g.concat(l.filter(x => !g.some(y => y.zone === x.zone))).slice(0, 5);
    }
    property int sel: 0
    onTypedChanged: { sel = 0; geo.restart(); }
    onAskChanged: if (!ask) web = { q: "", list: [] }
    Timer {
        id: geo; interval: 280
        onTriggered: {
            const q = c.typed.trim();
            if (!c.ask || q.length < 2) return;
            c.root.getJson("https://geocoding-api.open-meteo.com/v1/search?count=6&language=" + (/[а-яё]/i.test(q) ? "ru" : "en") + "&name=" + encodeURIComponent(q),
                           d => { if (c.ask && c.typed.trim() === q) c.web = { q: q, list: Tz.geo(d) }; }, () => {});
        }
    }
    function pinned(x) { return pins.findIndex(p => p.zone === x.zone && p.name === x.name); }
    function toggle(x) {
        const i = pinned(x), a = pins.slice();
        if (i >= 0) a.splice(i, 1); else if (a.length < 8) a.push({ name: x.name, zone: x.zone });
        Settings.set("clock", "cities", a);
    }
    function take(i) { const x = found[i]; if (!x) return; if (pinned(x) < 0) toggle(x); root.cityAsk = false; }
    Connections {
        target: c.root
        enabled: c.ask && c.live
        function onCityKey(d) { if (d === 0) c.take(c.sel); else if (c.found.length) c.sel = (c.sel + d + c.found.length) % c.found.length; }
    }

    component Mono: PicText { font.family: c.w ? c.w.mono : ""; font.pixelSize: c.w ? c.w.fs : 14; color: c.w ? c.w.fg : "white" }

    Item {   // ---- подпись и «+ city», она же строка ввода ----
        id: head
        width: c.width; height: c.k(34)
        Rectangle { x: c.m; width: parent.width - 2 * c.m; height: 2; color: c.w ? c.w.fg : "white"; opacity: 0.28 }
        Mono {
            id: capT
            visible: !c.ask
            x: c.m; y: c.k(12); font.pixelSize: c.w ? c.w.fsS : 12
            text: c.rel || (c.pins.length ? "now" : "time in other cities"); opacity: c.rel ? 1 : 0.55
        }
        Rectangle {
            id: inp
            visible: c.ask
            x: c.m; y: c.k(8); width: parent.width - 2 * c.m; height: c.k(22)
            color: "transparent"; border.width: 1; border.color: c.w ? c.w.fg : "white"
            Mono { id: inT; x: c.k(8); anchors.verticalCenter: parent.verticalCenter; text: c.typed; width: Math.min(implicitWidth, parent.width - c.k(60)); elide: Text.ElideLeft }
            Mono { visible: !c.typed; x: c.k(18); anchors.verticalCenter: parent.verticalCenter; text: "city or country"; opacity: 0.45 }
            Rectangle {
                x: inT.x + inT.width + 1; anchors.verticalCenter: parent.verticalCenter; width: c.k(7); height: c.k(14); color: c.w ? c.w.fg : "white"
                property bool on: true; visible: on
                Timer { interval: 530; repeat: true; running: c.ask && c.live; onTriggered: parent.on = !parent.on; onRunningChanged: parent.on = true }
            }
        }
        Mono {
            id: plus
            anchors.right: parent.right; anchors.rightMargin: c.m + (c.ask ? c.k(8) : 0)
            y: c.k(c.ask ? 11 : 12); font.pixelSize: c.w ? c.w.fsS : 12
            text: c.ask ? "esc" : "+ city"; opacity: plA.containsMouse ? 1 : 0.55
            MouseArea { id: plA; anchors.fill: parent; anchors.margins: -c.k(7); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.root.cityAsk = !c.root.cityAsk }
        }
    }
    Column {   // ---- что нашлось ----
        id: res
        y: head.height; width: c.width
        Repeater {
            model: c.resN
            Item {
                id: r
                required property int index
                readonly property var x0: c.found[index] || null
                readonly property bool hot: x0 !== null && index === c.sel
                readonly property var t: x0 && c.offs[x0.zone] !== undefined ? c.at(c.offs[x0.zone], 0) : null
                width: c.width; height: c.resH
                Rectangle { x: c.m; width: (parent.width - 2 * c.m) * (r.hot ? 1 : 0); height: parent.height; color: c.w ? c.w.fg : "white"; visible: width > 0 }
                Mono { id: rn; x: c.m + c.k(8); anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, c.k(150)); elide: Text.ElideRight
                       text: r.x0 ? r.x0.name : geo.running || c.web.q !== c.typed.trim() && c.typed.trim().length > 1 ? "searching" : "nothing found"; color: r.hot ? "#000000" : c.w.fg; opacity: r.x0 ? 1 : 0.5 }
                Mono { x: rn.x + rn.width + c.k(10); anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, rt.x - x - c.k(8)); visible: width > c.k(20); elide: Text.ElideRight
                       text: r.x0 ? (c.pinned(r.x0) >= 0 ? "pinned" : r.x0.country) : ""; color: rn.color; opacity: r.hot ? 0.7 : 0.5 }
                Mono { id: rt; anchors.right: parent.right; anchors.rightMargin: c.m + c.k(8); anchors.verticalCenter: parent.verticalCenter; text: r.t ? c.hm(r.t.m) : ""; color: rn.color }
                MouseArea { anchors.fill: parent; enabled: r.x0 !== null; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: c.sel = r.index; onClicked: c.take(r.index) }
            }
        }
    }
    Column {   // ---- здесь и закреплённые ----
        y: head.height + c.resN * c.resH + (c.resN ? c.k(8) : 0); width: c.width
        Repeater {
            model: c.pins.length ? c.pins.length + 1 : 0
            Item {
                id: ct
                required property int index
                readonly property var pin: index ? c.pins[index - 1] || null : null
                readonly property bool known: !index || pin !== null && c.offs[pin.zone] !== undefined
                readonly property int off: !index ? c.here : known ? c.offs[pin.zone] : 0
                readonly property var t: c.at(off, c.shown)
                readonly property real hour: t.m / 60
                width: c.width; height: c.rowH
                Mono { id: nm; x: c.m; y: 0; width: Math.min(implicitWidth, c.k(150)); elide: Text.ElideRight; text: ct.index ? ct.pin ? ct.pin.name : "" : "Here" }
                Mono {
                    x: nm.x + nm.width + c.k(9); y: 0; opacity: 0.5
                    text: !ct.index || !ct.known ? "" : (ct.off === c.here ? "same time" : Tz.diff(ct.off - c.here)) + (ct.t.day ? ", " + c.dayWord(ct.t.day) : "")
                }
                Mono { id: tm; anchors.right: parent.right; anchors.rightMargin: c.m; y: 0; text: ct.known ? c.hm(ct.t.m) : "--:--" }
                Mono {   // открепить
                    visible: ct.index > 0 && (rowA.containsMouse || xA.containsMouse || barA.containsMouse)
                    anchors.right: tm.left; anchors.rightMargin: c.k(10); y: 0; text: "unpin"; opacity: xA.containsMouse ? 1 : 0.5
                    MouseArea { id: xA; anchors.fill: parent; anchors.margins: -c.k(4); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (ct.pin) c.toggle(ct.pin) }
                }
                MouseArea { id: rowA; width: parent.width; height: c.k(20); z: -1; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                Item {   // сутки: 24 часа
                    id: day
                    x: c.m; y: c.k(19); width: parent.width - 2 * c.m; height: c.k(12)
                    readonly property real cw: (width + 2) / 24
                    Repeater {
                        model: 24
                        Rectangle {
                            required property int index
                            readonly property bool sun: index >= 7 && index < 21
                            readonly property real near: ct.known ? Math.max(0, 1 - Math.abs(index + 0.5 - ct.hour) / 1.0) : 0     // выступ под текущим часом, между часами — делится на два
                            x: Math.round(index * day.cw); width: Math.round((index + 1) * day.cw) - x - 2
                            height: 2 * Math.round((c.k(4) + near * c.k(8)) / 2); y: day.height - height
                            color: c.w ? c.w.fg : "white"
                            opacity: near > 0.5 ? 1 : sun ? 0.5 : 0.18
                        }
                    }
                    MouseArea {
                        id: barA
                        anchors.fill: parent; anchors.topMargin: -2; anchors.bottomMargin: -4
                        hoverEnabled: true; enabled: ct.known; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.NoButton
                        onPositionChanged: e => {
                            const want = Math.round(Math.max(0, Math.min(1, e.x / width)) * 96) * 15;      // по четверти часа
                            c.shift = want - c.at(ct.off, 0).m;
                        }
                        onContainsMouseChanged: if (containsMouse) back.stop(); else back.restart()
                    }
                }
            }
        }
    }
    Timer { id: back; interval: 120; onTriggered: c.shift = 0 }
}
