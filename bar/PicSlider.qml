import QtQuick

// Ползунок окон-картинок бара: линия 2 px и квадратная ручка. Тянуть, щёлкнуть или крутить колесо; ПКМ — mute
Item {
    id: s
    property real value: 0
    property color col: "white"
    property bool off: false
    signal moved(real v)
    signal alt()
    implicitHeight: 14
    readonly property real v: Math.max(0, Math.min(1, value))
    property real shown: v
    Behavior on shown { enabled: !ma.pressed; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Rectangle { y: 6; width: parent.width; height: 2; color: s.col; opacity: 0.28 }
    Rectangle { y: 6; width: Math.round(parent.width * s.shown); height: 2; color: s.col; opacity: s.off ? 0.28 : 1; Behavior on opacity { NumberAnimation { duration: 200 } } }
    Rectangle {
        x: Math.round((parent.width - width) * s.shown); y: 7 - height / 2
        width: 6; height: ma.containsMouse || ma.pressed ? 12 : 8
        Behavior on height { NumberAnimation { duration: 90 } }
        color: s.col; opacity: s.off ? 0.5 : 1
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent; anchors.topMargin: -3; anchors.bottomMargin: -3
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        function at(x) { s.moved(Math.max(0, Math.min(1, (x - 3) / Math.max(1, width - 6)))); }
        onPressed: m => m.button === Qt.RightButton ? s.alt() : at(m.x)
        onPositionChanged: m => { if (pressedButtons & Qt.LeftButton) at(m.x); }
        onWheel: w => s.moved(Math.max(0, s.value + (w.angleDelta.y > 0 ? 0.05 : -0.05)))
    }
}
