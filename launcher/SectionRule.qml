// Подпись раздела в карточке лаунчера: «wikipedia ─────» — как заголовок на рамке окна.
import QtQuick
import "../common"

Item {
    id: sr
    property string text: ""
    property color dim: Theme.ink("#8a8a8a")
    implicitHeight: tag.implicitHeight
    Text {
        id: tag
        text: sr.text
        color: sr.dim
        font.family: Settings.mono
        font.pixelSize: 14
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
        anchors.verticalCenter: parent.verticalCenter
    }
    Rectangle {
        x: tag.implicitWidth + 8
        y: Math.round(sr.height / 2)   // целый пиксель — линия не мылится
        width: Math.max(0, sr.width - x)
        height: 1
        color: sr.dim
        opacity: 0.4
    }
}
