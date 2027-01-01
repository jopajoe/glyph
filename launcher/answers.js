.pragma library
// Ответ на слово или фразу в лаунчере: перевод, значение, статья, программа — и какой из них главный.
// d — ответ словаря Google (массив), card — карточка webinfo.py (wiki, flat, pkg)

function norm(s) { return String(s || "").toLowerCase().replace(/ё/g, "е").replace(/\s*\(.*?\)\s*/g, " ").replace(/[^a-zа-яà-ž0-9]+/g, " ").trim(); }
function strip(s) { return String(s || "").replace(/<[^>]*>/g, "").replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&amp;/g, "&"); }
function main(d) { return d ? (d[0] || []).map(function (x) { return x[0] || ""; }).join("").trim() : ""; }

// переводы со всех частей речи: { w, pos, back, n: 1..3 — насколько частый }
function translations(d, max) {
    var out = [];
    (d && d[1] || []).forEach(function (g) {
        (g[2] || (g[1] || []).map(function (w) { return [w]; })).forEach(function (e) {
            var sc = e[3] || 0;
            out.push({ w: e[0], pos: String(g[0] || ""), back: (e[1] || []).slice(0, 3).join(", "), score: sc, n: sc > 0.08 ? 3 : sc > 0.008 ? 2 : 1 });
        });
    });
    var m = main(d).toLowerCase();
    return out.sort(function (a, b) { return ((b.w.toLowerCase() === m) - (a.w.toLowerCase() === m)) || b.score - a.score || (a.w < b.w ? -1 : 1); })
              .filter(function (x, i, a) { return a.findIndex(function (y) { return y.w === x.w; }) === i && !/^.{1,3}\.$/.test(x.w); }).slice(0, max || 6);
}
// значения: { pos, t, ex }
function defs(d, max) {
    var out = [];
    (d && d[12] || []).forEach(function (g) {
        (g[1] || []).slice(0, 3).forEach(function (x) { out.push({ pos: String(g[0] || ""), t: cap(strip(x[0])), ex: strip(x[2]) }); });
    });
    return out.slice(0, max || 6);
}
function cap(t) { t = String(t || "").trim(); return t ? t[0].toUpperCase() + t.slice(1) + (/[.!?…]$/.test(t) ? "" : ".") : ""; }
function examples(d, max) {
    return (d && d[13] && d[13][0] || []).map(function (x) { return strip(x[0]); }).filter(function (x) { return x.length > 8 && x.length < 110; }).slice(0, max || 2);
}
function synonyms(d, max) {
    var out = [];
    (d && d[11] || []).forEach(function (g) { (g[1] || []).forEach(function (s) { (s[0] || []).forEach(function (w) { if (out.indexOf(w) < 0) out.push(w); }); }); });
    return out.slice(0, max || 8);
}
function ipa(d) { var t = (d && d[0] || []).find(function (x) { return x[3]; }); return t ? t[3] : ""; }
function poses(d) { return (d && d[1] || []).concat(d && d[12] || []).map(function (g) { return String(g[0] || ""); }).filter(function (p, i, a) { return p && a.indexOf(p) === i; }).slice(0, 3); }

// статья правда про это: поиск Википедии на длинный вопрос отдаёт что попало (how do planes fly -> фильм How Do You Know).
// Больше половины слов вопроса должно встретиться в начале статьи
var small = " the and for how what why who when where which does did was were are is can you your not with from that this как что кто где когда почему зачем какой какая какие это для или ли чем ";
function fits(q, w) {
    if (!w) return false;
    var ws = norm(q).split(" ").filter(function (x) { return x.length > 2 && small.indexOf(" " + x + " ") < 0; });
    if (norm(q).split(" ").length < 2 || !ws.length) return norm(q).split(" ").length < 2 || norm(w.title) === norm(q);
    var ts = norm(w.title + " " + (w.desc || "") + " " + String(w.extract || "").slice(0, 700)).split(" ");
    var n = ws.filter(function (x) { var k = x.slice(0, Math.max(3, Math.min(5, x.length - 1))); return ts.some(function (t) { return t.slice(0, k.length) === k; }); }).length;
    return n / ws.length > 0.5;
}
// какие ответы есть: ["dict", "mean", "wiki", "pkg"]
function have(q, d, card) {
    var out = [], m = main(d);
    if (d && m && norm(m) !== norm(q)) out.push("dict");
    if (d && defs(d, 1).length) out.push("mean");
    if (card && card.wiki && card.wiki.extract && fits(q, card.wiki)) out.push("wiki");
    if (card && (card.flat || card.pkg)) out.push("pkg");
    return out;
}
// есть ли что показать под переводом, кроме самого перевода
function more(q, d, card) {
    var t = translations(d, 2);
    return t.length > 1 || t.length === 1 && t[0].w.toLowerCase() !== main(d).toLowerCase() || defs(d, 1).length > 0 || examples(d, 1).length > 0
        || !!(card && card.wiki && card.wiki.extract && fits(q, card.wiki));
}
// главный — первым. own — слово на языке пользователя: его не переводят, а объясняют
function order(q, d, card, own) {
    var h = have(q, d, card);
    if (h.length < 2) return h;
    var has = function (k) { return h.indexOf(k) >= 0; };
    var bd = d && d[1] && d[1][0] && d[1][0][1] && d[1][0][1][0] || "";
    var known = bd !== "" || has("mean"), lowQ = q[0] === q[0].toLowerCase();
    // словарь переводит с большой буквы — имя или место (saturn -> Сатурн)
    var head = bd || (lowQ ? main(d) : ""), proper = head !== "" && head[0] !== head[0].toLowerCase();
    var exact = has("wiki") && norm(card.wiki.title) === norm(q), many = norm(q).split(" ").length > 1;
    var soft = has("pkg") && (norm((card.flat || {}).name) === norm(q) || norm((card.pkg || {}).name) === norm(q));
    var first = exact && (proper || !known || many) ? "wiki"
              : soft && !known ? "pkg"
              : own && has("mean") ? "mean"
              : has("dict") && (known || !has("wiki") || !many) ? "dict"
              : has("wiki") ? "wiki" : h[0];
    return [first].concat(h.filter(function (k) { return k !== first; }));
}

// буфер обмена: знак Nerd Font по тому, что скопировано: картинка, ссылка, цвет, команда, текст
function clipSign(label, image) {
    const t = String(label || "").trim();
    return String.fromCodePoint(image ? 0xF02E9 : /^(https?:\/\/|www\.)\S+$/i.test(t) ? 0xF0337 : clipColor(t) ? 0xF03D8 : /^[\w.\/~-]+( \S+)* --?[a-z]/i.test(t) ? 0xF018D : 0xF027E);
}
function clipColor(label) { return /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.test(String(label || "").trim()); }
