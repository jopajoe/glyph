.pragma library
// Оттенок текста (Settings > Look > text): серые цвета текста -> тот же по роли цвет с оттенком.
// Считается в OKLCH: у жёлтого и синего одной светлоты и контраст с фоном одинаковый, в HSL — нет.

function lin(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }
function gam(v) { return v <= 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055; }

// {r,g,b} 0..1 -> { L, C, h }
function toOk(c) {
    const r = lin(c.r), g = lin(c.g), b = lin(c.b);
    const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    const L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
    const A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
    const B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
    return { L: L, C: Math.hypot(A, B), h: (Math.atan2(B, A) * 180 / Math.PI + 360) % 360 };
}
function raw(L, C, h) {
    const a = C * Math.cos(h * Math.PI / 180), b = C * Math.sin(h * Math.PI / 180);
    const l = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3);
    const m = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3);
    const s = Math.pow(L - 0.0894841775 * a - 1.2914855480 * b, 3);
    return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s];
}
// насыщенность, которой у этой светлоты нет в sRGB, убавляем, а не режем каналы: иначе уезжает оттенок
function fromOk(L, C, h) {
    const ok = v => v.every(x => x >= -0.0005 && x <= 1.0005);
    let v = raw(L, C, h);
    if (!ok(v)) {
        let lo = 0, hi = C;
        for (let i = 0; i < 12; i++) { const mid = (lo + hi) / 2; if (ok(raw(L, mid, h))) lo = mid; else hi = mid; }
        v = raw(L, lo, h);
    }
    return v.map(x => Math.max(0, Math.min(1, gam(Math.max(0, x)))));
}

function hueDist(a, b) { const d = Math.abs(a - b) % 360; return Math.min(d, 360 - d); }
function smooth(a, b, x) { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); }

// какой оттенок: mode — wallpaper (тон обоев) | contrast (непохожий на фон бара) | fixed (hue задан).
// bg — цвет фона бара (OKLCH) или null, main — главный цвет обоев или null, cols — [{ L, C, h, share }] палитра обоев.
// -> { on, h, C }; почти серые обои дают почти серый текст: выдумывать цвет, которого там нет, незачем
function spec(mode, strength, fixedHue, bg, main, cols) {
    const off = { on: false, h: 0, C: 0 };
    const full = 0.17 * Math.max(0, Math.min(1, strength));
    if (full <= 0) return off;
    if (mode === "fixed") return { on: true, h: fixedHue, C: full };
    const w = c => smooth(0.006, 0.035, c);
    const best = (list, score) => list.reduce((a, c) => !a || score(c) > score(a) ? c : a, null);
    const vivid = best(cols, c => c.C * Math.sqrt(0.05 + c.share));
    let pick = null;
    if (mode === "wallpaper") pick = main && main.C >= 0.02 ? main : vivid || main;
    else {
        const base = bg && bg.C >= 0.02 ? bg : main && main.C >= 0.02 ? main : null;
        if (!base) pick = vivid;                                    // фон серый — любой цвет обоев от него отличается
        else {
            // сначала настоящий цвет обоев, далёкий по оттенку от фона; нет такого — противоположный фону
            const far = cols.filter(c => c.C >= 0.03 && hueDist(c.h, base.h) >= 75);
            pick = best(far, c => c.C * Math.sqrt(0.05 + c.share) * (0.5 + hueDist(c.h, base.h) / 180))
                 || { h: (base.h + 180) % 360, C: base.C };
        }
    }
    if (!pick || w(pick.C) <= 0.02) return off;
    return { on: true, h: pick.h, C: full * w(pick.C) };
}

// как цвет выглядит на экране в тёмной (light = false) или светлой теме; c — серый, как он записан в QML
function visible(c, light, sp) {
    const t = Math.min(1, sp.C / 0.06);        // насколько тянуть светлоту: слабому оттенку — слабо
    if (!light) {
        const o = toOk(c);
        // у почти белого места для цвета нет — чуть темнее; приглушённый текст светлоту не теряет
        const L = o.L - t * 0.07 * Math.max(0, Math.min(1, (o.L - 0.6) / 0.32));
        return fromOk(L, sp.C * (o.L < 0.45 ? 0.6 : 1), sp.h);
    }
    // светлая тема — инверсия: белый -> чёрный. На чёрном оттенка не видно, поднимаем до тёмного цветного
    const v = Math.pow(1 - (Math.max(c.r, c.g, c.b) + Math.min(c.r, c.g, c.b)) / 2, 1.8);
    const L0 = toOk({ r: v, g: v, b: v }).L;
    const L = L0 + (Math.max(L0, 0.25 + L0 * 0.55) - L0) * t;
    return fromOk(L, sp.C * (L > 0.75 ? 0.5 : 1), sp.h);
}

// что рисовать в QML: в светлой теме шейдер окна вывернет светлоту L -> (1-L)^1.8, поэтому выворачиваем заранее
function source(c, light, sp) {
    const v = visible(c, light, sp);
    if (!light) return v;
    const mx = Math.max(...v), mn = Math.min(...v), l = (mx + mn) / 2, d = mx - mn;
    const s = d < 1e-6 ? 0 : d / Math.max(1e-6, 1 - Math.abs(2 * l - 1));
    let h = 0;
    if (d > 1e-6) h = mx === v[0] ? ((v[1] - v[2]) / d + 6) % 6 : mx === v[1] ? (v[2] - v[0]) / d + 2 : (v[0] - v[1]) / d + 4;
    const l2 = 1 - Math.pow(l, 1 / 1.8), a = s * Math.min(l2, 1 - l2);
    return [0, 8, 4].map(n => { const k = (n + h * 2) % 12; return Math.max(0, Math.min(1, l2 - a * Math.max(Math.min(k - 3, 9 - k, 1), -1))); });
}
