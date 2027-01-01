// Помидор в окне бара (tomato.frag): налит на оставшееся время, деления вокруг — сколько прошло; в перерыве наливается снова
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property bool on: root ? root.pomoOn : false
    readonly property string phase: root ? root.pomoPhase : "idle"
    readonly property int sec: root ? (on ? root.pomoSec : root.pomoLen("work")) : 0
    readonly property int total: root ? Math.max(1, root.pomoLen(on ? phase : "work")) : 1
    readonly property int heroH: 2 * k(92)
    implicitHeight: body.y + body.height
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }
    PicScene {
        w: pw; height: pw.heroH
        property real part: pw.on ? 1 - pw.sec / pw.total : 0
        property real fill: !pw.on ? 1 : pw.phase === "work" ? 1 - part : part
        Behavior on fill { NumberAnimation { duration: 400 } }
        property vector3d at: Qt.vector3d(122, 47, 32)
        gain: pw.root && pw.root.pomoPaused ? 0.6 : 1
        Behavior on gain { NumberAnimation { duration: 200 } }
        fragmentShader: Qt.resolvedUrl("tomato.frag.qsb")
    }
    RollText { id: big; x: pw.m - 2; cap: pw.k(26); text: pw.root ? pw.root.pomoFmt(pw.sec) : ""; font.family: pw.serif; font.pixelSize: pw.px(4); color: pw.fg }
    PicText { x: pw.m; cap: pw.k(92); text: ({ idle: "Ready", work: "Focus", short: "Break", long: "Long break" })[pw.phase] || ""; font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg }
    Mono { x: pw.m; cap: pw.k(114); text: !pw.root ? "" : pw.root.pomoPaused ? "paused" : pw.on ? "until " + Qt.formatTime(new Date(Date.now() + pw.sec * 1000), "HH:mm") : "click start"; opacity: 0.6 }
    Row {
        x: pw.m; y: pw.k(138); spacing: pw.k(6)
        Repeater {
            model: 4
            Rectangle {
                required property int index
                readonly property int done: pw.root ? pw.root.pomoDone % 4 : 0
                width: pw.k(12); height: width; color: index < done ? pw.fg : "transparent"; border.width: 2; border.color: pw.fg
                opacity: index < done || index === done && pw.phase === "work" ? 1 : 0.4
            }
        }
        Mono { text: pw.root && pw.root.pomoDone ? "  " + pw.root.pomoDone + " done" : ""; font.pixelSize: pw.fsS; opacity: 0.6 }
    }
    Column {
        id: body
        y: pw.heroH; width: pw.width
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        Row {
            readonly property bool run: pw.on && !!pw.root && !pw.root.pomoPaused
            PicTile { w: pw; width: Math.round(pw.width / 3); icon: parent.run ? "pause" : "play"; text: !pw.on ? "start" : parent.run ? "pause" : "resume"; onClicked: pw.root.pomoToggle() }
            PicTile { w: pw; width: Math.round(pw.width / 3); icon: "next"; text: pw.phase === "work" || !pw.on ? "to break" : "to work"; usable: pw.on; onClicked: pw.root.pomoNext(false) }
            PicTile { w: pw; width: pw.width - 2 * Math.round(pw.width / 3); icon: "restart"; text: "reset"; usable: pw.on; onClicked: pw.root.pomoReset() }
        }
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        Repeater {
            model: pw.root ? pw.root.pomoPresets.length : 0
            PicRow {
                required property int index
                readonly property var q: pw.root.pomoPresets[index]
                w: pw; mark: "radio"; on: pw.root.pomoPreset === index; text: q[0] + " min focus, " + q[1] + " break"; side: "long " + q[2]
                onClicked: { pw.root.pomoPreset = index; if (!pw.root.pomoOn) pw.root.pomoSave(); else pw.root.pomoStart(pw.root.pomoPhase); }
            }
        }
        Item { width: 1; height: pw.k(4) }
    }
}
