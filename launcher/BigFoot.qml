import QtQuick
import "../common"

// Нижняя полоска лаунчера: режим, что делают клавиши, место в списке
Item {
    id: foot
    property var app: null               // ModLauncher
    property var sp: ({})                // BigSpec.spec()
    property var cur: null               // строка, про которую он
    readonly property real p: foot.app.revealEnd
    component Chip: Rectangle { property string t: ""; width: ct.implicitWidth + 16; height: 23; color: Theme.ink("#e6e6e6"); opacity: Math.min(1, foot.p * 1.5); BigText { id: ct; anchors.centerIn: parent; text: foot.app.scramble(parent.t, foot.p); color: "#000000" } }
    Rectangle { width: parent.width; height: 1; color: Theme.ink("#e6e6e6"); opacity: 0.35 * Math.min(1, foot.app.intro * 1.5) }
    Chip { id: mode; x: 20; anchors.verticalCenter: parent.verticalCenter; t: foot.app.modeName.toUpperCase() }
    Row {
        anchors.verticalCenter: parent.verticalCenter; x: mode.x + mode.width + 16; spacing: 18
        Repeater {
            model: [["enter", foot.sp.act || ""], ["tab", foot.app.ansRows.length > 1 ? "next answer" : ""], ["↑↓", foot.app.results.length > 1 ? "move" : ""],
                    ["shift", foot.cur && foot.app.extrasFor(foot.cur).length ? "more" : ""], ["del", foot.cur && foot.cur.kind === "clip" ? "delete" : ""],
                    ["/", foot.app.mode !== "help" ? "help" : ""], ["esc", foot.app.query ? "clear" : "close"]].filter(k => k[1])
            Row {
                id: kr
                required property var modelData
                spacing: 7
                BigText { text: foot.app.scramble(kr.modelData[0], foot.p) }
                BigText { text: foot.app.scramble(kr.modelData[1], foot.p); o: 0.45 }
            }
        }
    }
    BigText { anchors.right: pos.left; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; o: 0.45
              text: foot.app.scramble(foot.app.mode ? "" : foot.app.query === "" ? "most used first" : foot.app.appHit ? "best match" : "", foot.p) }
    Chip { id: pos; anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; t: foot.app.results.length ? (foot.app.sel + 1) + "/" + foot.app.results.length : "0/0" }
}
