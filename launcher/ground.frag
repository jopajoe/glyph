#version 440
// Картинка карточки лаунчера: поле точек, густеет книзу, на нём значок теми же точками; вокруг значка поле пустое
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float gain; vec2 size; vec4 ink; vec4 rect; float neg; float px0; float g0; float g1; };
layout(binding = 1) uniform sampler2D src;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) { vec2 q = mod(c, 8.0); return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0; }
float L(vec4 t) { return dot(t.rgb, vec3(0.299, 0.587, 0.114)) / max(t.a, 0.001); }
vec4 S(vec2 p) { return p.x < 0.0 || p.y < 0.0 || p.x > 1.0 || p.y > 1.0 ? vec4(0.0) : texture(src, p); }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / px0), q = (c + 0.5) * px0 / size, st = px0 / size;
    float b = bayer8(c), near = 0.0, v = 0.0;
    for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) near = max(near, S(q + vec2(float(i), float(j)) * st).a);
    vec4 t = S(q);
    if (t.a > 0.5) {
        float lo = 1.0, hi = 0.0;
        for (int j = 0; j < 9; j++) for (int i = 0; i < 9; i++) { vec4 s = S((rect.xy + (vec2(float(i), float(j)) + 0.5) / 9.0 * rect.zw) / size); if (s.a > 0.6) { float l = L(s); lo = min(lo, l); hi = max(hi, l); } }
        float w = hi - lo;
        v = w < 0.12 ? 0.62 : clamp((L(t) - lo) / w, 0.0, 1.0) * 0.86 + 0.12;
        if (neg > 0.5) v = 1.06 - v;
        float e = min(min(S(q + vec2(st.x, 0.0)).a, S(q - vec2(st.x, 0.0)).a), min(S(q + vec2(0.0, st.y)).a, S(q - vec2(0.0, st.y)).a));
        if (e < 0.5) v = 1.0;
        v *= gain;
    } else if (near < 0.5) v = mix(g0, g1, pow(px.y / size.y, 1.5));
    fragColor = vec4(ink.rgb, 1.0) * step(b, v) * step(0.004, v) * qt_Opacity;
}
