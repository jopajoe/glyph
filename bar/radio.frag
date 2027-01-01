#version 440
// Волны в окне сети и радар в окне bluetooth (bar/PicHero.qml)
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o radio.frag.qsb radio.frag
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
    float radar;    // 0 волны, 1 радар
    float act;      // сколько идёт трафика / 1 — идёт поиск, 0..1
    float n;        // подключённых устройств
    vec3 at;        // центр и размер, клетки; x — от правого края картинки шириной 170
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
    vec2 p = vec2(x - (w - 170.0), y) - at.xy; float d = length(p), R = at.z, a = atan(p.y, p.x);
    if (radar < 0.5) {
        float f = exp(-d / 62.0), k = 0.5 + 0.5 * cos((d - time * 9.0) * 0.44880);
        g = pow(k, 2.2 - 1.2 * act) * f * (0.75 + 0.55 * act) * smoothstep(40.0, 84.0, x - (w - 170.0));
        if (g < 0.06) g = 0.0;
        if (d < 8.0) g = 0.0; if (d < 4.6) g = 1.0;
    } else if (d < R + 1.0) {
        float sw = mod(a - time * 1.5, 6.28318) / 6.28318;
        g = 0.42 * pow(sw, 3.0) * step(0.02, act) + 0.03;
        float q = mod(d, R / 3.0); if (q < 0.9 || d > R - 0.2) g = max(g, 0.5); if (d > R - 0.4) g = 1.0;
        if (min(abs(p.x), abs(p.y)) < 0.5) g = max(g, 0.28);
        if (sw > 0.988 && act > 0.02) g = 1.0;
        for (int i = 0; i < 5; i++) {
            float fi = float(i); if (fi >= n) break;
            float t = 0.9 + fi * 2.13; vec2 o = floor(vec2(cos(t), sin(t)) * R * (0.42 + 0.26 * mod(fi, 2.0))); float e = length(p - o);
            if (e < 6.0) g = e < 3.0 ? 1.0 : e > 4.6 && e < 6.0 ? 0.6 + 0.6 * sin(time * 2.4 + fi) : 0.0;
        }
        if (d < 3.5) g = 0.0; if (d < 2.2) g = 1.0;
    }
    if (inside(px, hole0) || inside(px, hole1)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
