// Раскладка строк, которые появляются и исчезают плавно (центр уведомлений).
// На вход — rows: каким список должен стать, [{ key, ... }], ключи не повторяются. Сравниваем с прежним:
// на месте ушедших строк остаётся «шторка», которая закрывается (run.open = false), новые строки выезжают из
// открывающейся (run.open = true). Остальные строки едут сами: их место — rowY(i).
// Шторок может быть несколько; если строки вернули (или убрали снова) на полпути — та же шторка идёт обратно.
// Высоты — в пикселях, все строки высотой lh.
import QtQuick
import "../common"

QtObject {
    id: fl
    property var rows: []
    property int lh: 19
    property bool still: false        // окно закрыто: меняем сразу, без анимации
    property bool blank: false        // «clear all»: строки уже растворились — просто сжать пустое место
    property real foldAlign: 0.5      // куда сжимается убранное: 0 — к верху, 0.5 — к середине, 1 — к низу
    property bool foldLast: false     // убранное — под новыми строками, а не над ними (раскрытие — зеркально закрытию)
    property int scroll: 0            // прокрутка: всё, что меняется выше неё, меняется сразу и сдвигает прокрутку (shift)
    signal shift(real d)
    signal settled()                  // шторка доиграла

    property var list: []             // строки, как они лежат сейчас (уже новые)
    property var runs: []             // шторки сверху вниз
    readonly property var spots: runs.map(r => ({ open: r.open, at: r.at, n: r.n, full: r.h, h: Math.round(r.h * r.k), k: r.k, align: r.align }))
    readonly property int hidden: { let n = 0; for (const s of spots) if (s.open) n += s.n; return n; }   // строк внутри открывающихся
    readonly property int contentH: rowY(list.length)

    // верх строки i (для строки внутри открывающейся шторки — верх шторки)
    function rowY(i) {
        let y = i * lh;
        for (const s of spots) {
            if (!s.open) { if (s.at <= i) y += s.h; }
            else if (s.at + s.n <= i) y -= s.full - s.h;
            else if (s.at < i) y -= (i - s.at) * lh;
        }
        return y;
    }
    function runY(j) {
        const me = spots[j];
        if (!me) return 0;
        let y = rowY(me.at);
        if (!me.open) for (let k = j; k < spots.length; k++) if (!spots[k].open && spots[k].at === me.at) y -= spots[k].h;
        return y;
    }
    // обычные строки (не в шторках) по порядку: o-я -> номер в list
    function rowOf(o) { for (const s of spots) if (s.open && o >= s.at) o += s.n; return o; }
    function firstAt(y) {             // первая обычная строка, которую видно с высоты y
        const total = list.length - hidden;
        let o = Math.max(0, Math.min(total - 1, Math.floor((y - (contentH - total * lh)) / lh)));
        while (o < total - 1 && rowY(rowOf(o)) + lh <= y) o++;
        return o;
    }
    function hit(y) {                 // строка на высоте y; в шторке — по тому, куда всё идёт
        for (let j = 0; j < spots.length; j++) {
            const s = spots[j], t = runY(j);
            if (y < t || y >= t + s.h) continue;
            if (s.open) return s.k > 0.5 ? runs[j].rows[Math.floor((y - t + (s.full - s.h) * s.align) / lh)] || null : null;
            if (s.k > 0.5) return null;      // закрылась наполовину — клик достаётся следующему (удаляют подряд)
            return [list[s.at], list[s.at + 1]].find(r => r && r.own) || null;
        }
        const r = rowOf(firstAt(y)), t = rowY(r);
        return r < list.length && y >= t && y < t + lh ? list[r] : null;
    }

    onRowsChanged: apply()
    function apply() {
        const a = list, b = rows;
        let old = runs;
        if (still || !a.length) { runs = []; list = b; old.forEach(r => r.destroy()); return; }
        if (blank) {
            const extra = contentH - b.length * lh;
            const c = extra > 0 ? make(false, [], extra, b.length) : null;
            list = b; runs = c ? [c] : [];
            old.forEach(r => r.destroy());
            if (c) c.go(false);
            return;
        }
        // что осталось: самая длинная общая последовательность
        const pos = new Map(a.map((r, i) => [r.key, i]));
        const src = b.map(r => pos.has(r.key) ? pos.get(r.key) : -1);
        const keep = increasing(src);
        const to = new Array(a.length).fill(-1);
        for (const i of keep) to[src[i]] = i;
        const top = scroll > 0 ? rowOf(firstAt(scroll)) : -1;
        // строка у верхнего края (или первая оставшаяся под ним): по ней поправим прокрутку
        let mark = top;
        while (mark >= 0 && mark < a.length && (to[mark] < 0 || runs.some(r => r.open && mark >= r.at && mark < r.at + r.n))) mark++;
        const markY = mark >= 0 && mark < a.length ? rowY(mark) : 0;
        // открывающаяся шторка, из середины которой что-то ушло или куда что-то вставили, делится на части
        const gone = [];
        old = [].concat(...old.map(r => {
            if (!r.open) return [r];
            const parts = [];
            for (let i = r.at, j; i < r.at + r.n; i = j) {
                for (j = i + 1; j < r.at + r.n && (to[i] < 0 ? to[j] < 0 : to[j] === to[j - 1] + 1); j++);
                parts.push([i, j]);
            }
            if (parts.length === 1) return [r];
            gone.push(r);
            return parts.map(([i, j]) => { const c = make(true, a.slice(i, j), (j - i) * lh, i); c.k = r.k; c.align = r.align; return c; });
        }));
        const at = new Map(old.map(r => [r, r.at]));     // места до изменения: ниже at переписываются
        const next = [], fresh = [], used = new Set();
        let a0 = 0, b0 = 0;
        for (const ib of keep.concat([b.length])) {      // куски между оставшимися строками: было a0..a1, стало b0..b1
            const a1 = ib < b.length ? src[ib] : a.length, b1 = ib;
            const standing = old.filter(r => !r.open && at.get(r) >= a0 && at.get(r) <= a1);
            if (top < 0 || a1 > top) {                   // выше экрана — сразу, без шторок
                const shut = standing.map(r => [at.get(r) - 0.5, r]);
                for (let i = a0; i < a1;) {
                    const o = old.find(r => r.open && at.get(r) === i);
                    if (o) { shut.push([i, o]); fresh.push([o, false]); used.add(o); i += o.n; continue; }
                    let j = i + 1;
                    while (j < a1 && !old.some(r => r.open && at.get(r) === j)) j++;
                    const c = make(false, a.slice(i, j), (j - i) * lh, 0);
                    shut.push([i, c]); fresh.push([c, false]);
                    i = j;
                }
                shut.sort((x, y) => x[0] - y[0]);
                // вернулись строки, которые ещё закрываются, — разворачиваем их шторку
                const taken = [];
                let place = b0;
                for (const [, r] of shut) {
                    used.add(r);
                    let f = -1;
                    if (standing.includes(r) && r.n) {
                        f = b.findIndex((x, i) => i >= place && i < b1 && x.key === r.rows[0].key);
                        if (f >= 0 && (f + r.n > b1 || r.rows.some((x, i) => b[f + i].key !== x.key))) f = -1;
                    }
                    if (f >= 0) { r.at = f; r.rows = b.slice(f, f + r.n); taken.push([f, f + r.n]); fresh.push([r, true]); place = f + r.n; }
                    else r.at = place;
                    next.push(r);
                }
                if (foldLast && !taken.length) for (const [, r] of shut) r.at = b1;
                let i = b0;
                for (const [f, t] of taken.concat([[b1, b1]])) {
                    if (f > i) { const c = make(true, b.slice(i, f), (f - i) * lh, i); next.push(c); fresh.push([c, true]); }
                    i = t;
                }
            }
            a0 = a1 + 1; b0 = b1 + 1;
        }
        for (const r of old) {        // открывающиеся, чьи строки остались: только новый номер
            if (used.has(r) || !r.open) continue;
            if (top >= 0 && at.get(r) + r.n <= top) continue;
            r.at = to[at.get(r)]; r.rows = b.slice(r.at, r.at + r.n);
            if (!runs.includes(r)) fresh.push([r, true]);     // часть поделённой — запустить
            next.push(r); used.add(r);
        }
        for (const [r, open] of fresh) r.open = open;
        const order = new Map(next.map((r, i) => [r, i]));
        next.sort((x, y) => x.at - y.at || x.open - y.open || order.get(x) - order.get(y));
        list = b;
        runs = next;
        old.concat(gone).forEach(r => { if (!next.includes(r)) r.destroy(); });
        for (const [r, open] of fresh) r.go(open);
        if (mark >= 0 && mark < a.length && rowY(to[mark]) !== markY) shift(rowY(to[mark]) - markY);
    }
    // номера элементов самой длинной возрастающей подпоследовательности (-1 — пропуск)
    function increasing(v) {
        const tail = [], prev = new Array(v.length).fill(-1);
        for (let i = 0; i < v.length; i++) {
            if (v[i] < 0) continue;
            let lo = 0, hi = tail.length;
            while (lo < hi) { const m = (lo + hi) >> 1; if (v[tail[m]] < v[i]) lo = m + 1; else hi = m; }
            if (lo) prev[i] = tail[lo - 1];
            tail[lo] = i;
        }
        const out = [];
        for (let i = tail.length ? tail[tail.length - 1] : -1; i >= 0; i = prev[i]) out.push(i);
        return out.reverse();
    }
    function make(open, rs, h, at) {
        const r = runComp.createObject(fl, { open: open, h: h, at: at, n: rs.length, k: open ? 0 : 1,
                                             align: !open ? foldAlign : at === 0 ? 1 : 0 });   // сверху списка — съезжает из-под черты
        r.rows = rs;                  // не через createObject: он копирует объекты
        return r;
    }
    property Component runComp: Component {
        QtObject {
            id: run
            property bool open: false
            property int at: 0        // открывается: номер первой строки; закрывается: перед какой строкой стоит
            property int n: 0
            property int h: 0
            property real k: 1        // 0 — закрыта, 1 — открыта
            property real align: 0.5
            property var rows: []
            function go(o) { anim.stop(); anim.to = o ? 1 : 0; anim.start(); }
            property NumberAnimation anim: NumberAnimation {
                target: run; property: "k"
                duration: Fx.resizeMs; easing.type: Fx.resizeEasing
                onFinished: { fl.runs = fl.runs.filter(x => x !== run); fl.settled(); run.destroy(); }
            }
        }
    }
}
