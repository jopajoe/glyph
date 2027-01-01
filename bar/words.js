.pragma library
// Переносит точное время слов (bar/lyricwords.py) в текст песни, который уже показан.
// Строка текста: { t: начало, с; s: текст; marks: [{ t, c }] } — к моменту t спето c символов

var CJK = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/;
// слова строки: { k: для сравнения, c0, c1 }; иероглифы — каждый отдельно
function tokens(s) {
    const out = [], re = /\S+/g;
    let m;
    while ((m = re.exec(s)) !== null) {
        if (CJK.test(m[0])) {
            for (let i = 0; i < m[0].length; i++) if (CJK.test(m[0][i])) out.push({ k: m[0][i], c0: m.index + i, c1: m.index + i + 1 });
            continue;
        }
        const k = m[0].toLowerCase().replace(/[.,!?;:'"`\u2018\u2019\u201c\u201d()\[\]{}\-\u2013\u2014\u2026*\u266a~]/g, "").replace(/\u0451/g, "\u0435");
        if (k) out.push({ k: k, c0: m.index, c1: m.index + m[0].length });
    }
    return out;
}
// когда спето c символов; marks — пары [время, символов]
function timeAt(marks, c) {
    for (let k = 0; k + 1 < marks.length; k++) {
        const a = marks[k], b = marks[k + 1];
        if (c <= b[1] && b[1] > a[1]) return a[0] + (b[0] - a[0]) * Math.max(0, c - a[1]) / (b[1] - a[1]);
    }
    return marks.length ? marks[marks.length - 1][0] : 0;
}
// где в потоке слов words лежит строка toks, спетая около времени t: { at, ok } или null
function find(toks, flat, t, win) {
    let best = null;
    for (let s = 0; s < flat.length; s++) {
        const d = Math.abs(flat[s].t0 - t);
        if (d > win) continue;
        let ok = 0;
        for (let k = 0; k < toks.length && s + k < flat.length; k++) if (flat[s + k].k === toks[k].k) ok++;
        const q = ok / toks.length - d / win * 0.25;
        if (ok / toks.length >= 0.6 && (!best || q > best.q)) best = { at: s, ok: ok, q: q };
    }
    return best;
}
// на сколько чужой текст сдвинут от нашего; null — это другая песня или запись
function shiftOf(lines, T, flat) {
    const good = ds => {
        if (ds.length < 3) return null;
        ds.sort((a, b) => a - b);
        const off = ds[Math.floor(ds.length / 2)];
        return ds.filter(d => Math.abs(d - off) < 1.5).length >= ds.length * 0.6 ? off : null;
    };
    const near = [], once = [];
    let want = 0;
    for (let i = 0; i < lines.length; i++) {
        if (T[i].length < 2) continue;
        want++;
        const f = find(T[i], flat, lines[i].t, 15);
        if (f) near.push(flat[f.at].t0 - lines[i].t);
    }
    const off = near.length >= want * 0.4 ? good(near) : null;
    if (off !== null) return off;
    // у клипа бывает длинное вступление: сверяем только строки, которые в песне звучат один раз
    for (let i = 0; i < lines.length; i++) {
        if (T[i].length < 3) continue;
        let at = -1, many = false;
        for (let s = 0; s + T[i].length <= flat.length && !many; s++)
            if (T[i].every((k, j) => flat[s + j].k === k.k)) { many = at >= 0; at = s; }
        if (at >= 0 && !many) once.push(flat[at].t0 - lines[i].t);
    }
    return good(once);
}
// переносит время слов в наши строки: { lines, n: сколько строк со словами, off: сдвиг }. keep — держать начало строк по-нашему
function merge(lines, other, keep) {
    const flat = [];
    for (const y of other) for (const k of tokens(y.s)) flat.push({ k: k.k, t0: timeAt(y.marks, k.c0 + 0.001), t1: timeAt(y.marks, k.c1) });
    const T = lines.map(l => tokens(l.s)), off = shiftOf(lines, T, flat);
    if (off === null) return null;
    const shift = keep ? off : 0;
    let n = 0, last = -1;
    const out = lines.map((l, i) => {
        const f = T[i].length ? find(T[i], flat, l.t + off, 3) : null;
        if (!f) return { t: l.t + off - shift, s: l.s };
        const marks = [];
        T[i].forEach((k, j) => {
            const w = flat[f.at + j];
            if (w && w.k === k.k) marks.push({ t: w.t0 - shift, c: k.c0 }, { t: w.t1 - shift, c: k.c1 });
        });
        n++;
        return { t: marks[0].c === 0 ? marks[0].t : Math.min(l.t + off - shift, marks[0].t), s: l.s, marks: marks };
    });
    for (const l of out) { if (l.t < last) l.t = last; last = l.t; }       // порядок строк не ломаем
    return { lines: out, n: n, off: off };
}
// лучший из вариантов [{ src, dur, lines }]; len — длина трека, own — длина записи, от которой наш текст
function best(lines, variants, len, own) {
    const rs = [];
    for (const v of variants) { const r = merge(lines, v.lines, false); if (r) rs.push({ v: v, r: r }); }
    if (!rs.length) return null;
    rs.sort((a, b) => b.r.n - a.r.n);
    const top = rs[0], off = Math.abs(top.r.off);
    // начало строк расходится: верим им, если другой источник говорит то же, иначе — записи, что ближе по длине
    const agree = rs.some(x => x.v.src !== top.v.src && Math.abs(x.r.off - top.r.off) < 0.5);
    const keep = off > 3 || off > 0.8 && !agree && Math.abs(own - len) <= Math.abs(top.v.dur - len);
    const r = keep ? merge(lines, top.v.lines, true) : top.r;
    return { lines: r.lines, n: r.n, off: r.off, src: top.v.src, keep: keep };
}
