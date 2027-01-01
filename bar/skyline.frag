#version 440
// Ночной город в окне процессора (bar/PicCpu.qml): дом — поток, свет поднимается по этажам с его загрузкой
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o skyline.frag.qsb skyline.frag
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
    float n;        // домов
    float hot;      // дом под курсором, -1 — нет
    float maxh;     // высота самого высокого дома, клетки
};
layout(binding = 1) uniform sampler2D loads;
float load(float i) { return texture(loads, vec2((i + 0.5) / n, 0.5)).r; }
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
    float s = h2(c + 17.0);
    if (s > 0.9952) g = 0.6 + 0.6 * sin(time * (0.5 + 2.0 * fract(s * 913.0)) + s * 400.0);
    float md = length(vec2(x - (w - 26.0), y - 20.0)), me = length(vec2(x - (w - 31.0), y - 17.0));
    if (md < 11.0) g = me < 9.5 ? 0.0 : 0.95; else if (md < 22.0) g = max(g, 0.16 * (1.0 - (md - 11.0) / 11.0));
    // дальний ряд
    float fi = floor(x / 7.0), ft = h - 10.0 - 20.0 * h1(fi + 3.0);
    if (y > ft) g = 0.20;
    g = max(g, 0.16 * smoothstep(h - 46.0, h, y));
    // дома
    float bw = w / n, i = floor(x / bw), l = floor(i * bw + 0.5), rr = floor((i + 1.0) * bw + 0.5) - 1.0, v = load(i);
    float tall = maxh * (0.42 + 0.58 * h1(i * 1.7 + 11.0)), top = floor(h - tall), lvl = h - tall * v, mid = floor((l + rr) * 0.5);
    bool me_ = abs(hot - i) < 0.5;
    if (c.x < rr) {
        if (y > top) {
            float wx = c.x - l - 1.0, wy = c.y - top - 2.0;
            bool face = c.x <= mid, on = y > lvl;                     // левая стена освещена; on — этаж горит
            g = on ? (face ? 0.86 : 0.34) : (face ? 0.20 : 0.07);
            if (c.y < top + 1.0 || c.x == l) g = on || c.y < top + 1.0 ? 1.0 : 0.55;
            else if (wx >= 0.0 && wy >= 0.0 && c.x < rr - 1.0 && mod(wx, 2.0) < 1.0 && mod(wy, 3.0) < 1.0) {
                float id = h2(vec2(wx + i * 31.0, floor(wy / 3.0))), w_ = h1(id * 97.0 + floor(time * 0.22 + id * 9.0));
                if (on) g = face ? 0.0 : 1.0; else if (w_ < 0.10) g = 1.0;      // выше уровня — редкие окна
            }
            if (me_) g = c.y < top + 1.0 || g > 0.3 ? 1.0 : 0.30;      // под курсором — ярче
        } else if (h1(i + 40.0) > 0.66 && bw > 4.0 && c.x == mid && y > top - 5.0) g = y < top - 4.0 ? step(0.0, sin(time * 2.2 + i)) : 0.9;
    } else if (y > top) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
