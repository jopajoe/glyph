// Колокольчик в баре: нет уведомлений — серый, есть — звенящий, «не беспокоить» — перечёркнутый.
// Смена вида: черта «не беспокоить» прорезает его наискось и так же втягивается назад;
// пустой наполняется снизу вверх, пустеет сверху вниз. Поворот — от «петельки».
import QtQuick
import "../common"

Item {
    id: b
    property bool dnd: false
    property int count: 0
    property color onColor: "white"
    property color offColor: "gray"
    property string fontFamily: ""
    property int size: 15

    readonly property int kind: dnd ? 2 : count > 0 ? 1 : 0
    property int from: kind       // что было
    property int to: kind         // что стало
    property real p: 1            // 0 — from, 1 — to
    property vector2d dir: Qt.vector2d(0, -1)
    implicitWidth: cur.implicitWidth
    implicitHeight: cur.implicitHeight
    transformOrigin: Item.Top

    function start() {
        if (kind === to) return;
        if (wipe.running && kind !== from) return;   // третий вид посреди смены — сперва доиграть (onFinished)
        if (wipe.running) {   // передумали на полпути — та же кромка едет обратно
            const was = p;
            wipe.stop();
            from = to; to = kind;
            dir = Qt.vector2d(-dir.x, -dir.y);
            p = 1 - was;
        } else {
            from = to; to = kind;
            // черта значка идёт из левого верхнего угла в правый нижний
            dir = to === 2 ? Qt.vector2d(1, 1) : from === 2 ? Qt.vector2d(-1, -1) : Qt.vector2d(0, to === 1 ? -1 : 1);
            p = 0;
        }
        wipe.start();
    }
    property bool ready: false        // при запуске бара — сразу нужный вид, без анимации
    Component.onCompleted: ready = true
    onKindChanged: {
        if (!ready) { from = to = kind; return; }
        const was = to;
        start();
        if (kind === 2) thud.restart();
        else if (was === 2) ring(0.6);
    }
    NumberAnimation { id: wipe; target: b; property: "p"; to: 1; duration: Fx.ms(b.to === 2 || b.from === 2 ? 380 : 320); easing.type: Easing.InOutQuad; onFinished: b.start() }

    // качнуть: k — сила (новое уведомление — 1)
    property real swing: 1
    function ring(k) { thud.stop(); swing = k; shake.restart(); }
    SequentialAnimation {
        id: shake
        NumberAnimation { target: b; property: "rotation"; to: 18 * b.swing; duration: 70; easing.type: Easing.OutQuad }
        NumberAnimation { target: b; property: "rotation"; to: -15 * b.swing; duration: 120; easing.type: Easing.InOutQuad }
        NumberAnimation { target: b; property: "rotation"; to: 10 * b.swing; duration: 110; easing.type: Easing.InOutQuad }
        NumberAnimation { target: b; property: "rotation"; to: -6 * b.swing; duration: 100; easing.type: Easing.InOutQuad }
        NumberAnimation { target: b; property: "rotation"; to: 0; duration: 90; easing.type: Easing.OutQuad }
    }
    // «не беспокоить»: черта толкает его вбок, и он сразу замирает
    SequentialAnimation {
        id: thud
        ScriptAction { script: shake.stop() }
        NumberAnimation { target: b; property: "rotation"; to: -9; duration: 130; easing.type: Easing.OutQuad }
        NumberAnimation { target: b; property: "rotation"; to: 0; duration: 220; easing.type: Easing.OutCubic }
    }

    component Bell: Text {
        property int k: 0
        text: String.fromCodePoint([0xF009A, 0xF009E, 0xF009B][k])
        color: k === 1 ? b.onColor : b.offColor
        font.family: b.fontFamily; font.pixelSize: b.size
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }
    Bell { id: cur; k: b.to; visible: !wipe.running }
    Loader {   // текстуры нужны только на время смены
        active: wipe.running
        sourceComponent: Item {
            width: b.implicitWidth; height: b.implicitHeight
            Bell { id: was; k: b.from }
            Bell { id: now; k: b.to }
            ShaderEffectSource { id: wasTex; sourceItem: was; hideSource: true; visible: false }
            ShaderEffectSource { id: nowTex; sourceItem: now; hideSource: true; visible: false }
            ShaderEffect {
                anchors.fill: parent
                property var from: wasTex
                property var to: nowTex
                property real p: b.p
                property real edge: 0.35
                property vector2d dir: b.dir
                property size size: Qt.size(width, height)
                fragmentShader: Qt.resolvedUrl("glyphwipe.frag.qsb")
            }
        }
    }
}
