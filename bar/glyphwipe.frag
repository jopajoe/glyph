#version 440
// Смена значка (bar/BellIcon.qml): новый проступает поверх старого вдоль dir, кромка рассыпана точками Байера 4x4.
// p 0 -> старый, 1 -> новый; size — размер в пикселях (сетка точек), edge — ширина кромки в долях значка.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o glyphwipe.frag.qsb glyphwipe.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float p;
    float edge;
    vec2 dir;
    vec2 size;
};
layout(binding = 1) uniform sampler2D from;
layout(binding = 2) uniform sampler2D to;

float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }   // матрица Байера 2x2 формулой, как в typedither.frag

void main() {
    vec2 q = floor(mod(qt_TexCoord0 * size, 4.0));
    vec2 lo = mod(q, 2.0), hi = floor(q / 2.0);
    float th = (4.0 * b2(lo) + b2(hi) + 0.5) / 16.0;
    float t = dot(qt_TexCoord0 - 0.5, dir) / (abs(dir.x) + abs(dir.y)) + 0.5;   // 0 — где начинается, 1 — где кончается
    float k = (p * (1.0 + edge) - t) / edge;
    fragColor = mix(texture(from, qt_TexCoord0), texture(to, qt_TexCoord0), step(th, k)) * qt_Opacity;
}
