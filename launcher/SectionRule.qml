// Подпись раздела в карточке лаунчера: «wikipedia ─────» — как заголовок на рамке окна.
import QtQuick
import "../common"
import QtQuick.Controls

Item {
    id: sr
    property string text: ""
    property color dim: Theme.ink("#8a8a8a")
    implicitHeight: tag.implicitHeight
    Label {
        id: tag
        text: sr.text
        color: sr.dim
        font.bold: false
        font.pixelSize: 12
        anchors.verticalCenter: parent.verticalCenter
    }
    Rectangle {
        x: tag.implicitWidth + 8
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, sr.width - x)
        height: 1
        color: sr.dim
        opacity: 0.4
    }
}
