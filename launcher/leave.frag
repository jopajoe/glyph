#version 440
// Прежнее содержимое плашки лаунчера уходит точками навстречу новому (dissolve.frag): закрашено ровно там, где нового ещё нет.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o leave.frag.qsb leave.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float k; vec2 size; };
layout(binding = 1) uniform sampler2D source;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) { vec2 q = mod(c, 8.0); return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0; }
void main() {
    float e = 0.9, a = (k * (1.0 + e) - qt_TexCoord0.x) / e;
    fragColor = texture(source, qt_TexCoord0) * (1.0 - step(bayer8(floor(qt_TexCoord0 * size / 2.0)), a)) * qt_Opacity;
}
