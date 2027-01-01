import QtQuick
import Quickshell
import "../common"

// Белая плашка лаунчера (стиль big): выбранное крупно — значок, имя, что про него известно.
// Что показать, решает BigView.spec()
Item {
    id: pl
    property var app: null
    property var win: null
    property var sp: ({})
    property int line: 1
    clip: true
    readonly property color paper: sp.sw !== undefined && sp.sw !== null ? sp.sw : sp.red ? app.depsRed : Theme.ink("#e6e6e6")
    readonly property color ink: sp.sw && (sp.dark === true) !== Theme.light ? "#ffffff" : "#000000"     // образец цвета светлая тема не переворачивает, а текст на нём — да
    Rectangle { id: bg; anchors.fill: parent; color: pl.paper
        layer.enabled: Theme.fxActive && !!pl.sp.sw; layer.effect: ThemeKeep { src: bg; winX: 0; screenW: pl.win.width; full: 1 } }

    // новое проступает точками; если листают быстро — сразу
    property real k: 1
    property real last: 0
    property string key: sp.key || ""
    onKeyChanged: {
        const t = Date.now(), quick = t - last < 170; last = t;
        ka.stop();
        if (quick || !app || app.roll < 1) k = 1; else { k = 0.25; ka.restart(); }
    }
    NumberAnimation { id: ka; target: pl; property: "k"; to: 1; duration: Fx.ms(210); easing.type: Easing.OutCubic }
    readonly property real show: Math.min(k, app ? app.rowP(line + 2) : 1)

    Item {
        id: body
        anchors.fill: parent
        layer.enabled: pl.show < 1
        layer.effect: ShaderEffect { property real k: pl.show; property size size: Qt.size(body.width, body.height); fragmentShader: Qt.resolvedUrl("dissolve.frag.qsb") }

        // справа: фото статьи, картинка, текст файла
        BigPic {
            id: ph
            readonly property bool on: !!pl.sp.pic
            anchors.right: parent.right; anchors.rightMargin: 1       // край рамки остаётся виден
            width: on ? Math.round(pl.width * (pl.sp.wide || 0.4)) : 0; height: parent.height
            src: pl.sp.pic || ""; photo: true; inv: true; align: pl.sp.align === undefined ? 0.25 : pl.sp.align
            TapHandler { enabled: !!pl.sp.shot; onTapped: pl.app.lightbox = pl.sp.shot }
            HoverHandler { enabled: !!pl.sp.shot; cursorShape: Qt.PointingHandCursor }
        }
        BigText {
            id: tx
            visible: !!pl.sp.text && !ph.on
            x: Math.round(pl.width * (pl.sp.title ? 0.5 : 0)) + 20; y: 12; width: pl.width - x - 20; height: pl.height - 20
            clip: true; wrapMode: Text.WrapAnywhere; maximumLineCount: 7; elide: Text.ElideRight; lineHeight: 1.15
            text: pl.sp.text || ""; color: pl.ink; o: 0.8
        }
        readonly property int rx: ph.on ? pl.width - ph.width : tx.visible && pl.sp.title ? tx.x - 20 : pl.width

        // слева: значок программы, знак, эмодзи
        BigPic { id: ic; x: 24; y: 14; width: 120; height: 120; src: pl.sp.icon || ""; inv: true }
        Text {
            id: gl
            visible: !ic.visible && !!pl.sp.glyph
            x: 24; width: 120; horizontalAlignment: Text.AlignHCenter
            // знак — посередине плашки по своему рисунку, а не по строке: «;» и «~» иначе висят где попало
            y: Math.round(pl.height / 2 - (text.length < 3 ? baselineOffset + gm.tightBoundingRect.y + gm.tightBoundingRect.height / 2 : implicitHeight / 2))
            TextMetrics { id: gm; font: gl.font; text: gl.text }
            text: pl.sp.glyph || ""; color: pl.ink
            font.family: pl.sp.nerd ? "JetBrainsMono Nerd Font" : pl.sp.sym ? Settings.mono : Settings.serif
            font.pixelSize: pl.sp.nerd || pl.sp.sym ? 84 : 192
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 32
            font.hintingPreference: Font.PreferFullHinting; renderType: Text.NativeRendering
        }
        readonly property int lx: ic.visible || gl.visible ? 168 : 20

        BigText { id: pre; visible: text !== ""; x: body.lx; y: 6; s: 64; text: pl.sp.pre || ""; color: pl.ink; o: 0.5; width: Math.min(implicitWidth, body.rx - x - 130); elide: Text.ElideRight }
        // имя: самый крупный кегль, который влезает; базовая линия всегда на одной высоте
        readonly property int room: rx - lx - 20 - (unit.visible ? 90 : 0)
        BigText { id: probe; visible: false; s: 128; text: pl.sp.title || "" }
        readonly property int big: {
            for (const s of [192, 128, 96, 64]) if (s <= (pl.sp.max || 128) && probe.implicitWidth * s / 128 <= room) return s;
            return probe.implicitWidth / 4 <= room * 2 ? 64 : 32;
        }
        readonly property bool tall: big > 128 && pre.visible      // цифры выше букв: вниз, подпись — вправо
        readonly property int base: tall ? 128 : pre.visible ? 106 : 92
        readonly property bool two: big <= 64 && probe.implicitWidth * big / 128 > room
        BigText {
            id: name
            readonly property int at: pl.sp.at === undefined ? -1 : pl.sp.at
            readonly property bool mark: at >= 0
            x: body.lx - (s > 96 ? 2 : 0)
            y: Math.round((body.two ? body.base - (s === 64 ? 34 : 24) : body.base) - baselineOffset)
            s: body.big; width: body.room + 10
            wrapMode: body.two ? Text.Wrap : Text.NoWrap; maximumLineCount: body.two ? (s === 64 ? 2 : 4) : 1; elide: Text.ElideRight
            color: pl.ink; o: pl.sp.pale ? 0.45 : 1
            textFormat: mark ? Text.StyledText : Text.PlainText
            text: {
                const t = String(pl.sp.title || "");
                if (!mark) return t;
                const e = s => pl.app.escH(s), dm = s => s ? "<font color='" + (Theme.light ? "#5c5c5c" : "#8a8a8a") + "'>" + e(s) + "</font>" : "";
                return dm(t.slice(0, at)) + e(t.slice(at, at + pl.sp.len)) + dm(t.slice(at + pl.sp.len));
            }
        }
        BigText { id: unit; visible: !!pl.sp.unit; s: 64; text: pl.sp.unit || ""; color: pl.ink; o: 0.5; x: name.x + Math.min(name.width, name.implicitWidth) + 18; y: Math.round(body.base - baselineOffset) }
        BigText { id: sub; x: body.tall ? body.rx - 20 - width - (rt.visible ? rt.width + 20 : 0) : body.lx + 2; y: 121; text: pl.sp.sub || ""; color: pl.ink; width: Math.min(implicitWidth, body.tall ? 360 : body.rx - body.lx - 22 - (rt.visible ? rt.width + 20 : 0)); elide: Text.ElideRight }
        BigText { id: rt; visible: text !== "" && !ph.on; anchors.right: parent.right; anchors.rightMargin: 20; y: 121; text: pl.sp.right || ""; color: pl.ink }
        BigText { visible: text !== "" && !ph.on && !tx.visible; anchors.right: parent.right; anchors.rightMargin: 20; y: 11; text: pl.sp.hint || ""; color: pl.ink; o: 0.6 }
    }
    MouseArea {
        anchors.fill: parent; z: -1
        enabled: pl.app !== null && pl.app.open
        cursorShape: Qt.PointingHandCursor
        onClicked: m => { pl.app.shiftLaunch = (m.modifiers & Qt.ShiftModifier) !== 0; pl.app.launch(pl.app.sel); pl.app.shiftLaunch = false; }
        onWheel: w => pl.app.wheelBy(w.angleDelta.y)
    }
}
