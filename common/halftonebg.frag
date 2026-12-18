#version 440
// Фон просмотра картинки (лаунчер): затемнение с газетной сеткой чёрных точек,
// к краям экрана точки крупнее (виньетка), сетка повёрнута на 45°. k — проявление 0..1.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o halftonebg.frag.qsb halftonebg.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float k;
    float w;
    float h;
};

void main() {
    vec2 size = vec2(w, h);
    vec2 p = qt_TexCoord0 * size;
    const float s = 0.70710678;
    const float cell = 9.0;
    vec2 r = vec2(s * p.x + s * p.y, -s * p.x + s * p.y);
    vec2 rc = (floor(r / cell) + 0.5) * cell;
    vec2 c = vec2(s * rc.x - s * rc.y, s * rc.x + s * rc.y) / size - 0.5;
    float vig = clamp(length(c * vec2(1.0, h / w)) * 1.9, 0.0, 1.0);   // 0 в центре .. 1 у краёв
    float rad = cell * (0.18 + 0.55 * vig) * k;
    float d = length(r - rc);
    float dotv = 1.0 - smoothstep(rad - 0.6, rad + 0.6, d);
    float a = k * (0.5 + 0.45 * dotv);
    fragColor = vec4(0.0, 0.0, 0.0, a) * qt_Opacity;
}
