// Фон меню погоды по текущей погоде (код WMO из Open-Meteo), упорядоченный дизеринг (Байер 4x4):
// всё рисуется точками 2x2 px на сетке, яркость — густотой точек (как в 1-битной графике).
// ясно — солнце (днём) / луна, звёзды и падающие звёзды (ночью); облачно — объёмные облака;
// туман — плывущие полосы; морось/дождь — пунктирные струи со всплесками; снег; гроза — молния и вспышка.
// Тусклее строк меню, к низу гаснет; тикает только пока меню погоды открыто.
import QtQuick

Canvas {
    id: fx
    property int code: 0
    property bool day: true
    property real wind: 0            // км/ч: наклон дождя и скорость облаков
    property color fg: "white"
    property bool running: false
    property string font: "Terminus (TTF)"   // не используется: всё точками; оставлено для совместимости
    property string snapPath: ""     // проверка: сохранить текущий кадр в файл
    onSnapPathChanged: if (snapPath && visible) save(snapPath)
    property real gain: 1.55         // общая яркость (под строками меню, поверх тёмного фона)
    // при открытии меню фон не вспыхивает сразу, а проявляется уже после строк
    property real fade: 0
    NumberAnimation on fade { id: fadeIn; running: false; from: 0; to: 1; duration: 1600; easing.type: Easing.InOutQuad }
    Timer { id: fadeDelay; interval: 450; onTriggered: fadeIn.restart() }

    renderTarget: Canvas.FramebufferObject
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
    readonly property bool wet: kind === "drizzle" || kind === "rain" || kind === "storm" || kind === "snow"

    property var st: null
    property double last: 0

    onKindChanged: reset()
    onDayChanged: reset()
    onWidthChanged: reset()
    onHeightChanged: if (!st || Math.abs(st.h - height) > 40) reset()
    onRunningChanged: {
        last = 0;
        if (running) { fade = 0; fadeDelay.restart(); if (!st) reset(); }
        else { fadeIn.stop(); fadeDelay.stop(); fade = 0; }
        requestPaint();
    }

    // ---- дизеринг ----
    readonly property var bayer: [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    function th(x, y) { return (bayer[((y >> 1) & 3) * 4 + ((x >> 1) & 3)] + 0.5) / 16; }
    function snap(v) { return Math.round(v / 2) * 2; }
    // спрайт: точки [dx, dy, ...] в рамке w x h, где яркость L(dx, dy) выше порога Байера
    function dither(w, h, L) {
        const out = [];
        for (let y = 0; y < h; y += 2)
            for (let x = 0; x < w; x += 2)
                if (L(x, y) > th(x, y)) out.push(x, y);
        return out;
    }
    function draw(ctx, pts, ox, oy) {
        ox = snap(ox); oy = snap(oy);
        for (let i = 0; i < pts.length; i += 2) ctx.fillRect(ox + pts[i], oy + pts[i + 1], 2, 2);
    }

    function rnd(a, b) { return a + Math.random() * (b - a); }

    // ---- небесные тела (в кэше: считаются один раз) ----
    property var cache: ({})
    // солнце: шар со светом сверху-слева и сияние с 8 неподвижными лучами; lvl 0..7 — «дыхание» сияния
    function sunSprite(lvl) {
        const key = "sun" + lvl;
        if (cache[key]) return cache[key];
        const R = 32, E = Math.round(R * 2.5), c = E;
        const breath = lvl / 7;
        const pts = dither(2 * E, 2 * E, (x, y) => {
            const dx = x - c, dy = y - c, d = Math.sqrt(dx * dx + dy * dy) / R;
            if (d <= 1) {
                const hx = (dx + R * 0.4) / R, hy = (dy + R * 0.4) / R;
                const L = 1.15 - 0.55 * (hx * hx + hy * hy);
                return d > 0.93 ? Math.min(L, 0.55) : L;
            }
            const ray = Math.pow(Math.abs(Math.cos(Math.atan2(dy, dx) * 4)), 10);
            return (0.36 + 0.07 * breath) * Math.exp(-(d - 1) * 2.1) * (0.45 + 1.7 * ray);
        });
        cache[key] = { pts: pts, c: c };
        return cache[key];
    }
    // луна: освещённый справа серп, тень с едва заметным «пепельным светом», кратеры, ореол
    function moonSprite() {
        if (cache.moon) return cache.moon;
        const R = 22, E = Math.round(R * 2.2), c = E;
        const craters = [[0.45, -0.25, 0.18], [0.62, 0.3, 0.13], [0.25, 0.5, 0.1], [0.75, -0.05, 0.08]];
        const pts = dither(2 * E, 2 * E, (x, y) => {
            const dx = x - c, dy = y - c, d = Math.sqrt(dx * dx + dy * dy) / R;
            if (d > 1) return 0.2 * Math.exp(-(d - 1) * 3.2);                 // ореол
            const sx = dx + R * 0.55, sy = dy + R * 0.12;                      // диск тени, сдвинутый влево
            const inShadow = Math.sqrt(sx * sx + sy * sy) / R < 1;
            const hx = (dx - R * 0.45) / R, hy = (dy + R * 0.3) / R;
            let L = 1.1 - 0.5 * (hx * hx + hy * hy);
            for (const [cxr, cyr, rr] of craters) {
                const qx = dx / R - cxr, qy = dy / R - cyr;
                if (qx * qx + qy * qy < rr * rr) L *= 0.55;
            }
            return inShadow ? 0.07 : L;
        });
        cache.moon = { pts: pts, c: c };
        return cache.moon;
    }
    // облако: объединение кругов; сверху светлее, к низу темнее; у грозовых плоское тёмное дно
    function cloudSprite(dark) {
        const n = 4 + Math.floor(Math.random() * 3);
        const W = Math.round(rnd(90, 140)), H = Math.round(rnd(38, 52));
        const circ = [];
        for (let i = 0; i < n; i++) {
            const r = rnd(H * 0.35, H * 0.55);
            circ.push([rnd(r, W - r), rnd(H * 0.35, H - r * 0.8), r]);
        }
        const base = H * 0.86;
        const pts = dither(W, H, (x, y) => {
            if (y > base) return 0;
            let m = 0;
            for (const [cx, cy, r] of circ) {
                const d = Math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) / r;
                if (d < 1) m = Math.max(m, 1 - d);
            }
            if (m <= 0) return 0;
            let L = (dark ? 0.42 : 0.72) * (1 - 0.6 * y / H);                 // свет сверху
            if (m < 0.12) L *= 0.55;                                           // мягкий край
            if (dark && y > base - 6) L *= 0.5;                                // тёмное дно
            return L;
        });
        return { pts: pts, w: W, h: H };
    }
    // полоса тумана: волнистая плотность по x, к краям по y тает; ширина — два экрана для прокрутки
    function fogSprite(w, hgt, ph) {
        const W = Math.ceil(w * 2 / 8) * 8;
        const pts = dither(W, hgt, (x, y) => {
            const v = 0.5 + 0.3 * Math.sin(x / 23 + ph) + 0.2 * Math.sin(x / 9.7 + ph * 2.3);
            const e = 1 - Math.abs(y - hgt / 2) / (hgt / 2);
            return 0.5 * v * Math.pow(Math.max(0, e), 1.4);
        });
        return { pts: pts, w: W / 2 };
    }
    // вспышка молнии: равномерная сетка точек по всему фону (уровень 1..4)
    function flashSprite(w, h, lvl) {
        const key = "flash" + w + "x" + h + ":" + lvl;
        if (cache[key]) return cache[key];
        const out = [];
        const L = lvl * 0.1;
        for (let y = 0; y < h; y += 4)
            for (let x = 0; x < w; x += 4)
                if (L > (bayer[((y >> 2) & 3) * 4 + ((x >> 2) & 3)] + 0.5) / 16) out.push(x, y);
        cache[key] = out;
        return out;
    }

    function reset() {
        const w = width, h = height;
        if (w < 10 || h < 10) { st = null; return; }
        const s = { w: w, h: h, t: 0, stars: [], clouds: [], drops: [], splash: [], flakes: [], fog: [], motes: [],
                    shoot: null, shootAt: rnd(3, 8), flash: 0, bolt: null, boltAt: rnd(1.5, 4) };
        const k = kind;
        if (!day && (k === "clear" || k === "partly"))
            for (let i = 0; i < Math.round(w * h / 2400); i++)
                s.stars.push({ x: snap(rnd(0, w)), y: snap(rnd(0, h * 0.8)), big: Math.random() < 0.18,
                               ph: rnd(0, 6.28), sp: rnd(0.6, 2.2), a: rnd(0.25, 0.6) });
        const nClouds = k === "partly" ? 2 : k === "cloudy" ? 3 : wet ? 3 : 0;
        for (let i = 0; i < nClouds; i++) s.clouds.push(newCloud(rnd(-60, w - 40), i, nClouds));
        const nDrops = k === "drizzle" ? 22 : k === "rain" ? (heavy ? 60 : 40) : k === "storm" ? 65 : 0;
        for (let i = 0; i < nDrops; i++) s.drops.push(newDrop(rnd(0, h)));
        const nFlakes = k === "snow" ? (heavy ? 55 : 34) : 0;
        for (let i = 0; i < nFlakes; i++) s.flakes.push(newFlake(rnd(0, h)));
        if (k === "fog")
            for (let i = 0; i < 5; i++) {
                const f = fogSprite(w, Math.round(rnd(18, 28)), rnd(0, 6.28));
                s.fog.push({ y: h * (0.08 + i * 0.17), x: rnd(-f.w, 0), sp: rnd(5, 12) * (i % 2 ? 1 : -1), spr: f });
            }
        if (day && (k === "clear" || k === "partly"))
            for (let i = 0; i < 12; i++)
                s.motes.push({ x: rnd(0, w), y: rnd(0, h), v: rnd(4, 10), ph: rnd(0, 6.28), sp: rnd(0.5, 1.2), a: rnd(0.15, 0.3) });
        st = s;
        requestPaint();
    }
    function newCloud(x, i, n) {
        const spr = cloudSprite(kind === "storm" || kind === "rain");
        return { x: x, y: 2 + (i / Math.max(1, n)) * Math.min(80, height * 0.25) + rnd(-2, 6),
                 spr: spr, sp: rnd(4, 9) + wind * 0.25 };
    }
    function newDrop(y) {
        const dz = kind === "drizzle";
        return { x: rnd(-20, width + 20), y: y, v: dz ? rnd(110, 160) : rnd(320, 460),
                 n: dz ? 2 : (Math.random() < 0.4 ? 5 : 4), a: rnd(0.22, 0.38) };
    }
    function newFlake(y) {
        const r = Math.random();
        return { x: rnd(0, width), y: y, v: rnd(16, 42), ph: rnd(0, 6.28), sw: rnd(6, 16),
                 shape: r < 0.5 ? 0 : r < 0.8 ? 1 : 2, a: rnd(0.25, 0.55) };
    }

    // кадр: ~30 к/с, пока меню погоды открыто
    Timer {
        interval: 33; repeat: true
        running: fx.running && fx.visible && !!fx.st
        onTriggered: fx.step()
    }
    function step() {
        const now = Date.now();
        const dt = last ? Math.min(0.1, (now - last) / 1000) : 0.033;
        last = now;
        const s = st; if (!s) return;
        s.t += dt;
        const w = s.w, h = s.h;
        const drift = Math.min(60, wind * 2);
        for (const c of s.clouds) {
            c.x += c.sp * dt;
            if (c.x > w + 10) { const nc = newCloud(0, Math.random() * 3, 3); nc.x = -nc.spr.w - 10; Object.assign(c, nc); }
        }
        for (const d of s.drops) {
            d.y += d.v * dt; d.x += drift * dt;
            if (d.y > h - 4) {
                if (kind !== "drizzle" && Math.random() < 0.5) s.splash.push({ x: d.x, y: h - 6, t: 0 });
                Object.assign(d, newDrop(rnd(-30, -4)));
            }
        }
        s.splash = s.splash.filter(p => (p.t += dt) < 0.2);
        for (const f of s.flakes) { f.y += f.v * dt; f.ph += dt * 1.6; if (f.y > h) Object.assign(f, newFlake(-6)); }
        for (const m of s.motes) { m.y -= m.v * dt; if (m.y < -6) { m.y = h + 4; m.x = rnd(0, w); } }
        for (const b of s.fog) { b.x += b.sp * dt; if (b.x > 0) b.x -= b.spr.w; if (b.x < -b.spr.w) b.x += b.spr.w; }
        if (s.stars.length) {
            s.shootAt -= dt;
            if (!s.shoot && s.shootAt <= 0) s.shoot = { x: rnd(w * 0.3, w * 0.9), y: rnd(4, h * 0.3), t: 0 };
            if (s.shoot && (s.shoot.t += dt) > 0.9) { s.shoot = null; s.shootAt = rnd(5, 12); }
        }
        if (kind === "storm") {
            s.boltAt -= dt;
            if (s.boltAt <= 0) {
                s.flash = 1;
                s.bolt = { path: makeBolt(), t: 0 };
                s.boltAt = Math.random() < 0.3 ? 0.18 : rnd(2.5, 7);
            }
            s.flash = Math.max(0, s.flash - dt * 4.5);
            if (s.bolt && (s.bolt.t += dt) > 0.3) s.bolt = null;
        }
        requestPaint();
    }
    // молния: ломаная из точек с ответвлением; ореол вокруг — редкие точки
    function makeBolt() {
        const core = [], glow = [];
        const seg = (x0, y0, x1, y1) => {
            const n = Math.max(1, Math.round(Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) / 2));
            for (let i = 0; i <= n; i++) {
                const x = snap(x0 + (x1 - x0) * i / n), y = snap(y0 + (y1 - y0) * i / n);
                core.push(x, y);
                for (const o of [-4, -2, 2, 4]) if (th(x + o, y) < 0.35 / Math.abs(o / 2)) glow.push(x + o, y);
            }
        };
        let x = rnd(width * 0.2, width * 0.8), y = 4;
        const end = height * rnd(0.5, 0.8);
        let branched = false;
        while (y < end) {
            const nx = x + rnd(-14, 14), ny = y + rnd(10, 18);
            seg(x, y, nx, ny);
            if (!branched && y > end * 0.3 && Math.random() < 0.35) {
                branched = true;
                let bx = nx, by = ny;
                for (let k = 0; k < 3; k++) { const ex = bx + rnd(6, 16) * (Math.random() < 0.5 ? -1 : 1), ey = by + rnd(8, 14); seg(bx, by, ex, ey); bx = ex; by = ey; }
            }
            x = nx; y = ny;
        }
        return { core: core, glow: glow };
    }

    function rgba(a) { return "rgba(" + Math.round(fg.r * 255) + "," + Math.round(fg.g * 255) + "," + Math.round(fg.b * 255) + "," + Math.min(0.8, a * gain * fade).toFixed(3) + ")"; }
    function dot(ctx, x, y) { ctx.fillRect(snap(x), snap(y), 2, 2); }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const s = st;
        if (!s) return;
        const w = s.w, h = s.h, t = s.t;

        // вспышка: весь фон на миг покрывается сеткой точек
        if (s.flash > 0.05) {
            ctx.fillStyle = rgba(0.22);
            const pts = flashSprite(w, h, Math.max(1, Math.round(s.flash * 4)));
            for (let i = 0; i < pts.length; i += 2) ctx.fillRect(pts[i], pts[i + 1], 2, 2);
        }

        // солнце и пылинки в тёплом воздухе
        if (day && (kind === "clear" || kind === "partly")) {
            const sun = sunSprite(Math.round((0.5 + 0.5 * Math.sin(t * 0.9)) * 7));
            ctx.fillStyle = rgba(0.19);
            draw(ctx, sun.pts, w - 78 - sun.c, 72 - sun.c);
            for (const m of s.motes) {
                ctx.fillStyle = rgba(m.a * (0.5 + 0.5 * Math.sin(t * m.sp + m.ph)));
                dot(ctx, m.x + Math.sin(t * 0.4 + m.ph) * 6, m.y);
            }
        }

        // звёзды: точки, яркие — крестиком, который «гаснет» до точки при мерцании
        for (const z of s.stars) {
            const tw = 0.5 + 0.5 * Math.sin(t * z.sp + z.ph);
            ctx.fillStyle = rgba(z.a * (0.4 + 0.6 * tw));
            ctx.fillRect(z.x, z.y, 2, 2);
            if (z.big && tw > 0.45) {
                ctx.fillStyle = rgba(z.a * 0.55 * tw);
                ctx.fillRect(z.x - 2, z.y, 2, 2); ctx.fillRect(z.x + 2, z.y, 2, 2);
                ctx.fillRect(z.x, z.y - 2, 2, 2); ctx.fillRect(z.x, z.y + 2, 2, 2);
            }
        }
        // падающая звезда: голова и пунктирный хвост, тает
        if (s.shoot) {
            const k = s.shoot.t / 0.9, hx = s.shoot.x - k * 150, hy = s.shoot.y + k * 66;
            for (let i = 0; i < 14; i++) {
                if (i > 2 && th(i * 2, i) > 1 - i / 14) continue;
                ctx.fillStyle = rgba(0.55 * (1 - i / 14) * (1 - k));
                dot(ctx, hx + i * 4.5, hy - i * 2);
            }
        }
        // луна
        if (!day && (kind === "clear" || kind === "partly" || kind === "cloudy")) {
            const m = moonSprite();
            ctx.fillStyle = rgba(0.21);
            draw(ctx, m.pts, w - 64 - m.c, 50 - m.c);
        }

        // облака
        ctx.fillStyle = rgba(kind === "storm" ? 0.22 : 0.17);
        for (const c of s.clouds) draw(ctx, c.spr.pts, c.x, c.y);

        // туман
        ctx.fillStyle = rgba(0.17);
        for (const b of s.fog) draw(ctx, b.spr.pts, b.x, b.y);

        // дождь: пунктирные струйки (через клетку), наклон по ветру; всплески — «корона» из точек
        const slant = Math.min(1.5, wind / 12);
        for (const d of s.drops) {
            ctx.fillStyle = rgba(d.a);
            for (let i = 0; i < d.n; i++) dot(ctx, d.x - i * 4 * slant * 0.5, d.y - i * 4);
        }
        for (const p of s.splash) {
            const k = p.t / 0.2, r = 2 + k * 6;
            ctx.fillStyle = rgba(0.32 * (1 - k));
            dot(ctx, p.x - r, p.y - k * 4); dot(ctx, p.x + r, p.y - k * 4);
            if (k < 0.5) dot(ctx, p.x, p.y - 2);
        }

        // снег: точка, крестик или «x»
        for (const f of s.flakes) {
            const x = f.x + Math.sin(f.ph) * f.sw, y = f.y;
            ctx.fillStyle = rgba(f.a);
            dot(ctx, x, y);
            if (f.shape === 1) { dot(ctx, x - 2, y); dot(ctx, x + 2, y); dot(ctx, x, y - 2); dot(ctx, x, y + 2); }
            else if (f.shape === 2) { dot(ctx, x - 2, y - 2); dot(ctx, x + 2, y - 2); dot(ctx, x - 2, y + 2); dot(ctx, x + 2, y + 2); }
        }

        // молния
        if (s.bolt) {
            const k = 1 - s.bolt.t / 0.3;
            ctx.fillStyle = rgba(0.38 * k);
            const g = s.bolt.path.glow;
            for (let i = 0; i < g.length; i += 2) ctx.fillRect(g[i], g[i + 1], 2, 2);
            ctx.fillStyle = rgba(0.8 * k);
            const c = s.bolt.path.core;
            for (let i = 0; i < c.length; i += 2) ctx.fillRect(c[i], c[i + 1], 2, 2);
        }

        // маска: сверху эффект целиком, к низу почти исчезает
        ctx.globalCompositeOperation = "destination-out";
        const gr = ctx.createLinearGradient(0, 0, 0, h);
        gr.addColorStop(0, "rgba(0,0,0,0)");
        gr.addColorStop(0.35, "rgba(0,0,0,0.05)");
        gr.addColorStop(1, "rgba(0,0,0,0.55)");
        ctx.fillStyle = gr;
        ctx.fillRect(0, 0, w, h);
        ctx.globalCompositeOperation = "source-over";
    }
}
