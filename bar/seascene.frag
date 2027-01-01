#version 440
// Закат над морем: окно плеера, когда у трека нет обложки
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o seascene.frag.qsb seascene.frag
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
    float hz = floor(h * 0.60), cx = w * 0.5, cy = hz - 18.0, R = 29.0 + 1.5 * pulse, d = length(vec2(x - cx, y - cy));
    g = 0.03 + 0.46 * pow(y / hz, 2.2) + 0.40 * exp(-max(d - R, 0.0) / 10.0);
    float st = smoothstep(0.50, 0.62, vn(vec2(x * 0.022 + time * 0.03, y * 0.22)) * 0.8 + 0.2 * vn(vec2(x * 0.08, y * 0.5))) * smoothstep(4.0, 24.0, y);
    g *= 1.0 - 0.65 * st; if (g < 0.05) g = 0.0;
    if (d < R) g = 1.0;
    for (int i = 0; i < 4; i++) { float f = float(i); if (abs(y - (cy + 4.0 + f * 6.0)) < 0.6 + f * 0.35 && d < R) g = 0.0; }
    if (y > hz) {
        float dep = (y - hz) / (h - hz), wav = sin(y * 2.1 / (0.25 + dep) + 9.0 * vn(vec2(x * 0.08, y * 0.3 - time * 0.5)) + x * 0.05 + time * 1.3);
        float refl = exp(-pow(abs(x - cx) / (11.0 + 36.0 * dep), 2.0));
        g = (0.03 + 0.22 * step(0.5, wav) * (1.0 - dep) + refl * 0.98 * step(-0.1, wav)) * (1.0 - smoothstep(0.55, 1.0, dep));
        if (g < 0.05) g = 0.0;
    }
    float a = 11.0 * pow(clamp(1.0 - x / 56.0, 0.0, 1.0), 0.8) * (0.75 + 0.5 * vn(vec2(x * 0.12, 3.0))), b = 16.0 * pow(clamp(1.0 - (w - x) / 50.0, 0.0, 1.0), 0.8) * (0.75 + 0.5 * vn(vec2(x * 0.12, 9.0)));
    if (y < hz && y > hz - max(a, b) && (x < 56.0 || x > w - 50.0)) g = 0.0;
    if (neg > 0.5) g = y < hz && d < R ? 1.0 - g : g;
    if (inside(px, hole0)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
