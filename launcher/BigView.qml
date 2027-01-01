import QtQuick
import Quickshell
import "../common"
import "answers.js" as Ans

// Лаунчер в стиле big (Settings > Apps > launcher > style): сверху на белой плашке крупно то, что выбрано, под ней остальное
// в две колонки; у ответов (перевод, статья, программа) слева подробности, справа остальные строки.
// Выбранное стрелками улетает на плашку, а то, что на ней было, встаёт в список на его место — сдвигается одна строка
Item {
    id: v
    property var app: null               // ModLauncher
    property var win: null
    readonly property int headH: 44
    readonly property int plateH: 148
    readonly property int baseBody: 204  // высота под плашкой, пока подробности в неё влезают
    readonly property int footH: 40
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property var cur: {         // что на плашке: у раскрытых по Shift действий — их строка
        const r = app.results[app.sel];
        return r && (r.kind === "x" || r.kind === "appact") ? app.results[app.onPlate] || r : r || null;
    }
    readonly property var sp: specs.spec(cur)
    readonly property bool split: !!sp.body
    readonly property bool toy: app.toyShown
    readonly property int toyW: toy ? 256 : 0      // дерево стоит под плашкой справа, список слева от него — одной колонкой
    readonly property int lw: Math.round(width)
    readonly property int bodyW: !split ? 0 : app.results.length > 1 ? Math.round(lw * 2 / 3) : lw
    // остальных строк мало — окно ниже, пустого места не остаётся: до двух — одна колонка, дальше поровну в две
    readonly property int rest: Math.max(0, app.results.length - 1)
    readonly property int rowsN: toy ? 8 : rest <= 2 ? rest : Math.min(6, Math.ceil(rest / 2))
    readonly property int rowH: 34
    readonly property real bodyNeed: split ? bd.implicitHeight : rowsN * rowH
    property real bodyWant: bodyNeed     // растёт сразу, сжимается, когда перестали печатать — иначе прыгает на каждой букве
    onBodyNeedChanged: if (bodyNeed >= bodyWant || app.roll < 1) { shrink.stop(); bodyWant = bodyNeed; } else shrink.restart();
    onToyChanged: { shrink.stop(); bodyWant = bodyNeed; }
    Timer { id: shrink; interval: 200; onTriggered: v.bodyWant = v.bodyNeed }
    readonly property real bodyH: height - headH - plateH - footH
    readonly property int sideH: 29
    readonly property int slotsN: split ? Math.max(4, Math.floor((Math.min(bodyWant, baseBody + app.bigExtra) - 28) / sideH)) : toy ? 8 : 12
    Binding { target: v.app; property: "bigSlots"; value: v.slotsN }
    Binding { target: v.app; property: "bigStep"; value: v.split ? v.slotsN : Math.max(1, v.rowsN) }
    readonly property var slots: {
        const out = [], n = app.results.length;
        for (let i = app.top; i < n && out.length < slotsN; i++) if (i !== app.onPlate) out.push(i);
        return out;
    }
    function lineAt(y) { return Math.max(0, Math.floor(y / win.lh)); }

    BigSpec { id: specs; app: v.app }

    // ---- рисуем ----
    component Line: Rectangle { height: 1; color: v.fg; opacity: 0.35 * Math.min(1, v.app.intro * 1.5) }
    BigText {   // справа в строке поиска: что показано
        anchors.right: parent.right; anchors.rightMargin: 20; y: Math.round(v.headH / 2 - height / 2)
        readonly property var an: v.app.ansRows
        visible: v.width - implicitWidth - 40 > v.app.headW
        o: 0.45
        text: v.app.scramble(v.app.query === "" ? v.app.apps.length + " apps" : an.length > 1 && v.app.sel < an.length
              ? [an[v.app.sel].desc.replace(/^\w\w > \w\w$/, "translation")].concat(["tab: " + an.filter((x, i) => i !== v.app.sel).map(x => x.desc.replace(/^\w\w > \w\w$/, "translation")).join(", ")]).join(", ")
              : v.app.results.length + (v.app.results.length === 1 ? " result" : " results"), v.app.reveal)
    }
    BigPlate { id: plate; app: v.app; win: v.win; sp: v.sp; y: v.headH; width: v.lw; height: v.plateH; line: v.lineAt(v.headH) }

    BigBody {   // подробности
        id: bd
        y: v.headH + v.plateH; width: v.bodyW; height: v.bodyH; clip: true
        visible: v.split; app: v.app; minH: v.baseBody
        kind: v.sp.body || ""; d: v.sp.d || ({})
        opacity: v.app.rowP(v.lineAt(y) + 3)
    }
    Line { visible: v.split; x: v.bodyW; y: v.headH + v.plateH; width: 1; height: v.bodyH }
    Item {   // остальные строки: две колонки или одна справа от подробностей
        id: side
        x: v.split ? v.bodyW + 1 : 0; y: v.headH + v.plateH
        width: v.lw - x - v.toyW; height: v.bodyH; clip: true
        readonly property int cols: v.split || v.toy || v.rest <= 2 ? 1 : 2
        readonly property int rh: v.split ? v.sideH : v.rowH
        Item {
            visible: v.split; width: parent.width; height: 26
            readonly property var first: v.slots.length ? v.app.results[v.slots[0]] : null
            BigText { id: cap; x: 14; y: 8; o: 0.45; text: v.app.scramble(!parent.first ? "" : parent.first.kind === "web" ? "google" : v.app.ansRows.indexOf(parent.first) >= 0 ? "more answers" : "apps", v.app.rowP(v.lineAt(side.y))) }
            Line { visible: cap.text !== ""; x: cap.x + cap.implicitWidth + 10; y: 15; width: parent.width - x - 16 }
        }
        Repeater {
            model: v.slotsN
            BigRow {
                required property int index
                app: v.app
                i: index < v.slots.length ? v.slots[index] : -1
                num: !v.split
                screenW: v.win ? v.win.width : 2560
                readonly property bool second: side.cols === 2 && index >= v.rowsN
                x: second ? Math.ceil(side.width / 2) : 0
                y: v.split ? 26 + index * side.rh : (second ? index - v.rowsN : index) * side.rh
                width: side.cols === 2 ? Math.floor(side.width / 2) : side.width; height: side.rh
                line: v.lineAt(side.y + y)
            }
        }
        Line { visible: side.cols === 2; x: Math.floor(side.width / 2); width: 1; height: v.rowsN * v.rowH }
    }

    // ---- бонсай / корова: справа под плашкой ----
    Item {
        id: toyBox
        visible: v.toy
        x: v.width - width; y: v.headH + v.plateH; width: 256; height: v.bodyH; clip: true
        Line { width: 1; height: parent.height }
        Binding { target: v.app; property: "toyCols"; value: 38 }
        Binding { target: v.app; property: "toyRows"; value: 20 }
        BigText {
            id: tree
            anchors.bottom: parent.bottom; anchors.bottomMargin: v.app.toyKind === "bonsai" ? 0 : 8
            anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 1
            s: 12; lineHeightMode: Text.FixedHeight; lineHeight: 12
            textFormat: v.app.toyKind === "bonsai" ? Text.StyledText : Text.PlainText
            text: !v.toy ? "" : v.app.toyKind === "bonsai" ? v.app.toyHtml() : v.app.toyCow
            opacity: v.app.rowP(v.lineAt(200))
        }
        BigText { visible: v.app.toyKind === "bonsai"; x: 14; y: 10; o: 0.45 * v.app.reveal; text: "bonsai, " + v.app.bonsaiAgeText() }
    }

    BigFoot { y: v.height - v.footH; width: v.width; height: v.footH; app: v.app; sp: v.sp; cur: v.cur }
}
