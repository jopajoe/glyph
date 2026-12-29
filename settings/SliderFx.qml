import QtQuick
import "../common"

// Ползунок в ASCII: [#########-------] 0.70 — заливка едет плавно, тянется мышью.
Item {
    id: sl
    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 0.05
    property bool hot: false
    property color fg: Theme.ink("#e6e6e6")
    property color dim: Theme.ink("#5a5a5a")
    property string fontName: Settings.mono
    property int fontSize: 16
    property int cells: 20
    signal moved(real v)
    readonly property real frac: (value - from) / (to - from)
    property real shown: frac
    Behavior on shown { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row
        Text { text: "["; color: sl.dim; font.family: sl.fontName; font.pixelSize: sl.fontSize }
        Item {
            id: track
            width: probe.implicitWidth * sl.cells; height: probe.implicitHeight
            Text { id: probe; visible: false; text: "#"; font.family: sl.fontName; font.pixelSize: sl.fontSize }
            Item {   // пустая часть: начинается там, где кончается заливка
                x: track.width * sl.shown
                width: track.width - x; height: parent.height; clip: true
                Text {
                    x: -parent.x
                    text: "-".repeat(sl.cells); color: sl.dim
                    font.family: sl.fontName; font.pixelSize: sl.fontSize
                }
            }
            Item {   // заполненная часть: обрезается плавно, не по целым клеткам
                width: track.width * sl.shown; height: parent.height; clip: true
                Text {
                    text: "#".repeat(sl.cells); color: sl.hot ? Theme.ink("#ffffff") : sl.fg
                    font.family: sl.fontName; font.pixelSize: sl.fontSize
                }
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                function apply(mx) {
                    const f = Math.max(0, Math.min(1, (mx - 4) / track.width));
                    const v = sl.from + Math.round(f * (sl.to - sl.from) / sl.step) * sl.step;
                    sl.moved(Math.round(v * 100) / 100);
                }
                onPressed: mouse => apply(mouse.x)
                onPositionChanged: mouse => { if (pressed) apply(mouse.x); }
            }
        }
        Text { text: "] "; color: sl.dim; font.family: sl.fontName; font.pixelSize: sl.fontSize }
        Text { text: sl.value.toFixed(sl.step >= 1 ? 0 : 2); color: sl.hot ? Theme.ink("#ffffff") : sl.fg; font.family: sl.fontName; font.pixelSize: sl.fontSize }
    }
}
