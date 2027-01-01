#version 440
// Вода в окне памяти (bar/PicRam.qml): уровень — занятая память, редкие точки выше — кэш
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o tank.frag.qsb tank.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;      // размер, px
    vec4 ink;       // цвет точек
    float gain;     // яркость всей картинки
    float neg;      // 1 — светлая тема
    float used;     // 0..1
    float cache;    // занято вместе с кэшем, 0..1
    vec4 hole0;     // места под текст (x, y, w, h в px)
    vec4 hole1;
};

float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) {
    vec2 q = mod(c, 8.0);
    return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0;
}
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w; }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0), wh = floor(size / 2.0);
    float x = c.x + 0.5, y = c.y + 0.5, w = wh.x, h = wh.y, g = 0.0;
    float wv = 1.5 * sin(x * 0.07 + time * 1.1) + 0.9 * sin(x * 0.17 - time * 1.7), wc = 1.2 * sin(x * 0.05 - time * 0.6 + 2.0);
    float su = h * (1.0 - used) + wv, sc = h * (1.0 - cache) + wc;
    if (y > sc) { g = 0.10 + 0.05 * step(0.6, vn(vec2(x * 0.1, y * 0.2 + time * 0.2))); if (y < sc + 1.0) g = 0.45; }
    if (y > su) {
        float d = (y - su) / max(h - su, 1.0), ca = vn(vec2(x * 0.09 + time * 0.35, y * 0.28)) + vn(vec2(x * 0.11 - time * 0.3, y * 0.31 + 5.0));
        g = 0.66 - 0.34 * d + 0.55 * smoothstep(0.10, 0.0, abs(ca - 1.0)) * (1.0 - d);
        if (y < su + 1.2) g = 1.0;
        // пузыри
        vec2 q = vec2(x, y + time * 9.0), id = floor(q / 17.0), f = q - id * 17.0; float r = h2(id + 4.0);
        vec2 o = vec2(4.0 + 9.0 * h1(r * 77.0) + sin(time * 2.0 + r * 30.0), 4.0 + 9.0 * h1(r * 131.0)); float b = length(f - o), R = 1.5 + 1.8 * h1(r * 19.0);
        if (r < 0.34 && y - su > 5.0) { if (b < R) g = 0.0; else if (b < R + 1.0) g = 1.0; }
    }
    float mk = mod(c.y - h, h / 4.0);
    if (c.x > w - 7.0 && abs(y - h * floor(y / h * 4.0 + 0.5) / 4.0) < 0.6) g = y > su ? 0.0 : 0.6;     // деления по четверти
    if (inside(px, hole0) || inside(px, hole1)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
