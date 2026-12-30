// Строка списка в центре уведомлений (ModNotifications.qml).
// d — { t: текст, time: справа, mark: "+" / "-" (раскрыть / свернуть), ind: отступ в символах, bright: ярким },
// cp — проявление из шума 0..1, hot — под курсором, markHot — курсор на [+].
import QtQuick
import "../common"

Item {
    id: el
    property var d: ({})
    property real cp: 1
    property bool hot: false
    property bool markHot: false
    property real cw: 8          // ширина символа
    property int lh: 19          // высота строки
    property int cols: 46        // ширина окна в символах
    property color fg: "white"
    property color dim: "gray"
    property font font
    height: lh
    function noise(t) { return Fx.scramble(t, el.cp, "notifications"); }

    Rectangle {
        x: el.cw; width: parent.width - 2 * el.cw; height: parent.height
        color: "#1fffffff"
        visible: el.hot
    }
    Text {
        visible: el.cp > 0 && !!el.d.t
        x: (2 + (el.d.ind || 0)) * el.cw
        height: el.lh; verticalAlignment: Text.AlignVCenter
        color: el.d.bright ? el.fg : el.dim
        font: el.font; renderType: Text.NativeRendering
        text: el.d.t ? el.noise(el.d.t) : ""
    }
    Rectangle {
        x: mark.x; width: mark.implicitWidth; height: parent.height
        color: el.fg
        visible: mark.visible && el.markHot
    }
    Text {
        id: mark
        visible: !!el.d.mark && el.cp > 0
        x: (el.cols - 11) * el.cw
        height: el.lh; verticalAlignment: Text.AlignVCenter
        color: el.markHot ? "#000000" : el.fg
        font: el.font; renderType: Text.NativeRendering
        text: el.d.mark ? el.noise("[" + el.d.mark + "]") : ""
    }
    Text {
        visible: !!el.d.time && el.cp > 0
        x: (el.cols - 2) * el.cw - width
        height: el.lh; verticalAlignment: Text.AlignVCenter
        color: el.dim
        font: el.font; renderType: Text.NativeRendering
        text: el.d.time ? el.noise(el.d.time) : ""
    }
}
