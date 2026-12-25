import QtQuick

// Маленькое число пиксельными цифрами (счётчики у значков бара): чёткое при любом шрифте.
// font: "3x5" — совсем мелкие, "4x7" — средние; px — размер «пикселя»
Item {
    id: pixNum
    property int value: 0
    property color col: "#e6e6e6"
    property int px: 1
    property string font: "4x7"
    readonly property string txt: String(value)
    readonly property int gw: font === "3x5" ? 3 : 4
    readonly property int gh: font === "3x5" ? 5 : 7
    implicitWidth: (txt.length * (gw + 1) - 1) * px
    implicitHeight: gh * px
    width: implicitWidth; height: implicitHeight
    onTxtChanged: pixCv.requestPaint()
    onColChanged: pixCv.requestPaint()
    onPxChanged: pixCv.requestPaint()
    onFontChanged: pixCv.requestPaint()
    readonly property var g35: ({ "0": "XXXX.XX.XX.XXXX", "1": ".X.XX..X..X.XXX", "2": "XXX..XXXXX..XXX", "3": "XXX..X.XX..XXXX",
                                  "4": "X.XX.XXXX..X..X", "5": "XXXX..XXX..XXXX", "6": "XXXX..XXXX.XXXX", "7": "XXX..X.X..X..X.",
                                  "8": "XXXX.XXXXX.XXXX", "9": "XXXX.XXXX..XXXX" })
    readonly property var g47: ({
        "0": ".XX.X..XX..XX..XX..XX..X.XX.", "1": "..X..XX...X...X...X...X..XXX",
        "2": ".XX.X..X...X..X..X..X...XXXX", "3": "XXX....X...X.XX....X...XXXX.",
        "4": "...X..XX.X.XX..XXXXX...X...X", "5": "XXXXX...XXX....X...XX..X.XX.",
        "6": ".XX.X...X...XXX.X..XX..X.XX.", "7": "XXXX...X..X...X..X...X...X..",
        "8": ".XX.X..XX..X.XX.X..XX..X.XX.", "9": ".XX.X..XX..X.XXX...X...X.XX." })
    Canvas {
        id: pixCv
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d"); c.reset(); c.fillStyle = pixNum.col;
            const t = pixNum.txt, w = pixNum.gw, h = pixNum.gh, k = pixNum.px;
            const G = pixNum.font === "3x5" ? pixNum.g35 : pixNum.g47;
            for (let i = 0; i < t.length; i++) {
                const g = G[t[i]]; if (!g) continue;
                for (let j = 0; j < w * h; j++) if (g[j] === "X") c.fillRect((i * (w + 1) + j % w) * k, Math.floor(j / w) * k, k, k);
            }
        }
    }
}
