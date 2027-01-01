#version 440
// Имя программы на плашке лаунчера (BigFace.qml) заливается по мере набора: до sol — сплошь, от sol до lit — точками.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o typed.frag.qsb typed.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float from; float sol; float lit; vec2 size; };
layout(binding = 1) uniform sampler2D source;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) { vec2 q = mod(c, 8.0); return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0; }
void main() {
    vec2 px = qt_TexCoord0 * size;
    float v = px.x < from || px.x >= lit ? 0.0 : px.x < sol ? 1.0 : mix(0.8, 0.3, (px.x - sol) / max(1.0, lit - sol));
    fragColor = texture(source, qt_TexCoord0) * step(bayer8(floor(px / 2.0)), v) * qt_Opacity;
}
