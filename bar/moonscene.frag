#version 440
// Луна в окне календаря (bar/PicCalendar.qml): настоящая фаза выбранного дня, кратеры, моря, звёзды. Точки 2x2, матрица Байера.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o moonscene.frag.qsb moonscene.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;      // размер, px
    vec4 ink;       // цвет точек
    vec3 at;        // центр и радиус, клетки; x — от правого края картинки шириной 170
    float phase;    // 0 новолуние, 0.5 полнолуние
    float gain;
    float neg;      // 1 — светлая тема
    vec4 hole0;     // места под текст (x, y, w, h в px)
    vec4 hole1;
    vec4 hole2;
    vec4 hole3;
};

float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) {
    vec2 q = mod(c, 8.0);
    return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0;
}
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
// кратеры: в каждой клетке сетки — не больше одного; чаша вниз, вал вверх
float pits(vec2 q, float seed, float many) {
    vec2 id = floor(q); float h = 0.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        vec2 k = id + vec2(float(i), float(j));
        float r = h2(k + seed);
        if (r > many) continue;
        vec2 o = k + 0.25 + 0.5 * vec2(h2(k + seed + 3.1), h2(k + seed + 7.7));
        float R = 0.18 + 0.30 * h2(k + seed + 11.0), d = length(q - o) / R;
        h += d < 1.0 ? -0.9 * R * (1.0 - d * d) : 0.0;
        h += 0.55 * R * exp(-pow((d - 1.05) / 0.22, 2.0));
    }
    return h;
}
float relief(vec2 u) {
    float k = 1.0 + 0.30 * dot(u, u);           // к краю диска кратеры сжимаются
    vec2 q = u * k;
    return 0.26 * pits(q * 2.1 + 4.3, 1.0, 0.75) + 0.13 * pits(q * 4.3 + 9.1, 21.0, 0.7) + 0.05 * vn(q * 9.0);
}
// моря видимой стороны: настоящие места, край рваный
float mare(vec2 u, float x, float y, float r) { return smoothstep(1.12, 0.80, length(u - vec2(x, y)) / r + 0.55 * (vn(u * 5.5 + 3.0) - 0.5)); }
float seas(vec2 u) {
    float s = max(mare(u, -0.30, -0.46, 0.30), mare(u, 0.17, -0.42, 0.20));      // Дождей, Ясности
    s = max(s, max(mare(u, 0.36, -0.14, 0.23), mare(u, 0.70, -0.30, 0.12)));       // Спокойствия, Кризисов
    s = max(s, max(mare(u, -0.62, -0.10, 0.30), mare(u, -0.42, 0.10, 0.24)));      // Океан Бурь
    s = max(s, max(mare(u, -0.20, 0.30, 0.20), mare(u, -0.56, 0.38, 0.13)));       // Облаков, Влажности
    return max(s, max(mare(u, 0.58, 0.10, 0.17), mare(u, 0.44, 0.27, 0.12)));      // Изобилия, Нектара
}
bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w; }

void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0), wh = floor(size / 2.0);
    vec2 p = vec2(c.x + 0.5 - (wh.x - 170.0), c.y + 0.5) - at.xy;
    float R = at.z, d = length(p), g = 0.0;
    vec3 l = vec3(sin(6.28318 * phase), -0.14, -cos(6.28318 * phase));
    float full = 0.5 - 0.5 * cos(6.28318 * phase);
    // звёзды: точки и редкие крестики
    float s = h2(c + 17.0);
    if (s > 0.9945) g = 0.6 + 0.6 * sin(time * (0.5 + 2.0 * fract(s * 913.0)) + s * 400.0);
    vec2 cell = floor(c / 30.0), m = cell * 30.0 + 6.0 + floor(18.0 * vec2(h2(cell + 2.0), h2(cell + 5.0)));
    vec2 q = abs(c - m);
    float tw = 1.5 + 1.2 * sin(time * 0.9 + 9.0 * h2(cell));
    if (h2(cell + 9.0) < 0.42 && min(q.x, q.y) < 0.5 && max(q.x, q.y) < tw) g = 1.0;
    // сияние с освещённой стороны
    float side = 0.5 + 0.5 * dot(normalize(p + 1e-3), normalize(vec2(l.x, -0.1))) * (1.0 - full) + 0.5 * full;
    if (d > R) { float h = 0.42 * full * side * exp(-(d - R) / 8.0); if (h > 0.04) g = max(g, h); }
    if (d < R + 1.6) g = 0.0;
    if (d < R) {
        vec2 u = p / R; float z = sqrt(max(0.0, 1.0 - dot(u, u)));
        const float e = 0.03;
        float h0 = relief(u), hx = relief(u + vec2(e, 0.0)), hy = relief(u + vec2(0.0, e));
        vec3 n = normalize(vec3(u - vec2(hx - h0, hy - h0) / e * 0.60, z));
        float sea = seas(u);
        vec2 ty = u - vec2(-0.14, 0.66); float td = length(ty);          // Тихо с лучами
        float rays = exp(-td * 2.6) * (0.4 + 0.6 * step(0.35, sin(atan(ty.y, ty.x) * 9.0 + 1.0))) + smoothstep(0.10, 0.05, td);
        float soft = smoothstep(-0.05, 0.16, dot(vec3(u, z), l));      // за терминатором темно, что бы ни торчало
        float v = soft * pow(clamp(dot(n, l), 0.0, 1.0), 0.55) * (0.86 + 0.30 * rays - 0.50 * sea * (1.0 - 0.5 * rays));
        // пепельный свет: тёмная сторона едва видна по краю
        float ash = d > R - 1.1 ? 0.30 : 0.0;
        g = neg > 0.5 ? (d > R - 1.1 ? 1.0 : clamp(0.95 - v, 0.0, 0.88)) : max(v, v < 0.05 ? ash : v);
    }
    if (inside(px, hole0) || inside(px, hole1) || inside(px, hole2) || inside(px, hole3)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
