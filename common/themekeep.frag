#version 440
// Иконки в светлой теме. Оконный шейдер (themefx.frag) меняет светлоту HSL: L -> (1-L)^1.8.
// Здесь цветная иконка заранее получает L -> 1 - L^(1/1.8), и после оконного шейдера её цвета
// возвращаются точно — вся иконка, вместе с белыми/серыми деталями.
// Одноцветную иконку (белые значки трея) не трогаем: пусть перевернётся с темой,
// иначе белая иконка пропадёт на белом фоне. inv = 1, когда окно в этой точке светлое.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float inv;
    float full;   // 1 — восстанавливать всё (превью окон), а не только цветные иконки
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

// есть ли в иконке цвет: сетка 8x8 по всей картинке (иконки маленькие — это дёшево)
bool colorful() {
    for (int i = 0; i < 8; i++) {
        for (int j = 0; j < 8; j++) {
            vec4 t = texture(source, (vec2(float(i), float(j)) + 0.5) / 8.0);
            if (t.a > 0.4) {
                vec3 rgb = t.rgb / t.a;
                float chroma = max(rgb.r, max(rgb.g, rgb.b)) - min(rgb.r, min(rgb.g, rgb.b));
                if (chroma > 0.2) return true;
            }
        }
    }
    return false;
}

void main() {
    vec4 c = texture(source, qt_TexCoord0);
    if (inv > 0.5 && c.a > 0.0 && (full > 0.5 || colorful())) {
        vec3 hsl = rgb2hsl(c.rgb / c.a);
        hsl.z = 1.0 - pow(hsl.z, 1.0 / 1.8);
        c = vec4(clamp(hsl2rgb(hsl), 0.0, 1.0) * c.a, c.a);
    }
    fragColor = c * qt_Opacity;
}
