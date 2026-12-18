#version 440
// Дизеринг-проявление буквы (common/TypeText.qml): точки по матрице Байера 4x4,
// progress 0 -> пусто, 1 -> целиком; снизу заполняется чуть раньше, чем сверху.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o typedither.frag.qsb typedither.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
};
layout(binding = 1) uniform sampler2D source;

// матрица Байера 2x2 [0 2; 3 1] формулой (массивы-константы не собираются под старый GLSL),
// 4x4 = 4*b2(младшие биты) + b2(старшие)
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }

void main() {
    vec2 q = floor(mod(gl_FragCoord.xy, 4.0));
    vec2 lo = mod(q, 2.0), hi = floor(q / 2.0);
    float th = (4.0 * b2(lo) + b2(hi) + 0.5) / 16.0;
    float t = th * 0.8 + (1.0 - qt_TexCoord0.y) * 0.2;
    fragColor = texture(source, qt_TexCoord0) * qt_Opacity * step(t, progress);
}
