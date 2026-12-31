#version 440
// Проявление окна-картинки (bar/PicMenu.qml): точки 2x2 расходятся от кнопки в баре, углы скругляются вместе с рамкой.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o picreveal.frag.qsb picreveal.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float p;          // 0 пусто .. 1 целиком
    float ox;         // откуда расходится, px от левого края (верх окна)
    float rr;         // скругление углов
    vec2 size;
    vec4 shape;       // видимая часть сейчас: x, y, w, h
};
layout(binding = 1) uniform sampler2D source;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0), q = mod(c, 4.0);
    float th = (4.0 * b2(mod(q, 2.0)) + b2(floor(q / 2.0)) + 0.5) / 16.0;
    float far = length(vec2(max(ox, size.x - ox), size.y)), d = length(px - vec2(ox, 0.0)) / max(1.0, far);
    float on = p >= 1.0 ? 1.0 : step(th * 0.35 + d * 0.65, p);
    vec2 hs = shape.zw * 0.5, e = abs(px - shape.xy - hs) - hs + rr;
    float round_ = clamp(rr - length(max(e, 0.0)) + 0.5, 0.0, 1.0);
    fragColor = texture(source, qt_TexCoord0) * on * round_ * qt_Opacity;
}
