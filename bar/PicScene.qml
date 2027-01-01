import QtQuick

// Картинка-шейдер окна бара: общие для всех сцен свойства и часы (20 кадров/с, только пока окно открыто)
ShaderEffect {
    id: s
    property var w: null                 // PicBase
    property real time: 10
    property real rate: 1
    readonly property size size: Qt.size(width, height)
    readonly property color ink: w ? w.fg : "white"
    property real gain: 1
    readonly property real neg: w ? w.neg : 0
    property vector4d hole0: Qt.vector4d(0, 0, 0, 0)
    property vector4d hole1: Qt.vector4d(0, 0, 0, 0)
    property bool run: true
    signal tick()
    blending: true
    width: w ? w.width : 0
    Timer { interval: 50; repeat: true; running: !!s.w && s.w.live && s.w.moves && s.run; onTriggered: { s.time += 0.05 * s.rate; s.tick(); } }
}
