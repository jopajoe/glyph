.pragma library
// Символы, которые есть в шрифте «Pixelated Times New Roman» (сгенерировано из файла шрифта).
// wrap(html): всё, чего в шрифте нет («», греческий, IPA, стрелки...), — мелким Terminus, чтобы запасной Times
// на 32 px не раздувал строки; знаки ударения (U+0300/U+0301) убираются.
var other = new RegExp("[^\\s\u0021-\u007e\u00a1-\u00a3\u00a5-\u00a6\u00b0-\u00b1\u00b5\u00bf-\u0101\u0104-\u010d\u0112-\u0113\u0116-\u011b\u0128-\u012b\u0139-\u013a\u0141-\u0144\u0147-\u0148\u014c-\u014d\u0152-\u0153\u015a-\u015d\u0160-\u0161\u0168-\u016b\u016e-\u016f\u0172-\u0173\u0176-\u017e\u0401\u0403\u040c-\u040e\u0410-\u0451\u0453\u045c-\u045e\u2013-\u2014\u2018-\u2019\u201c-\u201d\u2026\u20ac]+", "g");
function wrap(html, fam, px) {
    return String(html).replace(/[\u0300\u0301]/g, "").replace(/[«»„“”]/g, '"').split(/(<[^>]*>|&[#a-zA-Z0-9]+;)/).map(function (part, i) {
        if (i % 2 === 1) return part;
        return part.replace(other, function (m) { return "<span style=\"font-family:'" + fam + "'; font-size:" + px + "px\">" + m + "</span>"; });
    }).join("");
}
function esc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
