import QtQuick
import Quickshell
import "../common"

// Что на плашке лаунчера (BigPlate.qml): значок, имя самым крупным кеглем, что про него известно.
// Имя, которое набирают, заливается по буквам вслед за кареткой, как в Monkeytype
Item {
    id: face
    property var app: null
    property var win: null
    property var sp: ({})
    property color ink: "#000000"
    property bool on: true               // лицо на виду, а не уходящее
    property bool brief: false           // подробности справа от списка: на плашке их не повторяем
    readonly property color pale: Theme.light ? "#5c5c5c" : "#8a8a8a"

    // справа: фото статьи, картинка, текст файла
    BigPic {
        id: ph
        readonly property bool on: !!face.sp.pic
        anchors.right: parent.right; anchors.rightMargin: 1       // край рамки остаётся виден
        width: on ? Math.round(face.width * (face.sp.wide || 0.4)) : 0; height: parent.height
        src: face.sp.pic || ""; photo: true; inv: true; align: face.sp.align === undefined ? 0.25 : face.sp.align
        TapHandler { enabled: !!face.sp.shot; onTapped: face.app.lightbox = face.sp.shot }
        HoverHandler { enabled: !!face.sp.shot; cursorShape: Qt.PointingHandCursor }
    }
    BigText {
        id: tx
        visible: !!face.sp.text && !ph.on
        x: Math.round(face.width * (face.sp.title ? 0.5 : 0)) + 20; y: 12; width: face.width - x - 20; height: face.height - 20
        clip: true; wrapMode: Text.WrapAnywhere; maximumLineCount: 7; elide: Text.ElideRight; lineHeight: 1.15
        text: face.sp.text || ""; color: face.ink; o: 0.8
    }
    readonly property int rx: ph.on ? face.width - ph.width : tx.visible && face.sp.title ? tx.x - 20 : face.width

    // слева: значок программы, знак, эмодзи
    BigPic { id: ic; x: 24; y: 14; width: 120; height: 120; src: face.sp.icon || ""; inv: true }
    Text {
        id: gl
        visible: !ic.visible && !!face.sp.glyph
        x: 24; width: 120; horizontalAlignment: Text.AlignHCenter
        // знак — посередине плашки по своему рисунку, а не по строке: «;» и «~» иначе висят где попало
        y: Math.round(face.height / 2 - (text.length < 3 ? baselineOffset + gm.tightBoundingRect.y + gm.tightBoundingRect.height / 2 : implicitHeight / 2))
        TextMetrics { id: gm; font: gl.font; text: gl.text }
        text: face.sp.glyph || ""; color: face.ink
        font.family: face.sp.nerd ? "JetBrainsMono Nerd Font" : face.sp.sym ? Settings.mono : Settings.serif
        font.pixelSize: face.sp.nerd || face.sp.sym ? 84 : 192
        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 32
        font.hintingPreference: Font.PreferFullHinting; renderType: Text.NativeRendering
    }
    readonly property int lx: ic.visible || gl.visible ? 168 : 20

    BigText { id: pre; visible: text !== ""; x: face.lx; y: 6; s: 64; text: face.sp.pre || ""; color: face.ink; o: 0.5; width: Math.min(implicitWidth, face.rx - x - 130); elide: Text.ElideRight }
    // имя: самый крупный кегль, который влезает; базовая линия всегда на одной высоте
    readonly property int room: rx - lx - 20 - (unit.visible ? 90 : 0)
    BigText { id: probe; visible: false; s: 128; text: face.sp.title || "" }
    readonly property int big: {
        for (const s of [192, 128, 96, 64]) if (s <= (face.sp.max || 128) && probe.implicitWidth * s / 128 <= room) return s;
        return probe.implicitWidth / 4 <= room * 2 ? 64 : 32;
    }
    readonly property bool tall: big > 128 && pre.visible      // цифры выше букв: вниз, подпись — вправо
    readonly property int base: tall ? 128 : pre.visible ? 106 : 92
    readonly property bool two: big <= 64 && probe.implicitWidth * big / 128 > room
    BigText {
        id: name
        readonly property int at: face.sp.at === undefined ? -1 : face.sp.at
        readonly property bool mark: at >= 0
        x: face.lx - (s > 96 ? 2 : 0)
        y: Math.round((face.two ? face.base - (s === 64 ? 34 : 24) : face.base) - baselineOffset)
        s: face.big; width: face.room + 10
        wrapMode: face.two ? Text.Wrap : Text.NoWrap; maximumLineCount: face.two ? (s === 64 ? 2 : 4) : 1; elide: Text.ElideRight
        color: mark && face.typed ? face.pale : face.ink; o: face.sp.pale ? 0.45 : 1
        textFormat: mark && !face.typed ? Text.StyledText : Text.PlainText
        text: {
            const t = String(face.sp.title || "");
            if (!mark || face.typed) return t;
            const e = s => face.app.escH(s), dm = s => s ? "<font color='" + (Theme.light ? "#5c5c5c" : "#8a8a8a") + "'>" + e(s) + "</font>" : "";
            return dm(t.slice(0, at)) + e(t.slice(at, at + face.sp.len)) + dm(t.slice(at + face.sp.len));
        }
    }
    BigText { id: unit; visible: !!face.sp.unit; s: 64; text: face.sp.unit || ""; color: face.ink; o: 0.5; x: name.x + Math.min(name.width, name.implicitWidth) + 18; y: Math.round(face.base - baselineOffset) }
    BigText { id: sub; x: face.tall ? face.rx - 20 - width - (rt.visible ? rt.width + 20 : 0) : face.lx + 2; y: 121; text: face.sp.sub || ""; color: face.ink; width: Math.min(implicitWidth, face.tall ? 360 : face.rx - face.lx - 22 - (rt.visible ? rt.width + 20 : 0)); elide: Text.ElideRight }
    BigText { id: rt; visible: text !== "" && !ph.on; anchors.right: parent.right; anchors.rightMargin: 20; y: 121; text: face.brief ? "" : face.sp.right || ""; color: face.ink }
    BigText { visible: text !== "" && !ph.on && !tx.visible; anchors.right: parent.right; anchors.rightMargin: 20; y: 11; text: face.sp.hint || ""; color: face.ink; o: 0.6 }

    // ---- набранное ----
    readonly property bool typed: name.mark && !two && name.implicitWidth <= name.width && !face.sp.pale
    FontMetrics { id: fm; font: name.font }
    function upTo(n) { return fm.advanceWidth(String(sp.title || "").slice(0, n)); }
    readonly property real end: typed && big > 0 ? upTo(name.at + sp.len) : 0
    property real lit: 0                 // докуда доехала каретка
    property real sol: 0                 // докуда буквы уже сплошные
    property string was: ""
    function run() {
        if (!typed) { was = ""; return; }
        const k = String(sp.key);
        if (was !== k) { was = k; litA.stop(); solA.stop(); lit = sol = upTo(name.at + Math.max(0, sp.len - 1)); }
        if (end < sol) sol = end;
        litA.to = solA.to = end; litA.restart(); solA.restart();
        idle.restart(); blink = true;
    }
    onEndChanged: run()
    onTypedChanged: run()
    NumberAnimation { id: litA; target: face; property: "lit"; duration: Fx.ms(110); easing.type: Easing.OutCubic }
    NumberAnimation { id: solA; target: face; property: "sol"; duration: Fx.ms(320); easing.type: Easing.OutQuad }
    property bool blink: true
    Timer { id: idle; interval: 530; repeat: true; running: face.on && face.typed && face.app !== null && face.app.open; onTriggered: face.blink = !face.blink }
    BigText {
        visible: face.typed
        x: name.x; y: name.y; width: name.width; s: name.s; color: face.ink; text: face.typed ? name.text : ""
        layer.enabled: face.typed
        layer.effect: ShaderEffect { property real from: face.upTo(name.at); property real sol: face.sol; property real lit: face.lit; property size size: Qt.size(width, height); fragmentShader: Qt.resolvedUrl("typed.frag.qsb") }
    }
    Rectangle {
        readonly property int cap: Math.round(name.s * 0.42)
        visible: face.typed && face.on && face.blink
        x: Math.round(name.x + face.lit - width / 2 + (name.s > 96 ? 1 : 0)); y: face.base - cap - Math.round(name.s / 16); width: Math.max(2, Math.round(name.s / 32)); height: cap + Math.round(name.s / 8)
        color: face.ink
    }
}
