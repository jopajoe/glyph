import QtQuick

// Строки меню (menu.rows из ModBar.qml) в виде окна-картинки: пункты, подписи, заголовки, линии, графики.
// Держит последние строки своего вида: пока окно переезжает на другой модуль, menu.rows уже чужие
Column {
    id: l
    property var w: null
    readonly property bool mine: !!w && !!w.menu && w.menu.menuKind === w.kind
    property var rows: []
    readonly property var src: mine ? w.menu.rows : null
    onSrcChanged: if (src) rows = src
    width: w ? w.width : 0
    readonly property var marks: ({ "[x] ": ["check", true], "[ ] ": ["check", false], "(*) ": ["radio", true], "( ) ": ["radio", false], "+ ": ["plus", false] })
    Repeater {
        model: l.rows.length             // число: при обновлении данных строки остаются на месте
        Loader {
            id: ld
            required property int index
            readonly property var q: l.rows[index] || ({ kind: "" })
            width: l.width
            sourceComponent: q.kind === "entry" || q.kind === "back" || q.kind === "text" ? rowC : q.kind === "head" ? headC : q.kind === "sep" ? sepC : q.kind === "graph" ? graphC : null
            Component {
                id: rowC
                PicRow {
                    readonly property var q: ld.q
                    readonly property var mk: l.marks[q.mark || ""] || ["", false]
                    w: l.w; height: l.w.k(q.kind === "text" ? 21 : 26)
                    plain: q.kind === "text"; dim: !!q.dim; usable: q.enabled !== false
                    mark: mk[0]; on: mk[1]; sub: !!q.sub
                    text: q.kind === "back" ? "< back" : String(q.label || "").trim(); side: q.right || ""
                    onClicked: {
                        const d = q, bar = l.w.menu.host;
                        if (d.kind === "back") { bar.leaveSub(); return; }
                        if (d.sub) { bar.enterSub(d.entry); return; }
                        d.act();
                        if (!d.keep) l.w.menu.hide();
                    }
                }
            }
            Component {
                id: headC
                Item {
                    height: l.w.k(28)
                    Rectangle { y: l.w.k(5); width: parent.width; height: 2; color: l.w.fg; opacity: 0.28 }
                    PicText { x: l.w.m; y: l.w.k(11); text: ld.q.label; font.family: l.w.mono; font.pixelSize: l.w.fsS; color: l.w.fg; opacity: 0.55 }
                }
            }
            Component { id: sepC; Item { height: l.w.k(12); Rectangle { y: Math.round(parent.height / 2) - 1; width: parent.width; height: 2; color: l.w.fg; opacity: 0.28 } } }
            Component { id: graphC; Item { height: l.w.k(40); PicGraph { x: l.w.m; y: l.w.k(4); width: Math.floor((parent.width - 2 * x) / 2) * 2; height: 2 * l.w.k(16); hist: ld.q.vals; max: ld.q.top; span: ld.q.span || 0; fg: l.w.fg } } }
        }
    }
}
