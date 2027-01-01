import QtQuick

// Строка окна-картинки во всю ширину: под мышью — негатив. mark: check / radio / plus / ""; back и sub — стрелки
Item {
    id: r
    property var w: null
    property string text: ""
    property string side: ""
    property string mark: ""
    property bool on: false
    property bool usable: true
    property bool plain: false           // просто текст, без нажатия
    property bool dim: false
    property bool sub: false
    property string icon: ""
    property real bar: -1                // 0..1 — полоска доли под строкой
    property bool solid: false           // залита и без мыши (выбранное)
    signal clicked()
    signal wheel(int d)
    width: w ? w.width : 0; height: w ? w.k(26) : 26
    readonly property bool hot: ma.containsMouse && usable
    readonly property bool inv: hot || solid
    readonly property color col: inv ? w.paper : w.fg
    Rectangle { anchors.fill: parent; color: r.w ? r.w.fg : "white"; opacity: r.inv ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
    Item {
        id: box
        visible: r.mark !== ""
        x: r.w ? r.w.m : 0; y: Math.round((parent.height - height) / 2); width: r.w ? r.w.k(12) : 12; height: width
        opacity: r.usable ? 1 : 0.4
        Rectangle { visible: r.mark !== "plus"; anchors.fill: parent; color: "transparent"; border.width: 2; border.color: r.col; radius: r.mark === "radio" ? width / 2 : 0; antialiasing: false }
        Rectangle { visible: r.mark !== "plus"; anchors.centerIn: parent; width: r.on ? parent.width - 8 : 0; height: width; color: r.col; Behavior on width { NumberAnimation { duration: 110 } } }
        Rectangle { visible: r.mark === "plus"; anchors.centerIn: parent; width: parent.width - 2; height: 2; color: r.col }
        Rectangle { visible: r.mark === "plus"; anchors.centerIn: parent; width: 2; height: parent.width - 2; color: r.col }
    }
    PixIcon { id: ic; visible: r.icon !== ""; name: r.icon || "moon"; cell: r.w ? Math.max(1, Math.round(r.w.u)) : 1; col: r.col; x: box.x; y: Math.round((parent.height - height) / 2) }
    PicText {
        id: lt
        x: box.x + (r.mark !== "" ? box.width + r.w.k(10) : r.icon !== "" ? ic.width + r.w.k(9) : 0)
        y: Math.round((parent.height - implicitHeight) / 2)
        width: Math.min(implicitWidth, r.width - x - (r.w ? r.w.m : 0) - (rt.text || r.sub ? rt.implicitWidth + r.w.k(10) : 0)); elide: Text.ElideRight
        text: r.text; font.family: r.w ? r.w.mono : ""; font.pixelSize: r.w ? r.w.fs : 14; color: r.col
        opacity: !r.usable ? 0.4 : r.dim && !r.inv ? 0.55 : 1
    }
    PicText {
        id: rt
        x: r.width - (r.w ? r.w.m : 0) - implicitWidth; y: lt.y
        text: r.sub ? ">" : r.side; font: lt.font; color: r.col; opacity: r.inv ? 1 : 0.7
    }
    Rectangle { visible: r.bar >= 0; x: box.x; y: parent.height - 3; width: r.width - 2 * x; height: 2; color: r.col; opacity: 0.18 }
    Rectangle { visible: r.bar >= 0; x: box.x; y: parent.height - 3; width: Math.round((r.width - 2 * x) * Math.max(0, Math.min(1, r.bar))); height: 2; color: r.col; Behavior on width { NumberAnimation { duration: 260 } } }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true; enabled: r.usable && !r.plain
        cursorShape: Qt.PointingHandCursor
        onEntered: if (r.icon) ic.show()
        onClicked: r.clicked()
    }
}
