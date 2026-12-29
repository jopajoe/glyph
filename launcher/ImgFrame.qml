// Рамка картинки в лаунчере: тонкая линия с отступом (паспарту) + уголки-скобки, как у рамки окна.
// Обнимает реально нарисованную часть картинки (PreserveAspectFit), при Crop — всю картинку.
// Наведение (hot) — уголки вытягиваются, линия светлеет. Пока картинка грузится — пустой слот в точках.
// Ставится соседом картинки (в том же родителе).
import QtQuick
import "../common"

Item {
    id: f
    property Image img: null
    property color fg: Theme.ink("#e6e6e6")
    property color dim: Theme.ink("#8a8a8a")
    property bool hot: false
    property bool show: true
    property bool placeholder: true     // показывать пустой слот, пока грузится
    property int gap: 4
    readonly property bool ready: !!img && img.status === Image.Ready
    readonly property bool crop: !!img && img.fillMode === Image.PreserveAspectCrop
    readonly property real pw: !img ? 0 : (ready && !crop ? img.paintedWidth : img.width)
    readonly property real ph: !img ? 0 : (ready && !crop ? img.paintedHeight : img.height)
    x: img ? img.x + (img.width - pw) / 2 - gap : 0
    y: img ? img.y + (img.height - ph) / 2 - gap : 0
    width: pw + 2 * gap
    height: ph + 2 * gap
    visible: show && !!img && pw > 0 && (ready || placeholder)

    property real k: hot ? 1 : 0
    Behavior on k { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

    Text {   // пустой слот: сетка точек
        anchors.fill: parent
        anchors.margins: f.gap + 2
        visible: !f.ready
        clip: true
        text: "·   ".repeat(600)
        wrapMode: Text.WrapAnywhere
        color: f.dim
        opacity: 0.35
        font.pixelSize: 12
        lineHeight: 1.1
    }
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: f.ready ? f.dim : Qt.rgba(f.dim.r, f.dim.g, f.dim.b, 0.5)
        opacity: 0.4 + 0.4 * f.k
    }
    Repeater {
        model: 4
        Item {
            required property int index
            readonly property bool rt: index % 2 === 1
            readonly property bool bt: index > 1
            readonly property real len: 8 + 6 * f.k
            x: rt ? f.width - len + 1 : -1
            y: bt ? f.height - len + 1 : -1
            width: len; height: len
            opacity: f.ready ? 1 : 0.5
            Rectangle { x: parent.rt ? parent.len - 2 : 0; width: 2; height: parent.len; color: f.fg }
            Rectangle { y: parent.bt ? parent.len - 2 : 0; width: parent.len; height: 2; color: f.fg }
        }
    }
}
