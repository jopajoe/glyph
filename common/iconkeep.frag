#version 440
// Иконки в светлой теме. Оконный шейдер (themewin.frag) меняет светлоту HSL: L -> (1-L)^1.8.
// Здесь цветная иконка заранее получает L -> 1 - L^(1/1.8), и после оконного шейдера её цвета
// возвращаются точно — вся иконка, вместе с белыми/серыми деталями.
// Светлый силуэт (белые значки трея) не трогаем: пусть перевернётся с темой,
// иначе белая иконка пропадёт на белом фоне. inv = 1, когда окно в этой точке светлое.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o iconkeep.frag.qsb iconkeep.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float inv;
    float full;   // 1 — восстанавливать всё (превью окон, обложки), не разбираясь, что за иконка
};
layout(binding = 1) uniform sampler2D source;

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

// что делать с иконкой (сетка 12x12 по всей картинке — иконки маленькие, это дёшево):
// 0 — вернуть родные цвета: есть цвет или тёмные детали, на белом её и так видно (Zen, OBS — чёрно-белые, но не силуэт)
// 1 — перевернуть с темой: сплошь светлый силуэт (белые значки трея), на белом он бы пропал
// 2 — светлый тонкий значок с цветной отметкой (Telegram в трее): серое перевернуть, цветное оставить
int mode() {
    int n = 0, col = 0, light = 0, dark = 0;
    for (int i = 0; i < 12; i++) {
        for (int j = 0; j < 12; j++) {
            vec4 t = texture(source, (vec2(float(i), float(j)) + 0.5) / 12.0);
            if (t.a <= 0.4) continue;
            vec3 rgb = t.rgb / t.a;
            float mx = max(rgb.r, max(rgb.g, rgb.b)), mn = min(rgb.r, min(rgb.g, rgb.b));
            float l = (mx + mn) * 0.5;
            n++;
            if (mx - mn > 0.2) col++;
            else if (l > 0.6) light++;
            else if (l < 0.4) dark++;
        }
    }
    if (col == 0 && dark == 0) return 1;
    if (n < 72 && dark == 0 && light * 2 > n) return 2;
    return 0;
}

void main() {
    vec4 c = texture(source, qt_TexCoord0);
    int m = inv > 0.5 && c.a > 0.0 ? (full > 0.5 ? 0 : mode()) : 1;
    vec3 rgb = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
    if (m == 0 || (m == 2 && max(rgb.r, max(rgb.g, rgb.b)) - min(rgb.r, min(rgb.g, rgb.b)) > 0.2)) {
        vec3 hsl = rgb2hsl(rgb);
        hsl.z = 1.0 - pow(hsl.z, 1.0 / 1.8);
        c = vec4(clamp(hsl2rgb(hsl), 0.0, 1.0) * c.a, c.a);
    }
    fragColor = c * qt_Opacity;
}
