import QtQuick
import Quickshell
import "../common"

// Лаунчер в стиле big (Settings > Apps > launcher > style): сверху на белой плашке крупно то, что выбрано, под ней список
// в один столбец. Список стоит на месте, по нему ездит белая полоса; справа — что известно про выбранное
// (пока ничего не введено — дерево), у ответов (перевод, статья) — подробности
Item {
    id: v
    property var app: null               // ModLauncher
    property var win: null
    readonly property int headH: 44
    readonly property int plateH: 148
    readonly property int rowH: 34
    readonly property int footH: 40
    readonly property int gap: 8         // между плашкой и списком: полоса на первой строке с ней не сливается
    readonly property int baseBody: 8 * rowH      // под плашкой: у программ высота всегда такая
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property var cur: {         // у раскрытых по Shift действий на плашке — их строка
        const rs = app.results;
        let i = app.sel;
        while (i > 0 && rs[i] && (rs[i].kind === "x" || rs[i].kind === "appact")) i--;
        return rs[i] || null;
    }
    BigSpec { id: specs; app: v.app }
    readonly property var sp: specs.spec(cur)
    readonly property bool toy: app.toyShown
    readonly property int n: app.results.length
    readonly property bool progs: app.mode === "" && (app.query === "" || app.appHit)
    readonly property bool split: !!sp.body && !progs      // среди программ раскладка не меняется: замечания — тоже справа
    readonly property var facts: !cur || cur.kind === "color" ? [] : specs.facts(cur, true)
    readonly property bool side: !split && (progs || facts.length > 0)
    readonly property int listW: split ? (n > 1 ? 300 : 0) : side ? width - 256 : width
    property real divX: listW            // граница едет, а строки сразу стоят по новой ширине
    Behavior on divX { enabled: v.app.roll >= 1; NumberAnimation { duration: Fx.ms(190); easing.type: Easing.OutCubic } }

    // ---- высота: у программ постоянная, у остального — по списку и подробностям ----
    readonly property int capAt: app.mode !== "" ? -1 : app.results.findIndex((r, i) => i > 0 && (r.kind === "web" || r.kind === "go") && !["web", "go"].includes(app.results[i - 1].kind))
    readonly property int listNeed: n > 1 || side ? (Math.min(8, n) + (capAt > 0 && n < 8 ? 1 : 0)) * rowH : 0
    readonly property real bodyNeed: progs && !split ? baseBody : Math.max(listNeed, split ? bd.implicitHeight : side ? sidePane.implicitHeight : 0)
    property real bodyWant: bodyNeed     // растёт сразу, сжимается, когда перестали печатать — иначе прыгает на каждой букве
    onBodyNeedChanged: if (bodyNeed >= bodyWant || app.roll < 1) { shrink.stop(); bodyWant = bodyNeed; } else shrink.restart();
    Timer { id: shrink; interval: 200; onTriggered: v.bodyWant = v.bodyNeed }
    // под ответами высота — целое число строк списка: нижняя не режется пополам
    readonly property real maxBody: baseBody + Math.floor(app.bigExtra / rowH) * rowH
    readonly property real fullBody: Math.min(split ? Math.ceil(bodyWant / rowH) * rowH : bodyWant, maxBody)
    readonly property real bodyH: height - bodyY - footH
    readonly property int bodyY: headH + plateH + (bodyWant > 0 ? gap : 0)
    function lineAt(y) { return Math.max(0, Math.floor(y / win.lh)); }

    // ---- рисуем ----
    component Line: Rectangle { height: 1; color: v.fg; opacity: 0.35 * Math.min(1, v.app.intro * 1.5) }
    BigText {   // справа в строке поиска: что показано
        anchors.right: parent.right; anchors.rightMargin: 20; y: Math.round(v.headH / 2 - height / 2)
        readonly property var an: v.app.ansRows
        visible: v.width - implicitWidth - 40 > v.app.headW
        o: 0.45
        text: v.app.scramble(v.app.query === "" ? v.app.apps.length + " apps" : an.length > 1 && v.app.sel < an.length
              ? [an[v.app.sel].desc.replace(/^\w\w > \w\w$/, "translation")].concat(["tab: " + an.filter((x, i) => i !== v.app.sel).map(x => x.desc.replace(/^\w\w > \w\w$/, "translation")).join(", ")]).join(", ")
              : v.found + (v.found === 1 ? " result" : " results"), v.app.reveal)
    }
    readonly property int found: app.results.filter(r => r.kind !== "go").length
    BigPlate { app: v.app; win: v.win; sp: v.sp; brief: v.side && !v.toy; y: v.headH; width: v.width; height: v.plateH; line: v.lineAt(v.headH) }

    BigList {
        id: list
        visible: v.n > 1 || v.side
        y: v.bodyY; width: v.divX; height: v.bodyH; rowW: v.listW; rowH: v.rowH; fullH: v.fullBody; winY: v.bodyY
        app: v.app; win: v.win; num: !v.split
        capAt: v.capAt
        cap: v.capAt < 1 ? "" : v.progs ? "more with \"" + v.app.query.trim() + "\"" : "google"
        thumb: v.listW > 0
    }
    Line { visible: v.split || v.side || v.divX < v.width - 1; x: Math.round(v.divX); y: v.bodyY; width: 1; height: v.bodyH }

    Item {
        id: right
        x: Math.round(v.divX) + 1; y: v.bodyY; width: v.width - x; height: v.bodyH; clip: true
        BigBody {   // подробности ответа
            id: bd
            width: v.width - v.listW - 1; height: v.bodyH
            visible: v.split; app: v.app; win: v.win; minH: 6 * v.rowH
            room: v.split ? v.fullBody : 0; maxH: v.maxBody
            kind: v.sp.body || ""; d: v.sp.d || ({})
            opacity: v.app.rowP(v.lineAt(v.bodyY) + 3)
        }
        BigSide {
            id: sidePane
            width: 255; height: v.fullBody
            visible: v.side && p > 0
            p: v.toy ? 0 : v.app.rowP(v.lineAt(v.bodyY) + 3)
            Behavior on p { enabled: v.app.roll >= 1; NumberAnimation { duration: Fx.ms(160) } }
            app: v.app; cur: v.cur; facts: v.facts
            say: specs.say(v.cur)
            acts: v.cur ? v.app.extrasFor(v.cur) : []
        }
        Item {   // бонсай / корова
            id: toyBox
            width: 255; height: v.fullBody
            property real p: v.toy ? 1 : 0
            Behavior on p { enabled: v.app.roll >= 1; NumberAnimation { duration: Fx.ms(160) } }
            visible: v.side && p > 0; opacity: p
            Binding { target: v.app; property: "toyCols"; value: 38 }
            Binding { target: v.app; property: "toyRows"; value: 20 }
            BigText {
                anchors.bottom: parent.bottom; anchors.bottomMargin: v.app.toyKind === "bonsai" ? 0 : 8
                anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 1
                s: 12; lineHeightMode: Text.FixedHeight; lineHeight: 12
                textFormat: v.app.toyKind === "bonsai" ? Text.StyledText : Text.PlainText
                text: !toyBox.visible ? "" : v.app.toyKind === "bonsai" ? v.app.toyHtml() : v.app.toyCow
                opacity: v.app.rowP(v.lineAt(200))
            }
            BigText { visible: v.app.toyKind === "bonsai"; x: 14; y: 10; o: 0.45 * v.app.reveal; text: "bonsai, " + v.app.bonsaiAgeText() }
        }
    }

    BigFoot { y: v.height - v.footH; width: v.width; height: v.footH; app: v.app; sp: v.sp; cur: v.cur }
}
