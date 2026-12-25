import QtQuick

// Маленькое число пиксельными цифрами 3×5 (счётчики у значков бара): чёткое при любом шрифте.
Item {
    id: pixNum
    property int value: 0
    property color col: "#e6e6e6"
    property int px: 1          // размер «пикселя» цифры
    readonly property string txt: String(value)
    implicitWidth: (txt.length * 4 - 1) * px
    implicitHeight: 5 * px
    width: implicitWidth; height: implicitHeight
    onTxtChanged: pixCv.requestPaint()
    onColChanged: pixCv.requestPaint()
    onPxChanged: pixCv.requestPaint()
    Canvas {
        id: pixCv
        anchors.fill: parent
        onPaint: {
            // строки цифры подряд: 5 рядов по 3 пикселя
            const G = { "0": "XXXX.XX.XX.XXXX", "1": ".X.XX..X..X.XXX", "2": "XXX..XXXXX..XXX", "3": "XXX..X.XX..XXXX",
                        "4": "X.XX.XXXX..X..X", "5": "XXXX..XXX..XXXX", "6": "XXXX..XXXX.XXXX", "7": "XXX..X.X..X..X.",
                        "8": "XXXX.XXXXX.XXXX", "9": "XXXX.XXXX..XXXX" };
            const c = getContext("2d"); c.reset(); c.fillStyle = pixNum.col;
            const t = pixNum.txt;
            for (let i = 0; i < t.length; i++) {
                const g = G[t[i]]; if (!g) continue;
                for (let k = 0; k < 15; k++) if (g[k] === "X") c.fillRect((i * 4 + k % 3) * pixNum.px, Math.floor(k / 3) * pixNum.px, pixNum.px, pixNum.px);
            }
        }
    }
}
