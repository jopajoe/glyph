#version 440
// Пластинка в окне с текстом песни (bar/PicLyrics.qml): на ярлыке обложка трека, игла стоит там, где песня сейчас
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o lyricdisc.frag.qsb lyricdisc.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;     // идёт, пока играет музыка: от него поворот
    vec2 size;      // размер, px
    vec4 ink;       // цвет точек
    float gain;     // яркость всей картинки
    float neg;      // 1 — светлая тема
    float pulse;    // удар баса 0..1
    float has;      // есть обложка
    vec3 at;        // центр и радиус пластинки, клетки
    vec4 arm;       // стойка иглы и изгиб, клетки
    vec2 head;      // головка
    float needle;   // радиус, на котором стоит игла
    vec4 hole0;     // место под имя окна, px
    float fade;     // ярлык: 0 пустой .. 1 виден
};
layout(binding = 1) uniform sampler2D src;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) {
    vec2 q = mod(c, 8.0);
    return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0;
}
float lum(vec2 uv, float b) { return dot(texture(src, uv, b).rgb, vec3(0.299, 0.587, 0.114)); }
bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w; }
float seg(vec2 p, vec2 a, vec2 b) { vec2 q = p - a, d = b - a; return length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0)); }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0) + 0.5, p = c - at.xy;
    float r = length(p), R = at.z, a = atan(p.y, p.x), L = R * 0.42, spin = time * 0.9, g = 0.0;
    if (r < R) {
        // свет лежит на бороздках двумя клиньями и чуть дышит, пока пластинка крутится
        float v = 0.09 + 0.55 * pow(abs(cos(a + 0.70 + 0.05 * sin(spin * 2.0))), 14.0) + 0.16 * pow(abs(cos(a + 2.1)), 30.0);
        v *= 0.74 + 0.26 * sin(r * 2.1 + 0.9 * sin(a - spin));
        if (mod(r + 2.0, 13.0) < 1.0) v *= 0.3;
        // бас расходится кругами от иглы
        v += 0.30 * pulse * max(0.0, cos((r - needle) * 0.30 - time * 7.0)) * exp(-abs(r - needle) / 26.0);
        if (r > R - 1.3) v = 0.95;
        if (r < L) {
            vec2 q = mat2(cos(spin), -sin(spin), sin(spin), cos(spin)) * p / (2.0 * L);
            if (has > 0.5) {
                float lo = 1.0, hi = 0.0, av = 0.0;
                for (int j = 0; j < 3; j++) for (int i = 0; i < 3; i++) { float l = lum((vec2(float(i), float(j)) + 0.5) / 3.0, 5.0); lo = min(lo, l); hi = max(hi, l); av += l / 9.0; }
                float s = lum(q + 0.5, 0.0), w = max(hi * 1.10 - lo * 0.85, 0.22), m = clamp((av - lo * 0.85) / w, 0.08, 0.92);
                v = pow(clamp((s - lo * 0.85) / w, 0.0, 1.0), clamp(log(0.45) / log(m), 0.55, 1.8)) + (s - lum(q + 0.5, 2.5)) / w * 0.9;
            } else v = abs(q.y) < 0.16 ? 0.95 : 0.35 + 0.35 * step(0.0, q.y);      // без обложки — полоса на ярлыке, видно, что крутится
        }
        if (r < L) v *= fade;
        if (abs(r - L) < 0.9) v = 1.0;
        if (r < 2.6) v = neg;
        g = clamp(neg > 0.5 ? 1.0 - v : v, 0.0, 1.0);
        if (neg > 0.5 && r < L) g = clamp(1.0 - v, 0.0, 1.0);
    }
    // рука: вокруг неё просвет, чтобы читалась на пластинке
    float d = min(seg(c, arm.xy, arm.zw), seg(c, arm.zw, head));
    vec2 e = normalize(head - arm.zw), q = c - head; float u = dot(q, e), s = abs(dot(q, vec2(-e.y, e.x)));
    vec2 b = abs(c - arm.xy); float base = max(b.x, b.y);
    if (d < 3.2 || (abs(u) < 6.6 && s < 4.8) || base < 7.6) g = 0.0;
    if (d < 1.1 || (abs(u) < 5.0 && s < 3.1) || base < 6.0) g = 1.0;
    if (base > 2.0 && base < 4.0) g = 0.0;      // стойка: квадрат с прорезью
    if (inside(px, hole0)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(floor(px / 2.0)), g * gain) * step(0.004, g) * qt_Opacity;
}
