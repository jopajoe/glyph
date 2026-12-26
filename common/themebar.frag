#version 440
// Вариант themewin.frag для окна с картинкой (бар): картинка не инвертируется.
// Слои снизу вверх: перекрашенный фон -> картинка как есть -> перекрашенный контент.
// Контент перекрашивается ровно как в themewin.frag (вместе с фоном под ним), поэтому
// вне картинки результат тот же. Пересборка: qsb --qt6 -o themebar.frag.qsb themebar.frag
// bgRgb / bgRgbTo — цвет фона (оттенок бара, тёмная сторона пары) до волны и за ней, bgA / bgATo — его плотность
// Тема через "инверсию яркости": тёмная палитра -> светлая с сохранением оттенка.
// Переход: волна полутоновых точек слева направо — на сетке, повёрнутой на 45°, точки новой темы
// растут на кромке и сливаются в сплошную заливку (как газетная печать).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float wipe;      // 0..1 — где граница (доля ширины экрана, с запасом на полосу)
    float fromL;     // 1 — исходное состояние светлое
    float toL;       // 1 — целевое состояние светлое
    float seed;      // меняется каждый кадр перехода — мерцание глитча
    float itemX;     // глобальный x окна
    float itemW;     // ширина окна
    float itemH;
    float screenW;   // ширина экрана
    float band;      // ширина глитч-полосы, px
    float bgA;       // альфа фона окна там, где ещё старая тема (сам фон в source не рисуется)
    float bgATo;     // альфа фона там, где волна уже прошла (у светлой и тёмной — свои настройки)
    vec4 keepRect;   // где в окне лежит keep-слой: x, y, w, h (px)
    vec4 bgRgb;      // цвет фона старой темы, непрозрачный
    vec4 bgRgbTo;    // … и новой — за волной
};
layout(binding = 1) uniform sampler2D source;   // контент без фона и без картинки
layout(binding = 2) uniform sampler2D keep;     // картинка в родных цветах (hideSource)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// Светлота L -> (1-L)^1.8 в HSL: белое->чёрное, чёрное->белое, серые уходят в тёмные,
// чтобы приглушённый текст читался на светлом фоне. Оттенок и насыщенность не меняются.
// Преобразование взаимно однозначное — iconkeep.frag точно отменяет его для иконок.
// (плотность фона в светлой теме задаёт QML: Theme.bg())
vec3 rgb2hsl(vec3 c) {
    float mx = max(c.r, max(c.g, c.b));
    float mn = min(c.r, min(c.g, c.b));
    float l = (mx + mn) * 0.5;
    float d = mx - mn;
    float h = 0.0;
    float s = 0.0;
    if (d > 1e-5) {
        s = d / max(1e-5, 1.0 - abs(2.0 * l - 1.0));
        if (mx == c.r) h = mod((c.g - c.b) / d, 6.0);
        else if (mx == c.g) h = (c.b - c.r) / d + 2.0;
        else h = (c.r - c.g) / d + 4.0;
        h /= 6.0;
    }
    return vec3(h, clamp(s, 0.0, 1.0), l);
}
vec3 hsl2rgb(vec3 hsl) {
    vec3 k = mod(vec3(0.0, 8.0, 4.0) + hsl.x * 12.0, 12.0);
    float a = hsl.y * min(hsl.z, 1.0 - hsl.z);
    return hsl.z - a * max(min(min(k - 3.0, 9.0 - k), 1.0), -1.0);
}
vec4 invertLum(vec4 c) {
    if (c.a <= 0.0) return c;
    vec3 hsl = rgb2hsl(c.rgb / c.a);
    hsl.z = pow(1.0 - hsl.z, 1.8);
    return vec4(clamp(hsl2rgb(hsl), 0.0, 1.0) * c.a, c.a);
}

void main() {
    vec2 px = qt_TexCoord0 * vec2(itemW, itemH);
    vec2 g = vec2(itemX + px.x, px.y);                    // глобальные px (окна у верха экрана)
    float edge = wipe * (screenW + 2.0 * band) - band;   // граница в глобальных px
    const float s = 0.70710678;
    const float cell = 12.0;
    vec2 r = vec2(s * g.x + s * g.y, -s * g.x + s * g.y);
    vec2 rc = (floor(r / cell) + 0.5) * cell;
    float cx = s * rc.x - s * rc.y;                        // x центра клетки на экране
    float t = clamp((edge - cx + band) / (2.0 * band), 0.0, 1.0);   // 0 — до волны, 1 — уже залито
    float rad = t * cell * 0.75;                           // 0.75 клетки — точки сливаются
    float painted = step(length(r - rc), rad);
    vec4 c = texture(source, qt_TexCoord0);
    float inv = mix(fromL, toL, painted);
    float a = mix(bgA, bgATo, painted);
    vec4 bg = vec4(mix(bgRgb.rgb, bgRgbTo.rgb, painted) * a, a);
    vec4 cb = c + (1.0 - c.a) * bg;                     // контент поверх фона
    vec4 o = inv > 0.5 ? invertLum(cb) : cb;
    vec4 bgI = inv > 0.5 ? invertLum(bg) : bg;
    vec2 kp = (px - keepRect.xy) / max(keepRect.zw, vec2(1.0));
    if (all(greaterThanEqual(kp, vec2(0.0))) && all(lessThan(kp, vec2(1.0)))) {
        vec4 k = texture(keep, kp);
        // где контент прозрачен — картинка поверх фона; где плотный — контент
        o += (1.0 - c.a) * (k - k.a * bgI);
    }
    fragColor = o * qt_Opacity;
}
