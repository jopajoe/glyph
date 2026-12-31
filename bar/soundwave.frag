#version 440
// Волна в окне звука (bar/PicSound.qml): столбики 2 px через 2, слева от pos — сплошные, справа — точками.
// Уровни приходят в двух матрицах: 32 числа 0..1 (массивы ShaderEffect не умеет).
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o soundwave.frag.qsb soundwave.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    mat4 la;
    mat4 lb;
    vec2 size;
    vec4 ink;
    float pos;        // 0..1: громкость
    float raw;        // 1 — уровни как есть слева направо (история микрофона), 0 — спектр, басы в середине
    float dim;        // яркость правой части
    float off;        // 1 — выключен звук: точками всё
};
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float vn(float x) { float i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h1(i), h1(i + 1.0), f); }
float pick(mat4 m, float i) {
    // столбец и строка — сравнением: индекс-переменную старый GLSL не берёт
    vec4 c = i < 4.0 ? m[0] : i < 8.0 ? m[1] : i < 12.0 ? m[2] : m[3];
    float r = mod(i, 4.0);
    return r < 0.5 ? c.x : r < 1.5 ? c.y : r < 2.5 ? c.z : c.w;
}
float lv(float i) { i = clamp(floor(i + 0.5), 0.0, 31.0); return i < 16.0 ? pick(la, i) : pick(lb, i - 16.0); }
float level(float i) { return mix(lv(floor(i)), lv(floor(i) + 1.0), fract(i)); }

void main() {
    vec2 px = floor(qt_TexCoord0 * size);
    float n = floor(px.x / 4.0), cnt = floor(size.x / 4.0), t = (n + 0.5) / cnt, amp;
    if (raw > 0.5) amp = max(0.05, level(t * 31.0));
    else {
        // спокойная форма — четыре плавных холма, музыка её раскачивает
        float e = 0.14 + 0.86 * smoothstep(0.10, 0.90, vn(n * 0.093 + 4.0)); e *= 0.62 + 0.38 * vn(n * 0.41 + 1.7);
        amp = e * 0.62 + level(abs(t - 0.5) * 2.0 * 31.0) * (0.12 + 0.62 * e);
    }
    float half_ = floor(size.y / 4.0), k = max(1.0, floor(min(1.0, amp) * half_ + 0.5)) * 2.0;
    float dy = px.y - half_ * 2.0;                          // от середины
    float in_ = step(-k, dy) * step(dy, k - 1.0) * step(1.0, mod(px.x, 4.0)) * step(mod(px.x, 4.0), 2.0);
    bool full = (n * 4.0 + 2.0) / size.x < pos && off < 0.5;
    float a = full ? 1.0 : dim * step(mod(dy + 400.0, 4.0), 1.5);
    fragColor = vec4(ink.rgb, 1.0) * in_ * a * qt_Opacity;
}
