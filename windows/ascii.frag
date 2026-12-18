#version 440
// ASCII-рассыпание закрытого окна (призрак карточки в windows/shell.qml).
// Снимок окна превращается в ASCII: клетка = символ шрифта по яркости (атлас " .:-=+*#%@"), в цвете клетки.
// Потом символы выцветают по шкале вниз (@ -> % -> # ... -> .) и гаснут, столбики осыпаются вниз.
// Элемент выше снимка на drop: снизу место, куда сыпаться.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o ascii.frag.qsb ascii.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;        // 0 -> 1
    vec2 px;        // размер элемента в пикселях
    float drop;     // доля высоты снимка, добавленная снизу
    vec2 cellSz;    // клетка = размер символа в пикселях
    float nGlyph;   // символов в атласе
};
layout(binding = 1) uniform sampler2D source;   // снимок карточки
layout(binding = 2) uniform sampler2D atlas;    // строка символов шкалы, белым

float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void main() {
    vec2 p = qt_TexCoord0 * px;
    float srcH = px.y / (1.0 + drop);
    vec2 srcSize = vec2(px.x, srcH);

    // столбики символов осыпаются, каждый со своей задержкой, сдвиг — целыми строками
    float col = floor(p.x / cellSz.x);
    float st = clamp((t - 0.35 - h1(vec2(col, 7.0)) * 0.3) / 0.5, 0.0, 1.0);
    float dy = floor(st * st * srcH * drop / cellSz.y) * cellSz.y;

    vec2 sp = vec2(p.x, p.y - dy);
    if (sp.y < 0.0 || sp.y >= srcH) { fragColor = vec4(0.0); return; }

    vec2 id = floor(sp / cellSz);
    vec2 local = fract(sp / cellSz);

    // цвет клетки: среднее по четырём точкам
    vec2 c0 = id * cellSz;
    vec4 cc = (texture(source, (c0 + cellSz * vec2(0.25, 0.25)) / srcSize)
             + texture(source, (c0 + cellSz * vec2(0.75, 0.25)) / srcSize)
             + texture(source, (c0 + cellSz * vec2(0.25, 0.75)) / srcSize)
             + texture(source, (c0 + cellSz * vec2(0.75, 0.75)) / srcSize)) * 0.25;
    vec3 rgb = cc.a > 0.001 ? cc.rgb / cc.a : vec3(0.0);
    float lum = dot(rgb, vec3(0.299, 0.587, 0.114));

    // символ по яркости; со временем сползает вниз по шкале и пропадает
    float base = floor(clamp(lum * 1.15, 0.0, 1.0) * (nGlyph - 1.0) + 0.5);
    float r = h1(id);
    float k = clamp((t - 0.25 - r * 0.45) / 0.3, 0.0, 1.0);
    float idx = floor(base * (1.0 - k) + 0.5);
    // в процессе распада символы иногда мерцают случайными
    if (k > 0.0 && k < 1.0 && h1(id + floor(t * 30.0)) < 0.25) idx = floor(h1(id * 1.7 + t) * (nGlyph - 1.0)) + 1.0;
    if (k >= 1.0) idx = 0.0;

    float g = texture(atlas, vec2((idx + local.x) / nGlyph, local.y)).a;
    // цвет символа — цвет клетки, высветленный, чтобы тёмные места тоже читались
    vec3 ac = mix(rgb, vec3(1.0), 0.35);
    vec4 ascii = vec4(ac * g, g);

    // начало: картинка перетекает в ASCII
    vec4 fine = texture(source, sp / srcSize);
    fragColor = mix(fine, ascii, smoothstep(0.0, 0.2, t)) * qt_Opacity;
}
