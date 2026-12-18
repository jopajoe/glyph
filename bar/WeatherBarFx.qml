// Погода прямо в баре: мини-анимация под значком и температурой, тем же дизерингом (точки 1 px, Байер 4x4).
// ясно днём — сияние вокруг значка; ночью — звёзды и ореол луны; облачно — проплывающее облачко;
// дождь/морось/снег — сыплется сквозь бар; туман — полоса; гроза — дождь, вспышка сеткой и молния.
// Тусклая, по краям гаснет; 20 к/с для осадков, 8 к/с для медленных сцен.
import QtQuick

Canvas {
    id: fx
    property int code: 0
    property bool day: true
    property real wind: 0
    property color fg: "white"
    property bool running: true
    property real glyphX: 18          // центр значка погоды по x внутри холста
    property real gain: 0.7

    renderTarget: Canvas.Image   // маленький холст; Image не растягивает старый кадр при смене ширины
    renderStrategy: Canvas.Cooperative

    readonly property string kind: {
        const c = code;
        if (c === 0 || c === 1) return "clear";
        if (c === 2) return "partly";
        if (c === 3) return "cloudy";
        if (c === 45 || c === 48) return "fog";
        if (c >= 51 && c <= 57) return "drizzle";
        if ((c >= 61 && c <= 67) || (c >= 80 && c <= 82)) return "rain";
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "snow";
        if (c >= 95) return "storm";
        return "clear";
    }
    readonly property bool heavy: code === 65 || code === 67 || code === 82 || code === 75 || code === 86 || code >= 96

    property var st: null
    property double last: 0
    onKindChanged: reset()
    onDayChanged: reset()
    // ширина меняется вместе с соседними надписями (температура, дата, раскладка) — частицы остаются на месте,
    // только добираются/убираются по краю; полный сброс — лишь при смене погоды и высоты
    onWidthChanged: adapt()
    onHeightChanged: reset()
    Component.onCompleted: reset()

    readonly property var bayer: [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    // точки по 1 px: мельче, гуще и резче, чем 2x2 в меню
    function th(x, y) { return (bayer[(y & 3) * 4 + (x & 3)] + 0.5) / 16; }
    function snap(v) { return Math.round(v); }
    function rnd(a, b) { return a + Math.random() * (b - a); }
    function dither(w, h, L) {
        const out = [];
        for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (L(x, y) > th(x, y)) out.push(x, y);
        return out;
    }
    function rgba(a) { return "rgba(" + Math.round(fg.r * 255) + "," + Math.round(fg.g * 255) + "," + Math.round(fg.b * 255) + "," + Math.min(0.8, a * gain).toFixed(3) + ")"; }

    // сияние вокруг значка: солнце — с 8 лучами, луна — мягкий ореол; lvl 0..5 — «дыхание»
    property var cache: ({})
    function glow(lvl, sun) {
        const key = (sun ? "s" : "m") + lvl + ":" + Math.round(width) + ":" + Math.round(height) + ":" + Math.round(glyphX);
        if (cache[key]) return cache[key];
        const cx = glyphX, cy = height / 2, b = lvl / 5;
        const pts = dither(Math.ceil(width), Math.ceil(height), (x, y) => {
            const dx = x - cx, dy = y - cy, d = Math.sqrt(dx * dx + dy * dy);
            if (d < 8) return 0;                                    // сам значок не трогаем
            if (sun) {
                const ray = Math.pow(Math.abs(Math.cos(Math.atan2(dy, dx) * 4)), 8);
                return (0.3 + 0.07 * b) * Math.exp(-(d - 8) / 3.8) * (0.45 + 1.4 * ray);
            }
            return (0.2 + 0.05 * b) * Math.exp(-(d - 8) / 3.2);
        });
        cache[key] = pts;
        return pts;
    }
    function cloudSprite() {
        const W = Math.round(rnd(20, 28)), H = 10, circ = [];
        for (let i = 0; i < 3; i++) { const r = rnd(3.5, 5); circ.push([rnd(r, W - r), rnd(4, 7), r]); }
        return { w: W, pts: dither(W, H, (x, y) => {
            if (y > 8) return 0;
            let m = 0;
            for (const [cx, cy, r] of circ) { const d = Math.hypot(x - cx, y - cy) / r; if (d < 1) m = Math.max(m, 1 - d); }
            if (m <= 0) return 0;
            return (kind === "storm" || kind === "rain" ? 0.42 : 0.62) * (1 - 0.5 * y / H) * (m < 0.15 ? 0.55 : 1);
        }) };
    }

    function counts(w) {
        const k = kind, per = w / 100;
        return {
            stars: !day && (k === "clear" || k === "partly") ? Math.round(w / 7) : 0,
            drops: Math.round((k === "drizzle" ? 7 : k === "rain" ? (heavy ? 18 : 12) : k === "storm" ? 18 : 0) * per),
            flakes: Math.round((k === "snow" ? (heavy ? 16 : 11) : 0) * per)
        };
    }
    function newStar(w, h) { return { x: snap(rnd(0, w)), y: snap(rnd(2, h - 3)), big: Math.random() < 0.25, ph: rnd(0, 6.28), sp: rnd(0.8, 2.4), a: rnd(0.35, 0.75) }; }
    function newDrop(w, h) { const k = kind; return { x: rnd(0, w), y: rnd(0, h), v: k === "drizzle" ? rnd(25, 40) : rnd(60, 90), n: k === "drizzle" ? 2 : 4, a: rnd(0.45, 0.75) }; }
    function newFlake(w, h) { return { x: rnd(0, w), y: rnd(0, h), v: rnd(6, 12), ph: rnd(0, 6.28), big: Math.random() < 0.35, a: rnd(0.45, 0.8) }; }
    function fit(list, n, make, w, h) {
        const kept = list.filter(o => o.x < w);                    // за новым правым краем — убираем
        while (kept.length > n) kept.splice(Math.floor(Math.random() * kept.length), 1);
        while (kept.length < n) kept.push(make(w, h));
        return kept;
    }
    function adapt() {
        const w = width, h = height, s = st;
        if (!s || w < 10 || h < 10) { reset(); return; }
        const c = counts(w);
        s.stars = fit(s.stars, c.stars, newStar, w, h);
        s.drops = fit(s.drops, c.drops, newDrop, w, h);
        s.flakes = fit(s.flakes, c.flakes, newFlake, w, h);
        requestPaint();
    }

    function reset() {
        const w = width, h = height;
        if (w < 10 || h < 10) { st = null; return; }
        const s = { t: 0, stars: [], clouds: [], drops: [], flakes: [], fog: [], flash: 0, bolt: null, boltAt: rnd(2, 5) };
        const k = kind;
        if (!day && (k === "clear" || k === "partly"))
            for (let i = 0; i < Math.round(w / 7); i++)
                s.stars.push({ x: snap(rnd(0, w)), y: snap(rnd(2, h - 3)), big: Math.random() < 0.25, ph: rnd(0, 6.28), sp: rnd(0.8, 2.4), a: rnd(0.35, 0.75) });
        const per = w / 100;
        const nc = Math.round((k === "partly" ? 1 : (k === "cloudy" || k === "rain" || k === "storm" || k === "drizzle" || k === "snow") ? 1.6 : 0) * per);
        for (let i = 0; i < nc; i++) { const c = cloudSprite(); s.clouds.push({ x: rnd(-c.w, w), y: snap(rnd(-3, 3)), sp: rnd(2.5, 5) + wind * 0.1, spr: c }); }
        const nd = Math.round((k === "drizzle" ? 7 : k === "rain" ? (heavy ? 18 : 12) : k === "storm" ? 18 : 0) * per);
        for (let i = 0; i < nd; i++) s.drops.push({ x: rnd(0, w), y: rnd(0, h), v: k === "drizzle" ? rnd(25, 40) : rnd(60, 90), n: k === "drizzle" ? 2 : 4, a: rnd(0.45, 0.75) });
        const nf = Math.round((k === "snow" ? (heavy ? 16 : 11) : 0) * per);
        for (let i = 0; i < nf; i++) s.flakes.push({ x: rnd(0, w), y: rnd(0, h), v: rnd(6, 12), ph: rnd(0, 6.28), big: Math.random() < 0.35, a: rnd(0.45, 0.8) });
        if (k === "fog")
            for (let i = 0; i < 2; i++) {
                const W = Math.ceil(w * 2 / 8) * 8, ph = rnd(0, 6.28), H = 8;
                s.fog.push({ y: snap(h * (0.3 + i * 0.35) - 4), x: rnd(-W / 2, 0), sp: rnd(3, 6) * (i ? 1 : -1), w: W / 2,
                             pts: dither(W, H, (x, y) => 0.5 * (0.55 + 0.45 * Math.sin(x / 11 + ph)) * (1 - Math.abs(y - H / 2) / (H / 2))) });
            }
        st = s;
        requestPaint();
    }

    // медленные сцены (ясно, облака, туман) — 8 кадров/с: глазу хватает, CPU втрое меньше;
    // дождь, снег и гроза — 20
    readonly property bool fast: kind === "rain" || kind === "drizzle" || kind === "snow" || kind === "storm"
    Timer {
        interval: fx.fast ? 50 : 125; repeat: true
        running: fx.running && fx.visible && !!fx.st
        onTriggered: fx.step()
    }
    function step() {
        const now = Date.now();
        const dt = last ? Math.min(0.15, (now - last) / 1000) : 0.05;
        last = now;
        const s = st; if (!s) return;
        s.t += dt;
        const w = width, h = height;
        for (const c of s.clouds) { c.x += c.sp * dt; if (c.x > w + 4) { c.spr = cloudSprite(); c.x = -c.spr.w - 4; } }
        for (const d of s.drops) { d.y += d.v * dt; d.x += Math.min(20, wind) * dt * 0.5; if (d.y > h) { d.y = rnd(-6, -2); d.x = rnd(0, w); } }
        for (const f of s.flakes) { f.y += f.v * dt; f.ph += dt * 1.5; if (f.y > h) { f.y = -2; f.x = rnd(0, w); } }
        for (const b of s.fog) { b.x += b.sp * dt; if (b.x > 0) b.x -= b.w; if (b.x < -b.w) b.x += b.w; }
        if (kind === "storm") {
            s.boltAt -= dt;
            if (s.boltAt <= 0) {
                s.flash = 1;
                const pts = []; let x = rnd(w * 0.3, w * 0.9);
                for (let y = 0; y < h; y++) { x += rnd(-1.3, 1.3); pts.push(snap(x), y); }
                s.bolt = { pts: pts, t: 0 };
                s.boltAt = Math.random() < 0.3 ? 0.2 : rnd(3, 8);
            }
            s.flash = Math.max(0, s.flash - dt * 4);
            if (s.bolt && (s.bolt.t += dt) > 0.3) s.bolt = null;
        }
        requestPaint();
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const s = st;
        if (!s) return;
        const w = width, h = height, t = s.t;
        const put = (pts, ox, oy) => { ox = snap(ox); oy = snap(oy); for (let i = 0; i < pts.length; i += 2) ctx.fillRect(ox + pts[i], oy + pts[i + 1], 1, 1); };

        if (s.flash > 0.05) {                                   // вспышка: сетка точек по всему холсту
            ctx.fillStyle = rgba(0.3 * s.flash);
            for (let y = 0; y < h; y += 2) for (let x = 0; x < w; x += 2)
                if (s.flash * 0.45 > (bayer[((y >> 1) & 3) * 4 + ((x >> 1) & 3)] + 0.5) / 16) ctx.fillRect(x, y, 1, 1);
        }
        if (kind === "clear" || kind === "partly") {
            const b = Math.round((0.5 + 0.5 * Math.sin(t * 0.9)) * 5);
            ctx.fillStyle = rgba(day ? 0.5 : 0.42);
            put(glow(b, day), 0, 0);
        }
        for (const z of s.stars) {
            const tw = 0.5 + 0.5 * Math.sin(t * z.sp + z.ph);
            ctx.fillStyle = rgba(z.a * (0.4 + 0.6 * tw));
            ctx.fillRect(z.x, z.y, 1, 1);
            if (z.big && tw > 0.5) { ctx.fillRect(z.x - 1, z.y, 1, 1); ctx.fillRect(z.x + 1, z.y, 1, 1); ctx.fillRect(z.x, z.y - 1, 1, 1); ctx.fillRect(z.x, z.y + 1, 1, 1); }
        }
        ctx.fillStyle = rgba(0.42);
        for (const c of s.clouds) put(c.spr.pts, c.x, c.y + 9);
        ctx.fillStyle = rgba(0.4);
        for (const b of s.fog) put(b.pts, b.x, b.y);
        for (const d of s.drops) { for (let i = 0; i < d.n; i++) { ctx.fillStyle = rgba(d.a * (1 - i / (d.n + 1))); ctx.fillRect(snap(d.x - i * 0.3 * Math.min(1, wind / 12)), snap(d.y) - i, 1, 1); } }
        for (const f of s.flakes) { ctx.fillStyle = rgba(f.a); const fx2 = snap(f.x + Math.sin(f.ph) * 3), fy = snap(f.y); ctx.fillRect(fx2, fy, 1, 1);
            if (f.big) { ctx.fillRect(fx2 - 1, fy, 1, 1); ctx.fillRect(fx2 + 1, fy, 1, 1); ctx.fillRect(fx2, fy - 1, 1, 1); ctx.fillRect(fx2, fy + 1, 1, 1); } }
        if (s.bolt) {
            ctx.fillStyle = rgba(0.9 * (1 - s.bolt.t / 0.3));
            for (let i = 0; i < s.bolt.pts.length; i += 2) ctx.fillRect(s.bolt.pts[i], s.bolt.pts[i + 1], 1, 1);
        }

        // края по горизонтали гаснут
        ctx.globalCompositeOperation = "destination-out";
        const g = ctx.createLinearGradient(0, 0, w, 0);
        g.addColorStop(0, "rgba(0,0,0,1)");
        g.addColorStop(0.12, "rgba(0,0,0,0)");
        g.addColorStop(0.88, "rgba(0,0,0,0)");
        g.addColorStop(1, "rgba(0,0,0,1)");
        ctx.fillStyle = g;
        ctx.fillRect(0, 0, w, h);
        ctx.globalCompositeOperation = "source-over";
    }
}
