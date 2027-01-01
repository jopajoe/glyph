.pragma library
// Страница словаря (bar/PicDict.qml): ответ Google или Викисловаря -> статья, как в бумажном словаре.
// Языки, алфавитный порядок слов и поиск в списке — тоже здесь; порядок тот же, что в bar/dictdata.py

var langs = [["en", "English"], ["ru", "Russian"], ["uk", "Ukrainian"], ["sr", "Serbian"], ["de", "German"], ["fr", "French"], ["es", "Spanish"], ["it", "Italian"],
    ["pt", "Portuguese"], ["pl", "Polish"], ["nl", "Dutch"], ["cs", "Czech"], ["sv", "Swedish"], ["fi", "Finnish"], ["el", "Greek"], ["tr", "Turkish"], ["ar", "Arabic"],
    ["he", "Hebrew"], ["hi", "Hindi"], ["zh-CN", "Chinese"], ["ja", "Japanese"], ["ko", "Korean"], ["id", "Indonesian"], ["vi", "Vietnamese"]];
var codes = langs.map(function (l) { return l[0]; });
function langName(c) { var l = langs.find(function (x) { return x[0].toLowerCase() === String(c).toLowerCase() || x[0] === "zh-CN" && String(c).toLowerCase() === "zh"; }); return l ? l[1] : c === "auto" ? "any" : String(c || "").toUpperCase(); }
function short(c) { return c === "zh-CN" ? "zh" : c; }

// ---- порядок слов ----
var fold = { "ł": "l", "ø": "o", "đ": "d", "ß": "ss", "ı": "i", "æ": "ae", "œ": "oe", "ё": "е", "ґ": "г\uffff", "є": "е\uffff", "і": "и\uffff", "ї": "и\uffff\uffff" };
function key(w) {
    var s = String(w || "").toLowerCase().replace(/[łøđßıæœёґєії]/g, function (c) { return fold[c]; });
    s = s.replace(/[\u30a1-\u30f6]/g, function (c) { return String.fromCharCode(c.charCodeAt(0) - 0x60); });        // катакана — как хирагана
    return /[а-яёђјљњћџ]/.test(s) ? s : s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").normalize("NFC");
}
// первая позиция, где ключ не меньше k
function seek(keys, k) { var a = 0, b = keys.length; while (a < b) { var m = (a + b) >> 1; if (keys[m] < k) a = m + 1; else b = m; } return a; }
// где слово в списке: { i, own } — own: его там нет, встаёт перед i
function place(list, w) {
    var k = key(w), i = seek(list.keys, k), low = String(w).toLowerCase();
    for (var j = i; j < list.keys.length && list.keys[j] === k; j++) if (list.words[j] === low || list.words[j] === w) return { i: j, own: false };
    return { i: i, own: true };
}
// самое частое слово, которое так начинается
function best(list, pre) {
    var k = key(pre), i = seek(list.keys, k), r = -1;
    for (var j = i; j < list.keys.length && list.keys[j].slice(0, k.length) === k; j++) if (r < 0 || list.rank[j] < list.rank[r]) r = j;
    return r < 0 ? "" : list.words[r];
}
function parse(text) {
    var o = { words: [], keys: [], rank: [] };
    String(text).split("\n").forEach(function (l) { var p = l.split("\t"); if (p.length > 1) { o.words.push(p[0]); o.rank.push(+p[1]); o.keys.push(p[2] || p[0]); } });
    return o;
}
function often(list, w) { if (!list) return ""; var p = place(list, w); if (p.own) return ""; var r = list.rank[p.i]; return r < 2000 ? "very common" : r < 8000 ? "common" : r < 22000 ? "less common" : "rare"; }
// буквы на обрезе: первая буква каждого раздела и где он начинается
function thumbs(list) {
    var out = [], last = "";
    for (var i = 0; i < list.keys.length; i++) {
        var c = list.keys[i].charAt(0), code = c.charCodeAt(0);
        if (code >= 0xAC00 && code < 0xD7A4) c = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".charAt(Math.floor((code - 0xAC00) / 588));
        else if (code >= 0x3041 && code < 0x3097) c = "あかさたなはまやらわ".charAt([0x304b, 0x3055, 0x305f, 0x306a, 0x306f, 0x307e, 0x3083, 0x3089, 0x308e].filter(function (x) { return code >= x; }).length);
        else if (code >= 0x3400 && code < 0xA000) c = "字";
        else if (code >= 0x3097 && code < 0x3400) continue;
        else if (list.keys[i].charAt(1) === "\uffff") c = list.words[i].charAt(0).toLowerCase();
        if (c !== last) { out.push({ c: c, i: i }); last = c; }
    }
    return out.length > 2 && out.length < 48 ? out : [];
}

