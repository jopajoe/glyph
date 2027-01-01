// Значок в баре, который умеют выключать (микрофон): выключили — черта прорезает его наискось и следом он краснеет,
// включили — черта втягивается, значок подпрыгивает. Передумали на полпути — та же кромка едет обратно
import QtQuick
import "../common"

Item {
    id: b
    property bool off: false
    property int glyph: 0
    property int glyphOff: 0
    property color onColor: "white"
    property color offColor: "red"
    property string fontFamily: ""
    property int size: 14
    property real p: off ? 1 : 0     // 0 — включён, 1 — выключен
    property bool ready: false       // при запуске бара — сразу нужный вид
    Component.onCompleted: ready = true
    Behavior on p { enabled: b.ready; NumberAnimation { id: wipe; duration: Fx.ms(320); easing.type: Easing.InOutQuad } }
    implicitWidth: on.implicitWidth; implicitHeight: on.implicitHeight
    onOffChanged: if (ready) { hop.stop(); thud.stop(); rotation = 0; lift.y = 0; (off ? thud : hop).restart(); }

    transform: Translate { id: lift }
    SequentialAnimation {
        id: thud
        NumberAnimation { target: b; property: "rotation"; to: -12; duration: Fx.ms(120); easing.type: Easing.OutQuad }
        NumberAnimation { target: b; property: "rotation"; to: 0; duration: Fx.ms(240); easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: hop
        PauseAnimation { duration: Fx.ms(120) }
        NumberAnimation { target: lift; property: "y"; to: -3; duration: Fx.ms(110); easing.type: Easing.OutQuad }
        NumberAnimation { target: lift; property: "y"; to: 0; duration: Fx.ms(260); easing.type: Easing.OutBounce }
    }

    component Gl: Text {
        id: g
        property int code: 0
        text: code ? String.fromCodePoint(code) : ""
        font.family: b.fontFamily; font.pixelSize: b.size
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
        Text { x: 1; text: g.text; color: g.color; font: g.font; renderType: Text.NativeRendering }   // на пиксель жирнее
    }
    readonly property bool mid: p > 0 && p < 1
    Gl { id: on; code: b.glyph; color: b.onColor; visible: b.p <= 0 }
    Gl { code: b.glyphOff; color: b.offColor; visible: b.p >= 1 }
    Loader {   // текстуры нужны только на время смены
        active: b.mid
        sourceComponent: Item {
            width: b.implicitWidth + 2; height: b.implicitHeight
            Item { id: was; width: parent.width; height: parent.height; Gl { code: b.glyph; color: b.onColor } }
            Item { id: now; width: parent.width; height: parent.height; Gl { code: b.glyphOff; color: b.offColor } }
            ShaderEffectSource { id: wasTex; sourceItem: was; hideSource: true; visible: false }
            ShaderEffectSource { id: nowTex; sourceItem: now; hideSource: true; visible: false }
            ShaderEffect {
                anchors.fill: parent
                property var from: wasTex
                property var to: nowTex
                property real p: b.p
                property real edge: 0.3
                property vector2d dir: Qt.vector2d(1, 1)
                property size size: Qt.size(width, height)
                fragmentShader: Qt.resolvedUrl("glyphwipe.frag.qsb")
            }
        }
    }
}
