// Строка списка в центре уведомлений (ModNotifications.qml).
// d — {k: app|sum|body|gap|empty, e: уведомление, t: текст}, cp — проявление из шума 0..1, hot — под курсором.
import QtQuick
import "../common"

Item {
    id: el
    property var d: ({ k: "gap" })
    property real cp: 1
    property bool hot: false
    property real cw: 8          // ширина символа
    property int lh: 19          // высота строки
    property color fg: "white"
    property color dim: "gray"
    property font font
    height: lh

    component Part: Text {
        height: el.lh; verticalAlignment: Text.AlignVCenter
        font: el.font
        renderType: Text.NativeRendering
    }
    function noise(t) { return Fx.scramble(t, el.cp, "notifications"); }

    Rectangle {
        x: el.cw; width: parent.width - 2 * el.cw; height: parent.height
        color: "#1fffffff"
        visible: el.hot
    }
    Part {
        visible: el.cp > 0 && el.d.k !== "gap"
        x: 2 * el.cw
        color: el.d.k === "app" || el.d.k === "sum" ? el.fg : el.dim
        text: el.d.k === "app" ? el.noise("> " + el.d.e.app.toUpperCase())
            : el.d.k === "empty" ? el.noise("no notifications") : el.noise(el.d.t || "")
    }
    Part {   // время справа в строке приложения
        visible: el.d.k === "app"
        x: Math.floor(el.width / el.cw) * el.cw - 2 * el.cw - width
        color: el.dim
        text: el.d.k === "app" ? el.noise(Qt.formatTime(el.d.e.t, "HH:mm")) : ""
    }
}