// ---- статья ----
var parts = { adjective: "adj", adverb: "adv", pronoun: "pron", preposition: "prep", conjunction: "conj", interjection: "interj", abbreviation: "abbr", particle: "part", numeral: "num", "proper noun": "name", determiner: "det", "auxiliary verb": "verb" };
function part(p) { return parts[p] || p; }
function minor(w) { return /^(the|and|for|are|was|were|with|you|your|that|this|his|her|has|had|not|but|all|из|для|что|как|это|так|она|они|его|или|при|над|под|без)$/i.test(w); }
function strip(s) { s = String(s || ""); if (/[а-яё]/i.test(s)) s = s.replace(/[\u0300\u0301]/g, ""); return s.replace(/<[^>]*>/g, "").replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&amp;/g, "&"); }
function cap(t) { t = String(t || "").trim(); return t ? t[0].toUpperCase() + t.slice(1) + (/[.!?…。]$/.test(t) ? "" : ".") : ""; }
function main(d) { return d ? (d[0] || []).map(function (x) { return typeof x[0] === "string" ? x[0] : ""; }).join("").trim() : ""; }
function say(d, src) { var t = (d && d[0] || []).find(function (x) { return x[3] || x[2] && !x[0]; }); return t && t[3] ? t[3] : ""; }
function stems(t) { return String(t).toLowerCase().split(/[^a-zà-žа-яёіїєґ]+/).filter(function (x) { return x.length > 3; }).map(function (x) { return x.slice(0, Math.max(4, x.length - 2)); }); }
var small = ["with", "from", "that", "this", "have", "some", "someone", "something", "into", "which", "where", "when", "especially", "typically", "make", "cause", "person", "thing", "used", "other"].map(function (x) { return stems(x)[0]; });

