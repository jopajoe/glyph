// Тема в окне бара: сутки (dayarc.frag), светлая часть — когда тема светлая. Границы можно тянуть мышью, под ними — режимы
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property int heroH: 2 * k(76)
    readonly property bool plan: Theme.mode === "auto"
    property real hour: 0
    function tickNow() { const d = new Date(); hour = d.getHours() + d.getMinutes() / 60; }
    Component.onCompleted: tickNow()
    Timer { interval: 20000; repeat: true; running: pw.live; triggeredOnStart: true; onTriggered: pw.tickNow() }
    implicitHeight: body.y + body.height
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }
    PicScene {
        w: pw; y: pw.k(20); height: pw.heroH - y
        property real from: Theme.lightFrom % 24
        property real to: Theme.lightTo % 24
        property real now: pw.hour
        property real plan: pw.plan ? 1 : 0
        Behavior on from { NumberAnimation { duration: 140 } }
        Behavior on to { NumberAnimation { duration: 140 } }
        Behavior on plan { NumberAnimation { duration: 240 } }
        fragmentShader: Qt.resolvedUrl("dayarc.frag.qsb")
    }
    component Edge: Item {
        id: ed
        property real h: 0
        property bool end: false
        signal to(real v)
        x: Math.round(pw.width * (h % 24) / 24) - 10; y: pw.k(4); width: 20; height: pw.heroH - y
        opacity: pw.plan ? 1 : 0.35
        Rectangle { x: 9; y: pw.k(18); width: 2; height: parent.height - y; color: pw.fg }
        Rectangle { x: 10 - width / 2; y: parent.height - pw.k(24) - 5; width: eA.containsMouse || eA.pressed ? 12 : 8; height: width + 4; color: pw.fg }
        Mono { x: Math.max(4 - ed.x, Math.min(pw.width - ed.x - implicitWidth - 4, Math.round(10 - implicitWidth / 2))); y: pw.k(2); text: Theme.fmtHour(ed.h) }
        MouseArea {
            id: eA
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.SizeHorCursor; preventStealing: true
            onPositionChanged: e => { if (pressed) { const v = Math.round(mapToItem(pw, e.x, 0).x / pw.width * 48) / 2; if (v !== ed.h && v >= 0 && v <= 24) ed.to(v); } }
            onWheel: e => ed.to(ed.h + (e.angleDelta.y > 0 ? 0.5 : -0.5))
        }
    }
    Edge { h: Theme.lightFrom; onTo: v => Theme.setHours(v, Theme.lightTo) }
    Edge { h: Theme.lightTo; end: true; onTo: v => Theme.setHours(Theme.lightFrom, v) }
    Column {
        id: body
        y: pw.heroH; width: pw.width
        Row {
            Repeater {
                model: [["auto", "clock", "schedule"], ["light", "sun", "light"], ["dark", "moon", "dark"], ["wallpaper", "image", "wallpaper"]]
                PicTile {
                    required property var modelData
                    required property int index
                    w: pw; width: Math.round((index + 1) * pw.width / 4) - Math.round(index * pw.width / 4)
                    icon: modelData[1]; text: modelData[2]; on: Theme.mode === modelData[0]; onClicked: Theme.setMode(modelData[0])
                }
            }
        }
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        PicRow {
            w: pw; plain: true; dim: true; height: pw.k(30)
            text: Theme.mode === "wallpaper" ? (Theme.wall.ok && Theme.wall.light !== undefined ? "the wallpaper is " + Math.round(Theme.wall.light * 100) + "% bright" : "looking at the wallpaper...")
                : Theme.mode === "auto" ? (Theme.day ? "dark" : "light") + " at " + Theme.fmtHour(Theme.day ? Theme.lightTo : Theme.lightFrom) + ", drag the edges" : "always " + Theme.mode
            side: Theme.light ? "light now" : "dark now"
        }
    }
}
