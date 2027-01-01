import QtQuick
import "../common"

// Справа от списка лаунчера (стиль big): что известно про выбранное и что с ним можно сделать. Строки делят высоту поровну
Item {
    id: sd
    property var app: null               // ModLauncher
    property var cur: null               // строка результатов
    property string say: ""
    property var facts: []               // [подпись, значение]
    property var acts: []                // строки действий (ModLauncher.extrasFor)
    property real p: 1
    readonly property int m: 16
    readonly property int lines: facts.length + acts.length + (acts.length ? 1 : 0)
    readonly property int headH: say ? txt.implicitHeight + 22 : 10
    readonly property int rh: Math.max(20, Math.min(42, Math.floor((height - headH - 8) / Math.max(1, lines))))
    implicitHeight: headH + lines * 28 + 8
    opacity: p
    BigText { id: txt; visible: text !== ""; x: sd.m; y: 12; width: sd.width - 2 * sd.m; wrapMode: Text.Wrap; o: 0.8
        maximumLineCount: sd.lines > 7 ? 2 : sd.lines > 2 ? 4 : 12; elide: Text.ElideRight; text: sd.say }
    Column {
        y: sd.headH; width: sd.width
        Repeater {
            model: sd.facts
            Item {
                required property var modelData
                width: sd.width; height: sd.rh
                BigText { id: fk; x: sd.m; anchors.verticalCenter: parent.verticalCenter; o: 0.45; text: parent.modelData[0] }
                BigText { anchors.right: parent.right; anchors.rightMargin: sd.m; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, sd.width - fk.x - fk.implicitWidth - sd.m - 12); elide: Text.ElideRight; text: parent.modelData[1] }
            }
        }
        Item {
            visible: sd.acts.length > 0; width: sd.width; height: visible ? sd.rh : 0
            BigText { id: sh; x: sd.m; anchors.verticalCenter: parent.verticalCenter; o: 0.45; text: "shift" }
            Rectangle { x: sh.x + sh.implicitWidth + 10; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - sd.m; height: 1; color: Theme.ink("#e6e6e6"); opacity: 0.35 }
        }
        Repeater {
            model: sd.acts
            Rectangle {
                id: ac
                required property var modelData
                width: sd.width - 1; height: sd.rh
                color: ah.hovered ? Theme.ink("#e6e6e6") : "transparent"
                BigText { x: sd.m; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width - 2 * sd.m - (ad.visible ? ad.implicitWidth + 10 : 0)); elide: Text.ElideRight
                    color: ah.hovered ? "#000000" : Theme.ink("#e6e6e6"); text: String(ac.modelData.label).replace(/^↳ /, "") }
                BigText { id: ad; visible: ac.modelData.op === "win"; anchors.right: parent.right; anchors.rightMargin: sd.m; anchors.verticalCenter: parent.verticalCenter; o: 0.5; color: ah.hovered ? "#000000" : Theme.ink("#e6e6e6"); text: ac.modelData.desc }
                HoverHandler { id: ah; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: sd.app.launchRow(ac.modelData) }
            }
        }
    }
}
