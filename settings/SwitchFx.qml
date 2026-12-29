import QtQuick
import "../common"

// Переключатель: рамка-дорожка, квадратный ползунок едет с пружиной, дорожка заливается точками.
Item {
    id: sw
    property bool on: false
    property bool hot: false
    property color fg: Theme.ink("#e6e6e6")
    property color dim: Theme.ink("#5a5a5a")
    implicitWidth: 40
    implicitHeight: 18
    property real k: on ? 1 : 0
    Behavior on k { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.6 } }
    property real fill: on ? 1 : 0
    Behavior on fill { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    Rectangle {   // дорожка
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: sw.hot || sw.on ? sw.fg : sw.dim
        Behavior on border.color { ColorAnimation { duration: 160 } }
    }
    // заливка точками слева до ползунка
    Item {
        x: 2; y: 2
        width: Math.max(0, (sw.width - 4) * sw.fill)
        height: sw.height - 4
        clip: true
        Grid {
            columns: Math.ceil((sw.width - 4) / 3); spacing: 2
            Repeater {
                model: Math.ceil((sw.width - 4) / 3) * Math.ceil((sw.height - 4) / 3)
                Rectangle { width: 1; height: 1; color: sw.fg; opacity: 0.55 }
            }
        }
    }
    Rectangle {   // ползунок
        width: sw.height - 6; height: sw.height - 6
        y: 3
        x: 3 + (sw.width - 6 - width) * sw.k
        color: sw.on ? sw.fg : sw.dim
        Behavior on color { ColorAnimation { duration: 180 } }
    }
}