// части речи: [{ pos, rows: [{ n, words: [..], back: [..], f: 1..3, ex, def }] }]
// Переводы с общим обратным переводом — одно значение; толкование и пример достаются тому значению, с чьими словами совпали
function entry(d, q, perPos, src) {
    var out = [], low = String(q || "").toLowerCase(), lead = main(d).toLowerCase();
    // Викисловарь: у каждого значения уже своё толкование и свой пример
    if (d && d.senses) return d.senses.filter(function (sn, i, a) { return !/^(proper noun|suffix|prefix)$/i.test(sn.pos) || a.every(function (x) { return /^(proper noun|suffix|prefix)$/i.test(x.pos); }); }).slice(0, 4).map(function (sn) {
        var seen = [];
        return { pos: String(sn.pos || "").toLowerCase(), more: [], top: 0, rows: sn.defs.filter(function (x) { var g = (x.gloss || "").toLowerCase(); if (!g || seen.indexOf(g) >= 0) return false; seen.push(g); return true; }).slice(0, perPos || 5)
            .map(function (x) {
                var full = x.text.replace(/[.]$/, ""), list = full.split(/\s*[;,]\s*/).map(function (w) { var v = w.split("/"); return v.length === 2 && same(v[0].toLowerCase(), v[1].toLowerCase()) ? v[0] : w; });
                // толкование — просто перечень слов: это и есть переводы
                var bare = list.every(function (w) { return w && !/[()]/.test(w) && w.split(/\s+/).length <= 2; });
                return { words: bare ? list.slice(0, 4).map(function (w, i) { return i ? w : w.toLowerCase() === x.gloss.toLowerCase() ? x.gloss : w; }) : [x.gloss], keys: [], back: [], f: 0, en: true, ex: strip(x.ex), def: bare || full.toLowerCase() === x.gloss.toLowerCase() ? "" : cap(x.text) };
            }) };
    }).reduce(function (o, g) {          // одна часть речи из разных статей — один список
        var t = o.find(function (v) { return v.pos === g.pos; }); if (t) t.rows = t.rows.concat(g.rows); else o.push(g); return o;
    }, []).filter(function (g) { return g.rows.length; });
    var bd = (d && d[1] || []).slice(0, 4), md = d && d[12] || [], ss = d && d[11] || [];
    bd.forEach(function (g) {
        var items = (g[2] || (g[1] || []).map(function (w) { return [w]; })).filter(function (e) { return e[0] && !/^.{1,2}\.$/.test(e[0]); });
        items = items.slice().sort(function (a, b) { return (b[3] || 0) - (a[3] || 0); });
        var rows = [];
        items.slice(0, 12).forEach(function (e) {
            var b = (e[1] || []).map(function (x) { return x.toLowerCase(); }).filter(function (x) { return x !== low && !same(x, low); });
            var hit = rows.find(function (r) { return r.words.length < 3 && b.filter(function (x) { return r.keys.indexOf(x) >= 0; }).length >= (Math.min(b.length, r.keys.length) > 2 ? 2 : 1); });
            if (hit) { hit.words.push(e[0]); b.forEach(function (x) { if (hit.keys.indexOf(x) < 0) hit.keys.push(x); }); return; }
            rows.push({ words: [e[0]], keys: b.slice(), back: b.slice(0, 3), f: (e[3] || 0) > 0.08 ? 3 : (e[3] || 0) > 0.008 ? 2 : 1, ex: "", def: "" });
        });
        // толкования той же части речи; у толкования и его синонимов общий номер
        var defs = [], mg = md.find(function (x) { return x[0] === g[0]; }), sg = ss.find(function (x) { return x[0] === g[0]; });
        (mg ? mg[1] || [] : []).slice(0, 8).forEach(function (x) {
            var syn = [];
            (sg ? sg[1] || [] : []).forEach(function (s) { if (x[1] && s[1] === x[1]) syn = syn.concat(s[0] || []); });
            defs.push({ t: strip(x[0]), ex: strip(x[2]), st: stems(strip(x[0]) + " " + syn.join(" ")).filter(function (w) { return small.indexOf(w) < 0; }), used: false });
        });
        // перевод с плашки — первым
        var li = rows.findIndex(function (r) { return r.words.some(function (w) { return w.toLowerCase() === lead; }); });
        if (li > 0) rows.unshift(rows.splice(li, 1)[0]);
        rows = rows.slice(0, perPos || 5);
        rows.forEach(function (r) {
            var ks = stems(r.keys.join(" ")).filter(function (w) { return small.indexOf(w) < 0; }), top = null, ts = 0;
            defs.forEach(function (x) { if (x.used) return; var n = ks.filter(function (w, i, a) { return a.indexOf(w) === i && x.st.indexOf(w) >= 0; }).length; if (n > ts) { ts = n; top = x; } });
            if (top) { top.used = true; r.def = cap(top.t); r.ex = top.ex; }
        });
        // главное значение осталось без толкования — ему первое: оно и в толкованиях, и в переводах главное
        if (src === "en" && li >= 0 && rows.length && !rows[0].def && defs.length && !defs[0].used) { rows[0].def = cap(defs[0].t); rows[0].ex = defs[0].ex; defs[0].used = true; }
        out.push({ pos: String(g[0] || ""), rows: rows, more: defs.filter(function (x) { return !x.used; }).map(function (x) { return { def: cap(x.t), ex: x.ex }; }), top: items.length && items[0][3] || 0 });
    });
    // толкования, к которым переводов нет
    md.forEach(function (g) {
        if (out.find(function (o) { return o.pos === String(g[0] || ""); })) return;
        out.push({ pos: String(g[0] || ""), rows: [], top: -1, more: (g[1] || []).slice(0, 4).map(function (x) { return { def: cap(strip(x[0])), ex: strip(x[2]) }; }) });
    });
    return out;
}
function same(a, b) { return a.replace(/our/g, "or") === b.replace(/our/g, "or"); }        // harbour и harbor — одно слово
// другие варианты перевода целиком (фразы и слова без статьи)
function others(d, max) {
    var m = main(d).toLowerCase(), out = [];
    if (d && d[5] && d[5].length === 1 && d[5][0] && d[5][0][2]) d[5][0][2].forEach(function (x) { var w = String(x[0] || "").trim(); if (w && w.toLowerCase() !== m && !out.some(function (v) { return v.toLowerCase() === w.toLowerCase(); })) out.push(w); });
    return out.slice(0, max || 4);
}
function close(d, max) { var out = []; (d && d[11] || []).forEach(function (g) { (g[1] || []).slice(0, 2).forEach(function (s) { (s[0] || []).slice(0, 6).forEach(function (w) { if (out.indexOf(w) < 0) out.push(w); }); }); }); return out.slice(0, max || 8); }
function examples(d, max) { return (d && d[13] && d[13][0] || []).map(function (x) { return strip(x[0]); }).filter(function (x) { return x.length > 12 && x.length < 90; }).slice(0, max || 3); }
// английское слово, по которому ищем остальные языки
function pivot(d, q, src, dst) {
    var w = src === "en" ? q : dst === "en" ? (d && d[1] && d[1][0] && d[1][0][1] && d[1][0][1][0] || main(d)) : "";
    w = String(w || "").trim().replace(/^(to|an?|the) /i, "").replace(/[.!?]$/, "").split(/[,;\/]/)[0].trim();
    return w && w.split(/\s+/).length <= 2 ? (w === w.toUpperCase() ? w : w.toLowerCase()) : "";
}

// Каким шрифтом писать: 0 — пиксельный Times; 1 — Terminus: в Times нет букв этого языка; 2 — системный (иероглифы, арабский, вьетнамский).
// Язык пишется одним шрифтом целиком, иначе в списке слова скачут
function faceOfScript(t) { return !/[a-zà-ž]/i.test(t); }
var byLang = { cs: 1, tr: 1, el: 1, uk: 1, vi: 2, ar: 2, he: 2, hi: 2, "zh-CN": 2, ja: 2, ko: 2 };
function face(t, lang) {
    if (/[\u0590-\u06ff\u0900-\u097f\u1ea0-\u1eff\u3040-\u30ff\u3400-\u9fff\uac00-\ud7a3ơư]/i.test(t)) return 2;
    if (/[\u0370-\u03ffґєіїđďřťğışİ]/i.test(t)) return 1;
    return byLang[lang] === 1 ? 1 : 0;
}
