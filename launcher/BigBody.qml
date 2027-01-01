import QtQuick
import Quickshell
import "../common"
import "../common/pxtimes.js" as Px
import "answers.js" as Ans

// Подробности под плашкой лаунчера (стиль big): переводы, значения, статья, программа, обновление.
// kind и d приходят из BigView.spec(); высота — своя, окно растёт под неё
Item {
    id: bb
    property var app: null
    property string kind: ""
    property var d: ({})
    property real minH: 204
    property real maxH: 1e6             // выше этого статья обрезается по строке
    readonly property color fg: Theme.ink("#e6e6e6")
    implicitHeight: Math.max(minH, ld.item ? ld.item.implicitHeight : 0)
    readonly property var comps: ({ dict: dictC, mean: meanC, article: articleC, pkg: pkgC, log: logC, deps: depsC, wait: waitC })
    Loader { id: ld; width: parent.width; sourceComponent: bb.comps[bb.kind] || null }

    component Line: Rectangle { width: bb.width; height: 1; color: bb.fg; opacity: 0.35 }
    component Para: BigText { s: 32; x: 20; width: bb.width - 40; wrapMode: Text.Wrap }
    component Fact: Item {
        property string k: ""; property string v: ""; property bool links: false
        visible: v !== ""; width: bb.width; height: visible ? Math.max(24, fv.implicitHeight + 6) : 0
        BigText { x: 20; y: 4; text: parent.k; o: 0.45 }
        BigText {
            id: fv; x: 110; y: 4; width: bb.width - 130; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            textFormat: parent.links ? Text.StyledText : Text.PlainText; linkColor: bb.fg
            text: parent.links ? parent.v.split(", ").map(w => bb.app.lk(w, bb.fg)).join(", ") : parent.v
            onLinkActivated: l => bb.app.query = decodeURIComponent(l.slice(2))
            onHoveredLinkChanged: bb.app.hoverLink(hoveredLink)
            HoverHandler { enabled: fv.parent.links; cursorShape: fv.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
        }
    }
    component Bars: Row { id: br; property int n: 1; spacing: 3; Repeater { model: 3; Rectangle { required property int index; width: 8; height: 8; color: index < br.n ? bb.fg : "transparent"; border.width: 1; border.color: bb.fg; opacity: index < br.n ? 1 : 0.4 } } }
    // картинка точками, щелчок — крупно и в цвете
    component Shot: BigPic { id: sh; property var pic: null; src: pic ? "file://" + pic.p : ""; photo: true; align: 0.3; TapHandler { onTapped: bb.app.lightbox = sh.pic } HoverHandler { cursorShape: Qt.PointingHandCursor } }
    component Shots: Row {
        id: shs; property var pics: []
        x: 20; width: bb.width - 40; spacing: 8; visible: pics.length > 0
        Repeater { model: shs.pics; Shot { required property var modelData; pic: modelData; width: Math.floor((shs.width - 8 * (shs.pics.length - 1)) / shs.pics.length); height: Math.round(Math.min(150, width * 0.56)) } }
    }

    Component {   // ---- перевод: слово, что оно значит обратно, насколько частое ----
        id: dictC
        Column {
            readonly property var ex: Ans.examples(bb.d, 2)
            readonly property var tr0: Ans.translations(bb.d, ex.length ? 4 : 6)
            readonly property var tr: tr0.length === 1 && tr0[0].w.toLowerCase() === Ans.main(bb.d).toLowerCase() ? [] : tr0   // одно и то же слово — оно уже на плашке
            // переводов мало — место занимает значение слова, нет и его — начало статьи
            readonly property var df: Ans.defs(bb.d, tr.length > 3 ? 0 : tr.length > 1 ? 1 : 2)
            readonly property var wiki: tr.length + df.length + ex.length < 3 && bb.app.ansCard && Ans.fits(bb.app.ansQ, bb.app.ansCard.wiki) ? bb.app.ansCard.wiki : null
            topPadding: 4; bottomPadding: 8
            Repeater {
                model: parent.tr
                Item {
                    id: tw
                    required property var modelData
                    width: bb.width; height: 32
                    Rectangle { anchors.fill: parent; color: bb.fg; opacity: th.hovered ? 0.12 : 0 }
                    BigText { id: ww; s: 32; x: 20; y: Math.round(20 - baselineOffset); text: tw.modelData.w; width: Math.min(implicitWidth, bb.width * 0.55); elide: Text.ElideRight }
                    BigText { anchors.right: bs.left; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, bs.x - ww.x - ww.width - 34); elide: Text.ElideRight; text: tw.modelData.back || tw.modelData.pos; o: 0.5 }
                    Bars { id: bs; anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; n: tw.modelData.n }
                    HoverHandler { id: th; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: bb.app.query = tw.modelData.w }          // щелчок — найти это слово
                }
            }
            Item { width: 1; height: 5; visible: parent.tr.length > 0 && (parent.df.length > 0 || parent.wiki !== null) }
            Line { visible: parent.tr.length > 0 && (parent.df.length > 0 || parent.wiki !== null) }
            Repeater { model: parent.df; Para { required property var modelData; required property int index; text: modelData.t; topPadding: 6; o: index ? 0.65 : 1; maximumLineCount: 4; elide: Text.ElideRight } }
            Para { visible: parent.wiki !== null; text: visible ? parent.wiki.extract : ""; topPadding: 6; o: 0.65; maximumLineCount: 5; elide: Text.ElideRight }
            Item { width: 1; height: 4; visible: parent.ex.length > 0 && parent.tr.length > 0 }
            Line { visible: parent.ex.length > 0 && parent.tr.length > 0 }
            Item { width: 1; height: 5 }
            Repeater { model: parent.ex; Para { required property string modelData; required property int index; text: "\"" + modelData + "\""; maximumLineCount: 2; elide: Text.ElideRight; o: index ? 0.45 : 0.75 } }
        }
    }
    Component {   // ---- значение: первое крупно, если короткое ----
        id: meanC
        Column {
            readonly property var df: Ans.defs(bb.d, 4)
            readonly property bool large: df.length > 0 && df[0].t.length <= 96
            readonly property string syn: Ans.synonyms(bb.d, 7).join(", ")
            topPadding: 6; bottomPadding: 6
            Para { visible: parent.large; s: 64; text: parent.large ? parent.df[0].t : "" }
            Repeater {
                model: parent.large ? parent.df.slice(1, 3) : parent.df
                Para { required property var modelData; required property int index; topPadding: 4; text: modelData.t; o: parent.large ? 0.65 : index ? 0.65 : 1; maximumLineCount: 4; elide: Text.ElideRight }
            }
            Item { width: 1; height: 6 }
            Line { visible: parent.syn !== "" || exf.v !== "" }
            Item { width: 1; height: 2 }
            Fact { k: "like"; v: parent.syn; links: true }
            Fact { id: exf; k: "example"; v: (parent.df.find(x => x.ex) || { ex: "" }).ex || Ans.examples(bb.d, 1)[0] || "" }
        }
    }
    Component {   // ---- статья: две колонки, ниже остальные картинки ----
        id: articleC
        Column {
            id: ac
            readonly property var w: bb.d && bb.d.wiki ? bb.d.wiki : null
            readonly property var more: w && w.imgs ? w.imgs.slice(1, 4) : []
            topPadding: 8; bottomPadding: 10; spacing: 10
            Item {
                id: cols
                readonly property bool two: ac.w !== null && ac.w.extract.length > 230 && bb.width > 480
                readonly property int cw: two ? Math.floor((bb.width - 40 - 22) / 2) : bb.width - 40
                readonly property int lines: Math.max(1, Math.round(c1.implicitHeight / 24))
                readonly property int per: Math.min(two ? Math.ceil(lines / 2) : lines, Math.max(3, Math.floor((bb.maxH - 20 - (shs.visible ? shs.height + 10 : 0)) / 24)))
                readonly property string html: ac.w ? "<div style='line-height:24px'>" + Px.wrap(Px.esc(ac.w.extract), Settings.mono, 16) + "</div>" : ""
                x: 20; width: bb.width - 40; height: per * 24
                Item { width: cols.cw; height: parent.height; clip: true
                    SelText { id: c1; owner: bb.app; width: cols.cw; src: cols.html; textFormat: TextEdit.RichText; font.family: Settings.serif; font.pixelSize: 32 } }
                Item { visible: cols.two; x: cols.cw + 22; width: cols.cw; height: parent.height; clip: true
                    SelText { owner: bb.app; y: -cols.per * 24; width: cols.cw; src: cols.two ? cols.html : ""; textFormat: TextEdit.RichText; font.family: Settings.serif; font.pixelSize: 32 } }
            }
            Shots { id: shs; pics: ac.more }
        }
    }
    Component {   // ---- программа: чего в системе нет ----
        id: pkgC
        Column {
            id: pc
            readonly property var f: bb.d ? bb.d.flat : null
            readonly property var p: bb.d ? bb.d.pkg : null
            topPadding: 8; bottomPadding: 10; spacing: 4
            Para { text: pc.f && pc.f.summary ? pc.f.summary : pc.p ? pc.p.desc : ""; visible: text !== "" }
            Item { width: 1; height: 2 }
            Line {}
            Fact { k: "package"; v: pc.p ? pc.p.src + "/" + pc.p.name + " " + pc.p.ver : "" }
            Fact { k: "votes"; v: pc.p && pc.p.votes ? String(pc.p.votes) : "" }
            Fact { k: "by"; v: pc.f && pc.f.dev ? pc.f.dev : "" }
            Fact { k: "state"; v: !pc.p ? "" : pc.p.installed ? "installed" : "not installed, enter opens a terminal and asks there" }
            Item { width: 1; height: 2 }
            Shots { pics: pc.f && pc.f.shotPics ? pc.f.shotPics : [] }
        }
    }
    Component {   // ---- что нового ----
        id: logC
        Column {
            topPadding: 8; bottomPadding: 10
            Repeater {
                model: bb.d.log || []
                Item {
                    id: lg
                    required property var modelData
                    readonly property var q: typeof modelData === "string" ? { s: modelData, t: 0 } : modelData
                    width: bb.width; height: ls.implicitHeight + 6
                    Rectangle { x: 20; y: 7; width: 6; height: 6; color: bb.fg }
                    BigText { id: ls; x: 38; y: 2; width: bb.width - 58 - la.implicitWidth - 12; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; text: lg.q.s }
                    BigText { id: la; anchors.right: parent.right; anchors.rightMargin: 20; y: 2; o: 0.45; text: lg.q.t ? bb.app.ago(lg.q.t * 1000) : "" }
                }
            }
            BigText { visible: (bb.d.n || 0) > (bb.d.log || []).length; x: 38; topPadding: 2; o: 0.45; text: "and " + ((bb.d.n || 0) - (bb.d.log || []).length) + " more" }
            BigText { visible: !!bb.d.note; x: 20; topPadding: 8; o: 0.6; text: bb.d.note || "" }
        }
    }
    Component {   // ---- чего не хватает в системе ----
        id: depsC
        Column {
            topPadding: 6; bottomPadding: 10
            Repeater { model: bb.d.rows || []; Fact { required property var modelData; k: modelData[0]; v: modelData[1] } }
            Item { width: 1; height: 6 }
            Line { visible: !!bb.d.cmd }
            BigText { visible: !!bb.d.cmd; x: 20; width: bb.width - 40; topPadding: 8; wrapMode: Text.WrapAnywhere; maximumLineCount: 5; elide: Text.ElideRight; text: bb.d.cmd || "" }
        }
    }
    Component {   // ---- ещё ищем / не нашлось ----
        id: waitC
        Item {
            implicitHeight: bb.minH
            AsciiSpinner { anchors.centerIn: parent; visible: !!bb.d.busy; label: bb.d.busy || ""; cols: 15; rows: 5; pixelSize: 14; fg: bb.fg; dim: bb.app.dimColor; fontName: Settings.mono }
            BigText { visible: !bb.d.busy; x: 20; y: 12; width: bb.width - 40; wrapMode: Text.Wrap; s: 32; o: 0.5; text: bb.d.text || "" }
        }
    }
}
