import QtQuick
import "../common"

// Карточка справа в лаунчере (стиль card): картинка, имя, под ними что известно или подробности.
// Что показать, решает BigSpec.spec()
Item {
    id: pn
    property var app: null               // ModLauncher
    property var win: null
    property var sp: ({})
    property var facts: []               // [подпись, значение]
    property string say: ""              // пояснение крупным шрифтом (справка)
    property string letter: ""           // буква точками в углу (перевод, значение)
    property bool wide: false
    property bool toy: false             // вместо картинки — дерево или корова
    property real fullH: 396
    property real maxH: 1e6              // выше карточка стать не может
    clip: true
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property string body: sp.body || ""
    readonly property string kind: toy ? "toy" : sp.pic ? "photo" : sp.sw ? "swatch" : sp.icon || sp.glyph ? "icon" : ""
    readonly property int picMin: kind === "" ? 0 : toy && app.toyKind !== "bonsai" ? Math.max(228, tree.implicitHeight + 20) : body ? (wide ? 150 : 120) : kind === "photo" ? 220 : 150
    readonly property real restH: body ? bd.implicitHeight + 1 : facts.length ? facts.length * 26 + 7 : sayT.visible ? sayT.implicitHeight + 26 : tx.visible ? 60 : 0
    readonly property int picH: kind === "" ? 0 : body ? picMin : Math.max(picMin, Math.floor(fullH - head.height - restH))
    implicitHeight: picMin + head.height + restH

    // новое проступает точками; если листают быстро — сразу
    property real k: 1
    property real last: 0
    property string key: (toy ? "toy:" : "") + (sp.key || "")
    onKeyChanged: {
        const t = Date.now(), quick = t - last < 170; last = t;
        ka.stop();
        if (quick || !app || app.roll < 1) k = 1; else { k = 0.25; ka.restart(); }
    }
    NumberAnimation { id: ka; target: pn; property: "k"; to: 1; duration: Fx.ms(210); easing.type: Easing.OutCubic }
    readonly property real show: Math.min(k, app ? app.rowP(3) : 1)
    component Line: Rectangle { width: pn.width; height: 1; color: pn.fg; opacity: 0.35 }

    MouseArea {
        anchors.fill: parent
        enabled: pn.app !== null && pn.app.open
        onClicked: m => { pn.app.shiftLaunch = (m.modifiers & Qt.ShiftModifier) !== 0; pn.app.launch(pn.app.sel); pn.app.shiftLaunch = false; }
        onWheel: w => pn.app.wheelBy(w.angleDelta.y)
    }
    Item {
        id: all
        anchors.fill: parent
        layer.enabled: pn.show < 1
        layer.effect: ShaderEffect { property real k: pn.show; property size size: Qt.size(all.width, all.height); fragmentShader: Qt.resolvedUrl("dissolve.frag.qsb") }

        // ---- картинка ----
        Item {
            id: pic
            width: parent.width - 1; height: pn.picH; clip: true      // край рамки окна остаётся виден
            visible: pn.kind !== ""
            BigPic {
                anchors.fill: parent; visible: pn.kind === "photo"
                src: pn.kind === "photo" ? pn.sp.pic : ""; photo: true; align: pn.sp.align === undefined ? 0.25 : pn.sp.align
                TapHandler { enabled: !!pn.sp.shot; onTapped: pn.app.lightbox = pn.sp.shot }
                HoverHandler { enabled: !!pn.sp.shot; cursorShape: Qt.PointingHandCursor }
            }
            Rectangle {
                id: sw
                anchors.fill: parent; visible: pn.kind === "swatch"; color: pn.sp.sw || "#000000"
                layer.enabled: Theme.fxActive && visible; layer.effect: ThemeKeep { src: sw; winX: 0; screenW: pn.win.width; full: 1 }
            }
            Item {   // значок или знак; шейдер рисует его точками вместе с полем вокруг
                id: art
                anchors.fill: parent; visible: pn.kind === "icon"
                layer.enabled: visible; layer.smooth: true
                layer.effect: ShaderEffect {
                    property var source
                    property var src: source
                    property size size: Qt.size(width, height)
                    property color ink: pn.fg
                    property vector4d rect: Qt.vector4d(spot.x, spot.y, spot.width, spot.height)
                    property real gain: 1
                    property real neg: Theme.light ? 1 : 0
                    property real px0: 2
                    property real g0: 0.03
                    property real g1: 0.3
                    fragmentShader: Qt.resolvedUrl("ground.frag.qsb")
                }
                Item {
                    id: spot
                    readonly property int side: Math.max(0, Math.min(160, pic.height - 30))
                    x: 2 * Math.round((pic.width - side) / 4); y: 2 * Math.round((pic.height - side) / 4); width: side; height: side
                    Image {
                        id: ic
                        anchors.fill: parent; source: pn.kind === "icon" ? pn.sp.icon || "" : ""; asynchronous: false
                        smooth: true; mipmap: true; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(160, 160)
                    }
                    Text {
                        id: gl
                        visible: !pn.sp.icon
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        // посередине по рисунку знака, а не по строке: «;» и «~» иначе висят где попало
                        y: Math.round(parent.height / 2 - (text.length < 3 ? baselineOffset + k * (gm.tightBoundingRect.y + gm.tightBoundingRect.height / 2) : implicitHeight / 2))
                        readonly property bool big: !pn.sp.nerd && !pn.sp.sym
                        readonly property int k: big && text.length < 3 && gm.tightBoundingRect.width <= 80 ? 2 : 1      // «;», «>», буква — вдвое крупнее
                        TextMetrics { id: gm; font.family: gl.font.family; font.pixelSize: gl.big ? 192 : 128; text: gl.text }
                        text: pn.sp.glyph || ""; color: "#ffffff"; renderType: Text.NativeRendering
                        font.family: pn.sp.nerd ? "JetBrainsMono Nerd Font" : pn.sp.sym ? Settings.mono : Settings.serif
                        font.pixelSize: big ? 192 * k : 128
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 32
                    }
                }
            }
            BigText {
                id: tree
                visible: pn.toy
                anchors.bottom: parent.bottom; anchors.bottomMargin: pn.app.toyKind === "bonsai" ? 0 : 8
                anchors.horizontalCenter: parent.horizontalCenter
                s: 12; lineHeightMode: Text.FixedHeight; lineHeight: 12
                textFormat: pn.app.toyKind === "bonsai" ? Text.StyledText : Text.PlainText
                text: !pn.toy ? "" : pn.app.toyKind === "bonsai" ? pn.app.toyHtml() : pn.app.toyCow
            }
        }
        Line { visible: pic.visible; y: pn.picH - 1 }

        // ---- имя ----
        Item {
            id: head
            y: pn.picH; width: parent.width
            readonly property bool has: !!pn.sp.title || pre.visible
            readonly property int pad: pn.kind ? 14 : 18
            readonly property int room: pn.width - 40 - (unit.visible ? unit.implicitWidth + 16 : 0) - (ltr.visible && !pre.visible ? 130 : 0)
            BigText { id: probe; visible: false; s: 128; text: pn.sp.title || "" }
            readonly property var sizes: !pn.wide ? [64, 32] : pn.kind && pn.body ? [96, 64, 32] : [384, 256, 192, 128, 96, 64, 32]
            readonly property int big: {
                for (const s of sizes) if (s <= (pn.sp.max ? 384 : 128) && probe.implicitWidth * s / 128 <= room) return s;
                return pn.wide && probe.implicitWidth / 2 <= room * 1.8 ? 64 : 32;
            }
            // подпись: у перевода — под словом, у остальных — под именем; на широкой карточке, если влезает, — справа от имени
            readonly property bool side: pn.wide && !pre.visible && !ltr.visible && !unit.visible && name.lineCount === 1 && name.implicitWidth + sub.implicitWidth + 64 <= pn.width
            // буквы этого шрифта высотой 0.42 кегля, хвосты 0.14
            readonly property int preEnd: pre.visible ? Math.round(pad + pre.s * 0.58) : pad
            readonly property int y1: Math.max(ltr.visible && pre.visible ? 104 : 0, preEnd + (pre.visible ? (sub.visible ? 36 : 14) : 0))
            readonly property int base: Math.round(y1 + big * 0.42)
            readonly property int end: name.visible ? Math.round(base + (name.lineCount - 1) * big * 0.75 + big * 0.14) : y1
            height: !has ? 0 : Math.round(pre.visible || side || !sub.visible ? end + 12 : end + sub.implicitHeight + 20)
            BigText { id: pre; visible: text !== ""; x: 20; y: Math.round(head.pad + s * 0.42 - baselineOffset); text: pn.sp.pre || ""; o: 0.5
                      s: pn.wide && preP.implicitWidth / 2 <= pn.width - 40 - (ltr.visible ? 120 : 0) ? 64 : 32; width: pn.width - 40; elide: Text.ElideRight
                      BigText { id: preP; visible: false; s: 128; text: pre.text } }
            BigText {
                id: name
                visible: text !== ""
                x: 20 - (s > 96 ? 2 : 0); y: head.base - Math.round(baselineOffset)
                s: head.big; width: head.room + 4
                wrapMode: Text.Wrap; maximumLineCount: s === 32 ? (pn.wide ? 4 : 2) : s === 64 && pn.wide ? 2 : 1; elide: Text.ElideRight
                o: pn.sp.pale ? 0.45 : 1
                text: String(pn.sp.title || "")
                layer.enabled: s >= 192      // цифры ответа — точками
                layer.effect: Dots {}
            }
            BigText { id: unit; visible: !!pn.sp.unit; s: 64; text: pn.sp.unit || ""; o: 0.5; x: name.x + Math.min(name.width, name.implicitWidth) + 16; y: head.base - Math.round(baselineOffset) }
            BigText {
                id: sub
                visible: text !== "" && !pn.say
                text: pn.kind === "swatch" || pn.facts.length && pn.sp.max ? "" : [pn.sp.sub || "", pn.facts.length ? "" : pn.sp.right || ""].filter(x => x).join(", ")
                x: head.side ? pn.width - 20 - width : 21
                y: head.side ? head.base - Math.round(baselineOffset) : pre.visible ? head.preEnd + 6 : head.end + 8
                width: Math.min(implicitWidth, pn.width - 41 - (ltr.visible && pre.visible ? 110 : 0)); o: 0.55
                wrapMode: pn.wide ? Text.NoWrap : Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            }
            BigText { id: ltr; visible: text !== "" && pn.wide && !pn.kind; text: pn.letter; s: 192; anchors.right: parent.right; anchors.rightMargin: 24; y: Math.round(18 + 192 * 0.42 - baselineOffset)
                      layer.enabled: visible; layer.effect: Dots {} }
        }

        // ---- что известно / подробности / текст ----
        Line { visible: head.has && pn.restH > 0; y: pn.picH + head.height }
        Column {
            visible: !pn.body && pn.facts.length > 0
            y: pn.picH + head.height + 4
            Repeater {
                model: pn.body ? [] : pn.facts
                Item {
                    id: fc
                    required property var modelData
                    width: pn.width; height: 26
                    BigText { x: 21; anchors.verticalCenter: parent.verticalCenter; text: fc.modelData[0]; o: 0.45 }
                    BigText { x: 110; anchors.verticalCenter: parent.verticalCenter; width: pn.width - 130; elide: Text.ElideRight; text: fc.modelData[1] }
                }
            }
        }
        BigText { id: sayT; visible: pn.say !== "" && !pn.body; s: 32; x: 20; y: pn.picH + head.height + 12; width: pn.width - 40; wrapMode: Text.Wrap; o: 0.65; text: pn.say }
        BigText {
            id: tx
            visible: !!pn.sp.text && pn.kind !== "photo"
            x: 20; y: pn.picH + head.height + (head.has ? 12 : 16); width: pn.width - 40; height: pn.fullH - y - 8
            clip: true; wrapMode: Text.WrapAnywhere; maximumLineCount: Math.max(1, Math.floor(height / 17)); elide: Text.ElideRight; o: 0.8
            text: pn.sp.text || ""
        }
        BigBody {
            id: bd
            y: pn.picH + head.height + 1 + (pn.body === "wait" ? Math.max(0, Math.round((pn.fullH - pn.picH - head.height - minH) / 2)) : 0)
            width: pn.width; visible: pn.body !== ""
            app: pn.app; win: pn.win; minH: 130; maxH: Math.min(pn.wide ? 340 : 1e6, pn.maxH - pn.picMin - head.height); kind: pn.body; d: pn.sp.d || ({})
        }
    }
    component Dots: ShaderEffect {
        property var source
        property var src: source
        property size size: Qt.size(width, height)
        property color ink: pn.fg
        property real gain: 1
        property real neg: 0
        property real px0: 2
        property real photo: 0
        fragmentShader: Qt.resolvedUrl("dither.frag.qsb")
    }
}
