#version 440
// Халфтон-проявление картинки (лаунчер): сетка повёрнута на 45°, в каждой клетке точка цвета картинки,
// радиус — по яркости. progress 0 -> мелкие точки, растут, и к 1 сливаются в саму картинку.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o halftone.frag.qsb halftone.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float w;
    float h;
    float cell;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 size = vec2(w, h);
    vec2 p = qt_TexCoord0 * size;
    const float s = 0.70710678;
    vec2 r = vec2(s * p.x + s * p.y, -s * p.x + s * p.y);           // в повёрнутую сетку
    vec2 rc = (floor(r / cell) + 0.5) * cell;                        // центр клетки
    vec2 c = vec2(s * rc.x - s * rc.y, s * rc.x + s * rc.y);         // обратно
    vec4 col = texture(source, clamp(c / size, 0.0, 1.0));
    float lum = col.a > 0.0 ? dot(col.rgb / col.a, vec3(0.299, 0.587, 0.114)) : 0.0;
    float rad = cell * 0.75 * sqrt(lum) * (0.25 + 0.75 * progress) + cell * 0.12;
    float d = length(r - rc);
    float dot1 = 1.0 - smoothstep(rad - 0.6, rad + 0.6, d);
    vec4 ht = col * dot1;
    vec4 full = texture(source, qt_TexCoord0);
    fragColor = mix(ht, full, smoothstep(0.6, 1.0, progress)) * qt_Opacity;
}
