#version 440
// Небо в окне погоды (bar/PicWeather.qml): 1-битная картинка точками 2x2, порядок точек — матрица Байера 8x8.
// Солнце или луна в настоящей фазе, объёмные тучи (шары, свет сверху), каждый день другие, дождь, снег, туман, молния, холмы.
// Массивов-констант нет: они не собираются под старый GLSL.
// Пересборка: /usr/lib/qt6/bin/qsb --qt6 -o weathersky.frag.qsb weathersky.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 size;        // размер, px
    vec4 ink;         // цвет точек
    float day;        // 1 день, 0 ночь
    float phase;      // фаза луны: 0 новолуние, 0.5 полнолуние
    vec3 orb;         // солнце/луна: центр и радиус в клетках, x — от правого края картинки шириной 170
    float cloud;      // размер тучи: 0 нет
    vec2 cloudAt;     // сдвиг тучи, клетки
    float cloud2;     // вторая туча позади: 0 нет
    float cseed;      // форма туч
    float rain;       // густота дождя 0..1
    float snow;       // густота снега 0..1
    float fog;        // туман 0..1
    float slant;      // наклон дождя
    float flash;      // молния 0..1
    float seed;       // форма молнии
    float gain;       // яркость всей картинки: через неё меняются сцены
    float neg;        // 1 — светлая тема: свет — чистая бумага, тень — точки, как в гравюре
    vec4 hole0;       // места под текст (x, y, w, h в px): точек там нет
    vec4 hole1;
    vec4 hole2;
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
float fbm(vec2 p) { return (vn(p) * 4.0 + vn(p * 2.03 + 7.1) * 2.0 + vn(p * 4.1 + 3.7)) / 7.0; }

// шар тучи: ближний к зрителю перекрывает; near — рядом с тучей (просвет вокруг неё)
void ball(vec2 p, float x, float y, float r, float k, inout float best, inout float li, inout float near) {
    r += 0.45 * sin(time * 0.7 + x * 0.37) * k;
    vec2 u = (p - vec2(x, y)) / r;
    float rr = dot(u, u);
    if (length(p - vec2(x, y)) < r + (2.0 - neg) / k) near = 1.0;
    if (rr >= 1.0) return;
    float z = sqrt(1.0 - rr), Z = z * r + r * 0.4 + y * 0.9;
    if (Z <= best) return;
    best = Z; li = clamp(dot(vec3(u, z), vec3(0.22, -0.80, 0.40)), 0.0, 1.0);
}
// туча: x — яркость или -1, y — рядом ли с ней. Форма из числа sd: ширина, высота, две вершины, шары в три ряда
float bump(float t, float c, float w) { float d = (t - c) / w; return exp(-d * d); }
vec2 cloudShade(vec2 p, float k, float sd) {
    float W = 62.0 + 24.0 * h1(sd + 1.3), H = 11.0 + 17.0 * h1(sd + 2.7), c1 = 0.26 + 0.48 * h1(sd + 3.1);
    float c2 = c1 < 0.5 ? c1 + 0.28 + 0.14 * h1(sd + 4.9) : c1 - 0.28 - 0.14 * h1(sd + 4.9), a2 = 0.25 + 0.60 * h1(sd + 5.3);
    if (abs(p.x - 113.0) > W * 0.5 + 6.0 || p.y > 52.0 || p.y < 36.0 - H - 18.0) return vec2(-1.0, 0.0);
    float best = -1e6, li = 0.0, near = 0.0;
    for (int i = 0; i < 14; i++) {
        float f = float(i), q = h1(sd + f * 1.7 + 11.0) - 0.5, t, x, y, r;
        if (i < 6) { t = f / 5.0; r = 5.5 + 5.5 * sin(3.14159 * t) + 2.0 * q; x = mix(-W * 0.5 + r, W * 0.5 - r, t); y = 46.0 - 0.45 * r + 1.5 * q; }
        else if (i < 11) {
            t = (f - 5.5) / 5.0 + 0.10 * q; float e = max(bump(t, c1, 0.24), a2 * bump(t, c2, 0.20));
            r = 6.5 + 5.5 * e + 3.0 * q; x = (t - 0.5) * W * 0.80; y = 41.0 - 0.55 * H * e - 2.0 * q;
        } else {
            float e = i == 13 ? a2 : 1.0; t = i == 13 ? c2 : c1 + (i == 11 ? 0.0 : 0.13 * sign(c2 - c1));
            r = (i == 12 ? 8.0 : 10.0) * (0.72 + 0.28 * e) + 3.5 * q; x = (t - 0.5) * W * 0.80; y = 38.0 - H * e * (i == 12 ? 0.72 : 1.0);
        }
        ball(p, 113.0 + x, y, r, k, best, li, near);
    }
    float base = 49.0 + 1.5 * sin(p.x * 0.35 + sd);
    if (best < -1e5 || p.y >= base) return vec2(-1.0, p.y < 48.0 ? near : 0.0);
    return vec2(clamp(0.06 + 1.06 * pow(li, 1.35) - 0.34 * smoothstep(34.0, 49.0, p.y), 0.06, 1.0), 1.0);
}
bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w; }

