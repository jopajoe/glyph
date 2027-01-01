#version 440
// Обложка трека в окне плеера (bar/PicPlayer.qml): яркость растянута до полного размаха, край подчёркнут
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o coverart.frag.qsb coverart.frag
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
    float pulse;    // удар баса 0..1
    float art;      // высота самой обложки, px: ниже — полоска, где её последняя строка растворяется
    vec4 hole0;     // место под имя окна
};
layout(binding = 1) uniform sampler2D src;
float lum(vec2 uv, float b) { return dot(texture(src, uv, b).rgb, vec3(0.299, 0.587, 0.114)); }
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
    float ah = floor(art / 2.0); vec2 uv = vec2((c.x + 0.5) / w, min(c.y + 0.5, ah - 0.5) / ah);
    float lo = 1.0, hi = 0.0, av = 0.0;
    for (int j = 0; j < 4; j++) for (int i = 0; i < 6; i++) {
        float l = lum((vec2(float(i), float(j)) + 0.5) / vec2(6.0, 4.0), 4.0);
        lo = min(lo, l); hi = max(hi, l); av += l / 24.0;
    }
    float v = lum(uv, 0.0), r = max(hi * 1.10 - lo * 0.85, 0.22);
    float k = clamp((v - lo * 0.85) / r, 0.0, 1.0), m = clamp((av - lo * 0.85) / r, 0.08, 0.92);
    k = pow(k, clamp(log(0.42) / log(m), 0.55, 1.8));            // средняя яркость — к 0.42: и тёмные, и светлые обложки читаются
    k += (v - lum(uv, 2.5)) / r * 0.9;
    if (neg > 0.5) k = 1.0 - k;
    g = clamp(k * (0.94 + 0.16 * pulse), 0.0, 1.0) * (y < ah ? 1.0 : pow(1.0 - (y - ah) / (h - ah), 1.6));
    g *= texture(src, uv).a;                    // обложка вписана целиком: где её нет — пусто
    if (g < 0.03) g = 0.0;
    if (inside(px, hole0)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
