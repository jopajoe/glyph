import QtQuick
import "../common"

// Номер воркспейса в баре. style (Settings > Look > bar > workspace numbers):
//   times  — цифры шрифтом заголовков (пиксельный Times), roman — им же римские I II III
//   arcade — толстые пиксельные 6×10, keycap — они же, вырезаны в плашке-клавише
//   dice   — точки, как на кубике, kanji — 一 二 三 (оба 1..9, дальше — arcade)
//   bold   — шрифт бара, жирнее остального текста
// Воркспейс с именем вместо номера — всегда шрифтом бара.
Item {
    id: n
    property string text: ""
    property string style: "arcade"
    property color col: Theme.ink("#e6e6e6")
    property string mono: ""
    property int fontSize: 12

    readonly property bool num: /^[0-9]+$/.test(text)
    readonly property int val: num ? Number(text) : 0
    readonly property string kind: !num || !["times", "roman", "arcade", "keycap", "dice", "kanji"].includes(style) ? "bold"
        : (style === "dice" || style === "kanji") && (val < 1 || val > 9) ? "arcade"
        : style === "roman" && (val < 1 || val > 39) ? "times" : style
    readonly property bool serif: kind === "times" || kind === "roman"
    readonly property bool bits: !serif && kind !== "bold"
    readonly property int k: Math.max(1, Math.round(fontSize / 12))   // крупный шрифт бара — крупнее и цифры

    implicitWidth: bits ? cv.width : serif ? Math.ceil(serifM.tightBoundingRect.width) + 1 : boldA.implicitWidth + 1
    width: implicitWidth

    function toRoman(v) {
        let o = "";
        for (const [a, s] of [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]) while (v >= a) { o += s; v -= a; }
        return o;
    }

    // ---- шрифт бара: та же цифра ещё раз со сдвигом на 1 px ----
    component Mono: Text {
        visible: n.kind === "bold"
        anchors.verticalCenter: parent.verticalCenter
        text: n.text; color: n.col
        font.family: n.mono; font.pixelSize: n.fontSize; font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }
    Mono { id: boldA }
    Mono { x: 1 }

    // ---- шрифт заголовков: пиксельный Times чёткий на 32 px (цифры ~12 px высотой). Другой шрифт на 32 px
    // был бы вдвое выше — подбираем размер так, чтобы цифры были той же высоты ----
    TextMetrics { id: probe; font.family: Settings.serif; font.pixelSize: 32; text: "8" }
    readonly property int serifPx: {
        const h = probe.tightBoundingRect.height;
        return (h > 15 ? Math.max(10, Math.round(32 * 13 / h)) : 32) * k;
    }
    TextMetrics { id: serifM; font: serifT.font; text: serifT.text }
    Text {
        id: serifT
        visible: n.serif
        text: n.kind === "roman" ? n.toRoman(n.val) : n.text
        color: n.col
        font.family: Settings.serif; font.pixelSize: n.serifPx
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
        // по середине — сами цифры, а не строка с запасом под хвосты; целые пиксели — иначе мылится
        x: -Math.floor(serifM.tightBoundingRect.x)
        y: Math.round((n.height - serifM.tightBoundingRect.height) / 2 - serifM.tightBoundingRect.y - baselineOffset)
    }

    // ---- пиксельные: строки через "/", X — пиксель ----
    readonly property var digits: [
        ".XXXX./XX..XX/XX..XX/XX..XX/XX..XX/XX..XX/XX..XX/XX..XX/XX..XX/.XXXX.",
        "..XX../.XXX../XXXX../..XX../..XX../..XX../..XX../..XX../..XX../XXXXXX",
        ".XXXX./XX..XX/XX..XX/....XX/...XX./..XX../.XX.../XX..../XX..../XXXXXX",
        ".XXXX./XX..XX/....XX/....XX/..XXX./....XX/....XX/....XX/XX..XX/.XXXX.",
        "XX..XX/XX..XX/XX..XX/XX..XX/XXXXXX/XXXXXX/....XX/....XX/....XX/....XX",
        "XXXXXX/XX..../XX..../XXXXX./....XX/....XX/....XX/....XX/XX..XX/.XXXX.",
        ".XXXX./XX..XX/XX..../XX..../XXXXX./XX..XX/XX..XX/XX..XX/XX..XX/.XXXX.",
        "XXXXXX/....XX/....XX/...XX./...XX./..XX../..XX../..XX../..XX../..XX..",
        ".XXXX./XX..XX/XX..XX/XX..XX/.XXXX./XX..XX/XX..XX/XX..XX/XX..XX/.XXXX.",
        ".XXXX./XX..XX/XX..XX/XX..XX/XX..XX/.XXXXX/....XX/....XX/XX..XX/.XXXX."
    ]
    readonly property var kanji: [   // 1..9
        ".........../.........../.........../.........../.........../XXXXXXXXXXX/.........../.........../.........../.........../...........",
        ".........../.........../.XXXXXXXXX./.........../.........../.........../.........../.........../XXXXXXXXXXX/.........../...........",
        ".........../.XXXXXXXXX./.........../.........../.........../..XXXXXXX../.........../.........../.........../XXXXXXXXXXX/...........",
        ".........../XXXXXXXXXXX/X...X.X...X/X...X.X...X/X...X.X...X/X...X.X...X/X..X..X...X/X.X...XXX.X/X.........X/XXXXXXXXXXX/X.........X",
        ".........../.XXXXXXXXX./....X....../....X....../....X....../.XXXXXXXX../...X....X../...X....X../...X....X../...X....X../XXXXXXXXXXX",
        ".....X...../.....X...../.....X...../XXXXXXXXXXX/.........../...X...X.../...X...X.../..X.....X../..X.....X../.X.......X./X.........X",
        "....X....../....X....../....X....../....X...XXX/....XXXX.../XXXXX....../....X....../....X....../....X.....X/....X.....X/.....XXXXXX",
        ".........../....X.X..../....X.X..../....X.X..../...X...X.../...X...X.../...X...X.../..X.....X../..X.....X../.X.......X./X.........X",
        "....X....../....X....../....X....../.XXXXXXX.../....X..X.../....X..X.../....X..X.../...X...X.../...X...X..X/..X....X..X/.X......XXX"
    ]
    readonly property var pips: [[4], [2, 6], [2, 4, 6], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8],
                                 [0, 2, 3, 4, 5, 6, 8], [0, 1, 2, 3, 5, 6, 7, 8], [0, 1, 2, 3, 4, 5, 6, 7, 8]]
    Canvas {
        id: cv
        visible: n.bits
        readonly property int dw: n.text.length * 7 - 1        // ширина числа из цифр 6×10
        readonly property int gw: n.kind === "keycap" ? dw + 6 : n.kind === "arcade" ? dw : 11
        readonly property int gh: n.kind === "keycap" ? 16 : n.kind === "arcade" ? 10 : 11
        width: gw * n.k; height: gh * n.k
        y: Math.round((n.height - height) / 2)
        readonly property string sig: [n.text, n.kind, n.col, n.k].join()
        onSigChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"), k = n.k;
            c.reset();
            if (!n.bits) return;
            c.fillStyle = n.col;
            const draw = (bm, x0, y0) => bm.split("/").forEach((row, y) => {
                for (let x = 0; x < row.length; x++) if (row[x] === "X") c.fillRect((x0 + x) * k, (y0 + y) * k, k, k);
            });
            if (n.kind === "dice") {
                for (const p of n.pips[n.val - 1]) c.fillRect(p % 3 * 4 * k, Math.floor(p / 3) * 4 * k, 3 * k, 3 * k);
                return;
            }
            if (n.kind === "kanji") { draw(n.kanji[n.val - 1], 0, 0); return; }
            const key = n.kind === "keycap", o = key ? 3 : 0;
            if (key) {   // клавиша со срезанными уголками; цифры в ней — дырки, видно то, что под ней
                c.fillRect(k, 0, (gw - 2) * k, gh * k);
                c.fillRect(0, k, gw * k, (gh - 2) * k);
                c.globalCompositeOperation = "destination-out";
            }
            for (let i = 0; i < n.text.length; i++) draw(n.digits[Number(n.text[i])], o + i * 7, o);
        }
    }
}