void main() {
    vec2 px = qt_TexCoord0 * size;
    vec2 c = floor(px / 2.0), wh = floor(size / 2.0);
    float ox = wh.x - 170.0, x = c.x - ox, y = c.y, h = wh.y;
    vec2 p = vec2(x, y);
    float air = smoothstep(44.0, 104.0, x);      // слева текст: там небо чистое
    float g = day > 0.5 ? 0.13 * air * smoothstep(0.0, h, y) : 0.0;
    if (g < 0.05) g = 0.0;

    // звёзды
    if (day < 0.5 && fog < 0.5) {
        float s = h2(c + 17.0);
        if (s > 0.9955 && y < h - 26.0) g = 0.55 + 0.6 * sin(time * (0.6 + 2.0 * h1(s * 91.0)) + s * 400.0);
    }
    // светило и сияние
    if (orb.z > 0.5) {
        vec2 q = p - orb.xy; float d = length(q), R = orb.z;
        if (day > 0.5) {
            float a = atan(q.y, q.x), ray = step(0.0, sin(a * 12.0 + time * 0.25));
            g = max(g, d < R ? 1.0 - neg : d < R + 2.0 - neg ? neg : air * (0.16 + 0.46 * ray) * exp(-(d - R) / (R * 0.95)));
        } else {
            g = max(g, d < R + 1.5 ? 0.0 : air * 0.20 * exp(-(d - R) / 9.0));
            if (d < R) {
                vec2 u = q / R; float z = sqrt(max(0.0, 1.0 - dot(u, u)));
                // рельеф: крупный и мелкий шум, свет — от солнца по фазе
                float e = 0.7, k = R * 0.22;
                float n0 = fbm(u * k + 5.0), nx = fbm(u * k + 5.0 + vec2(e * 0.25, 0.0)), ny = fbm(u * k + 5.0 + vec2(0.0, e * 0.25));
                vec3 n = vec3(u - vec2(nx - n0, ny - n0) * 2.4, z);
                vec3 l = vec3(sin(6.28318 * phase), -0.12, -cos(6.28318 * phase));
                float sea = smoothstep(0.42, 0.66, fbm(u * 1.7 + 11.3));
                float v = pow(clamp(dot(n, l), 0.0, 1.0), 0.75) * (1.30 - 0.60 * sea);
                g = neg > 0.5 ? (d > R - 1.1 ? 1.0 : clamp(0.92 - v, 0.0, 0.92)) : v < 0.05 ? 0.0 : v;
            }
        }
    }
    // холмы: дальние светлее, по гребню — линия
    float lift = snow > 0.0 ? 0.34 - 0.48 * neg : 0.0;     // снег на холмах
    for (int i = 0; i < 3; i++) {
        float f = float(i), hy = i == 0 ? h - 20.0 : i == 1 ? h - 13.0 : h - 6.0, am = i == 0 ? 7.0 : i == 1 ? 6.0 : 4.0;
        float fr = i == 0 ? 0.045 : i == 1 ? 0.07 : 0.05, ph = i == 0 ? 1.0 : i == 1 ? 3.4 : 0.4;
        float t = hy - am * sin(x * fr + ph) - am * 0.45 * sin(x * fr * 2.7 + ph * 2.0);
        float v = i == 0 ? 0.34 : i == 1 ? 0.16 : 0.0;
        if (y > t) g = i == 2 ? 0.0 : max(0.05, v + lift) * (1.0 - 0.6 * clamp((y - t) / 16.0, 0.0, 1.0)) + 0.25 * flash;
        if (i < 2 && y > t && y < t + 1.0) g = 0.75;
    }
    // дождь
    if (rain > 0.0) {
        float k = floor(x + y * slant), r = h1(k + 3.0);
        float lo = 66.0 + 44.0 * slant, hi = 152.0 + 44.0 * slant;
        if (cloud2 > 0.0) hi = 400.0;
        if (h1(k * 1.7 + 9.0) < rain && k > lo && k < hi && y > 44.0 && y < h - 6.0) {
            float per = 17.0 + 13.0 * r, v = mod(y - time * (46.0 + 34.0 * h1(k + 31.0)) + 97.0 * r, per);
            if (v < 3.0 + 4.0 * h1(k + 57.0)) g = max(g, h1(k + 71.0) < 0.35 ? 0.55 : 1.0);
        }
    }
    // снег: два слоя хлопьев
    for (int i = 0; i < 2; i++) {
        if (snow <= 0.0) break;
        float cs = i == 0 ? 9.0 : 13.0;
        vec2 q = vec2(x + 2.5 * sin(time * 0.6 + y * 0.09 + float(i) * 2.0), y - time * (i == 0 ? 7.0 : 11.0));
        vec2 id = floor(q / cs), f = floor(q - id * cs);
        float r = h2(id + float(i) * 31.0);
        if (r < snow && y > (cloud > 0.0 ? 46.0 : 0.0)) {
            vec2 at = 1.0 + floor(vec2(h1(r * 71.0), h1(r * 133.0)) * (cs - 3.0)), d = abs(f - at);
            if (i == 0 ? d.x + d.y < 0.5 : d.x + d.y < 1.5) g = 1.0;
        }
    }
    // молния
    if (flash > 0.05) {
        g += 0.22 * flash * step(y, h - 24.0);
        float bx = 112.0 + 26.0 * (vn(vec2(y * 0.11, seed)) - 0.5) + 9.0 * (vn(vec2(y * 0.45, seed + 4.0)) - 0.5);
        if (y > 46.0 && y < h - 14.0 && abs(x - bx) < 1.1) g = 1.0;
    }
    // тучи: дальняя тусклее
    float dr = 4.0 * sin(time * 0.10);
    if (cloud2 > 0.0) {
        vec2 s = cloudShade((p - vec2(168.0 - dr, 47.0)) / cloud2 + vec2(113.0, 49.0), cloud2, cseed + 40.0);
        if (s.x >= 0.0) g = neg > 0.5 ? 0.55 * (1.0 - s.x) : s.x * 0.55 + 0.25 * flash; else if (s.y > 0.5) g = neg;
    }
    if (cloud > 0.0) {
        vec2 s = cloudShade((p - vec2(113.0 + dr + cloudAt.x, 49.0 + cloudAt.y)) / cloud + vec2(113.0, 49.0), cloud, cseed);
        if (s.x >= 0.0) g = neg > 0.5 ? 0.95 * (1.0 - s.x) - 0.06 : s.x + 0.35 * flash; else if (s.y > 0.5) g = neg;
    }
    if (fog > 0.0) {
        float b = fbm(vec2(x * 0.018 - time * 0.05, y * 0.13)), b1 = fbm(vec2(x * 0.03 + time * 0.035 + 9.0, y * 0.22));
        g = mix(g * 0.45, 0.62, fog * smoothstep(0.46, 0.74, 0.6 * b + 0.4 * b1 + 0.10 * y / h) * mix(air, 1.0, smoothstep(h - 34.0, h - 14.0, y)));
        if (g < 0.05) g = 0.0;
    }
    if (inside(px, hole0) || inside(px, hole1) || inside(px, hole2)) g = 0.0;
    float on = step(bayer8(c), g * gain) * step(0.004, g);
    fragColor = vec4(ink.rgb, 1.0) * on * qt_Opacity;
}
