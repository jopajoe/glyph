// Цифра часов в баре с перещёлкиванием: старая уезжает вверх и гаснет, новая выкатывается снизу (как на табло).
import QtQuick
import "../common"

Item {
    id: fd
    property string ch: ""
    property color color: "white"
    property string fontFamily: ""
    property int fontSize: 14
    property string cur: ""
    property string old: ""
    property real t: 1
    implicitWidth: fdNew.implicitWidth
    implicitHeight: fdNew.implicitHeight
    layer.enabled: t !== 1               // у краёв цифра тает, а не режется по линии
    layer.effect: EdgeFade { band: Math.max(3, (fd.height - fd.fontSize * 0.66) / 2) }
    Component.onCompleted: cur = ch
    onChChanged: {
        if (ch === cur) return;
        old = cur; cur = ch;
        fdAnim.restart();
    }
    NumberAnimation { id: fdAnim; target: fd; property: "t"; from: 0; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
    Text {
        text: fd.old; y: -fd.t * fd.height; opacity: 1 - fd.t; visible: fd.t < 1
        color: fd.color; font: fdNew.font; renderType: Text.NativeRendering
    }
    Text {
        id: fdNew
        text: fd.cur; y: (1 - fd.t) * fd.height
        color: fd.color
        font.family: fd.fontFamily; font.pixelSize: fd.fontSize; font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }
}
