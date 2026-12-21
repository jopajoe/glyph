#version 440
// Картинка в центре бара: края по горизонтали тают в прозрачность.
// fade — доля ширины с каждой стороны (0 — без фейда, 0.5 — фейд до самой середины).
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o barimg.frag.qsb barimg.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float fade;
    float op;        // прозрачность картинки (у самого элемента opacity 1)
};
layout(binding = 1) uniform sampler2D source;

void main() {
    float x = qt_TexCoord0.x;
    float f = max(fade, 1e-4);
    float a = smoothstep(0.0, f, x) * smoothstep(0.0, f, 1.0 - x);
    fragColor = texture(source, qt_TexCoord0) * a * op * qt_Opacity;
}
