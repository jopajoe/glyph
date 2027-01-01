// Quickshell: запуск приложений в стиле бара (ASCII-рамка, проявление из шума).
// Часть общей оболочки (shell.qml, запуск qs-run)
// Показать/скрыть: qs ipc call launcher toggle
//
// Поиск по названию, описанию и ключевым словам; понимает русскую раскладку («ашкуащч» = firefox),
// первые буквы слов («vsc» = Visual Studio Code) и пропущенные буквы. Без запроса — сначала самые запускаемые.
// Калькулятор: "2+2*3", "sqrt 2", "15% * 200", "=pi" — ответ первой строкой, Enter копирует.
// Валюты: "100 usd", "100 usd rub", "100$ в рублях", "€20 to rsd" — курсы open.er-api.com (кэш 6 ч).
// Клавиши: ↑/↓ / Tab — выбор, Enter — запустить, Backspace — стереть (Ctrl — всё),
// ←/→ — курсор (Ctrl — по словам, Shift — выделение), Home/End, Ctrl+A/C/X/V — выделить/копировать/вырезать/вставить,
// Esc — очистить запрос, потом закрыть. Мышь: наведение выбирает, клик запускает, колесо листает.

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import "../common"
import "../common/tz.js" as Tz
import "../common/pxtimes.js" as Px
import "answers.js" as Ans

