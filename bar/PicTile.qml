import QtQuick

// Кнопка окна-картинки: пиксельный значок и подпись, под мышью — негатив
Item {
    id: t
    property var w: null
    property string icon: "play"
    property string text: ""
    property bool on: false              // включено: залито всегда
    property bool usable: true
    property bool faint: false
    signal clicked()
    readonly property bool inv: ma.containsMouse && usable || on
    readonly property color col: inv ? w.paper : w.fg
    height: w ? w.k(text ? 58 : 42) : 42
    opacity: usable ? 1 : 0.35
    Rectangle { anchors.fill: parent; color: t.w ? t.w.fg : "white"; opacity: t.inv ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
    PixIcon { id: ic; name: t.icon; cell: t.w ? 2 * Math.max(1, Math.round(t.w.u)) : 2; col: t.col; opacity: t.faint && !t.inv ? 0.5 : 1; x: Math.round((parent.width - width) / 2); y: t.text ? t.w.k(7) : Math.round((parent.height - height) / 2) }
    PicText {
        x: Math.round((parent.width - implicitWidth) / 2); y: t.w ? t.w.k(39) : 0
        text: t.text; font.family: t.w ? t.w.mono : ""; font.pixelSize: t.w ? t.w.fsS : 12; color: t.col; opacity: t.inv ? 1 : 0.65
    }
    onIconChanged: ic.show()
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: t.usable; cursorShape: Qt.PointingHandCursor; onEntered: ic.show(); onClicked: t.clicked() }
}
