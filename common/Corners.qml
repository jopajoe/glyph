import QtQuick

// Утолщённые уголки рамки окна — одна настройка на все окна (Settings > Look > corner marks).
// x0..y1 — линия рамки, как в Shape рядом. Только у прямых углов: при скруглении окон Hyprland их нет
Item {
    id: c
    property real x0: 0.5
    property real y0: 0.5
    property real x1: parent ? parent.width - 0.5 : 0
    property real y1: parent ? parent.height - 0.5 : 0
    property real on: 1                  // раскрытие окна 0..1
    property color col: Theme.ink("#ffffff")
    readonly property bool used: Settings.fx("corners") === true && Theme.hyprRounding <= 0
    x: Math.floor(x0); y: Math.floor(y0)
    width: Math.ceil(x1) - x; height: Math.ceil(y1) - y
    opacity: on
    Repeater {
        model: c.used ? 4 : 0
        Item {
            required property int index
            readonly property bool r: index % 2 === 1
            readonly property bool b: index > 1
            x: r ? c.width - 14 : 0; y: b ? c.height - 14 : 0
            width: 14; height: 14
            Rectangle { x: parent.r ? 12 : 0; width: 2; height: 14; color: c.col }
            Rectangle { y: parent.b ? 12 : 0; width: 14; height: 2; color: c.col }
        }
    }
}
