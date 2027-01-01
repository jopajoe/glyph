#version 440
// Волна в окне звука (bar/PicSound.qml): столбик на каждый уровень, от середины вверх и вниз; слева от pos — сплошные,
// справа — точками. Своей формы у волны нет: только уровни, в тишине — ровная линия.
// Уровни приходят в шести матрицах: до 96 чисел 0..1 (массивы ShaderEffect не умеет).
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o soundbars.frag.qsb soundbars.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    mat4 l0;
    mat4 l1;
    mat4 l2;
    mat4 l3;
    mat4 l4;
    mat4 l5;
    vec2 size;
    vec4 ink;
    float pos;        // 0..1: громкость
    float pitch;      // шаг столбиков, px; столбик на 2 px уже
    float dim;        // яркость правой части
    float off;        // 1 — выключен звук: точками всё
};
float pick(mat4 m, float i) {
    // столбец и строка — сравнением: индекс-переменную старый GLSL не берёт
    vec4 c = i < 4.0 ? m[0] : i < 8.0 ? m[1] : i < 12.0 ? m[2] : m[3];
    float r = mod(i, 4.0);
    return r < 0.5 ? c.x : r < 1.5 ? c.y : r < 2.5 ? c.z : c.w;
}
float level(float i) {
    return i < 16.0 ? pick(l0, i) : i < 32.0 ? pick(l1, i - 16.0) : i < 48.0 ? pick(l2, i - 32.0)
         : i < 64.0 ? pick(l3, i - 48.0) : i < 80.0 ? pick(l4, i - 64.0) : pick(l5, i - 80.0);
}

void main() {
    vec2 px = floor(qt_TexCoord0 * size);
    float n = min(95.0, floor(px.x / pitch)), fx = px.x - n * pitch;
    float mid = floor(size.y / 4.0), k = max(1.0, floor(clamp(level(n), 0.0, 1.0) * mid + 0.5)) * 2.0;
    float dy = px.y - mid * 2.0;                            // от середины
    float bar = step(-k, dy) * step(dy, k - 1.0) * step(1.0, fx) * step(fx, pitch - 2.0);
    bool full = (n * pitch + pitch * 0.5) / size.x < pos && off < 0.5;
    float a = full ? 1.0 : dim * step(mod(dy + 400.0, 4.0), 1.5) * step(mod(fx - 1.0, 4.0), 1.5);
    fragColor = vec4(ink.rgb, 1.0) * bar * a * qt_Opacity;
}
