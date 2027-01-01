#version 440
// Радар в окне bluetooth (bar/PicBt.qml): луч, отзвуки за ним, круги от центра, устройства на орбитах и пакеты к ним
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o btradar.frag.qsb btradar.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;      // размер, px
    vec4 ink;       // цвет точек
    float gain;     // яркость всей картинки
    float on;       // адаптер включён 0..1
    float act;      // идёт поиск 0..1
    float n;        // подключённых устройств
    float seen;     // найденных, но не подключённых
    float pulse;    // удар баса 0..1, когда играет музыка
    vec3 at;        // центр и радиус, клетки; x — от правого края картинки шириной 170
    vec4 hole0;     // место под имя окна
};
const float TAU = 6.2831853;
float b2(vec2 a) { return 2.0 * abs(a.x - a.y) + a.y; }
float bayer8(vec2 c) {
    vec2 q = mod(c, 8.0);
    return (16.0 * b2(mod(q, 2.0)) + 4.0 * b2(mod(floor(q / 2.0), 2.0)) + b2(floor(q / 4.0)) + 0.5) / 64.0;
}
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w; }
// 1 — луч только что прошёл через этот угол, к следующему проходу спадает до 0
float after(float a) { return mod(a - time * 1.3, TAU) / TAU; }
void main() {
    vec2 px = qt_TexCoord0 * size, c = floor(px / 2.0), wh = floor(size / 2.0);
    vec2 p = vec2(c.x + 0.5 - (wh.x - 170.0), c.y + 0.5) - at.xy;
    float d = length(p), R = at.z, a = atan(p.y, p.x), g = 0.0;
    // ободок с делениями крутится навстречу лучу
    if (d > R + 1.6 && d < R + 5.0) {
        float k = mod(a + time * 0.10, TAU) / TAU * 48.0, big = step(mod(floor(k), 12.0), 0.5);
        if (fract(k) < 0.30 && d < R + 3.2 + 1.8 * big) g = mix(0.45, 1.0, big) * (0.4 + 0.6 * on);
    }
    if (d < R + 1.0) {
        float sw = after(a);
        g = (mix(0.26, 0.60, act) * pow(sw, 3.0) + 0.03) * on;
        // кольца: под музыку идут волной
        float dd = d + pulse * 1.4 * sin(a * 7.0 + time * 4.0) * smoothstep(3.0, 12.0, d) * step(d, R - 2.5);
        if (mod(dd, R / 3.0) < 0.9) g = max(g, 0.5 + 0.3 * pulse + 0.4 * sw * sw * on);
        if (min(abs(p.x), abs(p.y)) < 0.5) g = max(g, 0.22);
        // круги от центра
        for (int i = 0; i < 2; i++) {
            float q = fract(time * 0.28 + 0.5 * float(i));
            if (abs(d - q * R) < 0.8) g = max(g, (1.0 - q) * (0.35 + 0.65 * step(0.5, n)) * on);
        }
        // отзвуки: случайные точки вспыхивают за лучом и гаснут
        vec2 id = floor((p + 64.0) / 5.0), o = (id + 0.5) * 5.0 - 64.0;
        float oa = atan(o.y, o.x), turn = floor((time * 1.3 - oa) / TAU), r = h2(id + turn * 7.3);
        vec2 e = floor(p) - floor(o + 3.0 * (vec2(h1(r * 71.0), h1(r * 133.0)) - 0.5));
        if (on > 0.5 && r > mix(0.94, 0.84, act) && length(o) < R - 4.0 && max(abs(e.x), abs(e.y)) < (r > 0.97 ? 1.5 : 0.5)) g = max(g, 1.25 * pow(after(oa), 2.0));
        if (on > 0.5 && sw > 0.985) g = 1.0;
        // найденные рядом: квадратики, загораются от луча
        for (int i = 0; i < 6; i++) {
            float fi = float(i); if (fi >= seen) break;
            float t = 2.2 + fi * 2.4; vec2 q = abs(floor(p) - floor(vec2(cos(t), sin(t)) * R * (0.50 + 0.30 * h1(fi + 4.0))));
            float m = max(q.x, q.y), f = pow(after(t), 1.5);
            if (m < 3.5) g = m < 0.5 || m > 1.5 && m < 2.5 ? 0.25 + 0.9 * f : 0.0;
        }
        // подключённые: плывут по орбитам, к ним бегут пакеты, от луча расходится кольцо
        for (int i = 0; i < 5; i++) {
            float fi = float(i); if (fi >= n) break;
            float t = 0.9 + fi * 2.13 + time * (mod(fi, 2.0) < 0.5 ? 0.11 : -0.08), rr = R * (0.58 + 0.20 * mod(fi, 2.0)) + 1.5 * sin(time * 0.8 + fi);
            vec2 q = vec2(cos(t), sin(t)) * rr; float u = dot(p, q) / rr, side = abs(p.x * q.y - p.y * q.x) / rr, e = length(p - q), f = after(t);
            if (u > 4.0 && u < rr - 5.0 && side < 1.4) { float run = mod(u - time * 11.0, 10.0); g = side < 0.9 ? (run < 3.0 ? 1.0 : mod(floor(u), 3.0) < 0.5 ? 0.8 : 0.0) : 0.0; }
            float w = 4.5 + 9.0 * (1.0 - f);
            if (abs(e - w) < 0.8 && e > 5.0) g = max(g, pow(f, 2.0));
            float core = 2.9 + 1.0 * pow(f, 6.0) + 1.3 * pulse;
            if (e < core + 2.6) g = e < core ? 1.0 : e > core + 1.5 ? 0.75 : 0.0;
        }
        if (d < 4.2) g = d < 2.4 + 0.8 * pulse + 0.4 * sin(time * 2.2) * on ? 1.0 : 0.0;
        if (d > R - 0.2) g = 1.0;
    }
    if (inside(px, hole0)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
