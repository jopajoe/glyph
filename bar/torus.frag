#version 440
// Бублик в окне видеокарты (bar/PicGpu.qml): крутится тем быстрее, чем выше загрузка
// Точки 2x2 по матрице Байера 8x8. Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o torus.frag.qsb torus.frag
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
    vec2 rot;       // углы, рад
    vec3 at;        // центр и размер, клетки; x — от правого края картинки шириной 170
    vec4 hole0;     // места под текст (x, y, w, h в px)
    vec4 hole1;
};
vec3 turn(vec3 p) {
    float a = cos(rot.x), b = sin(rot.x), e = cos(rot.y), f = sin(rot.y);
    p.yz = vec2(a * p.y - b * p.z, b * p.y + a * p.z);
    p.xz = vec2(e * p.x - f * p.z, f * p.x + e * p.z);
    return p;
}
float sd(vec3 p) { p = turn(p); return length(vec2(length(p.xz) - 0.68, p.y)) - 0.31; }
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
    float s = h2(c + 17.0);
    if (s > 0.9952) g = 0.6 + 0.6 * sin(time * (0.5 + 2.0 * fract(s * 913.0)) + s * 400.0);
    vec2 p = vec2(x - (w - 170.0), y) - at.xy; vec2 uv = p / at.z;
    float r = length(uv), t = -1.2, near = 1.0; bool hit = false;
    if (r < 1.12) {
        for (int i = 0; i < 44; i++) {
            float d = sd(vec3(uv, t)); near = min(near, d);
            if (d < 0.004) { hit = true; break; }
            t += d * 0.9; if (t > 1.2) break;
        }
        if (near < 0.06) g = 0.0;
    }
    if (hit) {
        vec3 q = vec3(uv, t); vec2 e = vec2(0.01, 0.0);
        vec3 n = normalize(vec3(sd(q + e.xyy) - sd(q - e.xyy), sd(q + e.yxy) - sd(q - e.yxy), sd(q + e.yyx) - sd(q - e.yyx)));
        vec3 L = normalize(vec3(-0.5, -0.7, -0.55)), o = turn(q);
        float li = clamp(dot(n, L), 0.0, 1.0), sp = pow(clamp(dot(n, normalize(L + vec3(0, 0, -1))), 0.0, 1.0), 30.0);
        // сетка по телу: видно, что он крутится
        float A = atan(o.z, o.x) * 3.8197, B = atan(o.y, length(o.xz) - 0.68) * 1.9099;
        float gr = min(abs(fract(A) - 0.5), abs(fract(B) - 0.5));
        g = 0.07 + 0.84 * li + 0.5 * sp; if (gr < 0.05) g *= 0.55;
        g = neg > 0.5 ? clamp(1.05 - g * 0.9, 0.06, 1.0) : max(g, 0.05);
    }
    if (inside(px, hole0) || inside(px, hole1)) g = 0.0;
    fragColor = vec4(ink.rgb, 1.0) * step(bayer8(c), g * gain) * step(0.004, g) * qt_Opacity;
}
