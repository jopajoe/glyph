// Анимация ввода для полей (словарь, лаунчер, переключатель окон).
// text — настоящий текст поля; shown — что рисовать:
//   новая буква ~0.14 с «проявляется» по шкале плотности . : - = + * # и встаёт в себя,
//   стёртая — на миг остаётся «призраком» и рассыпается обратно # * + = : . в пустоту.
// Таймер тикает только пока есть что анимировать.
import QtQuick

QtObject {
    id: tf
    property string text: ""
    property string shown: text
    property bool enabled: true

    readonly property string ramp: ".:-=+*#"
    readonly property int inMs: 140
    readonly property int outMs: 170

    property string prev: ""
    property var born: []        // время появления каждой буквы (мс), 0 — давно
    property var ghosts: []      // { pos, ch, t } — стёртые буквы, ещё рассыпающиеся

    onTextChanged: {
        const now = Date.now(), a = prev, b = text;
        if (!enabled || Math.abs(b.length - a.length) > 8) {     // вставка/очистка целиком — без анимации
            born = new Array(b.length).fill(0); ghosts = []; prev = b; shown = b; return;
        }
        // общий префикс и суффикс: всё между ними — новое/стёртое
        let p = 0;
        while (p < a.length && p < b.length && a[p] === b[p]) p++;
        let sfx = 0;
        while (sfx < a.length - p && sfx < b.length - p && a[a.length - 1 - sfx] === b[b.length - 1 - sfx]) sfx++;
        const nb = born.slice(0, p);
        for (let i = p; i < b.length - sfx; i++) nb.push(now);
        const tail = born.slice(born.length - sfx);
        for (let i = 0; i < sfx; i++) nb.push(tail[i] || 0);
        born = nb;
        const g = ghosts.filter(x => now - x.t < outMs);
        const gone = a.slice(p, a.length - sfx);
        for (let i = 0; i < gone.length; i++) if (gone[i] !== " ") g.push({ pos: p, ch: gone[i], t: now, k: i });
        ghosts = g;
        prev = b;
        render();
        tick.start();
    }

    function render() {
        const now = Date.now(), b = text;
        let busy = false, out = "";
        const gs = ghosts.filter(x => now - x.t < outMs);
        for (let i = 0; i <= b.length; i++) {
            for (const gh of gs) if (gh.pos === i) {               // призраки стёртых букв — на месте стирания
                const q = (now - gh.t) / outMs;
                out += ramp[Math.max(0, Math.floor((1 - q) * ramp.length) - 1)] || "";
                busy = true;
            }
            if (i === b.length) break;
            const c = b[i], age = born[i] ? now - born[i] : inMs;
            if (age < inMs && c !== " ") { out += ramp[Math.min(ramp.length - 1, Math.floor(age / inMs * ramp.length))]; busy = true; }
            else out += c;
        }
        ghosts = gs;
        shown = out;
        if (!busy) tick.stop();
    }

    property Timer tick: Timer { interval: 16; repeat: true; onTriggered: tf.render() }
}
