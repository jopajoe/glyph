import QtQuick

// История точками: площадь под кривой, линия по верху. span — сколько замеров на всю ширину (0 — замер на клетку 2 px)
Canvas {
    id: g
    property var hist: []
    property color fg: "white"
    property int span: 0
    property real max: 1                 // значение наверху
    onHistChanged: requestPaint()
    onFgChanged: requestPaint()
    onMaxChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const c = getContext("2d"); c.reset(); c.fillStyle = fg;
        const n = Math.floor(width / 2), R = Math.floor(height / 2), b2 = (x, y) => 2 * Math.abs(x - y) + y;
        let a = hist || [];
        if (span > 1) {
            const src = a.slice(-span), k = (n - 1) / (span - 1), have = Math.round((src.length - 1) * k) + 1, out = [];
            for (let i = 0; i < have && src.length > 1; i++) { const f = (src.length - 1) - (have - 1 - i) / k, j = Math.max(0, Math.floor(f)), t = f - j; out.push(src[j] * (1 - t) + (src[j + 1] ?? src[j]) * t); }
            a = out;
        }
        a = a.slice(-n);
        const x0 = n - a.length, y = v => Math.round((1 - Math.max(0, Math.min(1, v / Math.max(1e-9, max)))) * (R - 1));
        c.globalAlpha = 0.28; c.fillRect(0, height - 2, x0 * 2, 2); c.globalAlpha = 1;
        for (let i = 0; i < a.length; i++) {
            const t = y(a[i]), p = i ? y(a[i - 1]) : t, X = x0 + i;
            c.fillRect(X * 2, Math.min(t, p) * 2, 2, 2 * Math.max(1, Math.abs(t - p)));
            for (let q = t + 1; q < R; q++) {
                const th = (16 * b2(X & 1, q & 1) + 4 * b2((X >> 1) & 1, (q >> 1) & 1) + b2((X >> 2) & 1, (q >> 2) & 1) + 0.5) / 64;
                if (0.72 * Math.pow(1 - q / R, 0.7) + 0.10 > th) c.fillRect(X * 2, q * 2, 2, 2);
            }
        }
    }
}