Scope {
    id: root

    // ---- стиль (как в остальных окнах) ----
    readonly property string fontName: Settings.mono
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#8a8a8a")
    readonly property int cols: 100         // ширина окна в символах
    readonly property int previewCols: 40   // панель предпросмотра справа (режимы ; и :)
    readonly property int visRows: big ? bigSlots : 10       // строк списка
    readonly property int dictCols: 54      // панель словарной статьи (шире: статья длинная)
    readonly property var fxDefaults: ["USD", "EUR", "RUB"]   // во что переводить, если валюта не указана
    function scramble(str, p) { return Fx.scramble(str, p, "launcher"); }
    // вид «TUI в терминале» (Settings → Apps → launcher → style): рамка со скруглением как у окон Hyprland,
    // секции с подписями, приглашение шелла, номера строк, статусная строка с подсказками клавиш,
    // полоса прокрутки на стенке рамки; classic — прежний вид.
    // big (по умолчанию) — выбранное крупно на белой плашке, под ней список (BigView.qml); рамка и приглашение — от tui.
    // card — слева список, справа карточка выбранного (CardView.qml); ответы, картинки точками и подробности у них общие
    readonly property bool tui: Settings.launcher("style") !== "classic"
    readonly property bool paned: Settings.launcher("style") === "card"
    readonly property bool big: paned || Settings.launcher("style") === "big"
    property real cardHead: 540             // сколько места у строки поиска в стиле card (задаёт CardView)
    property int bigSlots: 8                // сколько строк списка видно (задаёт BigList)
    property real bigExtra: 0               // насколько окну можно вырасти вниз
    readonly property real headW: 20 + prompt.implicitWidth + qMeasure.implicitWidth + 24
    // колонка номеров строк: всегда под 3 цифры — от числа результатов не зависит, иначе при смене запроса
    // (9 -> 102 результата) колонка расширялась и все строки съезжали вбок
    readonly property real gut: tui ? Math.ceil(4.5 * numProbe.width) : 0
    TextMetrics { id: numProbe; font.family: root.fontName; font.pixelSize: 16; font.bold: true; text: "0" }
    readonly property string userHost: (Quickshell.env("USER") || "user") + "@" + (hostFile.text().trim() || "glyph")
    FileView { id: hostFile; path: "/etc/hostname" }
    // знак приглашения — как у шелла пользователя ($SHELL): zsh — %, bash/sh — $, fish/nushell — >
    readonly property string promptChar: {
        const sh = String(Quickshell.env("SHELL") || "").split("/").pop();
        return ({ zsh: "%", fish: ">", nu: ">", nushell: ">", elvish: ">", xonsh: "$" })[sh] || "$";
    }
    readonly property string modeName: ({ help: "help", clip: "clipboard", sym: "symbols", cmd: "command", web: "web", file: "files" })[mode] || "run"
    // путь в приглашении — только настоящий: в поиске файлов — папка выбранного файла, иначе домашняя
    readonly property string modePath: mode === "file" && selRow && selRow.kind === "file" ? selRow.desc : "~"
    function escH(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

    // ---- состояние ----
    property bool open: false
    property string query: ""
    property int sel: 0
    property int top: 0                     // первая видимая строка
    property var hoverPos: null             // мышь выбирает только после того, как сдвинулась

    // ---- сколько раз запускали (порядок без запроса) ----
    property var usage: ({})
    // сортировка берёт снимок счётчиков на момент открытия: иначе запуск приложения тут же
    // пересортировывал список, и пока окно закрывается, подсветка прыгала на соседнюю строку
    property var usageView: ({})
    property bool usageInit: false
    FileView {
        id: usageFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-launcher.json"
        printErrors: false
        // порядок списка берётся отсюда только первый раз, дальше его обновляет show():
        // иначе запись после запуска пересортировала бы список прямо в анимации закрытия
        onLoaded: {
            try { root.usage = JSON.parse(text()) || {}; } catch (e) {}
            if (!root.usageInit && !root.open) { root.usageInit = true; root.usageView = root.usage; }
        }
    }
    function bump(id) {
        const u = Object.assign({}, usage);
        u[id] = (u[id] || 0) + 1;
        u._t = Object.assign({}, u._t, { [id]: Date.now() });   // когда запускали последний раз
        usage = u;
        usageFile.setText(JSON.stringify(u));
    }

    // ---- приложения ----
    function nameCmp(a, b) {
        const x = String(a.name).toLowerCase(), y = String(b.name).toLowerCase();
        return x < y ? -1 : x > y ? 1 : 0;
    }
    readonly property var apps: DesktopEntries.applications.values
        .filter(e => e && !e.noDisplay && e.name)
        .sort((a, b) => root.nameCmp(a, b))

    // ---- поиск ----
    readonly property string ruKeys: "йцукенгшщзхъфывапролджэячсмитьбю"
    readonly property string enKeys: "qwertyuiop[]asdfghjkl;'zxcvbnm,."
    function ruToEn(s) {
        let o = "";
        for (const ch of s) { const i = ruKeys.indexOf(ch); o += i >= 0 ? enKeys[i] : ch; }
        return o;
    }
    // пропущенные буквы: "tlgrm" -> telegram, "evsum" -> everlasting summer. Начинать надо с начала слова, и в следующее
    // слово переходить тоже с его первой буквы — иначе "ass" находило whAtSapp deSktop и dwArf fortreSS
    function subseq(v, q) {
        const ws = v.split(/[^\p{L}\p{N}]+/u).filter(w => w);
        const go = (wi, j) => {   // с j-й буквы запроса, слова начиная с wi
            for (let w = wi; w < ws.length; w++) {
                if (ws[w][0] !== q[j]) continue;
                let k = j + 1;
                if (k === q.length) return true;
                if (go(w + 1, k)) return true;
                for (let i = 1; i < ws[w].length; i++) if (ws[w][i] === q[k]) {
                    if (++k === q.length) return true;
                    if (go(w + 1, k)) return true;
                }
            }
            return false;
        };
        q = q.replace(/[^\p{L}\p{N}]+/gu, "");
        return q.length > 0 && go(0, 0);
    }
    // первые буквы слов: "vsc" -> "Visual Studio Code"
    function initials(v) {
        return v.split(/[^\p{L}\p{N}]+/u).filter(w => w).map(w => w[0]).join("");
    }
    // { score (меньше — лучше), at, len } — at/len подсветка в названии (-1 — нет)
    function scoreOf(e, q) {
        const name = e.name.toLowerCase();
        let best = null;
        const put = (s, at, len) => { if (!best || s < best.score) best = { score: s, at: at, len: len }; };
        for (const x of [q, ruToEn(q)]) {
            if (!x) continue;
            const at = name.indexOf(x);
            if (at === 0) put(0, 0, x.length);
            else if (at > 0) put(/[^\p{L}\p{N}]/u.test(name[at - 1]) ? 1 : 2, at, x.length);
            if (x.length > 1 && initials(name).startsWith(x)) put(1.5, -1, 0);
            const more = [e.genericName, (e.keywords || []).join(" "), e.id, e.comment];
            for (let k = 0; k < more.length; k++)
                if (String(more[k] || "").toLowerCase().includes(x)) put(3 + k, -1, 0);
            if (x.length > 2 && subseq(name, x)) put(8, -1, 0);
        }
        // ничего не нашлось — может, опечатка: "telegrem", "spotfy", "дискорд" в чужой раскладке
        if (!best) for (const x of [q, ruToEn(q)]) if (x && typoMatch(name, x)) { put(9, -1, 0); break; }
        return best;
    }
    // расстояние Дамерау–Левенштейна (замена, вставка, удаление, перестановка соседних букв);
    // больше max — сразу max + 1
    function editDist(a, b, max) {
        if (Math.abs(a.length - b.length) > max) return max + 1;
        let prev2 = null, prev = [];
        for (let j = 0; j <= b.length; j++) prev.push(j);
        for (let i = 1; i <= a.length; i++) {
            const cur = [i];
            let rowMin = i;
            for (let j = 1; j <= b.length; j++) {
                let v = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
                if (prev2 && i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) v = Math.min(v, prev2[j - 2] + 1);
                cur.push(v);
                if (v < rowMin) rowMin = v;
            }
            if (rowMin > max) return max + 1;
            prev2 = prev; prev = cur;
        }
        return prev[b.length];
    }
    // опечатка в начале названия или в одном из слов: до 4-6 букв — одна ошибка, длиннее — две
    function typoMatch(name, q) {
        if (q.length < 4) return false;
        const max = q.length >= 7 ? 2 : 1;
        const words = [name].concat(name.split(/[^\p{L}\p{N}]+/u).filter(w => w.length >= 3));
        for (const w of words)
            if (editDist(q, w.slice(0, q.length), max) <= max || editDist(q, w, max) <= max) return true;
        return false;
    }
    // ================= калькулятор =================
    // свой разбор выражения (без eval): + - * / ^ mod !, скобки, проценты, функции, константы, ans,
    // неявное умножение, 0x/0b/0o, "x" как умножение, "in hex|bin|oct", единицы измерения ("10 km in mi")
    readonly property var calcFns: ({
        sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, exp: Math.exp,
        sin: Math.sin, cos: Math.cos, tan: Math.tan, asin: Math.asin, acos: Math.acos, atan: Math.atan,
        ln: Math.log, log: Math.log10, lg: Math.log10, log2: Math.log2, round: Math.round, floor: Math.floor, ceil: Math.ceil
    })
    readonly property var calcConsts: ({ pi: Math.PI, e: Math.E, tau: 2 * Math.PI, deg: Math.PI / 180 })
    property real lastAns: 0                 // ans — последний скопированный результат
    function fact(n) {
        if (n < 0 || n !== Math.floor(n) || n > 170) return NaN;
        let r = 1; for (let i = 2; i <= n; i++) r *= i; return r;
    }
    // { value, ops } или null; ops — сколько было операций/функций (голое число — не пример)
    function calc(src) {
        let s = String(src).trim();
        if (s.startsWith("=")) s = s.slice(1);
        s = s.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/\*\*/g, "^")
             .replace(/(\d|\))\s*[xх]\s*(?=[\d(.])/g, "$1*")      // 2x3, 2 х 3 (но не 0x1f)
             .replace(/(\d),(\d)/g, "$1.$2");
        const toks = [];
        let i = 0, ops = 0;
        while (i < s.length) {
            const c = s[i];
            if (c === " ") { i++; continue; }
            const base = s.slice(i).match(/^0([xbo])([0-9a-f]+)/i);
            if (base) {
                const v = parseInt(base[2], { x: 16, b: 2, o: 8 }[base[1].toLowerCase()]);
                if (isNaN(v)) return null;
                toks.push({ t: "n", v: v }); ops++;         // 0xff — уже пример (перевод в десятичное)
                i += base[0].length; continue;
            }
            if (/[0-9.]/.test(c)) {
                let j = i;
                while (j < s.length && /[0-9.]/.test(s[j])) j++;
                let t = s.slice(i, j);
                if (!/^(\d+\.?\d*|\.\d+)$/.test(t)) return null;
                // 1e6, 2.5e-3
                const ex = s.slice(j).match(/^e([+-]?\d+)/i);
                if (ex) { t += "e" + ex[1]; j += ex[0].length; }
                toks.push({ t: "n", v: parseFloat(t) });
                i = j; continue;
            }
            if (/[a-z]/i.test(c)) {
                let j = i;
                while (j < s.length && /[a-z0-9]/i.test(s[j])) j++;
                const id = s.slice(i, j).toLowerCase();
                if (id === "mod") { ops++; toks.push({ t: "op", v: "mod" }); i = j; continue; }
                if (id === "ans") { toks.push({ t: "n", v: lastAns }); i = j; continue; }
                if (calcFns[id] === undefined && calcConsts[id] === undefined) return null;
                if (calcFns[id] !== undefined) ops++;
                toks.push({ t: "id", v: id });
                i = j; continue;
            }
            if ("+-*/^%()!".includes(c)) {
                if (c !== "(" && c !== ")") ops++;
                toks.push({ t: "op", v: c });
                i++; continue;
            }
            return null;   // любой другой символ — не пример
        }
        if (!toks.length) return null;
        let p = 0, lastPct = false;
        const peek = () => toks[p];
        const isOp = (t, v) => t && t.t === "op" && t.v === v;
        function expr() {
            let v = term();
            while (isOp(peek(), "+") || isOp(peek(), "-")) {
                const o = toks[p++].v;
                lastPct = false;
                const r = term();
                // 200 + 15% = 230: процент справа — от левой части
                const d = lastPct ? v * r : r;
                v = o === "+" ? v + d : v - d;
                lastPct = false;
            }
            return v;
        }
        function term() {
            let v = unary();
            for (;;) {
                const t = peek();
                if (isOp(t, "*") || isOp(t, "/") || isOp(t, "mod")) {
                    p++;
                    const r = unary();
                    v = t.v === "*" ? v * r : t.v === "/" ? v / r : ((v % r) + r) % r;
                    lastPct = false;
                } else if (t && (t.t === "id" || isOp(t, "("))) {
                    ops++;                 // неявное умножение: 2pi, 3(4+1); "2 2" — не пример
                    v *= unary();
                    lastPct = false;
                } else break;
            }
            return v;
        }
        function unary() {
            if (isOp(peek(), "-")) { p++; return -unary(); }
            if (isOp(peek(), "+")) { p++; return unary(); }
            return power();
        }
        function power() {
            const b = postfix();
            if (isOp(peek(), "^")) { p++; lastPct = false; return Math.pow(b, unary()); }
            return b;
        }
        function postfix() {
            let v = primary();
            lastPct = false;
            for (;;) {
                if (isOp(peek(), "%")) { p++; v /= 100; lastPct = true; }
                else if (isOp(peek(), "!")) { p++; v = fact(v); }
                else break;
            }
            return v;
        }
        function primary() {
            const t = toks[p++];
            if (!t) throw "end";
            if (t.t === "n") return t.v;
            if (t.t === "id") {
                if (calcConsts[t.v] !== undefined) return calcConsts[t.v];
                return calcFns[t.v](unary());
            }
            if (isOp(t, "(")) {
                const v = expr();
                if (p < toks.length && !isOp(toks[p], ")")) throw "paren";
                p++;                       // незакрытая скобка в конце — прощаем: "(2+3"
                return v;
            }
            throw "token";
        }
        try {
            const v = expr();
            if (p < toks.length || !isFinite(v)) return null;
            return { value: v, ops: ops };
        } catch (e) { return null; }
    }
    function fmtNum(x) { return String(parseFloat(x.toPrecision(12))); }
    // для глаз: 1 234 567.89 (копируется без пробелов)
    function prettyNum(str) {
        if (/e/i.test(str)) return str;
        const m = str.match(/^(-?)(\d+)(\.\d+)?$/);
        if (!m || m[2].length < 5) return str;
        return m[1] + m[2].replace(/\B(?=(\d{3})+(?!\d))/g, " ") + (m[3] || "");
    }

    // ---- единицы: "10 km in mi", "5кг в фунтах", "100 f to c", "1.5 gb in mb" ----
    // [категория, множитель к базовой единице]; температура — отдельно
    readonly property var units: ({
        mm: ["len", 0.001], cm: ["len", 0.01], m: ["len", 1], km: ["len", 1000], in: ["len", 0.0254], inch: ["len", 0.0254],
        ft: ["len", 0.3048], yd: ["len", 0.9144], mi: ["len", 1609.344], nmi: ["len", 1852],
        "мм": ["len", 0.001], "см": ["len", 0.01], "м": ["len", 1], "км": ["len", 1000], "миль": ["len", 1609.344], "мили": ["len", 1609.344],
        mg: ["mass", 1e-6], g: ["mass", 0.001], kg: ["mass", 1], t: ["mass", 1000], oz: ["mass", 0.028349523125], lb: ["mass", 0.45359237], lbs: ["mass", 0.45359237],
        "мг": ["mass", 1e-6], "г": ["mass", 0.001], "кг": ["mass", 1], "т": ["mass", 1000], "фунт": ["mass", 0.45359237], "фунтах": ["mass", 0.45359237], "фунты": ["mass", 0.45359237],
        ms: ["time", 0.001], s: ["time", 1], sec: ["time", 1], min: ["time", 60], h: ["time", 3600], hr: ["time", 3600], d: ["time", 86400], day: ["time", 86400],
        days: ["time", 86400], week: ["time", 604800], weeks: ["time", 604800], year: ["time", 31557600],
        "с": ["time", 1], "сек": ["time", 1], "мин": ["time", 60], "ч": ["time", 3600], "час": ["time", 3600], "часах": ["time", 3600], "минутах": ["time", 60], "сут": ["time", 86400], "дней": ["time", 86400],
        b: ["data", 1], kb: ["data", 1e3], mb: ["data", 1e6], gb: ["data", 1e9], tb: ["data", 1e12],
        kib: ["data", 1024], mib: ["data", 1048576], gib: ["data", 1073741824], tib: ["data", 1099511627776],
        "кб": ["data", 1e3], "мб": ["data", 1e6], "гб": ["data", 1e9], "тб": ["data", 1e12],
        "m/s": ["speed", 1], "km/h": ["speed", 1 / 3.6], kmh: ["speed", 1 / 3.6], mph: ["speed", 0.44704], kn: ["speed", 0.514444], "км/ч": ["speed", 1 / 3.6],
        ml: ["vol", 0.001], l: ["vol", 1], gal: ["vol", 3.785411784], "мл": ["vol", 0.001], "л": ["vol", 1],
        c: ["temp", 0], "°c": ["temp", 0], f: ["temp", 0], "°f": ["temp", 0], k: ["temp", 0]
    })
    // словами — то же самое
    readonly property var unitAlias: ({
        mile: "mi", miles: "mi", foot: "ft", feet: "ft", inches: "in", yard: "yd", yards: "yd", meter: "m", meters: "m", metre: "m", metres: "m",
        kilometer: "km", kilometers: "km", kilometre: "km", kilometres: "km", centimeters: "cm", millimeters: "mm", pound: "lb", pounds: "lb",
        ounce: "oz", ounces: "oz", gram: "g", grams: "g", kilogram: "kg", kilograms: "kg", ton: "t", tons: "t", second: "s", seconds: "s",
        minute: "min", minutes: "min", hour: "h", hours: "h", years: "year", liter: "l", liters: "l", litre: "l", litres: "l", gallon: "gal", gallons: "gal",
        celsius: "c", fahrenheit: "f", kelvin: "k", "футы": "ft", "футах": "ft", "футов": "ft", "фут": "ft", "дюйм": "in", "дюймы": "in", "дюймов": "in", "дюймах": "in",
        "милях": "mi", "метры": "m", "метров": "m", "метрах": "m", "километры": "km", "километров": "km", "километрах": "km", "фунтов": "lb",
        "часы": "h", "часов": "h", "минуты": "min", "минут": "min", "секунды": "s", "секунд": "s", "секундах": "s", "литры": "l", "литров": "l", "литрах": "l",
        "цельсия": "c", "фаренгейта": "f"
    })
    function tempConv(v, a, b) {
        a = a.replace("°", ""); b = b.replace("°", "");
        const c = a === "c" ? v : a === "f" ? (v - 32) * 5 / 9 : v - 273.15;
        return b === "c" ? c : b === "f" ? c * 9 / 5 + 32 : c + 273.15;
    }
    function unitRows(q) {
        const m = q.trim().toLowerCase().match(/^(-?[\d.,]+)\s*([a-zа-яё°\/]+)\s+(?:in|to|в|во|->|=)\s+([a-zа-яё°\/]+)$/);
        if (!m) return [];
        const v = parseFloat(m[1].replace(",", "."));
        const ua = units[unitAlias[m[2]] || m[2]], ub = units[unitAlias[m[3]] || m[3]];
        if (isNaN(v) || !ua || !ub || ua[0] !== ub[0]) return [];
        const r = ua[0] === "temp" ? tempConv(v, unitAlias[m[2]] || m[2], unitAlias[m[3]] || m[3]) : v * ua[1] / ub[1];
        const out = String(parseFloat(r.toPrecision(8)));   // 6.2137119 mi, без хвоста из 12 знаков
        return [{ kind: "calc", label: "= " + prettyNum(out) + " " + m[3], desc: m[1] + " " + m[2] + " -> " + m[3], copy: out, at: -1, len: 0 }];
    }

    function calcRows(q) {
        const u = unitRows(q);
        if (u.length) return u;
        // "255 in hex", "0xff to bin", "1010b"... — результат в другой системе счисления
        let tail = "";
        const bm = q.match(/\s+(?:in|to|в)\s+(hex|bin|oct|dec)\s*$/i);
        if (bm) { tail = bm[1].toLowerCase(); q = q.slice(0, bm.index); }
        if (!/\d/.test(q) && !q.startsWith("=") && !/\bans\b/i.test(q)) return [];
        const r = calc(q);
        if (!r || (r.ops === 0 && !q.startsWith("=") && !tail)) return [];
        const v = fmtNum(r.value);
        const rows = [];
        const isInt = Number.isInteger(r.value) && Math.abs(r.value) < 2 ** 53;
        if (tail && tail !== "dec" && isInt) {
            const pre = { hex: "0x", bin: "0b", oct: "0o" }[tail];
            const sv = (r.value < 0 ? "-" : "") + pre + Math.abs(r.value).toString({ hex: 16, bin: 2, oct: 8 }[tail]);
            rows.push({ kind: "calc", label: "= " + sv, desc: "= " + prettyNum(v), copy: sv, ans: r.value, at: -1, len: 0 });
        } else {
            // целое — заодно покажем hex/bin в описании, если ввод был в другой системе
            const desc = isInt && /0[xbo]/i.test(q) ? "0x" + Math.abs(r.value).toString(16) + "  0b" + Math.abs(r.value).toString(2).slice(-24)
                       : "calculator";
            rows.push({ kind: "calc", label: "= " + prettyNum(v), desc: desc, copy: v, ans: r.value, at: -1, len: 0 });
        }
        return rows;
    }

    // ================= валюты =================
    property var rates: null          // { USD: 1, EUR: 0.9, ... } относительно USD
    property real ratesUpd: 0         // когда курсы обновил источник (unix, с)
    property real ratesFetched: 0     // когда мы их скачали (unix, с)
    property bool ratesBusy: false
    FileView {
        id: ratesFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/qs-launcher-rates.json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(text());
                if (o && o.rates) { root.rates = o.rates; root.ratesUpd = o.upd || 0; root.ratesFetched = o.fetched || 0; }
            } catch (e) {}
        }
    }
    // у XMLHttpRequest в QML нет timeout: через ms обрываем сами, обработчик получит DONE со статусом 0
    function xhrLimit(x, ms) {
        const t = Qt.createQmlObject("import QtQuick; Timer { running: true }", root);
        t.interval = ms;
        t.triggered.connect(() => { if (x.readyState !== XMLHttpRequest.DONE) x.abort(); t.destroy(); });
    }
    function refreshRates() {
        if (ratesBusy || (rates && Date.now() / 1000 - ratesFetched < 6 * 3600)) return;
        ratesBusy = true;
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return;
            root.ratesBusy = false;
            try {
                const d = x.status === 200 ? JSON.parse(x.responseText) : null;
                if (d && d.result === "success" && d.rates) {
                    root.rates = d.rates;
                    root.ratesUpd = d.time_last_update_unix || Date.now() / 1000;
                    root.ratesFetched = Date.now() / 1000;
                    ratesFile.setText(JSON.stringify({ rates: root.rates, upd: root.ratesUpd, fetched: root.ratesFetched }));
                }
            } catch (e) {}
        };
        x.open("GET", "https://open.er-api.com/v6/latest/USD");
        x.send();
        root.xhrLimit(x, 12000);
    }
    readonly property var curSymbols: ({ "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₽": "RUB", "₴": "UAH", "₸": "KZT", "₺": "TRY" })
    readonly property var curStems: [
        ["долл", "USD"], ["бакс", "USD"], ["dollar", "USD"], ["buck", "USD"],
        ["евр", "EUR"], ["euro", "EUR"], ["руб", "RUB"], ["rubl", "RUB"], ["roubl", "RUB"],
        ["динар", "RSD"], ["дин", "RSD"], ["dinar", "RSD"], ["грив", "UAH"], ["грн", "UAH"], ["hryvn", "UAH"],
        ["тенге", "KZT"], ["фунт", "GBP"], ["pound", "GBP"], ["иен", "JPY"], ["йен", "JPY"], ["yen", "JPY"],
        ["юан", "CNY"], ["yuan", "CNY"], ["лир", "TRY"], ["lira", "TRY"], ["злот", "PLN"], ["zlot", "PLN"],
        ["франк", "CHF"], ["franc", "CHF"], ["лари", "GEL"], ["драм", "AMD"]
    ]
    // слово/символ/код -> "USD" или null
    function curOf(word) {
        const w = String(word).trim().toLowerCase();
        if (!w) return null;
        if (curSymbols[w]) return curSymbols[w];
        if (/^[a-z]{3}$/.test(w)) {
            const up = w.toUpperCase();
            if (!rates || rates[up] !== undefined) return up;   // пока курсов нет — верим коду
        }
        for (const st of curStems) if (w.startsWith(st[0])) return st[1];
        return null;
    }
    // "1 000,50" / "1,000.50" / "12.5" -> число или NaN
    function parseAmount(str) {
        let s = String(str).replace(/\s+/g, "");
        if (s.includes(",") && s.includes(".")) {
            const last = Math.max(s.lastIndexOf(","), s.lastIndexOf("."));
            s = s.slice(0, last).replace(/[.,]/g, "") + "." + s.slice(last + 1);
        } else s = s.replace(",", ".");
        return /^\d+(\.\d+)?$/.test(s) ? parseFloat(s) : NaN;
    }
    // { amount, from, to|null } или null
    function fxParse(q) {
        const s = q.trim().toLowerCase();
        let amount, from, rest;
        let m = s.match(/^([$€£¥₽₴₸₺])\s*(\d[\d\s.,]*)(.*)$/);
        if (m) { from = curOf(m[1]); amount = m[2]; rest = m[3]; }
        else {
            m = s.match(/^(\d[\d\s.,]*?)\s*([^\d\s.,]+)(.*)$/);   // валюта не начинается с цифры/разделителя
            if (!m) return null;
            amount = m[1]; from = curOf(m[2]); rest = m[3];
        }
        const a = parseAmount(amount);
        if (!from || isNaN(a)) return null;
        rest = rest.trim().replace(/^(to|in|into|в|во|->|=>|=|>)\s*/, "").trim();
        let to = null;
        if (rest) { to = curOf(rest); if (!to) return null; }
        return { amount: a, from: from, to: to };
    }
    function fmtMoney(x) {
        const s = Math.abs(x) >= 1 ? x.toFixed(2) : String(parseFloat(x.toPrecision(3)));
        const parts = s.split(".");
        parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, " ");
        return parts.join(".");
    }
    function fxRows(q) {
        const f = fxParse(q);
        if (!f) return [];
        if (!rates) return [{ kind: "fx", label: "loading exchange rates...", desc: "", copy: "", at: -1, len: 0 }];
        if (rates[f.from] === undefined || (f.to && rates[f.to] === undefined)) return [];
        const h = Math.max(0, Math.floor((Date.now() / 1000 - ratesUpd) / 3600));
        const desc = "rates " + (h < 1 ? "<1h" : h + "h") + " ago";
        let targets = f.to ? [f.to] : fxDefaults.filter(c => c !== f.from && rates[c] !== undefined);
        // карточка: под ответом та же сумма в других валютах
        if (big) targets = targets.concat(["USD", "EUR", "GBP", "JPY", "CHF", "CNY", "TRY", "PLN", "RSD", "RUB"].filter(c => c !== f.from && !targets.includes(c) && rates[c] !== undefined)).slice(0, 8);
        return targets.map(t => {
            const v = f.amount * rates[t] / rates[f.from];
            return { kind: "fx", label: (Number.isInteger(f.amount) ? fmtMoney(f.amount).replace(/\.00$/, "") : fmtMoney(f.amount)) + " " + f.from + " = " + fmtMoney(v) + " " + t,
                     cur: t, from: f.from, sum: fmtMoney(v), rate: rates[t] / rates[f.from], age: desc.slice(6), desc: desc, copy: Math.abs(v) >= 1 ? v.toFixed(2) : v.toPrecision(3), at: -1, len: 0 };
        });
    }

    // ================= режимы по префиксу запроса =================
    //   ;  история буфера обмена      :  эмодзи и значки Nerd Font
    //   >  команда в терминале (> kill имя — завершить процесс)      ?  поиск в вебе
    //   без префикса: "5m чай" / "1h30m" — таймер (отсчёт и уведомление — в баре)
    readonly property string webSearch: "https://www.google.com/search?q="
    readonly property string mode: query.startsWith("/") ? "help" : query.startsWith(";") ? "clip" : query.startsWith(":") && Settings.launcher("symbols") !== false ? "sym"
                                 : query.startsWith(">") ? "cmd" : query.startsWith("?") ? "web" : query.startsWith("~") ? "file" : ""
    readonly property string modeQuery: mode ? query.slice(1).trim() : ""
    readonly property string modeTitle: ({ help: "[ HELP ]", clip: "[ CLIPBOARD ]", sym: "[ SYMBOLS ]", cmd: "[ COMMAND ]", web: "[ WEB ]", file: "[ FILES ]" })[mode] || "[ RUN ]"
    readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    // ---- / гайд: что и как писать. Enter на строке подставляет префикс ----
    // гайд: слева — что писать, рядом — что это; справа серым — что сделает Enter
    readonly property var guide: [
        { ex: ";",       what: "clipboard",   fill: ";", say: "text and pictures you copied" },
        { ex: ":",       what: "emoji",       fill: ":", say: "symbols by name, enter pastes" },
        { ex: ">",       what: "command",     fill: ">", say: "runs in a terminal" },
        { ex: "> kill",  what: "processes",   fill: "> kill ", say: "find a process and end it" },
        { ex: "?",       what: "search",      fill: "?", say: "google with suggestions" },
        { ex: "~",       what: "files · recent", fill: "~", say: "recent ones, or find by name" },
        { ex: "5m",      what: "timer",       fill: "", say: "counts down in the bar, 5m tea" },
        { ex: "timer",   what: "timers",      fill: "timer ", say: "what is running now" },
        { ex: "2+2",     what: "calculator",  fill: "", say: "units too, 10 km in mi" },
        { ex: "usd rub", what: "currency",    fill: "", say: "100 usd in eur, today's rate" },
        { ex: "update",  what: "update",      fill: "update", say: "a new version of Glyph" },
        { ex: "#ff8800", what: "color",       fill: "#", say: "hex, rgb, hsl" },
        { ex: "time ...", what: "world time", fill: "time ", say: "any city, time tokyo" },
        { ex: "play",    what: "player",      fill: "play", say: "pause, next, prev, song" },
    ]
    function guideRows() {
        return guide.map(g => ({ kind: "guide", ex: g.ex, what: g.what, sign: big ? String.fromCodePoint(0xF018D) : " ", nerd: big, label: g.ex.padEnd(10) + g.what, desc: big ? g.say : "", fill: g.fill, at: -1, len: 0 }));
    }
    // нашлись программы — внизу списка тот же запрос в других местах: файлы, буфер, команда
    function goRows(raw) {
        return [["files", 0xF024B, "~", "with this in the name", "Looks through your home folder by name."],
                ["clipboard", 0xF014C, ";", "copied text with this in it", "What you copied before, enter pastes it."],
                ["symbols", 0xF01F2, ":", "emoji and signs by this name", "Enter pastes the symbol where you were typing."],
                ["processes", 0xF035B, "> kill ", "running now", "Finds a running program, enter ends it."],
                ["command", 0xF018D, ">", "run this in a terminal", "Opens a terminal with this command."]]
            .map(g => ({ kind: "go", label: g[0], sign: String.fromCodePoint(g[1]), nerd: true, fill: g[2] + raw, desc: g[3], say: g[4], at: -1, len: 0 }));
    }
    function hint(t) { return [{ kind: "hint", label: t, desc: "", sign: "-", at: -1, len: 0 }]; }
    function oneLine(t, n) { const v = t.replace(/\s+/g, " ").trim(); return v.length > n ? v.slice(0, n - 3) + "..." : v; }
    function ago(ms) {
        const m = Math.floor((Date.now() - ms) / 60000);
        return m < 1 ? "now" : m < 60 ? m + "m ago" : m < 1440 ? Math.floor(m / 60) + "h ago" : Math.floor(m / 1440) + "d ago";
    }

    // ---- ; буфер обмена: история в cliphist (текст и картинки). Слушатель буфера держит сам лаунчер ----
    // пароли из менеджеров паролей cliphist не сохраняет (CLIPBOARD_STATE=sensitive от wl-paste)
    Process {
        id: clipWatch
        running: true
        // прежний слушатель (остаётся после перезапуска лаунчера) гасим, чтобы не писать каждую копию дважды
        command: ["sh", "-c", "pkill -f '^(/usr/bin/)?wl-paste --watch cliphist store$'; exec wl-paste --watch cliphist store"]
        onExited: clipRestart.restart()
    }
    Timer { id: clipRestart; interval: 3000; onTriggered: clipWatch.running = true }
    property var clips: []                 // строки cliphist list: "id<TAB>превью", новые сверху
    property bool clipsLoaded: false
    Process {
        id: clipList
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: { root.clips = this.text.split("\n").filter(l => /^\d+\t/.test(l)); root.clipsLoaded = true; }
        }
    }
    function refreshClips() { clipList.running = false; clipList.running = true; }
    onModeChanged: if (mode === "clip") refreshClips()
    function clipRows(q) {
        if (!clips.length) return hint(clipsLoaded ? "clipboard history is empty" : "loading...");
        const ql = q.toLowerCase();
        const out = [];
        for (const line of clips) {
            const tab = line.indexOf("\t");
            const prev = line.slice(tab + 1);
            if (ql && !prev.toLowerCase().includes(ql)) continue;
            const img = /^\[\[ binary data/.test(prev);
            // "[[ binary data 74 KiB png 1003x317 ]]" -> вес, формат, размер
            const m = img ? prev.match(/binary data\s+([\d.]+\s*\w+)\s+(\w+)(?:\s+(\d+x\d+))?/) : null;
            const info = m ? { size: m[1], fmt: m[2].toUpperCase(), dims: m[3] || "" } : null;
            out.push({ kind: "clip", sign: img ? "#" : ";", line: line, info: info,
                       label: img ? "image" + (info && info.dims ? " " + info.dims.replace("x", "×") : "") : oneLine(prev, 90),
                       desc: img ? (info ? info.fmt.toLowerCase() + " · " + info.size : "binary") : "", at: -1, len: 0 });
        }
        return out.length ? out : hint("nothing matches");
    }
    // ---- словарь: слово в запросе -> строка перевода, полная статья в панели справа ----
    // слово: только буквы (латиница/кириллица), до трёх слов — иначе это команда/приложение/пример
    function dictWord(raw) {
        const t = raw.trim();
        if (t.length < 2 || t.length > 40) return "";
        if (!/^[A-Za-zÀ-žА-Яа-яЁё'’-]+(?: [A-Za-zÀ-žА-Яа-яЁё'’-]+){0,2}$/.test(t)) return "";
        return t;
    }
    property bool appHit: false          // запрос совпал с приложением — сеть не трогаем
    property var dictRes: null           // { q, d, sl, tl } — последний пришедший ответ
    property var dictCache: ({})         // уже переведённые слова: второй раз — без запроса
    property real dictOffUntil: 0        // Google отказал — 10 минут не спрашиваем
    property string dictWant: ""         // что сейчас запрошено
    property int dictSeq: 0
    Timer {   // ждём паузу в наборе, чтобы не слать запрос на каждую букву
        id: dictDelay
        interval: 600
        onTriggered: {
            const q = root.dictWant;
            if (!q || (root.dictRes && root.dictRes.q === q)) return;
            if (root.dictCache[q]) { root.dictRes = root.dictCache[q]; return; }
            if (Date.now() < root.dictOffUntil) return;
            const seq = ++root.dictSeq;
            const cyr = /[а-яё]/i.test(q);
            const sl = cyr ? "ru" : "auto", tl = cyr ? "en" : "ru";
            const x = new XMLHttpRequest();
            x.onreadystatechange = () => {
                if (x.readyState !== XMLHttpRequest.DONE || seq !== root.dictSeq) return;
                let d = null;
                try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
                // латиница, а Google решил, что это русский (транслит) — переводить некуда, пропускаем
                const src = d ? String(d[2] || sl) : sl;
                if (!d && x.status !== 0) root.dictOffUntil = Date.now() + 600000;   // блок/лимит — не долбим
                root.dictRes = d && src !== tl ? { q: q, d: d, sl: src, tl: tl } : { q: q, d: null, sl: src, tl: tl };
                if (d) {
                    const c = Object.assign({}, root.dictCache);
                    const ks = Object.keys(c);
                    if (ks.length >= 200) delete c[ks[0]];
                    c[q] = root.dictRes;
                    root.dictCache = c;
                }
            };
            x.open("GET", "https://translate.googleapis.com/translate_a/single?client=gtx&sl=" + sl + "&tl=" + tl
                   + "&hl=en&dt=t&dt=bd&dt=md&dt=ex&dt=rm&dt=ss&q=" + encodeURIComponent(q));
            x.send();
            root.xhrLimit(x, 12000);
        }
    }
    readonly property bool dictShown: live && mode === "" && dictRes !== null && dictRes.d !== null
        && dictRes.q === dictWord(query)
        && !!((dictRes.d[1] && dictRes.d[1].length > 0) || (dictRes.d[12] && dictRes.d[12].length > 0))   // !! — иначе undefined вместо false
    function dictMain(d) { return (d[0] || []).map(x => x[0] || "").join("").trim(); }
    function dictRows(raw) {
        const q = dictWord(raw);
        if (!q) return [];
        const r = dictRes;
        if (!r || r.q !== q) return [{ kind: "dictwait", sign: String.fromCodePoint(0xF05CA), nerd: true, label: q + "  ->  ...", desc: "dictionary", at: -1, len: 0 }];
        if (!r.d) return [];
        const main = dictMain(r.d);
        if (!main || main.toLowerCase() === q.toLowerCase()) return [];
        return [{ kind: "dict", sign: String.fromCodePoint(0xF05CA), nerd: true, label: q + "  ->  " + main, desc: r.sl + " > " + r.tl,
                  copy: main, at: -1, len: 0 }];
    }
    // ---- стиль big: ответ на слово или фразу, когда приложений не нашлось: перевод, значение, статья, программа (answers.js).
    // Порядок решается один раз, когда ответы пришли (или через 0.7 с после первого): потом главный не подменяется,
    // опоздавшие только дописываются следом
    readonly property string ansQ: big && mode === "" && !appHit && Settings.launcher("wiki") !== false && sugEligible(query) ? query.trim() : ""
    property var ansLock: ({ q: "", order: [] })
    readonly property var ansCard: ansQ ? cardCache[ansQ.toLowerCase()] || null : null
    readonly property var ansDict: ansQ && dictRes && dictRes.q === ansQ ? dictRes : null
    readonly property var ansRows: {
        if (!ansQ || ansLock.q !== ansQ) return [];
        const d = ansDict ? ansDict.d : null, h = Ans.have(ansQ, d, ansCard), c = ansCard || {};
        return ansLock.order.filter(k => h.includes(k)).concat(h.filter(k => !ansLock.order.includes(k))).map(k => {
            const g = { dict: 0xF05CA, mean: 0xF0284, wiki: 0xF05DA, pkg: 0xF03D6 }[k], o = { kind: k, sign: String.fromCodePoint(g), nerd: true, at: -1, len: 0 };
            if (k === "dict") { const m = Ans.main(d); return Object.assign(o, { label: m, desc: ansDict.sl + " > " + ansDict.tl, copy: m }); }
            if (k === "mean") { const t = Ans.defs(d, 1)[0].t; return Object.assign(o, { label: t, desc: "meaning", copy: t }); }
            if (k === "wiki") return Object.assign(o, { label: c.wiki.title, desc: "article", url: c.wiki.url });
            return Object.assign(o, { label: c.flat ? c.flat.name : c.pkg.name, desc: c.pkg && c.pkg.installed ? "installed" : "app, not installed" });
        });
    }
    function ansDecide(force) {
        const q = ansQ;
        if (!q || ansLock.q === q) return;
        const dr = !dictWant || ansDict !== null || Date.now() < dictOffUntil, c = ansCard, wr = c !== null && (!!c.wiki || c.done === true);
        if (!force && !(dr && wr)) { if ((dr && dictWant || wr) && !ansLate.running) ansLate.start(); return; }
        const o = Ans.order(q, ansDict ? ansDict.d : null, c, /[а-яё]/i.test(q));
        if (!o.length && !(dr && wr)) return;
        ansLock = { q: q, order: o };
    }
    onAnsDictChanged: ansDecide(false)
    onAnsCardChanged: ansDecide(false)
    Timer { id: ansLate; interval: 700; onTriggered: root.ansDecide(true) }
    // ответы встают над подсказками: выбранная строка остаётся той же
    property string selKey: ""
    function keyOf(r) { return r ? r.kind + ":" + (r.label || "") : ""; }
    onBaseResultsChanged: {
        if (!big || !ansQ || shiftHeld) return;
        if (sel > 0 && selKey && keyOf(results[sel]) !== selKey) { const i = results.findIndex(r => keyOf(r) === selKey); if (i >= 0) sel = i; }
        selKey = keyOf(results[sel]);
    }
    // статья целиком для панели (StyledText)
    function esc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
    // слово-ссылка: клик — найти это слово (подставляется в запрос)
    // подсветка ссылки под мышью: цвет светлеет и проступает подложка (hlK анимируется 0..1)
    property string hlLink: ""
    property real hlK: 0
    NumberAnimation { id: hlIn;  target: root; property: "hlK"; to: 1; duration: 160; easing.type: Easing.OutCubic }
    NumberAnimation { id: hlOut; target: root; property: "hlK"; to: 0; duration: 220; easing.type: Easing.OutCubic }
    function hoverLink(l) {
        if (l) { hlOut.stop(); if (l !== hlLink) hlK = 0; hlLink = l; hlIn.restart(); }
        else { hlIn.stop(); hlOut.restart(); }
    }
    function mixC(a, b, k) {
        const A = Qt.color(a), B = Qt.color(b);
        return Qt.rgba(A.r + (B.r - A.r) * k, A.g + (B.g - A.g) * k, A.b + (B.b - A.b) * k, 1).toString();
    }
    function aLink(href, label, color) {
        const k = href === hlLink ? hlK : 0;
        let st = "color:" + (k > 0 ? mixC(color, Theme.ink("#ffffff"), k) : color) + "; text-decoration:none";
        if (k > 0) st += "; background-color:" + mixC("#161616", fgColor, 0.22 * k);
        return "<a href=\"" + esc(href) + "\" style=\"" + st + "\">" + label + "</a>";
    }
    function lk(w, color) { return aLink("w:" + encodeURIComponent(w), esc(w), color); }
    readonly property var wikiLangs: ["en", "ru", "de", "fr", "es", "it", "pl", "uk", "sr", "ja", "zh"]
    function wikiUrl(q, sl) {
        const l = wikiLangs.includes(sl) ? sl : "en";
        return "https://" + l + ".wikipedia.org/wiki/Special:Search?search=" + encodeURIComponent(q);
    }
    readonly property string dictHtml: {
        const r = dictRes;
        if (!r || !r.d) return "";
        const d = r.d, dim = dimColor, fg = fgColor, out = [];
        const tr = (d[0] || []).find(x => x[3]);
        // подпись языков — мелким Terminus (пиксельный Times чёткий только на 32/64, а стрелки и IPA в нём нет)
        out.push("<span style=\"font-family:'" + fontName + "'; font-size:14px; color:" + dim + "\">" + (tr && tr[3] && r.sl !== "ru" ? "[" + esc(tr[3]) + "]  ·  " : "")
                 + esc(r.sl.toUpperCase()) + " → " + esc(r.tl.toUpperCase()) + "</span>");
        out.push("<span style=\"font-size:64px\">" + esc(dictMain(d)) + "</span>");
        if (d[1] && d[1].length)
            for (const g of d[1].slice(0, 4))
                out.push("<font color='" + dim + "'><i>" + esc(g[0]) + "</i></font>  " + g[1].slice(0, 6).map(w => lk(w, fg)).join(", "));
        if (d[12] && d[12].length)
            for (const g of d[12].slice(0, 3)) {
                out.push("<br><font color='" + dim + "'>" + esc(String(g[0]).toUpperCase()) + "</font>");
                g[1].slice(0, 3).forEach((df, i) => {
                    let h = "<b>" + (i + 1) + ".</b> " + esc(df[0]);
                    if (df[2]) h += " <font color='" + dim + "'><i>" + esc(df[2]) + "</i></font>";
                    out.push(h);
                });
            }
        if (d[11] && d[11].length && d[11][0][1] && d[11][0][1][0])
            out.push("<br><font color='" + dim + "'><i>see also:</i></font> " + d[11][0][1][0][0].slice(0, 6).map(w => lk(w, dim)).join(", "));
        out.push("<br>" + aLink(wikiUrl(r.q, r.sl), "wikipedia: " + esc(r.q) + "  ↗", fg));
        return out.join("<br>");
    }

    // ================= действия приложения (из .desktop: [Desktop Action ...]) =================
    function appActRows(e) {
        const out = [], al = e.actions || [];
        for (let i = 0; i < al.length && out.length < 4; i++)
            if (al[i] && al[i].name) out.push({ kind: "appact", e: e, act: al[i], label: "↳ " + al[i].name, desc: e.name, at: -1, len: 0 });
        return out;
    }

    // ================= ~ без запроса: недавние файлы (recently-used.xbel — его пишут почти все приложения) =================
    property var recent: []
    FileView {
        path: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/recently-used.xbel"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: root.recent = root.parseRecent(text())
    }
    function parseRecent(xml) {
        const out = [], seen = {};
        const re = /<bookmark\s([^>]*)>([\s\S]*?)<\/bookmark>/g;
        let m;
        while ((m = re.exec(xml)) !== null) {
            const href = (m[1].match(/href="([^"]+)"/) || [])[1] || "";
            if (!href.startsWith("file://")) continue;
            let path;
            try { path = decodeURIComponent(href.slice(7).replace(/&amp;/g, "&")); } catch (e) { continue; }
            if (seen[path]) continue;
            seen[path] = true;
            const t = Date.parse((m[1].match(/(?:visited|modified)="([^"]+)"/) || [])[1] || "") || 0;
            out.push({ path: path, t: t, dir: /type="inode\/directory"/.test(m[2]) });
        }
        return out.sort((a, b) => b.t - a.t).slice(0, 200);
    }
    function recentRows(q) {
        const lq = q.toLowerCase();
        return recent.filter(f => !lq || f.path.split("/").pop().toLowerCase().includes(lq)).slice(0, 60).map(f => {
            const base = f.path.split("/").pop(), dir = f.path.slice(0, f.path.lastIndexOf("/")) || "/";
            return { kind: "file", sign: String.fromCodePoint(f.dir ? 0xF024B : 0xF0214), nerd: true,
                     label: base + (f.dir ? "/" : ""), desc: dir.replace(root.home, "~") + (f.t ? "  ·  " + ago(f.t) : ""),
                     full: f.path, dir: f.dir, at: -1, len: 0 };
        });
    }

    // ================= цвет: #ff8800, #f80, rgb(255 136 0), hsl(32, 100%, 50%) =================
    function parseColor(q) {
        let m = q.match(/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i);
        if (m) {
            let h = m[1];
            if (h.length === 3) h = h.split("").map(c => c + c).join("");
            return { r: parseInt(h.slice(0, 2), 16), g: parseInt(h.slice(2, 4), 16), b: parseInt(h.slice(4, 6), 16),
                     a: h.length === 8 ? parseInt(h.slice(6, 8), 16) / 255 : 1 };
        }
        const num = "\\s*([\\d.]+%?)\\s*";
        m = q.match(new RegExp("^rgba?\\(" + num + "[,\\s]" + num + "[,\\s]" + num + "(?:[,/]" + num + ")?\\)$", "i"));
        if (m) {
            const ch = v => Math.round(v.endsWith("%") ? parseFloat(v) * 2.55 : parseFloat(v));
            const c = { r: ch(m[1]), g: ch(m[2]), b: ch(m[3]), a: m[4] ? (m[4].endsWith("%") ? parseFloat(m[4]) / 100 : parseFloat(m[4])) : 1 };
            return [c.r, c.g, c.b].every(v => v >= 0 && v <= 255) ? c : null;
        }
        m = q.match(new RegExp("^hsla?\\(\\s*([\\d.]+)(?:deg)?\\s*[,\\s]" + num + "[,\\s]" + num + "(?:[,/]" + num + ")?\\)$", "i"));
        if (m) {
            const h = parseFloat(m[1]) % 360 / 360, sat = parseFloat(m[2]) / 100, l = parseFloat(m[3]) / 100;
            const f = n => { const k = (n + h * 12) % 12; return l - sat * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1)); };
            return { r: Math.round(f(0) * 255), g: Math.round(f(8) * 255), b: Math.round(f(4) * 255),
                     a: m[4] ? (m[4].endsWith("%") ? parseFloat(m[4]) / 100 : parseFloat(m[4])) : 1 };
        }
        return null;
    }
    function colorRows(q) {
        const c = parseColor(q.replace(/\s+$/, ""));
        if (!c) return [];
        const hx = v => v.toString(16).padStart(2, "0");
        const hex = "#" + hx(c.r) + hx(c.g) + hx(c.b) + (c.a < 1 ? hx(Math.round(c.a * 255)) : "");
        const r = c.r / 255, g = c.g / 255, b = c.b / 255, mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2;
        let h = 0, sat = 0;
        if (mx !== mn) {
            const d = mx - mn;
            sat = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
            h = mx === r ? (g - b) / d + (g < b ? 6 : 0) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
            h *= 60;
        }
        const a = c.a < 1 ? ", " + Math.round(c.a * 100) / 100 : "";
        const vals = [hex, (a ? "rgba(" : "rgb(") + c.r + ", " + c.g + ", " + c.b + a + ")",
                      (a ? "hsla(" : "hsl(") + Math.round(h) + ", " + Math.round(sat * 100) + "%, " + Math.round(l * 100) + "%" + a + ")"];
        const sw = Qt.rgba(r, g, b, c.a);
        return vals.map(v => ({ kind: "color", sign: "■", swatch: sw, label: v, desc: "copy", copy: v, at: -1, len: 0,
                                col: { hex: hex, sw: sw, vals: vals, l: l } }));
    }

    // ================= время в другом городе: "time tokyo", "tokyo time", "время москва" =================
    property var tzZones: []            // [{ city, zone }] из zone1970.tab
    FileView {
        path: "/usr/share/zoneinfo/zone1970.tab"; printErrors: false
        onLoaded: {
            const out = [];
            for (const l of text().split("\n")) {
                if (!l || l[0] === "#") continue;
                const z = l.split("\t")[2];
                if (z) out.push({ city: z.split("/").pop().replace(/_/g, " ").toLowerCase(), zone: z });
            }
            root.tzZones = out;
        }
    }
    readonly property var tzAlias: Tz.alias
    readonly property string tzCity: {
        if (mode !== "") return "";
        const t = query.trim();
        const m = t.match(/^(?:time|время)\s+(?:in\s+|в\s+)?(.+)$/i) || t.match(/^(.+?)\s+(?:time|время)$/i);
        return m ? m[1].trim().toLowerCase() : "";
    }
    function tzFind(c) {
        if (!c) return [];
        if (tzAlias[c]) return [tzAlias[c]];
        const exact = tzZones.filter(z => z.city === c).map(z => z.zone);
        if (exact.length) return exact.slice(0, 3);
        return c.length < 3 ? [] : tzZones.filter(z => z.city.startsWith(c)).map(z => z.zone).slice(0, 4);
    }
    property var tzRes: ({ q: "", list: [] })
    onTzCityChanged: tzDelay.restart()
    Timer {
        id: tzDelay; interval: 120
        onTriggered: {
            const z = root.tzFind(root.tzCity);
            if (!z.length) { root.tzRes = { q: root.tzCity, list: [] }; return; }
            tzProc.q = root.tzCity; tzProc.buf = [];
            tzProc.command = ["sh", "-c", 'for z; do printf "%s\\t" "$z"; TZ="$z" date "+%H:%M%t%a %d %b%t%z"; done', "tz"].concat(z);
            tzProc.running = true;
        }
    }
    Process {
        id: tzProc
        property string q: ""
        property var buf: []
        stdout: SplitParser { onRead: line => { const p = line.split("\t"); if (p.length >= 4) tzProc.buf.push(p); } }
        onExited: root.tzRes = { q: q, list: buf }
    }
    function tzRows() {
        if (!tzCity) return [];
        if (tzRes.q !== tzCity) return [];
        if (!tzRes.list.length) return [{ kind: "hint", sign: "-", label: "unknown city: " + tzCity, desc: "try: time tokyo, berlin time", at: -1, len: 0 }];
        const here = -new Date().getTimezoneOffset();
        return tzRes.list.map(p => {
            const off = (p[3][0] === "-" ? -1 : 1) * (parseInt(p[3].slice(1, 3), 10) * 60 + parseInt(p[3].slice(3, 5), 10));
            const d = (off - here) / 60;
            const rel = d === 0 ? "same as you" : (d > 0 ? "+" : "") + (Number.isInteger(d) ? d : d.toFixed(1)) + "h from you";
            return { kind: "tz", sign: String.fromCodePoint(0xF0954), nerd: true,
                     label: p[0].split("/").pop().replace(/_/g, " ") + "   " + p[1], desc: p[2] + "  ·  " + rel, copy: p[1], at: -1, len: 0 };
        });
    }

    // ================= плеер (MPRIS): play, pause, next, prev, song, music =================
    readonly property var mediaWords: ["play", "pause", "next", "prev", "previous", "skip", "song", "music", "player", "media", "np",
                                       "плеер", "музыка", "трек", "пауза", "дальше", "назад", "песня"]
    readonly property var mediaPlayer: {
        const ps = Mpris.players.values;
        return ps.find(p => p.isPlaying) || ps.find(p => p.canControl) || ps[0] || null;
    }
    function mediaRows(q) {
        const w = q.trim().toLowerCase();
        if (!w || !mediaWords.some(m => m === w || (w.length >= 3 && m.startsWith(w) && m.length > 3))) return [];
        const p = mediaPlayer;
        if (!p) return [{ kind: "hint", sign: "-", label: "nothing is playing", desc: "no media player found", at: -1, len: 0 }];
        const title = p.trackTitle || "unknown track", artist = p.trackArtist || "";
        const main = { kind: "media", op: "toggle", nerd: true, sign: String.fromCodePoint(p.isPlaying ? 0xF03E4 : 0xF040A),
                       label: title + (artist ? " — " + artist : ""), desc: (p.isPlaying ? "pause · " : "play · ") + (p.identity || ""), at: -1, len: 0 };
        const nx = { kind: "media", op: "next", nerd: true, sign: String.fromCodePoint(0xF04AD), label: "next track", desc: p.canGoNext ? "" : "not available", at: -1, len: 0 };
        const pv = { kind: "media", op: "previous", nerd: true, sign: String.fromCodePoint(0xF04AE), label: "previous track", desc: p.canGoPrevious ? "" : "not available", at: -1, len: 0 };
        if (/^(next|skip|дальше)/.test(w)) return [nx, main, pv];
        if (/^(prev|назад)/.test(w)) return [pv, main, nx];
        return [main, nx, pv];
    }
    function mediaDo(op) {
        const p = mediaPlayer;
        if (!p) return;
        if (op === "toggle") p.togglePlaying();
        else if (op === "next" && p.canGoNext) p.next();
        else if (op === "previous" && p.canGoPrevious) p.previous();
    }

    // ---- предпросмотр выбранной строки: картинка/полный текст из буфера, значок крупно ----
    readonly property var selRow: results[sel] || null
    readonly property bool previewOn: otherPreview || toyShown
    readonly property bool otherPreview: live && selRow !== null
                                      && ((mode === "clip" || mode === "sym" || mode === "file") && (selRow.kind === "clip" || selRow.kind === "sym" || selRow.kind === "file")
                                          || selRow.kind === "dict" || selRow.kind === "web" || selRow.kind === "update" || selRow.kind === "updated" || selRow.kind === "deps"
                                          || selRow.kind === "color" || selRow.kind === "media") || dictShown
    property string previewImg: ""       // file:// картинки из буфера
    property string previewText: ""      // полный текст записи буфера
    property string previewKey: ""       // какая запись сейчас грузится/показана
    readonly property string previewDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    onSelRowChanged: { previewDelay.restart(); cardDelay.restart(); }
    Timer {   // не дёргаем cliphist на каждой строке, пока листаешь
        id: previewDelay
        interval: 90
        onTriggered: {
            const r = root.selRow;
            if (root.previewOn && r.kind === "file") {
                if (r.full === root.previewKey) return;
                root.previewKey = r.full;
                root.previewImg = ""; root.previewText = "";
                if (!r.dir && root.isImg(r.full)) { root.previewImg = "file://" + r.full; return; }
                textDecode.key = r.full;
                textDecode.command = ["sh", "-c",
                    'if [ -d "$1" ]; then ls -1p "$1" | head -80; '
                    + 'elif file -b --mime-type "$1" | grep -qE "^text/|json|xml|javascript|x-shellscript|empty"; then head -c 6000 "$1"; '
                    + 'else file -b "$1"; fi', "sh", r.full];
                textDecode.running = false; textDecode.running = true;
                return;
            }
            if (!root.previewOn || r.kind !== "clip") return;
            if (r.line === root.previewKey) return;
            root.previewKey = r.line;
            root.previewImg = ""; root.previewText = "";
            const id = r.line.slice(0, r.line.indexOf("\t"));
            if (r.sign === "#") {
                const f = root.previewDir + "/qs-launcher-preview-" + id;
                imgDecode.target = f; imgDecode.key = r.line;
                imgDecode.command = ["sh", "-c", 'printf "%s" "$1" | cliphist decode > "$2"', "sh", r.line, f];
                imgDecode.running = false; imgDecode.running = true;
            } else {
                textDecode.key = r.line;
                textDecode.command = ["sh", "-c", 'printf "%s" "$1" | cliphist decode | head -c 8000', "sh", r.line];
                textDecode.running = false; textDecode.running = true;
            }
        }
    }
    Process {
        id: imgDecode
        property string target
        property string key
        onExited: code => { if (code === 0 && key === root.previewKey) root.previewImg = "file://" + target; }
    }
    Process {
        id: textDecode
        property string key
        stdout: StdioCollector { onStreamFinished: { if (textDecode.key === root.previewKey) root.previewText = this.text; } }
    }
    function sh(script, arg) { Quickshell.execDetached(["sh", "-c", script, "sh", arg]); }

    // ---- : эмодзи и значки (symbols.tsv: код, название, набор) ----
    // грузим только когда реально ищут значок (":"), после закрытия лаунчера выкидываем
    property var symbols: []
    FileView {
        path: root.open && root.mode === "sym" ? Quickshell.shellDir + "/launcher/symbols.tsv" : ""
        printErrors: false
        onLoaded: root.symbols = text().split("\n").filter(l => l).map(l => {
            const f = l.split("\t");
            return { c: String.fromCodePoint(parseInt(f[0], 16)), n: f[1], k: f[2] };
        })
    }
    function symRows(q) {
        if (!q) return hint("type a name: heart, arrow, bell, fire...");
        const words = q.toLowerCase().split(/\s+/);
        const out = [];
        for (const s of symbols) {
            if (!words.every(w => s.n.includes(w))) continue;
            const score = s.n === words.join(" ") ? 0 : s.n.startsWith(words[0]) ? 1
                        : (" " + s.n).includes(" " + words[0]) ? 2 : 3;
            out.push({ s: s, score: score });
        }
        out.sort((a, b) => (a.score - b.score) || ((a.s.k === "emoji" ? 0 : 1) - (b.s.k === "emoji" ? 0 : 1))
                           || (a.s.n.length - b.s.n.length));
        return out.length ? out.slice(0, 200).map(o => ({ kind: "sym", sign: o.s.c, nerd: o.s.k.startsWith("nf"),
                            label: o.s.n, desc: o.s.k, copy: o.s.c, at: -1, len: 0 }))
                          : hint("nothing matches");
    }

    // ---- > команда в терминале; > kill имя — список своих процессов, Enter завершает ----
    readonly property bool killMode: mode === "cmd" && /^kill\b/.test(modeQuery)
    onKillModeChanged: if (killMode) refreshProcs()
    property var procs: []
    Process {
        id: psProc
        command: ["ps", "-u", Quickshell.env("USER") || "", "-o", "pid=,rss=,comm=", "--sort=-rss"]
        stdout: StdioCollector {
            onStreamFinished: root.procs = this.text.split("\n").map(l => l.trim().match(/^(\d+)\s+(\d+)\s+(.+)$/))
                                         .filter(m => m).map(m => ({ pid: m[1], mb: Math.round(+m[2] / 1024), name: m[3] }))
        }
    }
    function refreshProcs() { psProc.running = false; psProc.running = true; }
    function cmdRows(q) {
        if (killMode) {
            const name = q.replace(/^kill\s*/, "").toLowerCase();
            const out = procs.filter(p => !name || p.name.toLowerCase().includes(name)).slice(0, 100)
                             .map(p => ({ kind: "kill", sign: "x", label: "kill " + p.name, pid: p.pid,
                                          desc: "pid " + p.pid + " · " + p.mb + " MB", at: -1, len: 0 }));
            return out.length ? out : hint(procs.length ? "no such process" : "loading processes...");
        }
        if (!q) return hint("type a command, or: kill <name>");
        return [{ kind: "cmd", sign: ">", label: q, desc: "run in terminal", at: -1, len: 0 }];
    }

    // ---- ~ файлы: find по дому (без скрытых и мусорных папок), пауза в наборе — потом поиск ----
    property var files: []                 // [{ dir, path }] для fileQ
    property string fileQ: ""              // на что пришли files
    property bool fileBusy: false
    readonly property string home: Quickshell.env("HOME")
    readonly property var imgExt: ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg"]
    function isImg(path) { return imgExt.includes(path.split(".").pop().toLowerCase()); }
    Timer {
        id: fileDelay
        interval: 220
        onTriggered: {
            const q = root.modeQuery;
            if (root.mode !== "file" || q.length < 2 || q === root.fileQ) return;
            root.fileBusy = true;
            fileFind.q = q;
            fileFind.running = false;
            fileFind.command = ["sh", "-c",
                'find "$HOME" -mindepth 1 -maxdepth 7 \\( -name ".*" -o -name node_modules -o -name __pycache__ -o -name target -o -name .git \\) -prune'
                + ' -o -iname "*$1*" -printf "%y %P\\n" 2>/dev/null | head -2000', "sh", q];
            fileFind.running = true;
        }
    }
    Process {
        id: fileFind
        property string q
        stdout: StdioCollector {
            onStreamFinished: {
                if (fileFind.q !== root.modeQuery) return;
                root.files = this.text.split("\n").filter(l => l.length > 2)
                    .map(l => ({ dir: l[0] === "d", path: l.slice(2) }));
                root.fileQ = fileFind.q;
                root.fileBusy = false;
            }
        }
    }
    property bool shiftLaunch: false
    function fileRows(q) {
        if (q.length < 2) { const r = recentRows(q); return r.length ? r : hint("type at least 2 letters · searches your home folder"); }
        if (q !== fileQ) return hint("searching...");
        const lq = q.toLowerCase();
        const rows = files.map(f => {
            const base = f.path.split("/").pop(), lb = base.toLowerCase();
            const at = lb.indexOf(lq);
            // имя целиком > с начала > внутри имени > только в пути; ближе к дому — выше
            const score = (lb === lq ? 0 : at === 0 ? 1 : at > 0 ? 2 : 3) * 100 + f.path.split("/").length;
            const dirPath = f.path.includes("/") ? "~/" + f.path.slice(0, f.path.lastIndexOf("/")) : "~";
            return { kind: "file", sign: String.fromCodePoint(f.dir ? 0xF024B : 0xF0214), nerd: true,
                     label: base + (f.dir ? "/" : ""), desc: dirPath, full: root.home + "/" + f.path, dir: f.dir,
                     score: score, at: at, len: at >= 0 ? q.length : 0 };
        }).sort((a, b) => a.score - b.score).slice(0, 200);
        return rows.length ? rows : hint("nothing found");
    }

    // ---- ? поиск в вебе ----
    function webRows(q) {
        if (!q) return hint("type to search the web");
        return sugRows(q, 8);
    }
    // ---- подсказки поисковика: в обычном режиме и после "?" ----
    property var webSug: ({ q: "", list: [] })
    property string sugWant: ""
    property int sugSeq: 0
    function sugEligible(raw) {
        const t = raw.trim();
        return t.length >= 2 && t.length <= 120 && /[A-Za-zА-Яа-яЁё]/.test(t);
    }
    Timer {   // ждём паузу в наборе
        id: sugDelay
        interval: 400
        onTriggered: {
            const q = root.sugWant;
            if (!q || root.webSug.q === q) return;
            const seq = ++root.sugSeq;
            const x = new XMLHttpRequest();
            x.onreadystatechange = () => {
                if (x.readyState !== XMLHttpRequest.DONE || seq !== root.sugSeq) return;
                let d = null;
                try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
                root.webSug = { q: q, list: d && d[1] ? d[1].map(String) : [] };
            };
            x.open("GET", "https://suggestqueries.google.com/complete/search?client=firefox&ie=utf-8&oe=utf-8&hl="
                   + (/[а-яё]/i.test(q) ? "ru" : "en") + "&q=" + encodeURIComponent(q));
            x.send();
            root.xhrLimit(x, 12000);
        }
    }
    // строки поиска: сам запрос + подсказки (пока подсказки не пришли — только запрос)
    function sugRows(raw, n) {
        const q = raw.trim();
        if (!sugEligible(q)) return [];
        const lq = q.toLowerCase();
        const list = [q].concat(webSug.q === q ? webSug.list.filter(x => x.toLowerCase() !== lq) : []).slice(0, n);
        return list.map((s, i) => {
            const c = cardCache[s.toLowerCase()];
            const pk = c && c.pkg;
            const at = s.toLowerCase().indexOf(lq);
            return { kind: "web", sign: String.fromCodePoint(0xF0349), nerd: true, label: s,
                     desc: pk ? (pk.installed ? "installed" : pk.src === "aur" ? "in AUR" : "in " + pk.src) : i === 0 ? "google" : "",
                     at: i > 0 && at >= 0 ? at : -1, len: lq.length };
        });
    }
    // ---- карточка справа для выбранной строки поиска: википедия, программа (Flathub), пакет pacman/AUR ----
    property var cardCache: ({})          // запрос (lower) -> ответ webinfo.py
    property string cardKey: ""           // что сейчас грузится/показано
    // карточка той строки, что выбрана сейчас (а не той, что грузилась последней)
    readonly property var card: webSel ? cardCache[selRow.label.toLowerCase()] || null : null
    readonly property bool updSel: live && selRow !== null && (selRow.kind === "update" || selRow.kind === "updated" || selRow.kind === "deps")
    // выбрана строка со своей карточкой справа — словарная статья её не перекрывает
    readonly property bool ownCard: live && selRow !== null && (selRow.kind === "update" || selRow.kind === "updated" || selRow.kind === "deps" || selRow.kind === "media" || selRow.kind === "color")
    readonly property bool webSel: live && Settings.launcher("wiki") !== false && selRow !== null && selRow.kind === "web"
    onWebSelChanged: cardDelay.restart()
    Timer {
        id: cardDelay
        interval: 120
        onTriggered: {
            if (!root.webSel) return;
            const k = root.selRow.label.toLowerCase();
            root.cardKey = k;
            if (root.cardCache[k] && !root.cardCache[k].failed) return;   // не загрузилось — пробуем снова
            // занят другим запросом — не обрываем (его ответ пригодится), этот запустим следом
            if (cardProc.running) { cardProc.next = root.selRow.label; return; }
            root.cardStart(root.selRow.label);
        }
    }
    function cardStart(q) {
        cardProc.key = q.toLowerCase();
        cardProc.command = ["python3", Quickshell.shellDir + "/launcher/webinfo.py", q];
        cardProc.running = true;
    }
    Process {
        id: cardProc
        property string key
        property string next: ""
        // скрипт печатает карточку построчно по мере готовности — показываем каждую версию
        stdout: SplitParser {
            onRead: line => {
                let d = null;
                try { d = JSON.parse(line); } catch (e) { return; }
                const c = Object.assign({}, root.cardCache);
                c[cardProc.key] = d;
                root.cardCache = c;
            }
        }
        onExited: {
            const k = key;
            if (!root.cardCache[k] || !root.cardCache[k].done) {   // оборвался / ничего не пришло
                const c = Object.assign({}, root.cardCache);
                c[k] = Object.assign({ q: k, wiki: null, flat: null, pkg: null }, c[k] || {}, { done: true, failed: !c[k] });
                root.cardCache = c;
            }
            const n = next; next = "";
            const nc = n ? root.cardCache[n.toLowerCase()] : null;
            if (n && (!nc || nc.failed)) root.cardStart(n);
        }
    }
    readonly property bool cardLoading: webSel && !card
    // сеть не ответила — пробуем ещё, пока строка выбрана (не больше трёх раз на запрос)
    Timer {
        id: cardRetry
        property string q: ""
        property int tries: 0
        interval: 4000; repeat: true
        running: root.webSel && !!root.card && root.card.failed === true && !cardProc.running && (q !== root.cardKey || tries < 3)
        onTriggered: {
            if (q !== root.cardKey) { q = root.cardKey; tries = 0; }
            tries++;
            root.cardStart(root.selRow.label);
        }
    }
    Timer {
        id: cardPrefetch
        interval: 450
        onTriggered: {
            const q = root.sugWant.trim();
            if (!root.open || !root.sugEligible(q)) return;
            const k = q.toLowerCase();
            if (root.cardCache[k] && !root.cardCache[k].failed) return;
            if (cardProc.running) { if (!cardProc.next) cardProc.next = q; return; }
            root.cardStart(q);
        }
    }
    // ---- просмотр картинки: по центру экрана, фон затемнён и размыт; клик в любом месте / Esc — закрыть ----
    // ---- редактирование запроса: курсор, выделение (Shift+стрелки, Ctrl+A) ----
    property int cur: 0                   // позиция курсора в query
    property int anc: -1                  // второй конец выделения; -1 — ничего не выделено
    property bool editing: false          // query меняется клавишами — курсор не прыгает в конец
    readonly property bool hasSel: anc >= 0 && anc !== cur
    readonly property int selA: Math.min(anc, cur)
    readonly property int selB: Math.max(anc, cur)
    function edit(t, c) { editing = true; query = t; editing = false; cur = Math.max(0, Math.min(t.length, c)); anc = -1; }
    function insertText(t) {
        if (hasSel) edit(query.slice(0, selA) + t + query.slice(selB), selA + t.length);
        else edit(query.slice(0, cur) + t + query.slice(cur), cur + t.length);
    }
    function cutSel() { if (hasSel) edit(query.slice(0, selA) + query.slice(selB), selA); }
    function wordLeft(i) { while (i > 0 && query[i - 1] === " ") i--; while (i > 0 && query[i - 1] !== " ") i--; return i; }
    function wordRight(i) { const n = query.length; while (i < n && query[i] === " ") i++; while (i < n && query[i] !== " ") i++; return i; }
    function moveCur(to, extend) {
        if (extend) { if (anc < 0) anc = cur; }
        else anc = -1;
        cur = Math.max(0, Math.min(query.length, to));
    }
    // Ctrl+C / Ctrl+V. Ctrl+C копирует: выделенный запрос → выделенное в карточке → значение строки (калькулятор, символ) → запрос.
    property string flash: ""             // «copied» / «pasted» на месте заголовка рамки
    Timer { id: flashOff; interval: 1100; onTriggered: root.flash = "" }
    function flickBy(f, dy) {
        const max = Math.max(0, f.contentHeight - f.height);
        f.contentY = Math.round(Math.max(0, Math.min(max, f.contentY - dy / 120 * 72)));
    }
    property string cardSel: ""
    property Item keysItem: null           // обработчик клавиш лаунчера — сюда SelText пересылает нажатия            // текст, выделенный мышью в карточке (статья, словарь)
    function copyText() {
        if (hasSel) return query.slice(selA, selB);
        if (cardSel) return cardSel;
        const r = results[sel];
        if (r && r.kind !== "app" && r.copy) return String(r.copy);
        return query;
    }
    function doCopy() {
        const t = copyText();
        if (!t) return;
        Quickshell.execDetached(["wl-copy", "--", t]);
        flash = "copied"; flashOff.restart();
    }
    Process {   // вставка: только по Ctrl+V, первая строка буфера без переводов строк
        id: pasteProc
        command: ["wl-paste", "-n", "-t", "text"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = this.text.replace(/\r?\n/g, " ").slice(0, 4000);
                if (!t) return;
                root.insertText(t);
                root.flash = "pasted"; flashOff.restart();
            }
        }
    }
    property var lightbox: null           // { p: превью, big: ссылка на большую }
    property string lightboxBig: ""       // скачанная большая
    property bool lightboxTried: false    // большую пробовали качать (не вышло — остаётся превью)
    onLightboxChanged: {
        lightboxBig = "";
        lightboxTried = false;
        bigProc.running = false;
        if (lightbox && lightbox.big) {
            bigProc.want = lightbox.big;
            bigProc.command = ["python3", Quickshell.shellDir + "/launcher/webinfo.py", "--fetch", lightbox.big];
            bigProc.running = true;
        }
    }
    Process {
        id: bigProc
        property string want
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim();
                if (!root.lightbox || root.lightbox.big !== bigProc.want) return;
                root.lightboxTried = true;
                if (p) root.lightboxBig = p;
            }
        }
    }
    function fileUrl(p) { return p ? "file://" + p : ""; }

    // ---- таймер: "5m", "1h30m чай", "90s", "10 мин" — пишем в общий файл, бар считает и уведомляет ----
    readonly property string timersPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-timers.json"
    FileView { id: timersFile; path: root.timersPath; printErrors: false; watchChanges: true; onFileChanged: reload() }
    function timerParse(raw) {
        const m = raw.match(/^((?:\d+(?:[.,]\d+)?\s*(?:час|ч|h|мин|min|м|m|сек|sec|с|s)\.?\s*)+)(.*)$/i);
        if (!m) return null;
        let secs = 0;
        // matchAll в движке Quickshell нет — обычный цикл по exec
        const re = /(\d+(?:[.,]\d+)?)\s*(час|ч|h|мин|min|м|m|сек|sec|с|s)/gi;
        for (let p = re.exec(m[1]); p; p = re.exec(m[1])) {
            const v = parseFloat(p[1].replace(",", ".")), u = p[2].toLowerCase();
            secs += v * (/^(h|ч|час)$/.test(u) ? 3600 : /^(s|с|сек|sec)$/.test(u) ? 1 : 60);
        }
        secs = Math.round(secs);
        return secs > 0 && secs <= 86400 ? { secs: secs, label: m[2].trim() } : null;
    }
    function fmtDur(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), x = s % 60;
        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(x).padStart(2, "0");
    }
    // «таймер» / «timer»: число без единиц — минуты; одно слово — список запущенных (Enter отменяет)
    readonly property var timerWord: /^(таймер|timer|tmr)(?=\s|$)\s*/i
    function timerRows(raw) {
        const kw = timerWord.test(raw);
        let rest = kw ? raw.replace(timerWord, "") : raw;
        if (kw && /^\d+(?:[.,]\d+)?(\s|$)/.test(rest)) rest = rest.replace(/^(\d+(?:[.,]\d+)?)/, "$1m");
        const t = timerParse(rest);
        const out = t ? [{ kind: "timer", sign: "~", label: "timer " + fmtDur(t.secs) + (t.label ? " — " + t.label : ""),
                           desc: "Enter: start", secs: t.secs, tlabel: t.label, at: -1, len: 0 }] : [];
        if (kw && !t) {
            let list = [];
            try { list = JSON.parse(timersFile.text()) || []; } catch (e) {}
            const now = Date.now();
            for (const x of list.filter(x => x.end > now).sort((a, b) => a.end - b.end))
                out.push({ kind: "timerStop", sign: "~", label: fmtDur(Math.ceil((x.end - now) / 1000)) + (x.label ? "  " + x.label : "") + "   of " + fmtDur(x.secs),
                           desc: "Enter: cancel", end: x.end, at: -1, len: 0 });
            out.push({ kind: "hint", sign: "-", label: "timer 10 tea · 25m · 1h30m work · 90s", desc: "", at: -1, len: 0 });
        }
        return out;
    }
    // ================= обновления Glyph: common/update.sh (git fetch) =================
    // проверка через минуту после старта и раз в 6 ч; при открытии лаунчера — если с прошлой прошло > 1 ч
    property var upd: ({ behind: 0 })
    property real updAt: 0
    readonly property var updWord: /^(update|upgrade|обнов\S*)$/i
    Process {
        id: updProc
        command: ["sh", Quickshell.shellDir + "/common/update.sh", "check"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.upd = JSON.parse(this.text) || ({ behind: 0 }); } catch (e) {} root.updAt = Date.now(); }
        }
    }
    function updCheck() { if (!updProc.running) updProc.running = true; }
    function updApply() {
        // в фоне, без терминала: о ходе и ошибках — уведомлениями (update.sh apply --quiet)
        Quickshell.execDetached(["sh", Quickshell.shellDir + "/common/update.sh", "apply", "--quiet"]);
        hide();
    }
    Timer { interval: 60000; running: true; onTriggered: root.updCheck() }
    Timer { interval: 6 * 3600 * 1000; running: true; repeat: true; onTriggered: root.updCheck() }
    // ================= пакеты: common/deps.sh check — чего не хватает (тот же список, что у install.sh) =================
    // проверка при старте и при каждом открытии (не чаще раза в 10 с): ~30 мс, без сети
    property var deps: ({ missing: [], pkgs: "", cmd: "" })
    property real depsAt: 0
    readonly property color depsRed: "#ff5f5f"
    Process {
        id: depsProc
        command: ["bash", Quickshell.shellDir + "/common/deps.sh", "check"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { root.deps = JSON.parse(text); } catch (e) {} root.depsAt = Date.now(); } }
    }
    function depsCheck() { if (!depsProc.running && Date.now() - depsAt > 10000) depsProc.running = true; }
    function depsRows(raw) {
        const m = deps.missing || [];
        if (raw && !/^(deps?|depend|missing|packages?|pkg)/i.test(raw)) return [];
        if (!m.length) return raw ? [{ kind: "deps", sign: "!", at: -1, len: 0, label: "Glyph: all packages installed", desc: "nothing to install" }] : [];
        const req = m.filter(x => x.req).length;
        return [{ kind: "deps", sign: "!", red: true, at: -1, len: 0,
                  label: "missing: " + m.map(x => x.pkg).join(", ") + (req ? " (required)" : ""),
                  desc: "enter: copy the install command" }];
    }
    // ================= игрушка справа при пустом поиске (Apps -> launcher -> toy): launcher/toy.py =================
    // bonsai — дерево растёт само по себе с момента посадки (по настоящему времени, нон-стоп); cowsay — фортуна
    property var toyHas: ({ bonsai: false, cow: false })
    Process {
        id: toyHasProc
        running: true
        command: ["python3", Quickshell.shellDir + "/launcher/toy.py", "has"]
        stdout: StdioCollector { onStreamFinished: { try { root.toyHas = JSON.parse(text); } catch (e) {} } }
    }
    // auto — первое, что стоит: бонсай, потом корова
    readonly property string toyKind: {
        const v = String(Settings.launcher("toy") ?? "auto");
        if (v === "bonsai") return toyHas.bonsai ? "bonsai" : "";
        if (v === "cowsay") return toyHas.cow ? "cowsay" : "";
        if (v === "off") return "";
        return toyHas.bonsai ? "bonsai" : toyHas.cow ? "cowsay" : "";
    }
    property var toyLines: []          // бонсай: строки из кусков [текст, класс]
    property string toyCow: ""         // корова
    property int toyCols: 38
    property int toyRows: 20
    // посадка: зерно и когда посажено — общее для всех открытий (~/.local/state/glyph/bonsai.json)
    property var bonsaiState: ({})
    FileView {
        id: bonsaiFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/glyph/bonsai.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.bonsaiState = JSON.parse(text()); } catch (e) { root.bonsaiState = ({}); } }
        onLoadFailed: root.bonsaiState = ({})
    }
    function bonsaiPlant() {
        bonsaiState = { seed: Math.floor(Math.random() * 1e9), planted: Date.now() };
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" > "$1"', "sh",
                                 bonsaiFile.path, JSON.stringify(bonsaiState)]);
        toyLife = -1;
        toyRender();
    }
    // возраст -> life cbonsai: час — росток, полдня — куст, сутки-двое — полный бонсай (больше 44 — одни голые ветки)
    function bonsaiHours() { return Math.max(0, (Date.now() - (bonsaiState.planted || Date.now())) / 3600000); }
    function bonsaiLife() { return Math.round(6 + 38 * (1 - Math.exp(-bonsaiHours() / 8))); }
    function bonsaiAgeText() {
        const h = bonsaiHours();
        return h < 1 ? Math.max(1, Math.round(h * 60)) + " min" : h < 48 ? Math.floor(h) + " h" : Math.floor(h / 24) + " days";
    }
    property int toyLife: -1
    Process {
        id: toyProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const d = JSON.parse(text);
                if (d.lines) root.toyLines = d.lines;
                if (d.text !== undefined) root.toyCow = d.text;
            } catch (e) {}
        } }
    }
    function toyRender() {
        if (!toyKind || toyProc.running) return;
        if (toyKind === "bonsai") {
            if (!bonsaiState.seed) { bonsaiPlant(); return; }   // первый запуск — посадить
            toyLife = bonsaiLife();
            toyProc.command = ["python3", Quickshell.shellDir + "/launcher/toy.py", "bonsai", String(toyCols), String(toyRows),
                               String(bonsaiState.seed), String(toyLife)];
        } else {
            toyProc.command = ["python3", Quickshell.shellDir + "/launcher/toy.py", "cow", String(Math.max(16, toyCols - 6))];
        }
        toyProc.running = true;
    }
    onToyKindChanged: { toyLines = []; toyCow = ""; if (open) toyRender(); }
    // пока лаунчер открыт, дерево подрастает на глазах (новый life — новый снимок)
    Timer { interval: 60000; repeat: true; running: root.open && root.toyKind === "bonsai"
            onTriggered: if (root.bonsaiLife() !== root.toyLife) root.toyRender() }
    readonly property bool toyReady: toyKind === "bonsai" ? toyLines.length > 0 : toyKind === "cowsay" && toyCow !== ""
    // видна, только когда поиск пуст и справа больше нечего показывать
    readonly property bool toyShown: live && query === "" && toyReady && !otherPreview
    // цвета: natural — зелёные листья и коричневое дерево, mono — оттенки серого (как весь Glyph)
    // matugen — листья и ствол в цветах обоев (их собственные цвета, яркость под тему, чтобы читалось)
    readonly property string toyColorMode: String(Settings.launcher("toyColors") ?? "natural")
    readonly property bool toyMono: toyColorMode === "mono"
    function toyWallPal() {
        const cs = (Theme.wall && Theme.wall.ok && Theme.wall.colors) ? Theme.wall.colors.map(h => Qt.color(h)) : [];
        const dk = !Theme.light;
        const tone = (c, s, l) => Qt.hsla(Math.max(0, c.hslHue), Math.min(1, s), l, 1).toString();
        const col = cs.filter(c => c.hslLightness > 0.04 && c.hslLightness < 0.96 && c.hslSaturation > 0.04);
        // совсем серые обои — серое дерево (matugen тоже всё сереет)
        if (!col.length) return { l: dk ? "#8a8a8a" : "#5a5a5a", L: dk ? "#d0d0d0" : "#3a3a3a", w: dk ? "#6e6e6e" : "#707070",
                                  W: dk ? "#a0a0a0" : "#505050", "": "#7a7a7a" };
        const sc = c => c.hslSaturation * (1 - Math.abs(c.hslLightness - 0.5));
        const leaf = col.reduce((a, c) => sc(c) > sc(a) ? c : a);
        const hd = (a, b) => { const d = Math.abs(a - b) % 1; return Math.min(d, 1 - d); };
        // ствол — самый непохожий по оттенку цвет обоев (нет — тот же, темнее и глуше)
        const far = col.reduce((a, c) => hd(c.hslHue, leaf.hslHue) > hd(a.hslHue, leaf.hslHue) ? c : a);
        const wood = hd(far.hslHue, leaf.hslHue) > 0.08 ? far : leaf;
        // бледные обои — бледное дерево, но цвет всё же виден; сочные — сочное
        const ls = Math.min(0.85, Math.max(0.22, leaf.hslSaturation * 1.6)), ws = Math.min(0.6, Math.max(0.15, wood.hslSaturation * 1.2));
        return { l: tone(leaf, ls, dk ? 0.52 : 0.36), L: tone(leaf, Math.min(1, ls + 0.12), dk ? 0.72 : 0.48),
                 w: tone(wood, ws, dk ? 0.4 : 0.3), W: tone(wood, ws + 0.05, dk ? 0.58 : 0.42), "": dk ? "#6e6e6e" : "#7a7a7a" };
    }
    readonly property var toyPal: toyColorMode === "matugen" ? toyWallPal()
                                : toyMono ? { l: "#8a8a8a", L: "#e6e6e6", w: "#6e6e6e", W: "#b4b4b4", "": "#5a5a5a" }
                                          : { l: "#5f9a3c", L: "#a6d96a", w: "#8a6440", W: "#c9a06b", "": "#6e6e6e" }
    function toyHtml() {
        const esc = t => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/ /g, "&nbsp;");
        return toyLines.map(l => l.map(seg => seg[0].trim()
            ? "<font color='" + (toyPal[seg[1]] || toyPal[""]) + "'>" + esc(seg[0]) + "</font>" : esc(seg[0])).join("")).join("<br>");
    }

    // ---- шелловские бинды Hyprland (launcher/binds.py --check): каких нет — красной строкой, Enter копирует строки конфига ----
    property var binds: ({ missing: [], lines: "", lua: true })
    property real bindsAt: 0
    Process {
        id: bindsProc
        command: ["python3", Quickshell.shellDir + "/launcher/binds.py", "--check"]
        stdout: StdioCollector { onStreamFinished: { try { root.binds = JSON.parse(text); } catch (e) {} root.bindsAt = Date.now(); } }
    }
    function bindsCheck() { if (!bindsProc.running && Date.now() - bindsAt > 10000) bindsProc.running = true; }
    function bindsRows(raw) {
        const m = binds.missing || [];
        if (raw && !/^(binds?|keys?|hotkeys?|keybinds?)/i.test(raw)) return [];
        if (!m.length) return raw ? [{ kind: "binds", sign: "!", at: -1, len: 0, label: "Glyph: all shell keybinds set", desc: "nothing to add" }] : [];
        return [{ kind: "binds", sign: "!", red: true, at: -1, len: 0,
                  label: "not bound: " + m.map(x => x.what + " (" + x.keys + ")").join(", "),
                  desc: "enter: copy the lines for " + (binds.lua ? "hyprland.lua" : "hyprland.conf") }];
    }
    function bindsCopy() {
        if (!binds.lines) return;
        Quickshell.execDetached(["wl-copy", binds.lines]);
        Quickshell.execDetached(["notify-send", "-a", "Glyph", "-t", "6000", "Keybind lines copied",
                                 binds.lines + "\n\npaste them into ~/.config/hypr/" + (binds.lua ? "hyprland.lua" : "hyprland.conf")]);
        hide();
    }
    function depsCopy() {
        if (!deps.cmd) return;
        Quickshell.execDetached(["wl-copy", deps.cmd]);
        Quickshell.execDetached(["notify-send", "-a", "Glyph", "-t", "4000", "Install command copied", deps.cmd + "\n\npaste it into a terminal"]);
        hide();
    }

    // ================= после обновления: что вошло (common/update.sh apply пишет glyph-updated.json) =================
    property var updDone: null            // { from, to, t, log: [{ s, t }], notified, seen }
    property bool updDoneShown: false     // строку «обновлено» уже видели в этом открытии
    FileView {
        id: updDoneFile
        path: root.stateDir + "/glyph-updated.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let d = null;
            try { d = JSON.parse(text()); } catch (e) {}
            root.updDone = d && d.log && d.log.length && !d.seen ? d : null;
            // уведомление шлёт только оболочка, запущенная уже после обновления (первая загрузка файла)
            const first = root.updFirstLoad;
            root.updFirstLoad = false;
            if (first && root.updDone && !root.updDone.notified) updNotify.restart();
        }
    }
    property bool updFirstLoad: true
    // «обновлено» — только когда оболочка запустилась: ждём, пока имя уведомлений держит она сама (qs),
    // иначе notify-send разбудил бы установленный dunst/mako, и тот забрал бы уведомления себе
    Timer {
        id: updNotify
        interval: 1000
        onTriggered: {
            const d = root.updDone;
            if (!d || d.notified) return;
            const n = d.log.length;
            const body = d.log.slice(0, 5).map(x => "• " + x.s).join("\n") + (n > 5 ? "\n+ " + (n - 5) + " more" : "");
            const dm = root.deps.missing || [];
            const body2 = body + (dm.length ? "\n\n! missing packages: " + dm.map(x => x.pkg).join(", ") + "\nopen the launcher: Enter copies the install command" : "");
            Quickshell.execDetached(["sh", "-c",
                'for i in $(seq 30); do busctl --user status org.freedesktop.Notifications 2>/dev/null | grep -qx "Comm=qs" '
                + '&& exec notify-send -a Glyph "$1" "$2"; sleep 1; done', "sh",
                "Glyph updated · " + n + (n === 1 ? " change" : " changes"), body2]);
            root.updDoneMark({ notified: true });
        }
    }
    function updDoneMark(extra) {
        if (!updDone) return;
        const d = Object.assign({}, updDone, extra);
        updDoneFile.setText(JSON.stringify(d) + "\n");
        updDone = d.seen ? null : d;
    }
    function updDoneRows() {
        if (!updDone) return [];
        const n = updDone.log.length;
        return [{ kind: "updated", sign: "*", at: -1, len: 0, label: "Glyph updated: what's new",
                  desc: n + (n === 1 ? " change" : " changes") + (updDone.t ? "  ·  " + ago(updDone.t * 1000) : "") }];
    }
    function updRows(raw) {
        const asked = updWord.test(raw);
        if (!raw && !(upd.behind > 0)) return [];
        if (raw && !asked) return [];
        if (upd.behind > 0) {
            const n = upd.behind;
            return [{ kind: "update", sign: "^", at: -1, len: 0, label: "Glyph: new update", desc: n + (n === 1 ? " commit" : " commits") }];
        }
        return [{ kind: "updCheck", sign: "^", at: -1, len: 0,
                  label: upd.none ? "Glyph: updates unavailable" : updProc.running ? "Glyph: checking…" : "Glyph: up to date",
                  desc: upd.none ? "shell folder is not a git clone" : "Enter: check again" }];
    }
    function stopTimer(r) {
        let list = [];
        try { list = JSON.parse(timersFile.text()) || []; } catch (e) {}
        timersFile.setText(JSON.stringify(list.filter(t => t.end !== r.end && t.end > Date.now())));
    }
    function startTimer(r) {
        let list = [];
        try { list = JSON.parse(timersFile.text()) || []; } catch (e) {}
        list = list.filter(t => t.end > Date.now());
        list.push({ end: Date.now() + r.secs * 1000, secs: r.secs, label: r.tlabel || "" });
        timersFile.setText(JSON.stringify(list));
    }

    // ================= результаты: ответ калькулятора/валют сверху, потом приложения =================
    // зажатый Shift раскрывает под выбранной строкой её доп. действия (стрелки ходят по ним, Enter — выполнить)
    property bool shiftHeld: false
    property bool shiftArmed: false       // Shift зажат один, без других клавиш — ждём, не заглавную ли букву пишут
    property int shiftAt: -1              // строка, под которой раскрыто
    Timer {
        id: shiftHold; interval: 180
        onTriggered: if (root.shiftArmed && root.baseResults[root.sel] && root.extrasFor(root.baseResults[root.sel]).length) {
            root.shiftAt = root.sel; root.shiftHeld = true;
            // строка у нижнего края — подвигаем список, чтобы действия были видны
            if (root.big) root.top = Math.max(root.top, Math.min(root.shiftAt, root.shiftAt + root.xCount - root.visRows + 1));
        }
    }
    function shiftOff() {
        shiftArmed = false; shiftHold.stop();
        if (!shiftHeld || xOut.running) return;
        if (sel > shiftAt) sel = shiftAt;   // стояли на доп. действии — возвращаемся к его строке
        if (!open) { xIn.stop(); xReveal = 0; shiftHeld = false; shiftAt = -1; return; }
        xIn.stop(); xOut.restart();         // сворачиваем: строки сначала съезжают, потом пропадают
    }
    // раскрытие: доп. строки проявляются из шума, строки ниже разъезжаются (и обратно)
    property real xReveal: 0
    readonly property int xCount: shiftHeld && shiftAt >= 0 ? results.length - baseResults.length : 0
    onShiftHeldChanged: if (shiftHeld) { xOut.stop(); xIn.restart(); }
    NumberAnimation { id: xIn; target: root; property: "xReveal"; to: 1; duration: 240; easing.type: Easing.OutCubic }
    NumberAnimation {
        id: xOut; target: root; property: "xReveal"; to: 0; duration: 160; easing.type: Easing.InCubic
        onFinished: { root.shiftHeld = false; root.shiftAt = -1; }
    }
    readonly property var results: {
        const b = baseResults;
        if (!shiftHeld || shiftAt < 0 || !b[shiftAt]) return b;
        return b.slice(0, shiftAt + 1).concat(extrasFor(b[shiftAt]), b.slice(shiftAt + 1));
    }
    function xRow(base, op, label, extra) {
        return Object.assign({ kind: "x", op: op, base: base, label: "↳ " + label, desc: "", sign: " ", at: -1, len: 0,
                               e: base.e }, extra || {});
    }
    function extrasFor(r) {
        if (!r) return [];
        switch (r.kind) {
        case "app": {   // свои окна, если их несколько, и то, что объявило само приложение
            const ws = findWindows(r.e);
            return (ws.length > 1 ? ws.slice(0, 3).map(w => xRow(r, "win", w.title || r.e.name, { desc: "workspace " + w.workspace.name, addr: w.address })) : []).concat(appActRows(r.e));
        }
        case "file": return [xRow(r, "showfile", "show in folder", { desc: "shift+enter" }), xRow(r, "copypath", "copy path", { desc: r.full.replace(root.home, "~") })]
                            .concat(r.dir ? [] : [xRow(r, "openfolder", "open containing folder")]);
        case "web": {
            const c = cardCache[r.label.toLowerCase()], out = [];
            if (c && c.wiki && c.wiki.url) out.push(xRow(r, "wiki", "open wikipedia article"));
            if (c && c.pkg && !c.pkg.installed) out.push(xRow(r, "install", "install " + c.pkg.name, { desc: "in terminal" }));
            out.push(xRow(r, "copyq", "copy text"));
            return out;
        }
        case "wiki": return [xRow(r, "copyurl", "copy the link"), xRow(r, "google", "search google")];
        case "dict": case "mean": return [xRow(r, "google", "search google")];
        case "clip": return [xRow(r, "clipdel", "delete from history", { desc: "delete" })];
        }
        return [];
    }
    function doExtra(r) {
        const b = r.base;
        switch (r.op) {
        case "win": hide(); focusAddr = "address:0x" + r.addr; focusLater.restart(); return;
        case "showfile": Quickshell.execDetached(["sh", Quickshell.shellDir + "/common/showfile.sh", b.full]); hide(); return;
        case "openfolder": Quickshell.execDetached(["xdg-open", b.full.slice(0, b.full.lastIndexOf("/")) || "/"]); hide(); return;
        case "copypath": Quickshell.execDetached(["wl-copy", b.full]); hide(); return;
        case "copyq": Quickshell.execDetached(["wl-copy", b.label]); hide(); return;
        case "copyurl": Quickshell.execDetached(["wl-copy", b.url]); hide(); return;
        case "google": Quickshell.execDetached(["xdg-open", webSearch + encodeURIComponent(ansQ || b.label)]); hide(); return;
        case "wiki": shiftLaunch = true; launchRow(b); shiftLaunch = false; return;
        case "install": shiftLaunch = true; launchRow(b); shiftLaunch = false; return;
        case "clipdel": {
            sh('printf "%s" "$1" | cliphist delete', b.line);
            clips = clips.filter(l => l !== b.line);
            shiftOff(); return;
        }
        }
    }
    readonly property var baseResults: {
        switch (mode) {
        case "help": return guideRows();
        case "clip": return clipRows(modeQuery);
        case "sym": return symRows(modeQuery);
        case "cmd": return cmdRows(modeQuery);
        case "web": return webRows(modeQuery);
        case "file": return fileRows(modeQuery);
        }
        const raw = query.trim();
        const q = raw.toLowerCase();
        const u = usageView;
        // сортировка в QML не стабильная: при равенстве — по алфавиту явно, иначе порядок плывёт
        const byName = (a, b) => root.nameCmp(a.e, b.e);
        if (!q) {
            const all = apps.map(e => ({ kind: "app", e: e, at: -1, len: 0 })).sort((a, b) => ((u[b.e.id] || 0) - (u[a.e.id] || 0)) || byName(a, b));
            const notes = depsRows("").concat(bindsRows(""));
            // в стилях big и card первая строка сразу показана крупно: там самая частая программа, замечания идут следом
            return big ? updDoneRows().concat(all.slice(0, 1), notes, updRows(""), all.slice(1)) : notes.concat(updDoneRows(), updRows(""), all);
        }
        const out = [];
        for (const e of apps) {
            const m = scoreOf(e, q);
            if (m) out.push({ kind: "app", e: e, score: m.score, at: m.at, len: m.len });
        }
        // при равном совпадении — что запускают чаще
        out.sort((a, b) => (a.score - b.score) || ((u[b.e.id] || 0) - (u[a.e.id] || 0)) || root.nameCmp(a.e, b.e));
        const dr = big ? [] : dictRows(raw);
        const top3 = (Settings.launcher("calc") !== false ? calcRows(raw) : []).concat(depsRows(raw), bindsRows(raw), fxRows(raw), timerRows(raw), updRows(raw),
                                                                                    colorRows(raw), tzRows(), mediaRows(raw));
        // порядок жёсткий: все совпадения по приложениям (с начала, с середины, по второму слову) → перевод → поиск в вебе.
        // Перевод и подсказки приходят из сети позже — встают только под приложения, список сверху не прыгает
        const web = top3.length ? [] : sugRows(raw, big ? 9 : 6);
        if (big && ansQ === raw && !top3.length && !out.length)
            return (ansLock.q === ansQ ? ansRows : [{ kind: "wait", sign: String.fromCodePoint(0xF0349), nerd: true, label: raw, desc: "", at: -1, len: 0 }]).concat(web);
        return top3.concat(out, dr, web, big && out.length ? goRows(raw) : []);
    }
    // новый запрос/открытие — список встаёт в начало сразу, без проезда строк
    property bool jump: false
    onQueryChanged: {
        if (!editing) { cur = query.length; anc = -1; }   // запрос сменился не с клавиатуры — курсор в конец
        jump = true; sel = 0; top = 0; jump = false; selKey = ""; ansLate.stop();
        if (ansLock.q !== query.trim()) ansLock = { q: "", order: [] };
        // ищешь приложение (запрос совпал с чьим-то именем) — в сеть не ходим: ни перевода, ни подсказок Google,
        // ни Википедии. Иначе Google на каждую букву поиска программ считал нас роботом и блокировал IP
        const ql = query.trim().toLowerCase();
        appHit = mode === "" && ql !== "" && apps.some(e => scoreOf(e, ql) !== null);
        dictWant = mode === "" && !appHit && Settings.launcher("wiki") !== false && !parseColor(query.trim()) ? dictWord(query) : "";
        dictDelay.restart();
        sugWant = mode === "" ? (appHit ? "" : query.trim()) : mode === "web" ? modeQuery : "";
        sugDelay.restart();
        cardDelay.restart();
        cardPrefetch.restart();
        if (mode === "file") fileDelay.restart();
        ansDecide(false);
    }

    // стрелки ходят по кругу, страницы (wrap = false) упираются в край
    function moveSel(d, wrap) {
        const n = results.length;
        if (!n) return;
        sel = wrap === false ? Math.max(0, Math.min(n - 1, sel + d)) : ((sel + d) % n + n) % n;
        selKey = keyOf(results[sel]);
        if (sel < top) top = sel;
        else if (sel >= top + visRows) top = sel - visRows + 1;
    }
    // Tab: между ответами по кругу, если их несколько; иначе — как стрелка
    function tab(d) {
        const n = ansRows.length;
        if (big && n > 1 && sel < n) { sel = (sel + d + n) % n; selKey = keyOf(results[sel]); }
        else moveSel(d);
    }
    function scrollBy(d) {
        top = Math.max(0, Math.min(Math.max(0, results.length - visRows), top + d));
        sel = Math.max(top, Math.min(top + visRows - 1, sel));
    }
    // колесо: один щелчок (120) — wheelRows строк; тачпад шлёт мелкие порции — копим их
    readonly property int wheelRows: 3
    property real wheelAcc: 0
    function wheelBy(dy) {
        wheelAcc += dy;
        while (Math.abs(wheelAcc) >= 120) {
            const step = wheelAcc > 0 ? -1 : 1;
            wheelAcc += step * 120;
            scrollBy(step * wheelRows);
        }
    }

    function show() {
        if (open) return;
        usageView = usage; usageInit = true; updDoneShown = updDone !== null;
        jump = true; query = ""; sel = 0; top = 0; jump = false; hoverPos = null;
        const at = Hyprland.activeToplevel;
        prevApp = at ? ((at.wayland && at.wayland.appId) || (at.lastIpcObject || {}).class || "") : "";
        live = true;
        open = true;
        refreshRates();
        if (Date.now() - updAt > 3600 * 1000) updCheck();
        depsCheck();
        bindsCheck();
        toyRender();
    }
    function hide() { if (updDoneShown) { updDoneShown = false; updDoneMark({ seen: true }); } shiftOff(); open = false; }
    // бар узнаёт, что лаунчер открыт (отпускает свою клавиатуру), и сообщает, где его окна
    FileView { id: stateOut; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-launcher-state"; printErrors: false }
    // меню бара, окно текста, уведомления: {x, y, w, h} в координатах экрана
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-bar-areas.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.barAreas = JSON.parse(text()) || []; } catch (e) {} }
    }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-notif-state"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { const a = JSON.parse(text()).area; root.notifArea = a && a.h > 0 ? a : null; } catch (e) {} }
    }
    property var barAreas: []
    property var notifArea: null
    function toggle() { if (open) hide(); else show(); }
    function launch(i) { launchRow(results[i]); }
    function launchRow(r) {
        if (!r) return;
        if (r.kind === "x") { doExtra(r); return; }
        switch (r.kind) {
        case "hint": return;
        case "dictwait": return;
        case "wait": Quickshell.execDetached(["xdg-open", webSearch + encodeURIComponent(r.label)]); hide(); return;
        case "wiki": Quickshell.execDetached(["xdg-open", r.url]); hide(); return;
        case "pkg": {
            const c = ansCard, pk = c && c.pkg;
            if (pk && !pk.installed) Quickshell.execDetached(["sh", Quickshell.shellDir + "/common/term.sh", "--hold",
                'for h in paru yay; do command -v "$h" >/dev/null && exec "$h" -S "$1"; done; sudo pacman -S "$1"', pk.name]);
            else Quickshell.execDetached(["xdg-open", webSearch + encodeURIComponent(r.label)]);
            hide(); return;
        }
        case "go": query = r.fill; return;
        case "guide": query = r.fill; return;   // подставляем префикс и остаёмся в лаунчере
        case "cmd": Quickshell.execDetached(["sh", Quickshell.shellDir + "/common/term.sh", "--hold", r.label]); hide(); return;
        case "kill": Quickshell.execDetached(["kill", r.pid]); killRefresh.restart(); return;   // окно не закрываем
        case "web": {
            // Enter — поиск в браузере; Shift: пакета нет в системе — поставить (yay в терминале, подтверждаешь сам),
            // иначе — открыть статью википедии
            const c = cardCache[r.label.toLowerCase()];
            if (shiftLaunch && c && c.pkg && !c.pkg.installed)
                Quickshell.execDetached(["sh", Quickshell.shellDir + "/common/term.sh", "--hold",
                    'for h in paru yay; do command -v "$h" >/dev/null && exec "$h" -S "$1"; done; sudo pacman -S "$1"', c.pkg.name]);
            else if (shiftLaunch && c && c.wiki && c.wiki.url) Quickshell.execDetached(["xdg-open", c.wiki.url]);
            else Quickshell.execDetached(["xdg-open", webSearch + encodeURIComponent(r.label)]);
            hide(); return;
        }
        // папка — в файловом менеджере по умолчанию; файл — в своём приложении, а с Shift — показать в файловом менеджере
        case "file":
            if (r.dir) Quickshell.execDetached(["xdg-open", r.full]);
            else if (shiftLaunch) Quickshell.execDetached(["sh", Quickshell.shellDir + "/common/showfile.sh", r.full]);
            else Quickshell.execDetached(["xdg-open", r.full]);
            hide(); return;
        case "timer": startTimer(r); hide(); return;
        case "appact": bump(r.e.id); hide(); r.act.execute(); return;
        case "media": mediaDo(r.op); return;   // окно не закрываем: видно, что трек сменился
        case "timerStop": stopTimer(r); hide(); return;
        case "update": updApply(); return;
        case "deps": depsCopy(); return;
        case "binds": bindsCopy(); return;
        case "updated": updDoneMark({ seen: true }); return;
        case "updCheck": updCheck(); return;
        // сначала в буфер (дождаться, пока wl-copy его возьмёт), потом вставить в окно, где был курсор —
        // по очереди, иначе вставлялось прежнее содержимое буфера
        case "clip": pasteAfter('printf "%s" "$1" | cliphist decode | wl-copy', r.line); return;
        case "sym": pasteAfter('printf "%s" "$1" | wl-copy', r.copy); return;
        }
        if (r.kind !== "app") {   // калькулятор, валюты, буфер, значки — в буфер обмена
            if (!r.copy) return;
            if (r.ans !== undefined) lastAns = r.ans;
            Quickshell.execDetached(["wl-copy", r.copy]);
            hide();
            return;
        }
        bump(r.e.id);
        // приложение уже открыто — переходим в его окно (и на его воркспейс), второе не запускаем;
        // с Shift — всё равно запускаем (новое окно / вторая копия; однокопийные вроде Telegram покажут главное окно)
        const win = shiftLaunch ? null : findWindow(r.e);
        hide();
        if (!win) { r.e.execute(); return; }
        // Hyprland игнорирует просьбы активировать окно (focus_on_activate) — фокусируем сами,
        // чуть позже: пока лаунчер держит клавиатуру, фокус вернулся бы к нему
        focusAddr = "address:0x" + win.address;
        focusLater.restart();
    }
    Timer { id: killRefresh; interval: 400; onTriggered: root.refreshProcs() }
    // Delete: убрать запись из истории буфера
    function deleteSel() {
        const r = results[sel];
        if (!r || r.kind !== "clip") return;
        sh('printf "%s" "$1" | cliphist delete', r.line);
        clips = clips.filter(l => l !== r.line);
        sel = Math.min(sel, Math.max(0, results.length - 1));
    }
    // вставка (wtype) в окно, где был фокус до лаунчера; в терминалах — Ctrl+Shift+V
    property string prevApp: ""
    // вставка: в терминалах Ctrl+Shift+V, иначе Ctrl+V; ждём, пока окно снова получит клавиатуру
    function pasteAfter(copyCmd, arg) {
        const term = /kitty|term|alacritty|foot|wezterm|ghostty|konsole/i.test(prevApp);
        const keys = term ? "wtype -M ctrl -M shift -k v -m shift -m ctrl" : "wtype -M ctrl -k v -m ctrl";
        hide();
        Quickshell.execDetached(["sh", "-c", copyCmd + " && sleep 0.35 && " + keys, "sh", arg]);
    }
    property string focusAddr: ""
    Timer {
        id: focusLater
        interval: 200
        onTriggered: Quickshell.execDetached(["hyprctl", "eval",
            `local w = hl.get_window("${root.focusAddr}"); if w then hl.dispatch(hl.dsp.focus({ window = w })); `
            + `local ws = hl.get_active_workspace(); if ws and ws.tiled_layout == "scrolling" then `
            + `hl.dispatch(hl.dsp.layout("fit_into_view")) end end`])
    }
    // окно приложения: сверяем appId окна с id ярлыка, его StartupWMClass и названием
    function findWindow(e) { return findWindows(e)[0] || null; }
    function findWindows(e) {
        const norm = k => (k || "").toLowerCase().replace(/\.desktop$/, "");
        const keys = [norm(e.id), norm(e.startupClass), norm(e.name)].filter(k => k);
        const match = id => {
            id = norm(id);
            return id !== "" && keys.some(k => id === k || id.endsWith("." + k) || k.endsWith("." + id));
        };
        return Hyprland.toplevels.values.filter(t => t.wayland && t.workspace && t.workspace.id !== -1
                                                     && match(t.wayland.appId || (t.lastIpcObject || {}).class));
    }

    // горячая клавиша приходит прямо в процесс (hl.dsp.global), без запуска `qs ipc`
    GlobalShortcut { appid: "qs"; name: "launcher"; onPressed: root.toggle() }
    // буфер обмена сразу (qs ipc call launcher clipboard): лаунчер в режиме «;» — Enter вставляет выбранное
    function clipboard() { if (open && mode === "clip") { hide(); return; } show(); query = ";"; }

    IpcHandler {
        target: "launcher"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
        function clipboard(): void { root.clipboard(); }
        function bonsaiNew(): void { root.bonsaiPlant(); }   // посадить заново
        // как зажатый / отпущенный Shift (для проверки без клавиатуры)
        function extras(on: bool): void { if (on) { root.shiftArmed = true; shiftHold.restart(); } else root.shiftOff(); }
        function checkUpdates(): void { root.updCheck(); }   // проверить обновления Glyph сейчас
        // для проверки: открыть с запросом и выбрать строку
        function search(q: string): void { root.show(); root.query = q; }
        function select(i: int): void { root.sel = i; }
        function next(d: int): void { root.moveSel(d); }
        function image(i: int): void { const w = root.card && root.card.wiki; root.lightbox = w && w.imgs ? w.imgs[i] || null : null; }
    }

    // ---- анимация: как у окон громкости и раскладки внизу экрана (volume/ModVolume.qml) ----
    // окно разворачивается строка за строкой, каждая строка вместе с ASCII-рамкой проступает из шума,
    // под конец по рамке пробегает белая линия, а ASCII гаснет; закрытие — то же обратно
    property real roll: 1       // ход 0..1: первая треть пути на строку — место под неё, остальное — шум
    readonly property int rowsN: win.rowsN                        // строк во всё окно
    readonly property real noiseN: Math.max(4, rowsN * 0.6)       // сколько строк одновременно шумит
    readonly property real rolled: roll * (rowsN + noiseN)
    function rowP(i) { return roll >= 1 ? 1 : Math.max(0, Math.min(1, (rolled - i) / noiseN)); }
    readonly property real reveal: rowP(0)                        // верх окна: строка поиска, заголовок
    readonly property real revealEnd: rowP(rowsN - 1)             // низ окна: статусная строка
    property real intro: 0      // белая рамка
    // открыт или ещё доигрывает закрытие: карточки справа держатся до конца анимации, иначе на Enter
    // они пропадали сразу и список под ними съезжал
    property bool live: false
    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: root; property: "roll"; from: 0; to: 1; duration: Fx.revealMs }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(Fx.revealMs * (1 - Fx.morphLead / 6)) }
            NumberAnimation { target: root; property: "intro"; from: 0; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        }
    }
    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "roll"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "intro"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
        }
        ScriptAction { script: { root.roll = 1; if (!root.open) root.live = false; } }
    }
    // после закрытия (когда доиграла анимация) выкидываем всё временное: эмодзи, карточки, подсказки,
    // скачанные картинки (лежат в tmpfs — это тоже оперативка) — и просим JS-движок собрать мусор
    Timer {
        id: dropTimer
        interval: Fx.closeMs + 300
        onTriggered: {
            root.symbols = [];
            root.cardCache = {};
            root.webSug = { q: "", list: [] };
            root.previewText = "";
            root.lightboxBig = "";
            Quickshell.execDetached(["sh", "-c", 'rm -rf "$1"', "sh",
                (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-launcher-web"]);
            gc();
        }
    }
    onOpenChanged: {
        anc = -1; cur = query.length;
        if (open) dropTimer.stop(); else dropTimer.restart();
        if (!open) lightbox = null;
        stateOut.setText(JSON.stringify({ open: open }));
        if (open) { hideAnim.stop(); roll = 0; intro = 0; showAnim.restart(); }
        else { showAnim.stop(); hideAnim.restart(); }
    }

    component Label: Text {
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: 16
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }


    property bool blinkOn: true
    Timer { interval: 530; repeat: true; running: root.open; onTriggered: root.blinkOn = !root.blinkOn }

    // окно на весь экран и прозрачное: размер поверхности не меняется никогда (без дёрганья)
    PanelWindow {
        id: win
        visible: root.open || hideAnim.running
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-launcher"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно
        Component { id: winFx; ThemeFx { spot: winSpot; itemX: 0; screenW: win.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }

        MouseArea { anchors.fill: parent; onClicked: root.hide() }   // клик мимо — закрыть

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 10
        readonly property int rowsN: Math.max(3, Math.ceil(box.fullH / lh))

        // ---- клавиатура ----
        Item {
            id: keys
            focus: true
            Component.onCompleted: root.keysItem = keys
            Keys.onReleased: ev => { if (ev.key === Qt.Key_Shift) root.shiftOff(); }
            Keys.onPressed: ev => {
                const k = ev.key;
                if (k === Qt.Key_Shift) { if (!ev.isAutoRepeat && !root.shiftHeld) { root.shiftArmed = true; shiftHold.restart(); } }
                else if (root.shiftArmed && !root.shiftHeld) { root.shiftArmed = false; shiftHold.stop(); }   // Shift+буква — просто заглавная
                else if (root.shiftHeld && ev.text && ev.text.length === 1 && ev.text > " ") root.shiftOff();   // начали печатать
                const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0, shift = (ev.modifiers & Qt.ShiftModifier) !== 0;
                // строка ввода: Ctrl+A — выделить всё, Shift+←/→/Home/End — выделение, Ctrl+←/→ — по словам;
                // Ctrl+C копирует выделенное (без выделения — результат строки), Ctrl+X вырезает; буква/вставка заменяют выделенное
                if (k === Qt.Key_A && ctrl) { if (root.query.length) { root.anc = 0; root.cur = root.query.length; } ev.accepted = true; return; }
                if ((k === Qt.Key_C || k === Qt.Key_Insert) && ctrl) { root.doCopy(); ev.accepted = true; return; }
                if (k === Qt.Key_X && ctrl) { if (root.hasSel) { root.doCopy(); root.cutSel(); } root.blinkOn = true; ev.accepted = true; return; }
                if ((k === Qt.Key_V && ctrl) || (k === Qt.Key_Insert && shift)) {
                    pasteProc.running = true; root.blinkOn = true; ev.accepted = true; return;
                }
                if (!root.lightbox && (k === Qt.Key_Left || k === Qt.Key_Right || k === Qt.Key_Home || k === Qt.Key_End)) {
                    const c = root.cur;
                    if (!shift && root.hasSel && (k === Qt.Key_Left || k === Qt.Key_Right)) root.moveCur(k === Qt.Key_Left ? root.selA : root.selB, false);
                    else root.moveCur(k === Qt.Key_Home ? 0 : k === Qt.Key_End ? root.query.length
                                      : k === Qt.Key_Left ? (ctrl ? root.wordLeft(c) : c - 1) : (ctrl ? root.wordRight(c) : c + 1), shift);
                    root.blinkOn = true; ev.accepted = true; return;
                }
                // прочие клавиши (стрелки по списку, Enter, Esc…) снимают выделение
                if (root.hasSel && k !== Qt.Key_Shift && k !== Qt.Key_Control && k !== Qt.Key_Alt && k !== Qt.Key_Meta
                    && k !== Qt.Key_Backspace && k !== Qt.Key_Delete && !(ev.text && ev.text >= " " && !ctrl)) root.anc = -1;
                if (root.lightbox && (k === Qt.Key_Plus || k === Qt.Key_Equal)) { lb.zoomAt(lb.zoom * 1.5, lb.width / 2, lb.height / 2); ev.accepted = true; return; }
                if (root.lightbox && k === Qt.Key_Minus) { lb.zoomAt(lb.zoom / 1.5, lb.width / 2, lb.height / 2); ev.accepted = true; return; }
                if (root.lightbox && k === Qt.Key_0) { lb.resetZoom(true); ev.accepted = true; return; }
                if (k === Qt.Key_Escape) { if (root.lightbox && lb.zoomed) lb.resetZoom(true); else if (root.lightbox) root.lightbox = null; else if (root.query) root.query = ""; else root.hide(); }
                else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                    root.shiftLaunch = (ev.modifiers & Qt.ShiftModifier) !== 0;
                    root.launch(root.sel);
                    root.shiftLaunch = false;
                }
                else if (k === Qt.Key_Backtab || (k === Qt.Key_Tab && (ev.modifiers & Qt.ShiftModifier))) root.tab(-1);
                else if (k === Qt.Key_Tab) root.tab(1);
                else if (k === Qt.Key_Up) root.moveSel(-1);
                else if (k === Qt.Key_Down) root.moveSel(1);
                else if (k === Qt.Key_PageUp) root.moveSel(-root.visRows, false);
                else if (k === Qt.Key_PageDown) root.moveSel(root.visRows, false);
                else if (k === Qt.Key_Delete) {   // в конце строки — как раньше: удалить выбранную строку списка (буфер и т.п.)
                    if (root.hasSel) root.cutSel();
                    else if (root.cur < root.query.length) root.edit(root.query.slice(0, root.cur) + root.query.slice(root.cur + 1), root.cur);
                    else root.deleteSel();
                }
                else if (k === Qt.Key_Backspace) {
                    if (ctrl) root.edit("", 0);
                    else if (root.hasSel) root.cutSel();
                    else if (root.cur > 0) root.edit(root.query.slice(0, root.cur - 1) + root.query.slice(root.cur), root.cur - 1);
                }
                else if (ev.text && ev.text.length === 1 && ev.text >= " " && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier)))
                    root.insertText(ev.text);
                else return;
                root.blinkOn = true;
                ev.accepted = true;
            }
        }
        Connections {
            target: root
            function onOpenChanged() { if (root.open) keys.forceActiveFocus(); }
        }

        // ---------- просмотр картинки: затемнение + размытие (Hyprland размывает под полупрозрачным), картинка по центру ----------
        Item {
            id: lb
            anchors.fill: parent
            z: 100
            property real k: root.lightbox ? 1 : 0
            Behavior on k { NumberAnimation { duration: root.lightbox ? 260 : Fx.closeMs; easing.type: root.lightbox ? Easing.OutCubic : Fx.closeEasing } }
            visible: k > 0
            property var shown: null              // держим картинку, пока доигрывает закрытие
            Connections { target: root; function onLightboxChanged() { if (root.lightbox) lb.shown = root.lightbox; lb.resetZoom(false); } }
            Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.62 * lb.k }   // простое затемнение
            // ---- зум: колесо — к курсору, перетаскивание — двигать, двойной клик — 1× ↔ 2.5×, Esc / 0 — сброс ----
            property real zoom: 1
            property real panX: 0
            property real panY: 0
            property bool dragging: false
            Behavior on zoom { enabled: !lb.dragging; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on panX { enabled: !lb.dragging; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on panY { enabled: !lb.dragging; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            readonly property bool zoomed: zoom > 1.01
            function resetZoom(anim) { dragging = !anim; zoom = 1; panX = 0; panY = 0; dragging = false; }
            // картинка не улетает: край не дальше середины экрана
            function clampPan() {
                const im = lbBig.status === Image.Ready ? lbBig : lbSmall;
                const mx = Math.max(0, (im.paintedWidth * zoom - width) / 2) + width * 0.25 * (zoom > 1 ? 1 : 0);
                const my = Math.max(0, (im.paintedHeight * zoom - height) / 2) + height * 0.25 * (zoom > 1 ? 1 : 0);
                panX = Math.max(-mx, Math.min(mx, panX)); panY = Math.max(-my, Math.min(my, panY));
            }
            // точка под курсором остаётся на месте
            function zoomAt(z2, mx, my) {
                z2 = Math.max(1, Math.min(10, z2));
                const cx = width / 2, cy = height / 2, z = zoom;
                if (z2 <= 1.001) { resetZoom(true); return; }
                const nx = mx - cx - (mx - cx - panX) * z2 / z, ny = my - cy - (my - cy - panY) * z2 / z;
                zoom = z2; panX = nx; panY = ny;
                clampPan();
            }
            MouseArea {
                anchors.fill: parent
                enabled: lb.k > 0
                cursorShape: lb.dragging ? Qt.ClosedHandCursor : lb.zoomed ? Qt.OpenHandCursor : Qt.ArrowCursor
                property real sx: 0; property real sy: 0; property real spx: 0; property real spy: 0
                property bool moved: false
                onPressed: m => { sx = m.x; sy = m.y; spx = lb.panX; spy = lb.panY; moved = false; }
                onPositionChanged: m => {
                    if (!pressed || !lb.zoomed) return;
                    if (!moved && Math.abs(m.x - sx) + Math.abs(m.y - sy) < 4) return;
                    moved = true; lb.dragging = true;
                    lb.panX = spx + m.x - sx; lb.panY = spy + m.y - sy;
                    lb.clampPan();
                }
                onReleased: lb.dragging = false
                onClicked: if (!moved && !lb.zoomed) root.lightbox = null
                onDoubleClicked: m => { if (lb.zoomed) lb.resetZoom(true); else lb.zoomAt(2.5, m.x, m.y); }
                onWheel: w => lb.zoomAt(lb.zoom * Math.pow(1.2, w.angleDelta.y / 120), w.x, w.y)
            }
            Item {   // всё, что зумится: превью, большая картинка, рамка
                id: zoomer
                anchors.fill: parent
                transform: [
                    Scale { origin.x: zoomer.width / 2; origin.y: zoomer.height / 2; xScale: lb.zoom; yScale: lb.zoom },
                    Translate { x: lb.panX; y: lb.panY }
                ]
            Image {   // большую скачать не вышло — превью в родном размере (не растягиваем, чтобы не мылить)
                id: lbSmall
                anchors.centerIn: parent
                // светлая тема: картинка в родных цветах; текстура слоя — в разрешении картинки, чтобы зум не мылил
                readonly property real layerK: Math.max(1, Math.min(3, sourceSize.width / Math.max(1, width)))
                layer.textureSize: Qt.size(Math.round(width * layerK), Math.round(height * layerK)); layer.smooth: true
                layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: lbSmall; screenW: win.width; full: 1 }
                width: Math.min(parent.width * 0.8, sourceSize.width)
                height: Math.min(parent.height * 0.8, sourceSize.height)
                fillMode: Image.PreserveAspectFit
                source: root.lightboxTried && !root.lightboxBig ? root.fileUrl(lb.shown ? lb.shown.p : "") : ""
                asynchronous: true
                cache: false
                smooth: true
                visible: source != ""
                opacity: lb.k
                scale: 0.92 + 0.08 * lb.k
            }
            Image {   // большая, когда докачается — поверх превью
                id: lbBig
                anchors.centerIn: parent
                readonly property real layerK: Math.max(1, Math.min(3, sourceSize.width / Math.max(1, width)))
                layer.textureSize: Qt.size(Math.round(width * layerK), Math.round(height * layerK)); layer.smooth: true
                layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: lbBig; screenW: win.width; full: 1 }
                width: Math.min(parent.width * 0.8, sourceSize.width)
                height: Math.min(parent.height * 0.8, sourceSize.height)
                fillMode: Image.PreserveAspectFit
                source: root.fileUrl(root.lightboxBig)
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                property real appear: status === Image.Ready ? 1 : 0
                Behavior on appear { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                opacity: lb.k * appear
                scale: (0.92 + 0.08 * lb.k) * (0.96 + 0.04 * appear)
            }
            ImgFrame {
                img: lbBig.status === Image.Ready ? lbBig : lbSmall
                show: lb.k > 0 && (lbBig.status === Image.Ready || lbSmall.visible)
                placeholder: false
                gap: 10
                opacity: lb.k
                scale: lbBig.scale
                fg: root.fgColor; dim: root.dimColor
            }
            }   // zoomer
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.verticalCenter
                anchors.topMargin: Math.min(parent.height * 0.4, Math.max(lbSmall.paintedHeight, lbBig.paintedHeight) / 2) + 22
                opacity: lb.k
                color: root.dimColor
                font.bold: false
                readonly property bool ready: lbBig.status === Image.Ready || (root.lightboxTried && !root.lightboxBig) || lbBig.status === Image.Error
                visible: ready && !lb.zoomed
                text: "wheel: zoom · double click · click / Esc: close"
            }
            AsciiSpinner {   // пока большая качается — по центру
                anchors.centerIn: parent
                visible: lb.k > 0 && lbBig.status !== Image.Ready && !(root.lightboxTried && !root.lightboxBig) && lbBig.status !== Image.Error
                opacity: lb.k
                label: "loading"
                cols: 19; rows: 9; pixelSize: 22
                fg: root.fgColor; dim: root.dimColor; fontName: root.fontName
            }
        }

        // ---------- рамка ----------
        Item {
            id: box
            // авто-прозрачность (common/SpotDens.qml): где окно, раскрытое до конца
            SpotDens {
                id: winSpot
                key: "launcher"; screen: win.screen
                on: root.open
                rect: [box.x, box.wantY, box.width, box.baseH + box.extraWant]
            }
            readonly property int pad: Math.round(win.cw * 2)
            width: root.big ? 900 : Math.ceil(root.cols * win.cw) + 2 * pad
            // TUI: поле сверху и снизу по 0.75 pad, подпись над списком — своя строка, перед статусной — 16 px с линией посередине
            readonly property real baseH: root.paned ? 436 : root.big ? 512 : root.tui ? Math.round(1.5 * pad) + header.height + win.lh + root.visRows * win.lh + 16 + footer.height
                                                   : header.height + root.visRows * win.lh + footer.height + 2 * pad
            readonly property real fullH: baseH + extraH
            // карточка растёт только вниз и только до края экрана: окно не прыгает под курсором
            readonly property real extraCap: Math.max(0, Math.min(win.height * 0.5, parent.height - 12 - wantY - baseH))
            height: root.roll >= 1 ? fullH : Math.max(2, Math.min(fullH, Math.ceil(root.rolled) * win.lh))
            clip: root.roll < 1
            // доп. высота под словарную статью: вниз, плавно; что не влезло — листается колесом
            Binding { target: root; property: "bigExtra"; value: box.extraCap }
            readonly property real extraWant: root.big ? (bigL.item ? Math.min(box.extraCap, bigL.item.bodyWant - bigL.item.baseBody) : 0)
                : !root.previewOn ? 0
                : root.webSel ? Math.max(0, Math.min(box.extraCap, cardCol.implicitHeight + 8 - root.visRows * win.lh))
                : root.updSel ? Math.max(0, Math.min(box.extraCap, (depsCard.visible ? depsCard : updCard).implicitHeight + 8 - root.visRows * win.lh))
                : root.selRow && root.selRow.kind === "media" ? Math.max(0, Math.min(box.extraCap, mediaCard.implicitHeight + 8 - root.visRows * win.lh))
                : root.selRow && root.selRow.kind === "color" ? Math.max(0, Math.min(box.extraCap, colorCard.implicitHeight + 8 - root.visRows * win.lh))
                : (root.dictShown || (root.selRow && root.selRow.kind === "dict"))
                ? Math.max(0, Math.min(box.extraCap, dictText.implicitHeight + 8 - root.visRows * win.lh)) : 0
            property real extraH: extraWant
            Behavior on extraH { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            // место из настроек: center / top (на 22% высоты) / bottom — по центру по горизонтали,
            // custom — x/y в пикселях от левого верхнего угла
            readonly property string posMode: String(Settings.launcher("pos") || "center")
            readonly property bool customPos: posMode === "custom"
            x: customPos ? Math.round(Math.max(0, Math.min(parent.width - width, Number(Settings.launcher("x")) || 0)))
                         : Math.round((parent.width - width) / 2)
            // если там окна бара/уведомления — встаёт под ними (но не ниже края экрана)
            readonly property real baseY: customPos ? Math.round(Number(Settings.launcher("y")) || 0)
                : posMode === "top" ? Math.round(parent.height * 0.22)
                : posMode === "bottom" ? Math.round(parent.height * 0.92 - baseH)
                : Math.round((parent.height - baseH) / 2)
            readonly property real wantY: {
                let y = baseY;
                if (win.screen !== Quickshell.screens[0]) return y;
                const areas = root.barAreas.concat(root.notifArea ? [root.notifArea] : []).sort((p, q) => p.y - q.y);
                for (const a of areas)
                    if (a && a.h > 0 && x < a.x + a.w && x + width > a.x && a.y < y + baseH)
                        y = Math.max(y, a.y + a.h + 12);
                return Math.round(Math.max(0, Math.min(y, parent.height - baseH - 12)));
            }
            y: wantY
            Behavior on y { enabled: root.open; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            // под просмотром картинки лаунчер размывается
            layer.enabled: lb.k > 0
            layer.effect: MultiEffect { blurEnabled: true; blur: lb.k; blurMax: 40; brightness: -0.15 * lb.k }

            MouseArea {   // клики внутри не закрывают; колесо листает список в любом месте окна
                anchors.fill: parent
                onWheel: wheel => root.wheelBy(wheel.angleDelta.y)
            }

            // фон разворачивается вместе с рамкой
            Rectangle {
                width: parent.width
                height: parent.height
                color: Theme.bg(0.6, winSpot)
                radius: Theme.radiusFor(width, height) * root.intro    // скругление как у окон Hyprland
            }

            // белая линия по периметру прорисовывается (dash-трюк), разрыв под заголовок
            Shape {
                id: frame
                visible: !root.tui
                opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                readonly property real x0: 0.5
                readonly property real y0: 0.5
                readonly property real x1: width - 0.5
                readonly property real y1: height - 0.5
                readonly property real tx0: box.pad - 3
                readonly property real tx1: tx0 + titleTag.width + 6
                readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                ShapePath {
                    strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: root.intro >= 1 ? ShapePath.SolidLine : ShapePath.DashLine   // после прорисовки — сплошная (окно растёт под карточку)
                    dashPattern: [frame.per + 2, frame.per + 2]
                    dashOffset: (frame.per + 2) * (1 - root.intro)
                    startX: frame.tx1; startY: frame.y0
                    // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                    PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
                }
            }
            // ---- TUI: скруглённая рамка ╭─ glyph · run ─╮, секции ├───┤ с подписями, полоса прокрутки ----
            Shape {
                id: tframe
                visible: root.tui
                opacity: Fx.frameOpacity
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                readonly property real rr: Math.min(Theme.hyprRounding, height / 2, width / 2)
                readonly property real x0: 0.5
                readonly property real y0: 0.5
                readonly property real x1: width - 0.5
                readonly property real y1: height - 0.5
                readonly property real tx0: box.pad - 3
                readonly property real tx1: tx0 + titleTag.width + 6
                readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                ShapePath {
                    strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: root.intro >= 1 ? ShapePath.SolidLine : ShapePath.DashLine
                    dashPattern: [tframe.per + 2, tframe.per + 2]
                    dashOffset: (tframe.per + 2) * (1 - root.intro)
                    startX: tframe.tx1; startY: tframe.y0
                    // контур по часовой от разрыва под заголовком; углы — суперэллипс с rounding_power Hyprland
                    PathPolyline { path: Theme.roundRectPath(tframe.x0, tframe.y0, tframe.x1, tframe.y1, tframe.rr, tframe.tx0, tframe.tx1) }
                }
            }
            // разделители секций: линия от стенки до стенки, подпись слева и справа в разрыве линии
            Repeater {
                model: root.tui && !root.big ? 2 : 0
                Item {
                    id: tr
                    required property int index
                    readonly property string ltext: index ? "" : root.mode === "help" ? "guide" : root.mode === "clip" ? "history"
                                                             : root.mode === "file" ? "entries" : "results"
                    readonly property string rtext: index ? "" : root.results.length + (root.results.length === 1 ? " item" : " items")
                    x: 0; y: Math.round(index ? footer.y - 8 : listArea.y - win.lh / 2)
                    width: box.width; height: 1
                    opacity: Fx.frameOpacity * Math.min(1, root.intro * 1.5)
                    readonly property real lw: ltext ? tl.implicitWidth + 2 * win.cw : 0
                    readonly property real rw: rtext ? trt.implicitWidth + 2 * win.cw : 0
                    Rectangle { x: 0; width: box.pad - win.cw; height: 1; color: root.dimColor }
                    Rectangle { x: box.pad - win.cw + tr.lw; width: Math.max(0, box.width - x - tr.rw - box.pad + win.cw); height: 1; color: root.dimColor }
                    Rectangle { x: box.width - box.pad + win.cw; width: box.pad - win.cw; height: 1; color: root.dimColor }
                    Label { id: tl; x: box.pad; anchors.verticalCenter: parent.verticalCenter; font.bold: false; color: root.dimColor; text: root.scramble(tr.ltext, root.reveal) }
                    Label { id: trt; x: box.width - box.pad - implicitWidth; anchors.verticalCenter: parent.verticalCenter; font.bold: false; color: root.dimColor; text: root.scramble(tr.rtext, root.reveal) }
                }
            }
            // полоса прокрутки на правой стенке рамки напротив списка
            Item {
                visible: root.tui && !root.big && root.results.length > root.visRows
                x: box.width - 3; y: listArea.y
                width: 5; height: root.visRows * win.lh
                opacity: Math.min(1, root.intro * 1.5)
                Rectangle {
                    readonly property real n: Math.max(1, root.results.length)
                    x: 1; width: 3
                    y: parent.height * Math.min(1, (listArea.scrollY / win.lh) / n)
                    height: Math.max(8, parent.height * root.visRows / n)
                    color: root.fgColor
                }
            }
            // уголки и заголовок рамки — поверх окна, но вне его обрезки: при сворачивании (roll)
            // окно обрезается по своему краю, а «[ RUN ]» висит над ним на линии рамки
            Item {
                parent: box.parent
                x: box.x; y: box.y; z: box.z + 1
                width: box.width; height: box.height
                opacity: box.opacity
                visible: box.visible
                // уголки-скобки, как у окна настроек
                Repeater {
                    model: root.tui || Theme.hyprRounding > 0 || Settings.fx("corners") !== true ? 0 : 4   // уголки-скобки — только у квадратных окон: при скруглении Hyprland их нет
                    Item {
                        required property int index
                        readonly property bool r: index % 2 === 1
                        readonly property bool b: index > 1
                        x: r ? box.width - 12 : -2; y: b ? box.height - 12 : -2
                        width: 14; height: 14
                        opacity: Math.min(1, root.intro * 1.6)
                        Rectangle { x: parent.r ? 12 : 0; y: 0; width: 2; height: 14; color: Theme.ink("#ffffff"); opacity: Fx.frameOpacity }
                        Rectangle { x: 0; y: parent.b ? 12 : 0; width: 14; height: 2; color: Theme.ink("#ffffff"); opacity: Fx.frameOpacity }
                    }
                }
                // заголовок висит на линии рамки: над рамкой фона нет — даём ему свою подложку
                Rectangle {
                    x: titleTag.x - 3
                    y: titleTag.y
                    width: titleTag.width + 6
                    height: Math.max(0, -titleTag.y - ascii.my)
                    topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius   // верх — по скруглению Hyprland
                    color: Theme.bg(0.6, winSpot)
                }
                Label {
                    id: titleTag
                    x: box.pad
                    y: -height / 2
                    // в скобках, как у меню бара (словарь и т.д.)
                    text: root.flash ? "[ " + root.flash.toUpperCase() + " ]"
                        : root.tui ? root.scramble("[ GLYPH · " + root.modeName.toUpperCase() + " ]", root.reveal) : root.scramble(root.modeTitle, root.reveal)
                }
            }

            // ASCII-рамка, пока окно разворачивается: символы стоят по линии рамки (центр знака — на краю окна), поэтому фон
            // сначала на полклетки шире окна, а с белой линией ужимается до неё. Раскрылось — ничего этого нет
            Item {
                id: ascii
                parent: box.parent
                x: box.x; y: box.y; z: box.z + 1
                readonly property bool on: root.roll < 1 || root.intro < 1
                visible: on && box.visible
                readonly property int mx: on ? Math.round(win.cw / 2 * (1 - root.intro)) : 0
                readonly property int my: on ? Math.round(win.lh / 2 * (1 - root.intro)) : 0
                Rectangle { x: -parent.mx; y: -parent.my; width: box.width + 2 * parent.mx; height: parent.my; color: Theme.bg(0.6, winSpot) }
                Rectangle { x: -parent.mx; y: box.height; width: box.width + 2 * parent.mx; height: parent.my; color: Theme.bg(0.6, winSpot) }
                Rectangle { x: -parent.mx; width: parent.mx; height: box.height; color: Theme.bg(0.6, winSpot) }
                Rectangle { x: box.width; width: parent.mx; height: box.height; color: Theme.bg(0.6, winSpot) }
                readonly property int cols: win.cw > 0 ? Math.max(4, Math.round(box.width / win.cw) + 1) : 4      // до раскладки ширина знака — ноль
                // место под имя окна: оно само стоит на линии
                readonly property int t0: win.cw > 0 ? Math.max(1, Math.floor((box.pad - 3) / win.cw + 0.5)) : 1
                readonly property int t1: win.cw > 0 ? Math.max(t0, Math.ceil((box.pad + titleTag.width + 3) / win.cw + 0.5)) : 1
                Repeater {
                    model: ascii.on ? win.rowsN + 1 : 0
                    Label {
                        required property int index
                        readonly property bool last: index === win.rowsN
                        readonly property real p: root.rowP(Math.min(index, win.rowsN - 1))
                        x: Math.round(-win.cw / 2); y: Math.round((last ? box.fullH : index * win.lh) - win.lh / 2); height: win.lh
                        verticalAlignment: Text.AlignVCenter
                        visible: p > 0 && (last || y + win.lh * 0.75 < box.fullH)
                        opacity: 1 - Fx.asciiFade(root.intro)
                        text: {
                            const c = ascii.cols;
                            return root.scramble(last ? "+" + "-".repeat(c - 2) + "+" : index ? "|" + " ".repeat(c - 2) + "|"
                                : "+" + "-".repeat(ascii.t0 - 1) + " ".repeat(ascii.t1 - ascii.t0) + "-".repeat(Math.max(0, c - ascii.t1 - 1)) + "+", p);
                        }
                    }
                }
            }

            // ---- стиль big: всё, кроме строки поиска и рамки; живёт, только пока окно открыто ----
            Loader {
                id: bigL
                active: root.big && root.live
                readonly property var panel: win
                width: box.width; height: box.fullH
                sourceComponent: root.paned ? cardC : bigC
                Component { id: bigC; BigView { app: root; win: bigL.panel } }
                Component { id: cardC; CardView { app: root; win: bigL.panel } }
            }

            // ---- строка поиска ----
            Item {
                id: header
                x: root.big ? 20 : box.pad
                y: root.big ? Math.round(22 - height / 2) : root.tui ? Math.round(box.pad * 0.75) : box.pad / 2
                width: root.paned ? root.cardHead : box.width - 2 * box.pad
                clip: root.paned
                height: win.lh + 8
                Item {
                width: parent.width; height: parent.height
                x: root.paned ? -Math.max(0, Math.ceil(prompt.implicitWidth + curMeasure.implicitWidth + 2 * win.cw - width)) : 0
                Label {
                    id: prompt
                    anchors.verticalCenter: parent.verticalCenter
                    // TUI: как в терминале — user@host ~/путь и знак своего шелла (символы только из основного шрифта: ❯ ⏎ в Terminus нет)
                    textFormat: root.tui && root.reveal >= 1 ? Text.StyledText : Text.PlainText
                    text: !root.tui ? root.scramble("> ", root.reveal)
                        : root.reveal < 1 ? root.scramble(root.userHost + " " + root.modePath + " " + root.promptChar + " ", root.reveal)
                        : root.escH(root.userHost) + " " + root.escH(root.modePath)   // user@host белым, как во время появления
                          + " " + root.escH(root.promptChar) + "&nbsp;"   // обычный пробел в конце Qt съедает
                    color: root.tui && !root.big ? root.fgColor : root.dimColor
                    font.bold: !root.big
                }
                Label { id: qMeasure; visible: false; text: root.query }
                Label { id: curMeasure; visible: false; text: root.query.slice(0, root.cur) }
                Label { id: selAMeasure; visible: false; text: root.query.slice(0, root.hasSel ? root.selA : root.cur) }
                Label { id: selBMeasure; visible: false; text: root.query.slice(0, root.hasSel ? root.selB : root.cur) }
                Rectangle {   // выделение (Ctrl+A / Shift+стрелки): растекается, снимается — сжимается
                    visible: width > 0.5
                    x: prompt.implicitWidth - 1 + selAMeasure.implicitWidth
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.hasSel ? selBMeasure.implicitWidth - selAMeasure.implicitWidth + 2 : 0
                    Behavior on width { NumberAnimation { duration: root.hasSel ? 180 : 120; easing.type: Easing.OutCubic } }
                    height: probe.implicitHeight
                    color: "#55ffffff"
                }
                Label {
                    id: qText
                    x: prompt.implicitWidth
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.query
                }
                // есть обновление Glyph — подпись справа в строке поиска (Enter на строке «обновление» / клик — обновить)
                Label {
                    id: updNote
                    readonly property bool want: root.upd.behind > 0 && !root.big
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: want && prompt.implicitWidth + qMeasure.implicitWidth + 24 < x
                    color: root.dimColor
                    font.bold: false
                    text: root.scramble("^ update available · " + root.upd.behind, root.reveal)
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.updApply()
                    }
                }
                Rectangle {   // блочный курсор; буква под ним рисуется поверх, цветом фона
                    visible: root.blinkOn && root.open
                    x: prompt.implicitWidth + curMeasure.implicitWidth
                    Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }   // курсор доезжает, а не прыгает
                    anchors.verticalCenter: parent.verticalCenter
                    width: win.cw
                    height: probe.implicitHeight
                    color: root.fgColor
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.query.charAt(root.cur)
                        color: "#000000"
                    }
                }
                Rectangle {   // линия под поиском
                    visible: !root.tui
                    anchors.bottom: parent.bottom
                    width: parent.width * Math.min(1, root.intro * 1.3)
                    height: 1
                    color: root.dimColor
                    opacity: 0.5
                }
                }
            }

            // ---- список ----
            Item {
                id: listArea
                visible: !root.big
                x: box.pad - win.cw
                y: header.y + header.height + (root.tui ? win.lh : 4)
                // ширина без анимации — по ней строки обрезают текст (иначе описания дёргаются, пока панель уезжает);
                // сама ширина едет плавно и в целых пикселях: на дробных текст скачет на пиксель туда-сюда
                readonly property real targetW: box.width - 2 * box.pad + 2 * win.cw - previewPane.room
                property real animW: targetW
                Behavior on animW { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                width: Math.round(animW)
                // ширина, по которой строки обрезают текст: сужение — сразу, расширение — после анимации
                // (иначе длинные описания на миг налезают на названия), в обоих случаях один пересчёт
                property real elideW: targetW
                onTargetWChanged: { if (targetW < elideW) { elideW = targetW; elideLater.stop(); } else elideLater.restart(); }
                Timer { id: elideLater; interval: 210; onTriggered: listArea.elideW = listArea.targetW }
                height: root.visRows * win.lh + box.extraH
                clip: true
                // плавная прокрутка, как в окне текста песни (Fx.scrollMs)
                property real scrollY: root.top * win.lh
                Behavior on scrollY {
                    enabled: !root.jump
                    NumberAnimation { duration: Fx.scrollMs; easing.type: Fx.scrollEasing }
                }

                Repeater {
                    model: root.big ? 0 : root.results.length
                    Item {
                        id: row
                        required property int index
                        readonly property int i: index
                        readonly property var r: root.results[i] || null
                        readonly property bool cur: i === root.sel
                        // проявление волной сверху вниз (от верха видимой части); задержка ограничена — все строки доходят до 1
                        // доп. действия (Shift): проявляются по очереди сверху вниз
                        readonly property int xk: root.xCount > 0 && i > root.shiftAt && i <= root.shiftAt + root.xCount ? i - root.shiftAt : 0
                        readonly property real xp: xk ? Math.max(0, Math.min(1, root.xReveal * (1 + 0.25 * root.xCount) - 0.25 * (xk - 1))) : 1
                        readonly property real p: xp * root.rowP(2 + Math.max(0, Math.min(index - root.top, root.visRows)))
                        width: listArea.width
                        height: win.lh
                        // ниже раскрытой строки всё разъезжается: доп. строки выезжают из-под неё, остальные съезжают вниз
                        readonly property real xShift: root.xCount > 0 && i > root.shiftAt
                                                       ? -(xk ? xk : root.xCount) * win.lh * (1 - root.xReveal) : 0
                        y: index * win.lh - listArea.scrollY + xShift
                        z: xk ? 0 : 1
                        visible: r !== null && p > 0 && y > -height && y < listArea.height

                        // выбранная строка: плашка заезжает слева, текст чёрный (как пункты меню бара)
                        property real hp: cur ? 1 : 0
                        Behavior on hp { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        readonly property string nm: row.r ? (row.r.kind === "app" ? row.r.e.name : row.r.label) : ""
                        function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
                        // содержимое строки создаётся, только пока строка на экране: раньше лаунчер держал
                        // готовые строки на ВСЕ приложения (~200 МБ оперативки даже в закрытом виде)
                        Loader {
                            anchors.fill: parent
                            active: row.visible
                            sourceComponent: Item {
                                Rectangle {
                                    width: parent.width * row.hp * Math.min(1, root.rowP(2 + row.index - root.top) * 1.6)    // при раскрытии — вместе с текстом строки
                                    height: parent.height
                                    color: row.r && row.r.red ? root.depsRed : root.fgColor   // «не хватает пакетов» — красная плашка
                                    visible: row.hp > 0
                                }

                                // TUI: номер строки по порядку, выровнен вправо; у выбранной — ярче
                                Label {
                                    visible: root.tui
                                    x: win.cw; width: root.gut - win.cw
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignRight
                                    font.bold: row.cur
                                    color: row.hp > 0.5 ? "#000000" : row.cur ? root.fgColor : root.dimColor
                                    text: root.scramble(String(row.i + 1), row.p)
                                }
                                IconImage {
                                    id: icon
                                    x: win.cw + root.gut
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitSize: 20
                                    source: row.r && (row.r.kind === "app" || row.r.kind === "appact" || (row.r.kind === "x" && row.r.e)) && row.r.e.icon ? Quickshell.iconPath(row.r.e.icon, true) : ""
                                    opacity: row.p
                                    visible: source != ""
                                    // светлая тема: цветная иконка сохраняет родные цвета (common/ThemeKeep.qml)
                                    layer.enabled: Theme.fxActive
                                    layer.effect: ThemeKeep { src: icon; winX: 0; screenW: win.width }
                                }
                                Label {   // у ответа вместо иконки — знак
                                    x: win.cw + root.gut
                                    width: 20
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignHCenter
                                    visible: row.r !== null && row.r.kind !== "app" && row.r.kind !== "appact" && !(row.r.kind === "x" && row.r.e)
                                    color: row.r && row.r.swatch ? row.r.swatch : row.hp > 0.5 ? "#000000" : row.r && row.r.red ? root.depsRed : root.fgColor
                                    // значок из Nerd Font — его шрифтом; эмодзи шрифт найдёт сам (Noto Color Emoji)
                                    font.family: row.r && row.r.nerd ? "JetBrainsMono Nerd Font" : root.fontName
                                    font.bold: !(row.r && row.r.kind === "sym")
                                    readonly property string sign: !row.r ? "" : row.r.sign || (row.r.kind === "fx" ? "$" : "=")
                                    text: row.r && row.r.kind === "sym" ? (row.p > 0.5 ? sign : "") : root.scramble(sign, row.p)
                                }
                                Label {
                                    id: nameText
                                    x: win.cw + root.gut + 20 + win.cw
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, listArea.elideW * 0.6)
                                    elide: Text.ElideRight
                                    color: row.hp > 0.5 ? "#000000" : row.r && row.r.red ? root.depsRed : root.fgColor
                                    // совпадение подсвечиваем подчёркиванием, пока строка не в шуме
                                    // условие считаем прямо по row.r в каждой привязке: textFormat может ещё быть старым
                                    textFormat: row.p >= 1 && row.r && row.r.at >= 0 ? Text.StyledText : Text.PlainText
                                    text: {
                                        const r = row.r;
                                        if (!(row.p >= 1 && r && r.at >= 0)) return root.scramble(row.nm, row.p);
                                        return row.esc(row.nm.slice(0, r.at)) + "<u>" + row.esc(row.nm.slice(r.at, r.at + r.len)) + "</u>"
                                               + row.esc(row.nm.slice(r.at + r.len));
                                    }
                                }
                                Label {   // описание справа, серым
                                    anchors.right: parent.right
                                    anchors.rightMargin: win.cw
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(0, listArea.elideW - nameText.x - nameText.width - 4 * win.cw)
                                    horizontalAlignment: Text.AlignRight
                                    elide: Text.ElideRight
                                    font.bold: false
                                    color: row.hp > 0.5 ? "#333333" : root.dimColor
                                    text: root.scramble(!row.r ? "" : row.r.kind === "app" ? (row.r.e.genericName || row.r.e.comment || "")
                                                                          : row.r.desc, row.p)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPositionChanged: mouse => {
                                        const g = mapToItem(null, mouse.x, mouse.y);
                                        if (!root.hoverPos) { root.hoverPos = { x: g.x, y: g.y }; return; }
                                        // строки едут под неподвижным курсором (набор, прокрутка) — это не движение мыши:
                                        // выбираем строку мышью, только если курсор реально сдвинулся с прошлого раза
                                        if (Math.abs(g.x - root.hoverPos.x) + Math.abs(g.y - root.hoverPos.y) < 4) return;
                                        root.hoverPos = { x: g.x, y: g.y };
                                        root.sel = row.i;
                                    }
                                    onClicked: mouse => { root.shiftLaunch = (mouse.modifiers & Qt.ShiftModifier) !== 0; root.launch(row.i); root.shiftLaunch = false; }
                                    onWheel: wheel => root.wheelBy(wheel.angleDelta.y)
                                }
                            }
                        }
                    }
                }

                Label {
                    visible: root.results.length === 0
                    anchors.centerIn: parent
                    color: root.dimColor
                    text: root.scramble("nothing found", root.reveal)
                }
            }

            // ---- предпросмотр справа (буфер: картинка / полный текст; значки: крупно) ----
            Item {
                id: previewPane
                readonly property int pcols: root.dictShown || (r && (r.kind === "dict" || r.kind === "web" || r.kind === "update" || r.kind === "updated" || r.kind === "deps" || r.kind === "media")) ? root.dictCols : root.previewCols
                readonly property real room: root.previewOn ? Math.ceil(pcols * win.cw) : 0
                property real shown: root.previewOn ? 1 : 0
                Behavior on shown { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                visible: shown > 0 && !root.big
                opacity: shown
                x: Math.round(box.width - box.pad - width)
                y: listArea.y
                width: Math.round(Math.ceil(pcols * win.cw) - 2 * win.cw)
                height: listArea.height
                readonly property var r: root.selRow
                Rectangle {   // разделитель
                    x: -win.cw - 1; width: 1; height: parent.height * root.revealEnd
                    color: root.dimColor; opacity: 0.4
                }
                Image {
                    id: prevImg
                    x: 8; y: 8
                    width: parent.width - 16
                    height: parent.height - 16 - win.lh
                    visible: previewPane.r !== null && (previewPane.r.kind === "clip" && previewPane.r.sign === "#"
                             || previewPane.r.kind === "file" && !previewPane.r.dir && root.isImg(previewPane.r.full))
                    source: visible ? root.previewImg : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    smooth: true
                    // светлая тема: картинка в родных цветах
                    layer.enabled: Theme.fxActive && visible
                    layer.effect: ThemeKeep { src: prevImg; winX: 0; screenW: win.width; full: 1 }
                }
                ImgFrame { img: prevImg; show: prevImg.visible; placeholder: false; fg: root.fgColor; dim: root.dimColor }
                // ---- игрушка: бонсай по низу панели / корова с фортуной ----
                Item {
                    id: toyCard
                    visible: root.toyShown
                    anchors.fill: parent
                    // сколько символов влезает — по ним cbonsai и рисует (сетка та же, что у строк)
                    Binding { when: !root.big; target: root; property: "toyCols"; value: Math.max(20, Math.floor(previewPane.width / win.cw)) }
                    Binding { when: !root.big; target: root; property: "toyRows"; value: Math.max(10, Math.floor((previewPane.height - win.lh) / toyLbl.lineH)) }
                    Label {
                        id: toyLbl
                        readonly property real lineH: probe.implicitHeight
                        anchors.bottom: parent.bottom; anchors.bottomMargin: root.toyKind === "bonsai" ? 0 : 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        textFormat: root.toyKind === "bonsai" ? Text.StyledText : Text.PlainText
                        text: root.toyKind === "bonsai" ? root.toyHtml() : root.toyCow
                        color: root.fgColor
                        font.bold: false
                        lineHeightMode: Text.FixedHeight; lineHeight: lineH
                        opacity: root.reveal
                    }
                    Text {
                        visible: root.toyKind === "bonsai"
                        anchors.top: parent.top; anchors.right: parent.right
                        text: "bonsai · " + root.bonsaiAgeText()
                        color: root.dimColor; opacity: root.reveal
                        font.family: root.fontName; font.pixelSize: 13
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                }
                // ---- цвет: большой образец, на чёрном и на белом, значения ----
                Column {
                    id: colorCard
                    readonly property var c: previewPane.r && previewPane.r.kind === "color" ? previewPane.r.col : null
                    visible: c !== null
                    x: 4; y: 0
                    width: parent.width - 8
                    spacing: 8
                    Rectangle {
                        width: parent.width; height: 120
                        color: colorCard.c ? colorCard.c.sw : "transparent"
                        border.width: 1; border.color: root.dimColor
                    }
                    Row {
                        spacing: 8
                        Repeater {
                            model: ["#000000", "#ffffff"]
                            Rectangle {
                                required property string modelData
                                width: (colorCard.width - 8) / 2; height: 34
                                color: modelData
                                border.width: 1; border.color: root.dimColor
                                Text {
                                    anchors.centerIn: parent
                                    text: "Aa  text"
                                    color: colorCard.c ? colorCard.c.sw : "transparent"
                                    font.family: root.fontName; font.pixelSize: 15
                                    font.hintingPreference: Font.PreferFullHinting
                                    renderType: Text.NativeRendering
                                }
                            }
                        }
                    }
                    Text {
                        text: colorCard.c ? colorCard.c.hex : ""
                        color: Theme.ink("#ffffff")
                        font.family: Settings.serif; font.pixelSize: 40
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Text {
                        text: colorCard.c ? colorCard.c.vals.slice(1).join("\n") + "\nlightness " + Math.round(colorCard.c.l * 100) + "%" : ""
                        color: root.dimColor
                        lineHeight: 1.2
                        font.family: root.fontName; font.pixelSize: 14
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                }
                // ---- плеер: обложка, трек крупно, исполнитель и альбом ----
                Column {
                    id: mediaCard
                    readonly property var pl: previewPane.r && previewPane.r.kind === "media" ? root.mediaPlayer : null
                    visible: pl !== null
                    x: 4; y: 0
                    width: parent.width - 8
                    spacing: 6
                    Text {
                        text: mediaCard.pl ? (mediaCard.pl.isPlaying ? "playing" : "paused") + "  ·  " + (mediaCard.pl.identity || "") : ""
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 14
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Row {
                        width: parent.width
                        spacing: 14
                        Rectangle {
                            id: artBox
                            width: 150; height: 150
                            visible: art.status === Image.Ready
                            color: "transparent"
                            border.width: 1; border.color: root.dimColor
                            Image {
                                id: art
                                anchors.fill: parent; anchors.margins: 1
                                source: mediaCard.pl && mediaCard.pl.trackArtUrl ? mediaCard.pl.trackArtUrl : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true; cache: true
                                sourceSize.width: 300; sourceSize.height: 300
                                // светлая тема: обложка в родных цветах
                                layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: art; screenW: win.width; full: 1 }
                            }
                        }
                        Column {
                            width: parent.width - (artBox.visible ? artBox.width + parent.spacing : 0)
                            spacing: 6
                            Text {
                                width: parent.width
                                text: mediaCard.pl ? (mediaCard.pl.trackTitle || "unknown track") : ""
                                color: Theme.ink("#ffffff")
                                wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                                font.family: Settings.serif; font.pixelSize: 32
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: mediaCard.pl ? (mediaCard.pl.trackArtist || "") : ""
                                color: root.fgColor
                                wrapMode: Text.Wrap
                                font.family: root.fontName; font.pixelSize: 15
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: mediaCard.pl ? (mediaCard.pl.trackAlbum || "") : ""
                                color: root.dimColor
                                wrapMode: Text.Wrap
                                font.family: root.fontName; font.pixelSize: 14
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                    Item { width: 1; height: 4 }
                    Text {
                        text: "Enter: run the selected action, the launcher stays open"
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 13
                    }
                }
                // ---- не хватает пакетов: что не работает и чем поставить ----
                Column {
                    id: depsCard
                    visible: previewPane.r !== null && previewPane.r.kind === "deps"
                    readonly property var m: root.deps.missing || []
                    x: 4; y: 0
                    width: parent.width - 8
                    spacing: 6
                    Text {
                        text: depsCard.m.length ? depsCard.m.length + (depsCard.m.length === 1 ? " package missing" : " packages missing") : "all packages installed"
                        color: depsCard.m.length ? root.depsRed : root.dimColor
                        font.family: root.fontName; font.pixelSize: 16
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Text {
                        text: "Glyph"
                        color: Theme.ink("#ffffff")
                        font.family: Settings.serif; font.pixelSize: 64
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                        lineHeightMode: Text.FixedHeight; lineHeight: 50
                    }
                    Item { width: 1; height: 2 }
                    SectionRule { width: parent.width; text: "not working without them"; dim: root.dimColor; visible: depsCard.m.length > 0 }
                    Repeater {
                        model: depsCard.m
                        Item {
                            required property var modelData
                            width: depsCard.width
                            height: Math.max(dpk.implicitHeight, dwh.implicitHeight)
                            Text {
                                id: dpk
                                text: "! " + parent.modelData.pkg + (parent.modelData.req ? "  (required)" : "")
                                color: root.depsRed
                                font.family: root.fontName; font.pixelSize: 16
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                            Text {
                                id: dwh
                                anchors.right: parent.right
                                width: Math.max(0, parent.width - dpk.implicitWidth - 16)
                                horizontalAlignment: Text.AlignRight
                                wrapMode: Text.Wrap
                                text: parent.modelData.what
                                color: root.dimColor
                                font.family: root.fontName; font.pixelSize: 16
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                    Item { width: 1; height: 4; visible: depsCard.m.length > 0 }
                    SectionRule { width: parent.width; text: "install"; dim: root.dimColor; visible: depsCard.m.length > 0 }
                    Text {
                        visible: depsCard.m.length > 0
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: "$ " + root.deps.cmd
                        color: Theme.ink("#ffffff")
                        font.family: root.fontName; font.pixelSize: 16
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Item { width: 1; height: 6 }
                    Text {
                        text: depsCard.m.length ? "Enter: copy the command, then paste it into a terminal" : "type \"deps\" any time to check again"
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 16
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                }
                // ---- обновление Glyph: заголовок как у словаря, ниже — что нового (коммиты с GitHub) ----
                Column {
                    id: updCard
                    visible: previewPane.r !== null && (previewPane.r.kind === "update" || previewPane.r.kind === "updated")
                    readonly property bool done: previewPane.r !== null && previewPane.r.kind === "updated" && root.updDone !== null
                    readonly property var src: done ? { behind: root.updDone.log.length, log: root.updDone.log, dirty: false } : root.upd
                    x: 4; y: 0
                    width: parent.width - 8
                    spacing: 6
                    readonly property var log: (src.log || []).map(x => typeof x === "string" ? { s: x, t: 0 } : x)
                    Text {
                        text: (updCard.done ? "updated  ·  " : "new update  ·  ") + updCard.src.behind + (updCard.src.behind === 1 ? " commit" : " commits")
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 14
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                    Text {
                        text: "Glyph"
                        color: Theme.ink("#ffffff")
                        font.family: Settings.serif; font.pixelSize: 64
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                        lineHeightMode: Text.FixedHeight; lineHeight: 50
                    }
                    Item { width: 1; height: 2 }
                    SectionRule { width: parent.width; text: "what's new"; dim: root.dimColor }
                    Repeater {
                        model: updCard.log
                        Item {
                            required property var modelData
                            width: updCard.width
                            height: Math.max(subj.implicitHeight, when.implicitHeight)
                            Text {
                                id: subj
                                width: parent.width - when.implicitWidth - 12
                                text: "- " + parent.modelData.s
                                wrapMode: Text.Wrap
                                color: root.fgColor
                                font.family: root.fontName; font.pixelSize: 15
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                            Text {
                                id: when
                                anchors.right: parent.right
                                text: parent.modelData.t ? root.ago(parent.modelData.t * 1000) : ""
                                color: root.dimColor
                                font.family: root.fontName; font.pixelSize: 13
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                    Text {
                        visible: updCard.src.behind > updCard.log.length
                        text: "+ " + (updCard.src.behind - updCard.log.length) + " more"
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 13
                    }
                    Item { width: 1; height: 6 }
                    Text {
                        text: updCard.done ? "Enter: got it (also hides after you close the launcher)"
                            : "Enter: update and restart the shell" + (root.upd.dirty ? "\nlocal changes in the shell folder may block it" : "")
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 13
                        font.hintingPreference: Font.PreferFullHinting
                        renderType: Text.NativeRendering
                    }
                }
                Label {
                    anchors.centerIn: parent
                    visible: prevImg.visible && prevImg.status !== Image.Ready
                    color: root.dimColor
                    font.bold: false
                    text: "loading..."
                }
                Label {   // подпись: формат, размер, вес / символы и строки
                    anchors.bottom: parent.bottom
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    font.bold: false
                    color: root.dimColor
                    visible: previewPane.r !== null && (previewPane.r.kind === "clip" || previewPane.r.kind === "file")
                    text: {
                        const r = previewPane.r;
                        if (r && r.kind === "file") return r.desc + "/" + r.label;
                        if (!r || r.kind !== "clip") return "";
                        if (r.sign === "#") {
                            const i = r.info;
                            if (!i) return "image";
                            return [i.fmt, i.dims.replace("x", "×"), i.size].filter(x => x).join("  ·  ");
                        }
                        const t = root.previewText;
                        return t ? t.length + (t.length >= 8000 ? "+" : "") + " chars  ·  " + t.split("\n").length + " lines" : "";
                    }
                }
                Text {   // полный текст записи
                    x: 0; y: 0
                    width: parent.width
                    height: parent.height - win.lh - 4
                    visible: previewPane.r !== null && (previewPane.r.kind === "clip" && previewPane.r.sign !== "#"
                             || previewPane.r.kind === "file" && !(!previewPane.r.dir && root.isImg(previewPane.r.full)))
                    text: root.previewText
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideRight
                    clip: true
                    color: root.fgColor
                    font.family: root.fontName
                    font.pixelSize: 14
                    font.hintingPreference: Font.PreferFullHinting
                    renderType: Text.NativeRendering
                }
                Flickable {   // словарная статья
                    id: dictFlick
                    anchors.fill: parent
                    // текст выделяется мышью, поэтому перетаскивание не листает — листает колесо
                    interactive: false
                    WheelHandler { onWheel: e => root.flickBy(dictFlick, e.angleDelta.y) }
                    visible: root.dictShown && !root.webSel && !root.ownCard || (previewPane.r !== null && previewPane.r.kind === "dict")
                    contentHeight: dictText.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    SelText {
                        id: dictText
                        owner: root
                        width: parent.width
                        // жирного у пиксельного шрифта нет (синтетический размазывается) — выделение ярким цветом
                        src: visible ? Px.wrap(root.dictHtml.replace(/<(b|strong)(\s[^>]*)?>/gi, "<font color='" + root.fgColor + "'>").replace(/<\/(b|strong)>/gi, "</font>")
                              .replace(/<(i|em)(\s[^>]*)?>/gi, "<i><font color='" + Theme.ink("#8c8c8c") + "'>").replace(/<\/(i|em)>/gi, "</font></i>")
                              .replace("font-size:64px", "font-size:64px; color:" + Theme.ink("#ffffff")), root.fontName, 16) : ""
                        textFormat: TextEdit.RichText
                        // клик по слову — найти его; по википедии — открыть в браузере
                        onLinkActivated: link => {
                            if (link.startsWith("w:")) root.query = decodeURIComponent(link.slice(2));
                            else { Quickshell.execDetached(["xdg-open", link]); root.hide(); }
                        }
                        onLinkHovered: link => root.hoverLink(link)
                        HoverHandler { cursorShape: dictText.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        wrapMode: Text.WordWrap
                        color: root.fgColor
                        font.family: Settings.serif   // пиксельный: чёткий только на 32 px
                        font.pixelSize: 32
                        renderType: Text.NativeRendering
                        font.hintingPreference: Font.PreferFullHinting
                    }
                }
                // ---- карточка строки поиска: программа (иконка, скриншоты, пакет) + статья википедии ----
                Component {
                    id: cardImg
                    Item {
                        id: cic
                        property var pic: null        // { p, big }
                        property bool crop: false     // плитки галереи — ровно обрезаны
                        property bool framed: true    // иконке программы рамка не нужна
                        Image {
                            id: ci
                            anchors.fill: parent
                            anchors.margins: cic.framed ? 6 : 0
                            source: root.fileUrl(cic.pic ? cic.pic.p : "")
                            fillMode: cic.crop ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                            clip: cic.crop
                            asynchronous: true
                            cache: false
                            sourceSize.width: 720
                            smooth: true
                            mipmap: true
                            opacity: status === Image.Ready ? 1 : 0
                            scale: ciHover.hovered ? 1.015 : 1
                            Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                            // светлая тема — ThemeKeep (родные цвета)
                            layer.enabled: Theme.fxActive
                            layer.effect: themeKeepC
                        }
                        Component { id: themeKeepC; ThemeKeep { src: ci; winX: 0; screenW: win.width; full: 1 } }
                        ImgFrame { img: ci; show: cic.framed; hot: ciHover.hovered; fg: root.fgColor; dim: root.dimColor }
                        HoverHandler { id: ciHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.lightbox = cic.pic }   // клик — посмотреть крупно
                    }
                }
                AsciiSpinner {   // карточка грузится — большое кольцо по центру панели
                    anchors.centerIn: parent
                    visible: root.cardLoading && previewPane.shown > 0
                    opacity: previewPane.shown
                    label: "searching"
                    fg: root.fgColor; dim: root.dimColor; fontName: root.fontName
                }
                Flickable {
                    id: cardFlick
                    anchors.fill: parent
                    // текст выделяется мышью, поэтому перетаскивание не листает — листает колесо
                    interactive: false
                    WheelHandler { onWheel: e => root.flickBy(cardFlick, e.angleDelta.y) }
                    visible: root.webSel
                    contentHeight: cardCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property var c: root.card
                    readonly property var w: c ? c.wiki : null
                    readonly property var f: c ? c.flat : null
                    readonly property var pk: c ? c.pkg : null
                    onCChanged: contentY = 0
                    // прокрутка — на целые пиксели, иначе пиксельный шрифт мылится
                    onContentYChanged: if (!moving && contentY !== Math.round(contentY)) contentY = Math.round(contentY)
                    Column {
                        id: cardCol
                        width: parent.width
                        spacing: 10
                        Label {
                            visible: !!cardFlick.c && !cardFlick.w && !cardFlick.f && !cardFlick.pk && cardFlick.c.done
                            width: parent.width
                            wrapMode: Text.WordWrap
                            color: root.dimColor
                            font.bold: false
                            text: (cardFlick.c && cardFlick.c.failed ? "no connection" : "nothing found") + "\nEnter: search google"
                        }

                        // программа
                        SectionRule {
                            visible: !!(cardFlick.f || cardFlick.pk)
                            width: parent.width
                            dim: root.dimColor
                            text: cardFlick.f ? "app" : "package"
                        }
                        Row {
                            visible: !!(cardFlick.f || cardFlick.pk)
                            width: parent.width
                            spacing: 12
                            Loader {
                                id: appIconL
                                active: !!(cardFlick.f && cardFlick.f.iconPic)
                                visible: active
                                width: 56; height: 56
                                sourceComponent: cardImg
                                onLoaded: { item.framed = false; item.pic = Qt.binding(() => cardFlick.f ? cardFlick.f.iconPic : null); item.anchors.fill = appIconL; }
                            }
                            Column {
                                width: parent.width - (appIconL.visible ? 68 : 0)
                                spacing: 2
                                anchors.verticalCenter: parent.verticalCenter
                                Label {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    font.pixelSize: 18
                                    text: cardFlick.f ? cardFlick.f.name : cardFlick.pk ? cardFlick.pk.name : ""
                                }
                                Label {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    font.bold: false
                                    color: root.dimColor
                                    text: cardFlick.f && cardFlick.f.summary ? cardFlick.f.summary + (cardFlick.f.dev ? "  ·  " + cardFlick.f.dev : "")
                                          : cardFlick.pk ? cardFlick.pk.desc : ""
                                }
                                Label {   // пакет: где лежит, стоит ли, что сделает Shift+Enter
                                    visible: !!cardFlick.pk
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    font.bold: false
                                    color: cardFlick.pk && cardFlick.pk.installed ? root.fgColor : root.dimColor
                                    text: !cardFlick.pk ? "" : cardFlick.pk.src + "/" + cardFlick.pk.name + " " + cardFlick.pk.ver
                                          + (cardFlick.pk.votes ? "  ·  " + cardFlick.pk.votes + " votes" : "")
                                          + (cardFlick.pk.installed ? "  ·  ✓ installed" : "  ·  Shift+Enter: install")
                                }
                            }
                        }
                        Row {   // скриншоты программы
                            visible: !!(cardFlick.f && cardFlick.f.shotPics && cardFlick.f.shotPics.length)
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: cardFlick.f && cardFlick.f.shotPics ? cardFlick.f.shotPics : []
                                Loader {
                                    required property var modelData
                                    readonly property int n: cardFlick.f.shotPics.length
                                    width: n === 1 ? cardCol.width : (cardCol.width - 8 * (n - 1)) / n
                                    height: Math.round(n === 1 ? cardCol.width * 0.56 : width * 0.62)
                                    sourceComponent: cardImg
                                    onLoaded: { item.crop = n > 1; item.pic = modelData; item.anchors.fill = this; }
                                }
                            }
                        }
                        SectionRule {   // раздел статьи
                            visible: !!cardFlick.w
                            width: parent.width
                            dim: root.dimColor
                            text: "wikipedia"
                        }

                        // статья википедии
                        Label {
                            visible: !!cardFlick.w
                            width: parent.width
                            wrapMode: Text.WordWrap
                            color: Theme.ink("#ffffff")
                            font.family: Settings.serif
                            font.pixelSize: 64
                            font.bold: false
                            font.hintingPreference: Font.PreferFullHinting
                            renderType: Text.NativeRendering
                            lineHeightMode: Text.FixedHeight
                            lineHeight: 46
                            text: cardFlick.w ? cardFlick.w.title : ""
                        }
                        Label {
                            visible: !!(cardFlick.w && cardFlick.w.desc)
                            width: parent.width
                            wrapMode: Text.WordWrap
                            font.bold: false
                            font.italic: true
                            color: root.dimColor
                            text: cardFlick.w ? cardFlick.w.desc : ""
                        }
                        Loader {   // главная картинка статьи
                            id: wMain
                            active: !!(cardFlick.w && cardFlick.w.imgs && cardFlick.w.imgs.length)
                            visible: active
                            width: parent.width
                            height: Math.round(parent.width * 0.5)
                            sourceComponent: cardImg
                            onLoaded: { item.pic = Qt.binding(() => cardFlick.w && cardFlick.w.imgs ? cardFlick.w.imgs[0] || null : null); item.anchors.fill = wMain; }
                        }
                        SelText {   // выделяется мышью, Ctrl+C копирует выделенное
                            owner: root
                            visible: !!(cardFlick.w && cardFlick.w.extract)
                            width: parent.width
                            // чего нет в пиксельном шрифте («», греческий...) — мелким Terminus (common/pxtimes.js)
                            // line-height в px — строки на целых пикселях (21 × 1.12 = 23.52 мылило каждую вторую)
                            src: cardFlick.w ? "<div style='line-height:24px'>" + Px.wrap(Px.esc(cardFlick.w.extract), root.fontName, 16) + "</div>" : ""
                            textFormat: TextEdit.RichText
                            font.family: Settings.serif
                            font.pixelSize: 32
                        }
                        Row {   // ещё фото из статьи
                            visible: !!(cardFlick.w && cardFlick.w.imgs && cardFlick.w.imgs.length > 1)
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: cardFlick.w && cardFlick.w.imgs ? cardFlick.w.imgs.slice(1, 4) : []
                                Loader {
                                    required property var modelData
                                    readonly property int n: Math.min(3, cardFlick.w.imgs.length - 1)
                                    width: (cardCol.width - 8 * (n - 1)) / n
                                    height: Math.round(width * 0.7)
                                    sourceComponent: cardImg
                                    onLoaded: { item.crop = true; item.pic = modelData; item.anchors.fill = this; }
                                }
                            }
                        }
                        AsciiSpinner {   // ещё догружается (картинки, программа) — маленькое кольцо внизу
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!cardFlick.c && !cardFlick.c.done && !root.cardLoading
                            label: "loading more"
                            cols: 9; rows: 3; pixelSize: 14
                            fg: root.fgColor; dim: root.dimColor; fontName: root.fontName
                        }
                        Text {   // ссылка на статью
                            id: wikiLink
                            visible: !!(cardFlick.w && cardFlick.w.url)
                            width: parent.width
                            textFormat: Text.RichText
                            text: cardFlick.w ? root.aLink(cardFlick.w.url, "wikipedia: " + root.esc(cardFlick.w.title) + "  ↗", root.fgColor)
                                              + (cardFlick.pk || !cardFlick.w ? "" : "<br><font color='" + root.dimColor + "'>Shift+Enter: open article</font>") : ""
                            onLinkActivated: link => { Quickshell.execDetached(["xdg-open", link]); root.hide(); }
                            onHoveredLinkChanged: root.hoverLink(hoveredLink)
                            HoverHandler { cursorShape: wikiLink.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                            font.family: root.fontName
                            font.pixelSize: 14
                        }
                    }
                }
                Column {   // значок крупно + название
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: 10
                    visible: previewPane.r && previewPane.r.kind === "sym"
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: previewPane.r && previewPane.r.kind === "sym" ? previewPane.r.sign : ""
                        color: root.fgColor
                        font.family: previewPane.r && previewPane.r.nerd ? "JetBrainsMono Nerd Font" : root.fontName
                        font.pixelSize: 96
                    }
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: previewPane.r && previewPane.r.kind === "sym" ? previewPane.r.label : ""
                    }
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        font.bold: false
                        color: root.dimColor
                        text: previewPane.r && previewPane.r.kind === "sym"
                              ? "U+" + previewPane.r.sign.codePointAt(0).toString(16).toUpperCase() + "  " + previewPane.r.desc : ""
                    }
                }
            }

            // ---- низ: позиция в списке + полоса прокрутки ----
            Item {
                id: footer
                visible: !root.big
                x: box.pad
                y: listArea.y + listArea.height + (root.tui ? 16 : 4)
                width: box.width - 2 * box.pad
                height: win.lh
                // ---- TUI: статусная строка, как у vim/tmux: [ RUN ] подсказки клавиш ··· [ 3/142 ] 12% ----
                Row {
                    visible: root.tui
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0
                    opacity: Math.min(1, root.revealEnd * 1.5)
                    Rectangle {   // режим — инверсной плашкой
                        width: modeChip.implicitWidth + 2 * win.cw; height: win.lh
                        color: root.fgColor
                        Label { id: modeChip; anchors.centerIn: parent; color: "#000000"; text: root.scramble(root.modeName.toUpperCase(), root.revealEnd) }
                    }
                    Item { width: 2 * win.cw; height: 1 }
                    Repeater {
                        // клавиша — яркая, что делает — серым
                        model: [["enter", root.mode === "help" ? "go" : "open"], ["↑↓", "move"], ["shift", "more"], ["/", "help"], ["esc", "close"]]
                            .filter(k => k[1] !== "more" || (root.selRow !== null && root.extrasFor(root.selRow).length > 0))
                            .filter(k => k[1] !== "help" || root.mode !== "help")
                        Row {
                            required property var modelData
                            anchors.verticalCenter: parent.verticalCenter
                            Label { text: root.scramble(modelData[0], root.revealEnd) }
                            Label { font.bold: false; color: root.dimColor; text: root.scramble(" " + modelData[1] + "   ", root.revealEnd) }
                        }
                    }
                }
                Row {
                    visible: root.tui
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: Math.min(1, root.revealEnd * 1.5)
                    Label {   // где мы в списке, как в vim: top / bot / NN%
                        anchors.verticalCenter: parent.verticalCenter
                        font.bold: false; color: root.dimColor
                        readonly property int n: root.results.length
                        text: root.scramble((n <= root.visRows ? "all" : root.top <= 0 ? "top" : root.top + root.visRows >= n ? "bot"
                                             : Math.round(100 * root.top / Math.max(1, n - root.visRows)) + "%") + "  ", root.revealEnd)
                    }
                    Rectangle {
                        width: posChip.implicitWidth + 2 * win.cw; height: win.lh
                        color: root.fgColor
                        Label { id: posChip; anchors.centerIn: parent; color: "#000000"
                                text: root.scramble(root.results.length ? (root.sel + 1) + "/" + root.results.length : "0/0", root.revealEnd) }
                    }
                }
                Label {
                    visible: !root.tui
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    font.bold: false
                    color: root.dimColor
                    id: posText
                    text: root.scramble(root.results.length ? (root.sel + 1) + "/" + root.results.length : "0", root.revealEnd)
                }
                Label {   // у выбранной строки есть доп. действия — подсказка про Shift
                    visible: !root.tui && !root.shiftHeld && root.selRow !== null && root.extrasFor(root.selRow).length > 0
                    anchors.right: helpText.left
                    anchors.rightMargin: 3 * win.cw
                    anchors.verticalCenter: parent.verticalCenter
                    font.bold: false
                    color: root.dimColor
                    text: root.scramble("hold shift: more", root.revealEnd)
                }
                Label {   // напоминание про гайд
                    id: helpText
                    visible: !root.tui && root.mode !== "help"
                    anchors.right: posText.left
                    anchors.rightMargin: 3 * win.cw
                    anchors.verticalCenter: parent.verticalCenter
                    font.bold: false
                    color: root.dimColor
                    text: root.scramble("/ help", root.revealEnd)
                }
                // где мы в списке
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.6
                    height: 1
                    visible: !root.tui && root.results.length > root.visRows
                    Rectangle { width: parent.width; height: 1; color: root.dimColor; opacity: 0.4 }
                    Rectangle {
                        readonly property real n: Math.max(1, root.results.length)
                        x: parent.width * (listArea.scrollY / win.lh) / n   // едет вместе со списком
                        width: Math.max(4, parent.width * root.visRows / n)
                        height: 1
                        color: root.fgColor
                    }
                }
            }
        }
    }
}
