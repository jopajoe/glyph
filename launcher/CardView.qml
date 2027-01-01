import QtQuick
import "../common"
import "answers.js" as Ans

// Лаунчер в стиле card (Settings > Apps > launcher > style): слева список, по нему ездит белая полоса, справа карточка
// выбранного. У программ карточка узкая, у ответов, буфера и файлов — широкая, а список уже
Item {
    id: v
    property var app: null               // ModLauncher
    property var win: null
    readonly property int headH: 44
    readonly property int footH: 40
    readonly property int rowH: 32
    readonly property int capH: 26
    readonly property int baseBody: 396  // высота без нижней полоски: 11 строк
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property var cur: {         // у раскрытых по Shift действий карточка — их строки
        const rs = app.results;
        let i = app.sel;
        while (i > 0 && rs[i] && (rs[i].kind === "x" || rs[i].kind === "appact")) i--;
        return rs[i] || null;
    }
    BigSpec { id: specs; app: v.app }
    readonly property var sp: {
        const s = specs.spec(cur), r = cur;
        if (r && r.kind === "clip" && !s.pic && !s.text && r.sign !== "#") { if (Ans.clipColor(r.label)) s.sw = r.label.trim(); else { s.glyph = Ans.clipSign(r.label); s.nerd = true; } }
        // показать нечего, кроме имени, — картинкой становится знак строки
        if (r && !s.body && !s.pic && !s.icon && !s.glyph && !s.text && !s.max && !s.sw && r.kind !== "clip") { s.glyph = r.nerd ? r.sign : r.kind === "cmd" ? ">" : r.kind === "kill" ? "x" : " "; s.nerd = !!r.nerd; }
        return s;
    }
    readonly property bool wide: !["", "web"].includes(app.mode) ? app.mode !== "cmd" && app.mode !== "sym" : !app.results.some(r => r.kind === "app")
    readonly property int listW: wide ? 330 : 580
    Binding { target: v.app; property: "cardHead"; value: v.listW - 40 }
    property real divX: listW            // граница едет, а строки сразу стоят по новой ширине: иначе текст обрезался бы заново каждый кадр
    Behavior on divX { enabled: v.app.roll >= 1; NumberAnimation { duration: Fx.ms(190); easing.type: Easing.OutCubic } }
    readonly property var facts: {
        const r = cur;
        if (!r) return [];
        if (r.kind === "app") {
            const e = r.e, u = app.usageView, n = u[e.id] || 0, t = (u._t || {})[e.id] || 0, w = app.findWindow(e);
            return [["opened", n ? n + (n === 1 ? " time" : " times") : "never from here"], ["last", t ? app.ago(t) : "-"], ["window", w ? "workspace " + w.workspace.name : "not open"]];
        }
        if (r.cur) { const f = r.from.toLowerCase(), c = r.cur.toLowerCase(), k = x => String(parseFloat(x.toPrecision(4))); return [["rate", "1 " + f + " = " + k(r.rate) + " " + c], ["back", "1 " + c + " = " + k(1 / r.rate) + " " + f], ["from", r.age]]; }
        if (r.kind === "color") return r.col.vals.map(x => [x[0] === "#" ? "hex" : x.split("(")[0], x]).concat([["lightness", Math.round(r.col.l * 100) + "%"]]);
        return [];
    }

    // ---- высота: у программ постоянная, у ответов — по списку и карточке, пустого места не остаётся ----
    readonly property int n: app.results.length
    readonly property int capAt: wide && app.mode === "" ? app.results.findIndex((r, i) => i > 0 && (r.kind === "web" && app.results[i - 1].kind !== "web" || !!r.cur && i === 1)) : -1
    readonly property real bodyNeed: Math.max(wide ? headH + Math.min(11, n) * rowH + (capAt > 0 ? capH : 0) : baseBody, pane.implicitHeight)
    property real bodyWant: bodyNeed     // растёт сразу, сжимается, когда перестали печатать — иначе прыгает на каждой букве
    onBodyNeedChanged: if (bodyNeed >= bodyWant || app.roll < 1) { shrink.stop(); bodyWant = bodyNeed; } else shrink.restart();
    Timer { id: shrink; interval: 200; onTriggered: v.bodyWant = v.bodyNeed }
    readonly property real fullH: Math.min(bodyWant, baseBody + app.bigExtra)
    readonly property real listH: fullH - headH
    readonly property int slotsN: Math.max(1, Math.floor((listH - (capAt > 0 ? capH : 0)) / rowH))
    Binding { target: v.app; property: "bigSlots"; value: v.slotsN }
    function lineAt(y) { return Math.max(0, Math.floor(y / win.lh)); }
    component Line: Rectangle { height: 1; color: v.fg; opacity: 0.35 * Math.min(1, v.app.intro * 1.5) }

    // ---- список ----
    function absY(i) { return i * rowH + (capAt > 0 && i >= capAt ? capH : 0); }
    Line { y: v.headH - 1; width: v.divX }
    Item {
        id: list
        y: v.headH; width: v.divX; height: Math.min(v.listH, v.height - v.headH - v.footH); clip: true
        property real scrollY: v.absY(v.app.top)
        Behavior on scrollY { enabled: !v.app.jump && v.app.roll >= 1; NumberAnimation { duration: Fx.scrollMs; easing.type: Fx.scrollEasing } }
        property real barY: v.absY(v.app.sel)
        Behavior on barY { enabled: !v.app.jump && v.app.roll >= 1; NumberAnimation { duration: Fx.ms(120); easing.type: Easing.OutCubic } }
        readonly property int first: {
            const y = scrollY, c = v.capAt;
            return Math.max(0, c > 0 && y >= c * v.rowH ? Math.max(c, Math.floor((y - v.capH) / v.rowH)) : Math.floor(y / v.rowH));
        }
        Item {
            visible: v.capAt > 0; y: v.capAt * v.rowH - list.scrollY; width: v.listW; height: v.capH
            BigText { id: cap; x: 16; anchors.verticalCenter: parent.verticalCenter; o: 0.45; text: v.app.scramble(v.app.results[v.capAt] && v.app.results[v.capAt].cur ? "other currencies" : "google", v.app.rowP(v.lineAt(v.headH + parent.y))) }
            Line { x: cap.x + cap.implicitWidth + 10; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 16 }
        }
        Repeater {
            id: rows
            model: v.slotsN + 2          // строки по кругу: при прокрутке меняется одна, а не все
            BigRow {
                required property int index
                readonly property int at: list.first + ((index - list.first) % rows.count + rows.count) % rows.count
                app: v.app; i: at < v.n ? at : -1
                num: !v.wide; slide: true
                screenW: v.win ? v.win.width : 2560
                // раскрываются действия по Shift: они стоят на своих местах и открываются шторкой, строки ниже съезжают
                readonly property real gap: v.app.xCount * v.rowH * v.app.xReveal
                cut: xk ? Math.max(0, Math.min(v.rowH, Math.round(gap - (xk - 1) * v.rowH))) : v.rowH
                y: Math.round(v.absY(at) - list.scrollY - (v.app.xCount > 0 && at > v.app.shiftAt + v.app.xCount ? v.app.xCount * v.rowH - gap : 0)); width: v.listW; height: v.rowH
                barY: list.barY - v.absY(at)
                line: v.lineAt(v.headH + y)
            }
        }
    }

    // ---- карточка ----
    CardPane {
        id: pane
        x: Math.round(v.divX) + 1; width: v.width - v.listW - 1; height: v.height - v.footH
        app: v.app; win: v.win; sp: v.sp; wide: v.wide; facts: v.facts; fullH: v.fullH; maxH: v.baseBody + v.app.bigExtra
        toy: !v.wide && v.app.toyShown && v.app.sel === 0      // пока ничего не выбирали — дерево, дальше значок программы
        say: v.cur && v.cur.kind === "guide" ? v.sp.sub || "" : ""
        letter: v.cur && (v.cur.kind === "dict" || v.cur.kind === "mean") ? v.app.ansQ.charAt(0).toUpperCase() : ""
        Binding { target: v.app; property: "toyCols"; value: 46 }
        Binding { target: v.app; property: "toyRows"; value: 19 }
    }
    Line { x: Math.round(v.divX); width: 1; height: v.height - v.footH }
    Rectangle {   // где мы в списке — на границе
        readonly property real room: list.height
        visible: v.n > v.slotsN && v.app.roll >= 1
        x: Math.round(v.divX) - 1; width: 3; color: v.fg
        height: Math.max(16, Math.round(room * v.slotsN / Math.max(1, v.n)))
        y: v.headH + Math.round((room - height) * Math.min(1, list.scrollY / Math.max(1, v.absY(v.n - v.slotsN))))
    }
    BigFoot { y: v.height - v.footH; width: v.width; height: v.footH; app: v.app; sp: v.sp; cur: v.cur }
}
