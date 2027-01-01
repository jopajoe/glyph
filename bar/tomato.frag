#version 440
// Помидор-таймер (bar/PicPomo.qml): налит на оставшееся время, деления вокруг — прошедшее
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o tomato.frag.qsb tomato.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;      // размер, px
    vec4 ink;       // цвет точек
    float gain;     // яркость всей картинки
    float neg;      // 1 — светлая тема
    float part;     // прошло, 0..1
    float fill;     // сколько ещё налито, 0..1
    vec3 at;        // центр и радиус, клетки; x — от правого края картинки шириной 170
    vec4 hole0;     // места под текст (x, y, w, h в px)
    vec4 hole1;
};

float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) {
    vec2 q = mod(c, 8.0);
    return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0;
}
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w; }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0), wh = floor(size / 2.0);
    float x = c.x + 0.5, y = c.y + 0.5, w = wh.x, h = wh.y, g = 0.0;
    vec2 p = vec2(x - (w - 170.0), y) - at.xy; float R = at.z;
    // деления
    float r = length(p), an = atan(p.x, -p.y) / 6.28318; an = an < 0.0 ? an + 1.0 : an;
    float k = floor(an * 60.0 + 0.5), ta = k / 60.0 * 6.28318; vec2 dir = vec2(sin(ta), -cos(ta));
    float big = mod(k, 5.0) < 0.5 ? 1.0 : 0.0, along = dot(p, dir), off = abs(dot(p, vec2(-dir.y, dir.x)));
    if (along > R + 5.0 - big * 1.5 && along < R + 9.0 && off < 0.75) g = mod(k, 60.0) / 60.0 < part || part >= 1.0 ? 1.0 : 0.25;
    // тело: приплюснутый шар с дольками
    vec2 u = vec2(p.x, (p.y - R * 0.10) / 0.86) / (R * 0.94);
    float lob = 1.0 - 0.035 * (1.0 - cos(u.x * 9.0)) * step(u.y, 0.0), rr = length(u) / lob;
    if (rr < 1.0) {
        float z = sqrt(1.0 - rr * rr); vec3 n = normalize(vec3(u.x + 0.16 * sin(u.x * 9.0) * z, u.y, z)), L = normalize(vec3(-0.55, -0.62, 0.56));
        float li = clamp(dot(n, L), 0.0, 1.0), sp = pow(clamp(dot(n, normalize(L + vec3(0, 0, 1))), 0.0, 1.0), 34.0);
        float body = 0.10 + 0.72 * li + 0.7 * sp, lv = 1.0 - 2.0 * fill + 0.03 * sin(u.x * 7.0 + time * 1.6);
        g = u.y > lv ? body : 0.05 + 0.10 * li;
        if (abs(u.y - lv) < 0.03 && fill > 0.01 && fill < 0.99) g = 1.0;
        if (rr > 0.965) g = 0.8;
        if (neg > 0.5 && rr <= 0.965) g = u.y > lv ? clamp(1.0 - body * 0.95, 0.05, 1.0) : 0.03;
    }
    // листья и хвостик
    vec2 q = p - vec2(0.0, -R * 0.66); float qa = atan(q.y * 1.9, q.x), ql = length(q * vec2(1.0, 1.9));
    float leaf = R * (0.20 + 0.36 * pow(abs(cos(qa * 2.5 + 0.35)), 1.6));
    if (ql < leaf + 1.6) g = 0.0;
    if (ql < leaf) g = 0.55 + 0.45 * step(0.0, sin(qa * 5.0 + 0.7));
    if (abs(p.x - 1.5 * sin(p.y * 0.2)) < 1.6 && p.y > -R * 1.02 && p.y < -R * 0.66) g = 1.0;
    if (inside(px, hole0) || inside(px, hole1)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
