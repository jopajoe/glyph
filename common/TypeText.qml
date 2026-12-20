// Текст поля ввода с дизеринг-анимацией (лаунчер, словарь, переключатель окон).
// Новая буква проявляется точками по матрице Байера (пусто -> целиком, ~0.2 с),
// стёртая рассыпается точками и при этом схлопывается по ширине, текст плавно съезжает.
// Вставка/очистка больше 8 символов — без анимации. Таймер тикает, только пока есть что анимировать.
import QtQuick

Row {
    id: tt
    property string text: ""
    property font font
    property color color: "#ffffff"
    property int renderType: Text.NativeRendering
    property int inMs: 200
    property int outMs: 180

    property real now: 0
    property var cells: []          // { ch, b: время появления, g: время стирания (0 — живая) }
    property string prev: ""

    function reset() {
        cells = text.split("").map(ch => ({ ch: ch, b: 0, g: 0 }));
        prev = text;
    }

    Component.onCompleted: reset()

    onTextChanged: {
        const t = Date.now(), a = prev, b = text;
        const live = cells.filter(c => !c.g || t - c.g < outMs);
        if (Math.abs(b.length - a.length) > 8 || live.filter(c => !c.g).length !== a.length) { reset(); return; }
        let p = 0;
        while (p < a.length && p < b.length && a[p] === b[p]) p++;
        let sfx = 0;
        while (sfx < a.length - p && sfx < b.length - p && a[a.length - 1 - sfx] === b[b.length - 1 - sfx]) sfx++;
        const out = [];
        let k = 0, done = false;
        const ins = () => { for (const ch of b.slice(p, b.length - sfx)) out.push({ ch: ch, b: t, g: 0 }); done = true; };
        for (const c of live) {
            if (c.g) { out.push(c); continue; }
            if (k >= p && k < a.length - sfx) out.push({ ch: c.ch, b: 0, g: t });     // стёрта
            else { if (k >= a.length - sfx && !done) ins(); out.push(c); }
            k++;
        }
        if (!done) ins();
        cells = out;
        prev = b;
        now = t;
        tick.start();
    }

    Timer {
        id: tick
        interval: 16
        repeat: true
        onTriggered: {
            const t = Date.now();
            tt.now = t;
            let busy = false, dead = false;
            for (const c of tt.cells) {
                if (c.g) { if (t - c.g < tt.outMs) busy = true; else dead = true; }
                else if (c.b && t - c.b < tt.inMs) busy = true;
            }
            if (dead) tt.cells = tt.cells.filter(c => !c.g || t - c.g < tt.outMs);
            if (!busy) stop();
        }
    }

    Repeater {
        model: tt.cells.length
        Text {
            id: cell
            required property int index
            readonly property var c: tt.cells[index] || ({ ch: "", b: 0, g: 0 })
            readonly property real p: c.g ? Math.max(0, 1 - (tt.now - c.g) / tt.outMs)
                                          : (c.b ? Math.min(1, Math.max(0, (tt.now - c.b) / tt.inMs)) : 1)
            text: c.ch
            font: tt.font
            color: tt.color
            renderType: tt.renderType
            width: c.g ? implicitWidth * p : implicitWidth
            layer.enabled: p < 1 && Fx.glitchOn
            layer.effect: ShaderEffect {
                property real progress: cell.p
                fragmentShader: Qt.resolvedUrl("typedither.frag.qsb")
            }
        }
    }
}
