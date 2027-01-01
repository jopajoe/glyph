#version 440
// Глаз в окне приватности (bar/PicPrivacy.qml): открыт, когда кто-то пишет, и смотрит на курсор
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o eye.frag.qsb eye.frag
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
    float open;     // 0 закрыт .. 1 открыт
    vec2 look;      // куда смотрит, -1..1
    vec4 hole0;     // место под имя окна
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
    vec2 p = vec2(x - w * 0.5, y - h * 0.5 + 1.0); float W = 50.0, u = clamp(p.x / W, -1.0, 1.0), cur = 1.0 - u * u;
    float up = -25.0 * cur * open + 9.0 * cur * (1.0 - open), dn = 19.0 * cur * mix(0.5, 1.0, open);
    up = min(up, dn);
    bool in_ = abs(p.x) < W && p.y > up && p.y < dn;
    if (in_ && open > 0.03) {
        vec2 e = p - look * vec2(17.0, 7.0); float d = length(e), R = 16.5, a = atan(e.y, e.x);
        g = 0.07 * smoothstep(0.3, 1.0, abs(u)) + 0.22 * smoothstep(7.0, 0.0, p.y - up);
        if (neg > 0.5) g *= 1.0;
        if (d < R) { g = 0.25 + 0.55 * step(0.0, sin(a * 17.0 + 3.0 * vn(vec2(a * 3.0, 2.0)))) * smoothstep(6.0, 10.0, d); if (d > R - 1.4) g = 1.0; }
        if (d < 7.0) g = neg > 0.5 ? 1.0 : 0.0;
        if (d > 6.0 && d < 7.2) g = 1.0;
        if (length(e - vec2(-5.0, -6.0)) < 3.0) g = neg > 0.5 ? 0.0 : 1.0;
    }
    if (abs(p.x) < W && (abs(p.y - up) < 1.3 || abs(p.y - dn) < 0.8)) g = 1.0;
    // ресницы
    for (int i = -4; i <= 4; i++) {
        float f = float(i) / 4.6, b0 = (-25.0 * open + 9.0 * (1.0 - open)) * (1.0 - f * f), s = mix(1.0, -1.0, open);
        vec2 o = vec2(f * W, b0), t = normalize(vec2(f * 1.1, s)), q = p - o; float l = dot(q, t);
        if (l > 0.0 && l < 8.0 && abs(dot(q, vec2(-t.y, t.x))) < 0.8) g = 1.0;
    }
    float r = length(p * vec2(0.8, 1.2)); if (g < 0.01 && open > 0.5) { g = 0.20 * exp(-max(r - 42.0, 0.0) / 18.0) * step(0.0, sin(atan(p.y, p.x) * 16.0 + time * 0.3)) * step(38.0, r); if (g < 0.04) g = 0.0; }
    if (inside(px, hole0)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
