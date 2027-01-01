import QtQuick

// Мягкие края окошка, в котором прокатывается цифра (layer.effect): у верха и низа она тает, а не режется по линии.
// band — высота края, px: стоящая цифра начинается сразу за ним, поэтому сама не тускнеет
ShaderEffect {
    property var source
    property real band: 4
    property real h: height
    fragmentShader: Qt.resolvedUrl("edgefade.frag.qsb")
}
