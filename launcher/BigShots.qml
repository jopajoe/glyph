import QtQuick
import "../common"

// Картинки под статьёй и снимки программы (стили big и card): обычные, в цвете, вплотную к рамке окна, как фото на плашке.
// Ряд занимает всю ширину, у картинок одна высота, ширина у каждой своя — по её форме, поэтому почти ничего не срезано.
// Если в ряд встаёт плохо (одна высокая картинка), они идут столбцом справа от текста
Item {
    id: g
    property var app: null
    property var win: null
    property var pics: []                // [{ p: файл, w, h, t: подпись, big }]; пока файла нет — место уже занято
    property int room: 0                 // ширина, в которую вписываемся
    property int chars: 0                // сколько текста рядом: от него зависит, влезет ли столбец
    property real maxH: 1e6              // выше окно не вырастет
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property bool has: pics.length > 0
    function asp(p) { return p.w > 0 && p.h > 0 ? Math.max(0.5, Math.min(2.6, p.w / p.h)) : 1.5; }
    // сколько картинок взять и как поставить, чтобы меньше срезать
    readonly property var lay: {
        const ps = pics.slice(0, 4), W = room;
        let best = null;
        if (!ps.length || W < 60) return { rail: false, n: 0, h: 0, w: W };
        const put = o => { if (!best || o.score < best.score) best = o; };
        for (let n = 1; n <= ps.length; n++) {
            const sum = ps.slice(0, n).reduce((s, p) => s + asp(p), 0), h0 = (W - (n - 1)) / sum;
            const h = Math.round(Math.max(118, Math.min(n === 1 ? 230 : 196, h0)));
            put({ rail: false, n: n, h: h, w: W, score: Math.max(h0 / h, h / h0) - 0.06 * n + Math.abs(h - 150) / 900 });
        }
        if (W > 480 && chars > 0) for (const rw of [176, 200, 224, 250]) for (let n = 1; n <= Math.min(2, ps.length); n++) {
            const need = Math.max(204, Math.ceil(chars / ((W - rw - 40) / 7.6)) * 24 + 26), h = Math.min(need, maxH), h0 = ps.slice(0, n).reduce((s, p) => s + rw / asp(p), 0);
            put({ rail: true, n: n, h: h, w: rw, score: Math.max(h0 / h, h / h0) - 0.06 * n + 0.1 + (need / h - 1) * 2 + Math.max(0, h - 340) / 400 });
        }
        return best;
    }
    readonly property bool rail: lay.rail
    readonly property real sum: pics.slice(0, lay.n).reduce((s, p) => s + (rail ? 1 / asp(p) : asp(p)), 0)
    property int hot: -1

    Repeater {
        model: g.lay.n
        Item {
            id: cell
            required property int index
            readonly property var pic: g.pics[index] || ({})
            function at(i) { const a = g.pics.slice(0, i).reduce((s, p) => s + (g.rail ? 1 / g.asp(p) : g.asp(p)), 0); return i >= g.lay.n ? (g.rail ? g.height : g.width) + 1 : Math.round(a / g.sum * ((g.rail ? g.height : g.width) + 1)); }
            readonly property int a: at(index)
            readonly property int b: at(index + 1) - 1
            x: g.rail ? 0 : a; y: g.rail ? a : 0
            width: g.rail ? g.width : b - a; height: g.rail ? b - a : g.height
            Item {
                id: shot
                anchors.fill: parent; clip: true
                layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: shot; winX: 0; screenW: g.win ? g.win.width : 2560; full: 1 }      // светлая тема: цвета родные
                Image {
                    id: im
                    readonly property real k: implicitWidth > 0 ? Math.max(cell.width / implicitWidth, cell.height / implicitHeight) : 1
                    width: implicitWidth * k; height: implicitHeight * k
                    x: (cell.width - width) / 2; y: (cell.height - height) * 0.3        // лица и главное обычно выше середины
                    source: cell.pic.p ? "file://" + cell.pic.p : ""
                    asynchronous: true; smooth: true; mipmap: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Fx.ms(240); easing.type: Easing.OutCubic } }
                    scale: g.hot === cell.index ? 1.04 : 1
                    Behavior on scale { NumberAnimation { duration: Fx.ms(260); easing.type: Easing.OutCubic } }
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) g.hot = cell.index; else if (g.hot === cell.index) g.hot = -1 }
            TapHandler { enabled: !!cell.pic.p; onTapped: g.app.lightbox = cell.pic }          // щелчок — крупно
            Rectangle { visible: cell.index > 0; x: g.rail ? 0 : -1; y: g.rail ? -1 : 0; width: g.rail ? parent.width : 1; height: g.rail ? 1 : parent.height; color: g.fg; opacity: 0.35 }
        }
    }
    Rectangle {   // подпись из статьи: выезжает снизу во всю ширину, когда навели
        id: cap
        readonly property var pic: g.hot >= 0 && g.hot < g.lay.n ? g.pics[g.hot] : null
        readonly property string now: pic && pic.t ? pic.t : ""
        onNowChanged: if (now) ct.text = now
        property real k: now ? 1 : 0
        Behavior on k { NumberAnimation { duration: Fx.ms(180); easing.type: Easing.OutCubic } }
        visible: k > 0; clip: true
        width: parent.width; height: Math.min(parent.height, ct.implicitHeight + 14); y: parent.height - Math.round(height * k)
        color: Theme.ink("#0b0c10"); opacity: 0.92
        BigText { id: ct; x: g.rail ? 10 : 20; y: 7; width: parent.width - 2 * x; wrapMode: Text.Wrap; maximumLineCount: g.rail ? 7 : 3; elide: Text.ElideRight; s: 12 }
    }
    Rectangle { visible: g.has; width: g.rail ? 1 : parent.width; height: g.rail ? parent.height : 1; x: g.rail ? -1 : 0; y: g.rail ? 0 : -1; color: g.fg; opacity: 0.35 }
}
