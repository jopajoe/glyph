// ASCII-загрузка: по эллипсу из точек бегает «голова» с длинным угасающим шлейфом (@ % # * + = - : ·),
// под кольцом — подпись с бегущими точками. Размер кольца — cols × rows клеток.
import QtQuick
import "../common"

Column {
    id: sp
    property string label: "loading"
    property color fg: Theme.ink("#e6e6e6")
    property color dim: Theme.ink("#8a8a8a")
    property string fontName: Settings.mono
    property int pixelSize: 20
    property int cols: 15
    property int rows: 7
    property bool running: visible
    spacing: 8

    // точки эллипса: идём по углу и берём клетки по порядку, без повторов
    readonly property var ring: {
        const r = [], seen = {};
        const cx = (cols - 1) / 2, cy = (rows - 1) / 2;
        const N = (cols + rows) * 4;
        for (let i = 0; i < N; i++) {
            const a = -Math.PI / 2 + 2 * Math.PI * i / N;
            const x = Math.round(cx + cx * Math.cos(a)), y = Math.round(cy + cy * Math.sin(a));
            const k = y * cols + x;
            if (!seen[k]) { seen[k] = true; r.push([y, x]); }
        }
        return r;
    }
    readonly property var trail: ["@", "@", "%", "#", "#", "*", "+", "+", "=", "-", ":", "·"]
    property int head: 0
    property int tick: 0
    Timer {
        interval: 45; repeat: true; running: sp.running
        onTriggered: { sp.head = (sp.head + 1) % sp.ring.length; sp.tick++; }
    }

    function hex(a, b, k) {
        const h = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0");
        return "#" + h(a.r + (b.r - a.r) * k) + h(a.g + (b.g - a.g) * k) + h(a.b + (b.b - a.b) * k);
    }
    readonly property string art: {
        const g = [];
        for (let y = 0; y < rows; y++) { g.push([]); for (let x = 0; x < cols; x++) g[y].push("&nbsp;"); }
        const n = ring.length, faint = hex(dim, Qt.rgba(0, 0, 0, 1), 0.35);
        for (let i = 0; i < n; i++) {
            const [y, x] = ring[i];
            const back = (head - i + n) % n;          // насколько клетка позади головы
            g[y][x] = back < trail.length
                ? "<font color='" + hex(fg, dim, back / (trail.length - 1)) + "'>" + trail[back] + "</font>"
                : "<font color='" + faint + "'>·</font>";
        }
        return g.map(r => r.join("")).join("<br>");
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: sp.art
        textFormat: Text.StyledText
        font.family: sp.fontName
        font.pixelSize: sp.pixelSize
        lineHeight: 0.8
        renderType: Text.NativeRendering
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: sp.label + ".".repeat(Math.floor(sp.tick / 8) % 4) + " ".repeat(3 - Math.floor(sp.tick / 8) % 4)
        color: sp.dim
        font.family: sp.fontName
        font.pixelSize: Math.round(sp.pixelSize * 0.8)
        renderType: Text.NativeRendering
    }
}
