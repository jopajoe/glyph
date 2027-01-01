#version 440
// Сутки в окне темы (bar/PicTheme.qml): светлая часть — день по расписанию, ход солнца и где оно сейчас
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o dayarc.frag.qsb dayarc.frag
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
    float from;     // с какого часа светло, до какого — to, сейчас — now
    float to;
    float now;
    float plan;     // 1 — расписание действует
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
    float hr = x / w * 24.0, hz = h - 12.0;
    bool day = from < to ? hr >= from && hr < to : hr >= from || hr < to;
    float len = from < to ? to - from : to + 24.0 - from, a = mod(hr - from + 24.0, 24.0) / max(len, 0.5), b = mod(hr - to + 24.0, 24.0) / max(24.0 - len, 0.5);
    float nowd = mod(now - from + 24.0, 24.0), na = nowd / max(len, 0.5), nb = mod(now - to + 24.0, 24.0) / max(24.0 - len, 0.5);
    bool nd = na < 1.0;
    float arcY = day ? hz - (hz - 14.0) * sin(3.14159 * a) : hz + 8.0 * sin(3.14159 * b);
    if (day) g = (0.05 + 0.24 * pow(y / hz, 2.0)) * (0.5 + 0.5 * plan); else { float s = h2(c + 17.0); if (s > 0.985) g = 0.5 + 0.6 * sin(time * (0.5 + 2.0 * fract(s * 913.0)) + s * 400.0); }
    if (y > hz) g = day ? 0.34 : 0.10;
    if (abs(y - hz) < 0.6) g = 1.0;
    if (abs(y - arcY) < 0.7 && mod(c.x, 4.0) < 2.0) g = day ? 0.9 : 0.6;
    vec2 o = vec2(now / 24.0 * w, nd ? hz - (hz - 14.0) * sin(3.14159 * na) : 16.0), q = vec2(x, y) - o; float d = length(q);
    if (nd) {
        if (d < 15.0) { float ray = step(0.0, sin(atan(q.y, q.x) * 8.0 + time * 0.5)); g = d < 8.0 ? 1.0 : d < 10.0 ? 0.0 : max(g * 0.3, ray * 0.8 * step(d, 13.5)); }
        if (y > hz + 1.0) g = 0.34;
    } else if (d < 11.0) g = d < 8.5 ? (length(q - vec2(-4.0, -2.5)) < 7.5 ? 0.0 : 1.0) : 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
