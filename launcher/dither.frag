#version 440
// Значок или картинка точками (лаунчер, стиль big): точка px0 x px0 по матрице Байера 8x8, яркость растянута до полного
// размаха самой картинки, край значка обведён. neg — тёмное рисуется точками (чёрным по белой плашке).
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o dither.frag.qsb dither.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; vec4 ink; float gain; float neg; float px0; float photo; };
layout(binding = 1) uniform sampler2D src;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) { vec2 q = mod(c, 8.0); return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0; }
float L(vec4 t) { return dot(t.rgb, vec3(0.299, 0.587, 0.114)) / max(t.a, 0.001); }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / px0), uv = (c + 0.5) * px0 / size, st = px0 / size;
    vec4 t = texture(src, uv);
    float lo = 1.0, hi = 0.0, av = 0.0, n = 0.0;
    for (int j = 0; j < 9; j++) for (int i = 0; i < 9; i++) {
        vec4 s = texture(src, (vec2(float(i), float(j)) + 0.5) / 9.0);
        if (s.a > 0.6) { float l = L(s); lo = min(lo, l); hi = max(hi, l); av += l; n += 1.0; }
    }
    float w = hi - lo, v = w < 0.12 ? 0.62 : clamp((L(t) - lo) / w, 0.0, 1.0);
    if (photo > 0.5) {                          // фото: средняя яркость — к середине, иначе тёмное сплошь чёрное
        float m = clamp((av / max(n, 1.0) - lo) / max(w, 0.05), 0.1, 0.9);
        v = pow(v, clamp(log(0.46) / log(m), 0.5, 1.9));
        if (neg > 0.5) v = 1.0 - v;
    } else {
        v = w < 0.12 ? v : v * 0.86 + 0.12;
        if (neg > 0.5) v = 1.06 - v;
        float e = min(min(texture(src, uv + vec2(st.x, 0.0)).a, texture(src, uv - vec2(st.x, 0.0)).a), min(texture(src, uv + vec2(0.0, st.y)).a, texture(src, uv - vec2(0.0, st.y)).a));
        if (e < 0.5) v = 1.0;
    }
    v *= step(0.5, t.a);
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), v * gain) * step(0.004, v) * qt_Opacity;
}
