import QtQuick
import "../common"

// Значок (photo: false) или фото, нарисованные точками. inv — чёрным по белой плашке.
// Светлую тему делает шейдер всего окна (ThemeFx), поэтому там светлое и тёмное меняются местами
Item {
    id: q
    property string src: ""
    property bool inv: false
    property bool photo: false
    property real align: 0.5             // какая часть кадра видна по высоте: 0 — верх, 1 — низ
    property color ink: inv ? "#000000" : Theme.ink("#e6e6e6")
    property real px0: photo || width >= 80 ? 2 : 1
    readonly property bool ready: im.status === Image.Ready
    visible: src !== ""
    clip: photo
    Item {
        id: box
        anchors.fill: parent
        visible: false
        layer.enabled: true; layer.smooth: true      // всегда: после выключения слоя ShaderEffect источник не находит
        Image {
            id: im
            readonly property real k: implicitWidth > 0 && implicitHeight > 0 ? Math.max(q.width / implicitWidth, q.height / implicitHeight) : 1
            width: q.photo ? Math.ceil(implicitWidth * k) : q.width
            height: q.photo ? Math.ceil(implicitHeight * k) : q.height
            x: Math.round((q.width - width) / 2)
            y: Math.round((q.height - height) * (q.photo ? q.align : 0.5))
            source: q.src
            asynchronous: q.photo        // значки — только сразу: image://icon в чужом потоке роняет шелл (KIconLoader не для потоков)
            smooth: true; mipmap: true
            fillMode: q.photo ? Image.Stretch : Image.PreserveAspectFit
            sourceSize: q.photo ? Qt.size(720, 0) : Qt.size(q.width, q.height)
        }
    }
    property real gain: ready ? 1 : 0
    Behavior on gain { enabled: q.photo; NumberAnimation { duration: Fx.ms(260); easing.type: Easing.OutCubic } }
    ShaderEffect {
        anchors.fill: parent
        property var src: box
        property size size: Qt.size(width, height)
        property color ink: q.ink
        property real gain: q.gain
        property real neg: q.inv !== Theme.light ? 1 : 0
        property real px0: q.px0
        property real photo: q.photo ? 1 : 0
        fragmentShader: Qt.resolvedUrl("dither.frag.qsb")
    }
}
