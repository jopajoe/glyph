#version 440
// Логотип дистрибутива в окне системы (bar/PicSystem.qml): значок шрифта, выдавленный в толщину, точками 2x2 по матрице
// Байера. Луч идёт сквозь повёрнутую пластину и читает форму из картинки значка, поэтому годится любой значок.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o logo3d.frag.qsb logo3d.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;      // размер, px
    vec4 ink;       // цвет точек
    vec2 rot;       // поворот: вокруг вертикали и горизонтали, рад
    vec3 at;        // центр логотипа и половина его размера, клетки; x — от правого края картинки шириной 170
    float gain;     // яркость: через неё сменяется логотип
    float neg;      // 1 — светлая тема
    vec4 hole0;     // место под текст (x, y, w, h в px)
};
layout(binding = 1) uniform sampler2D src;

float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) {
    vec2 q = mod(c, 8.0);
    return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0;
}
// форма: 0..1, координаты -1..1
float shape(vec2 p) {
    if (abs(p.x) > 1.0 || abs(p.y) > 1.0) return 0.0;
    return texture(src, p * 0.5 + 0.5).a;
}
// куда смотрит край: размытый перепад формы
vec2 slope(vec2 p, float r) {
    float d = r * 0.7;
    return vec2(shape(p + vec2(r, 0.0)) - shape(p - vec2(r, 0.0)) + 0.7 * (shape(p + vec2(d, d)) - shape(p - vec2(d, d)) + shape(p + vec2(d, -d)) - shape(p - vec2(d, -d))),
                shape(p + vec2(0.0, r)) - shape(p - vec2(0.0, r)) + 0.7 * (shape(p + vec2(d, d)) - shape(p - vec2(d, d)) + shape(p + vec2(-d, d)) - shape(p - vec2(-d, d)))) / 3.4;
}

void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0), wh = floor(size / 2.0);
    vec2 p = vec2(c.x + 0.5 - (wh.x - 170.0), c.y + 0.5) - at.xy;
    vec2 uv = p / at.z;
    float ca = cos(rot.x), sa = sin(rot.x), cb = cos(rot.y), sb = sin(rot.y);
    const float T = 0.20;        // половина толщины
    // столбцы обратного поворота: экранные x, y и луч z в осях пластины
    vec3 ex = vec3(ca, sa * sb, -sa * cb), ey = vec3(0.0, cb, sb), ez = vec3(sa, -ca * sb, ca * cb);
    vec3 o = ex * uv.x + ey * uv.y;
    float iz = 1.0 / (abs(ez.z) < 0.02 ? 0.02 : ez.z);
    float t0 = (-T - o.z) * iz, t1 = (T - o.z) * iz;
    if (t0 > t1) { float q = t0; t0 = t1; t1 = q; }
    vec3 L = normalize(vec3(-0.55, -0.62, -0.66));    // свет слева сверху, от зрителя
    float g = -1.0, near = 0.0;
    float dt = (t1 - t0) / 40.0;
    for (int i = 0; i <= 40; i++) {
        vec3 h = o + ez * (t0 + dt * float(i));
        if (shape(h.xy) > 0.5) {
            vec3 n;
            if (i == 0) {                              // лицо: плоское, к краю — фаска
                vec2 s = slope(h.xy, 0.042);
                n = normalize(vec3(-s * 1.5, -sign(ez.z)));
            } else {                                   // бок
                vec2 s = slope(h.xy, 0.05);
                n = vec3(-s / max(length(s), 1e-3), 0.0);
            }
            vec3 w = vec3(dot(n, ex), dot(n, ey), dot(n, ez));
            float li = clamp(dot(w, L), 0.0, 1.0);
            vec3 hv = normalize(L + vec3(0.0, 0.0, -1.0));
            float sp = pow(clamp(dot(w, hv), 0.0, 1.0), 26.0);
            g = i == 0 ? 0.16 + 0.86 * li + 0.45 * sp : 0.17 + 0.50 * li;
            break;
        }
    }
    if (g < 0.0) {
        // вокруг — тонкий просвет, дальше лучи
        float k = 2.2 / at.z;
        for (int i = 0; i < 8; i++) {
            float a = float(i) * 0.7854;
            vec2 q = uv + k * vec2(cos(a), sin(a));
            vec3 m = ex * q.x + ey * q.y;
            vec3 h0 = m + ez * ((-T - m.z) * iz), h1 = m + ez * ((T - m.z) * iz), h2 = m - ez * (m.z * iz);
            near = max(near, max(shape(h0.xy), max(shape(h1.xy), shape(h2.xy))));
        }
        float r = length(p), an = atan(p.y, p.x);
        float ray = step(0.0, sin(an * 14.0 + time * 0.16));
        g = near > 0.5 ? 0.0 : (0.05 + 0.30 * ray) * smoothstep(at.z * 0.80, at.z * 1.25, r) * exp(-max(r - at.z, 0.0) / 22.0) * smoothstep(44.0, 92.0, c.x - (wh.x - 170.0));
        if (g < 0.04) g = 0.0;
    } else if (neg > 0.5) g = clamp(1.08 - g * 0.86, 0.12, 1.0);      // бумага: свет светлый, тень чёрная
    if (px.x >= hole0.x && px.y >= hole0.y && px.x < hole0.x + hole0.z && px.y < hole0.y + hole0.w && near < 0.5 && g < 0.45) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
