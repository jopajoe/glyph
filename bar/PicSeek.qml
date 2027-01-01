import QtQuick
import "../common"

// Перемотка трека: линия и квадрат-бегунок (плеер и окно с текстом песни). Мышь на полоске — бегунок подрос,
// на нём самом — ещё, нажат — самый большой; колесо — на 5 секунд
Item {
    id: seek
    property var w: null                 // PicBase
    property real pos: 0                 // секунды
    property real len: 0
    property bool usable: true
    signal moved(real to)
    height: w ? w.k(20) : 20
    readonly property bool dragging: ma.pressed
    readonly property real hoverV: ma.containsMouse || ma.pressed ? Math.max(0, Math.min(1, ma.mouseX / width)) : -1
    readonly property real v: ma.pressed ? hoverV : Math.max(0, Math.min(1, pos / Math.max(1, len)))
    property bool over: ma.containsMouse || ma.pressed
    property bool held: ma.pressed
    property bool near: held || ma.containsMouse && Math.abs(ma.mouseX - knob.cx) < (w ? w.k(12) : 12)
    property real sv: v                  // догоняет настоящее место: щелчок по полоске — скользит туда
    Behavior on sv { enabled: !!seek.w && seek.w.live; NumberAnimation { duration: seek.held ? Fx.ms(60) : Fx.ms(180); easing.type: Easing.OutCubic } }
    property real thick: over ? 4 : 2
    Behavior on thick { NumberAnimation { duration: Fx.ms(140); easing.type: Easing.OutCubic } }
    readonly property int mid: Math.round(height * 0.4) + 1
    readonly property color col: w ? w.fg : "white"
    Rectangle { y: seek.mid - height / 2; width: parent.width; height: seek.thick; color: seek.col; opacity: 0.28 }
    Rectangle { y: seek.mid - height / 2; width: Math.round(parent.width * seek.sv); height: seek.thick; color: seek.col }
    Rectangle {
        id: knob
        readonly property real cx: 4 + (seek.width - 8) * seek.sv
        property real s: seek.held ? 18 : seek.near ? 14 : seek.over ? 10 : 8
        Behavior on s { NumberAnimation { duration: Fx.ms(200); easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
        width: 2 * Math.round(s / 2); height: width      // у краёв окна не вылезает за рамку
        x: Math.round(Math.max(1, Math.min(seek.width - width - 1, cx - width / 2))); y: seek.mid - width / 2
        color: seek.col
    }
    Rectangle { visible: seek.hoverV >= 0 && !seek.near; x: Math.round((parent.width - 2) * seek.hoverV); y: seek.mid - 6; width: 2; height: 12; color: seek.col; opacity: 0.6 }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true; enabled: seek.usable; cursorShape: Qt.PointingHandCursor
        onReleased: m => seek.moved(Math.max(0, Math.min(1, m.x / width)) * seek.len)
        onWheel: e => seek.moved(Math.max(0, Math.min(seek.len, seek.pos + (e.angleDelta.y > 0 ? 5 : -5))))
    }
}
