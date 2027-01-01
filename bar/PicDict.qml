import QtQuick
import Quickshell
import "../common"
import "dictpage.js" as Dp

// Словарь — страница бумажного словаря. Слева поле и слова по алфавиту (уже искавшиеся ярче), справа на обрезе буквы,
// посередине статья: перевод на плашке, значения по номерам с примерами, то же слово на других языках.
// Само поле ввода живёт в окне бара (ModBar.qml, dictInput): здесь только его рисунок. Данные — DictStore.qml
PicBase {
    id: d
    readonly property var ds: root ? root.dictX : null
    readonly property var field: menu ? menu.dictField : null
    readonly property var bar: menu ? menu.host : null
    readonly property var data_: root ? root.dictData : null
    readonly property string st: root ? root.dictState : ""
    readonly property string typed: field ? field.text : ""
    readonly property string q: typed.trim()
    readonly property color paperC: Theme.ink("#e6e6e6")
    readonly property color tone: Qt.rgba(fg.r, fg.g, fg.b, 0.055)
    readonly property int leftW: k(212)
    readonly property int railW: thumbs.length ? k(27) : 0
    readonly property int midX: leftW
    readonly property int midW: k(680) + k(27) - railW
    readonly property int barH: k(43)
    readonly property int pad: k(26)
    implicitWidth: leftW + k(707)
    implicitHeight: hh

    // ---- что на странице ----
    readonly property bool blank: !q && !browsing
    readonly property bool stale: !blank && (st === "loading" || !data_ || (root.dictQuery !== data_.asked))
    readonly property string word: data_ ? data_.asked || "" : ""
    readonly property string src: data_ ? Dp.codes.find(c => c.toLowerCase() === String(data_.src).toLowerCase()) || data_.src || "" : ""
    readonly property string dst: data_ ? data_.dst || "" : ""
    readonly property string said: Dp.main(data_)
    readonly property bool phrase: word.split(/\s+/).length > 3 || word.length > 26 || said.length > 42
    readonly property var groups: data_ && !phrase ? Dp.entry(data_, word, 5, src) : []
    // английское слово, по которому ищутся остальные языки; пара без английского — его сначала надо перевести
    readonly property bool viaEn: src === "en" || dst === "en"
    readonly property string pivot: !data_ || phrase || !src ? "" : viaEn ? Dp.pivot(data_, word, src, dst) : ds && ds.pivots[src + ":" + word] || ""
    readonly property bool pivotWait: !!data_ && !phrase && !viaEn && src !== "" && !!ds && ds.pivots[src + ":" + word] === undefined
    readonly property string pos0: groups.length ? groups[0].pos : ""
    readonly property bool sheet: blank && st !== "error" || pick !== ""
    property string pick: ""             // выбираем язык: "sl" — с какого, "tl" — на какой
    onWordChanged: { appear = 0; show.restart(); }
    property real appear: 1
    NumberAnimation { id: show; target: d; property: "appear"; from: 0; to: 1; duration: Fx.ms(340) }

    // другие языки: спрашиваем, когда слово устоялось
    readonly property string otherKey: [pivot, /^(noun|verb|adjective|adverb)$/.test(pos0) ? pos0 : "", (src === "en" ? "" : src + "=" + word + "|") + (dst === "en" ? "" : dst + "=" + said)].join("\n")
    readonly property var otherMap: ds && ds.other[otherKey] || null
    Timer { running: d.live && !d.stale && (d.pivotWait || d.pivot !== "" && !d.otherMap); interval: 350; onTriggered: d.pivotWait ? d.ds.askPivot(d.src, d.word) : d.ds.askOther(d.otherKey) }
    readonly property var others: {
        if (!pivot && !pivotWait) return [];
        const used = root ? root.dictUsed : [], skip = [src, dst].map(c => String(c).toLowerCase());
        const order = used.concat(Dp.codes).filter((c, i, a) => a.indexOf(c) === i && !skip.includes(c.toLowerCase()));
        if (!otherMap) return order.slice(0, 12).map(c => [c, "", ""]);
        const m = Object.assign({ en: [pivot, ""] }, otherMap);
        return order.filter(c => m[c]).slice(0, 12).map(c => [c, m[c][0], m[c][1]]);
    }
    readonly property int otherRows: Math.ceil(others.length / 3)
    readonly property int otherH: otherRows ? otherRows * k(30) + k(20) : 0

    // ---- размеры: страница не прыгает, высота меняется только когда статья заметно короче ----
    readonly property int headH: phrase ? Math.max(k(150), phr.height) : k(128)
    readonly property int maxH: k(620)
    readonly property int minH: k(phrase ? 300 : 375)
    readonly property int room: maxH - headH - otherH - barH
    readonly property int used: Math.min(room, body.need)
    readonly property int want: sheet ? k(560) : Math.max(minH, headH + used + otherH + barH)
    property int hh: k(560)
    onWantChanged: if (want >= hh || !live) { shrink.stop(); hh = want; } else shrink.restart();
    Timer { id: shrink; interval: 450; onTriggered: d.hh = d.want }

    // буквы, которых нет в пиксельном Times, — другим шрифтом подходящего размера
    readonly property bool pixel: serif === "Pixelated Times New Roman"
    function faceOf(t, lang) { const f = Dp.face(t, lang); return f === 1 && !pixel ? 0 : f; }
    function famOf(t, lang) { return [serif, mono, "sans-serif"][faceOf(t, lang)]; }
    function sizeOf(t, lang, z) { const f = faceOf(t, lang), p = px(z); return f === 1 ? p / 2 : f === 2 ? Math.round(p * 0.56) : p; }
    component TM: TextMetrics { property int sz: 1; property string lang: ""; font.family: d.famOf(text, lang); font.pixelSize: d.sizeOf(text, lang, sz) }
    component T: PicText { property real o: 1; property int sz: 1; property string lang: ""; font.family: d.famOf(text, lang); font.pixelSize: d.sizeOf(text, lang, sz); color: d.fg; opacity: o; horizontalAlignment: Text.AlignLeft }
    component M: PicText { property real o: 1; font.family: d.mono; font.pixelSize: d.fs; color: d.fg; opacity: o; horizontalAlignment: Text.AlignLeft }
    component Line: Rectangle { height: 1; color: d.fg; opacity: 0.35 }
    component Key: Rectangle { property string t: ""; property bool inv: false; width: kt.implicitWidth + d.k(10); height: d.k(18); color: "transparent"; border.width: 1; border.color: Qt.rgba(inv ? 0 : d.fg.r, inv ? 0 : d.fg.g, inv ? 0 : d.fg.b, 0.5)
        M { id: kt; anchors.centerIn: parent; font.pixelSize: d.fsS; text: parent.t; color: parent.inv ? d.paper : d.fg; o: 0.75 } }

    // ================= слева: поле и слова =================
    Rectangle { width: d.leftW; height: parent.height; color: d.tone }
    Item {
        id: inp
        x: d.k(18); width: d.leftW - x - d.k(8); height: d.k(70); clip: true
        readonly property bool big: big64.advanceWidth <= width - 6
        TM { id: big64; sz: 2; text: d.typed }
        readonly property int capY: big ? d.k(24) : d.k(30)
        readonly property real over: Math.min(0, width - 6 - xs[2])      // длинное: видно место, где каретка
        T {
            id: ft
            x: inp.over; cap: inp.capY; sz: inp.big ? 2 : 1
            text: d.typed
        }
        T { visible: d.typed === ""; x: 8; cap: inp.capY; sz: 2; text: "word"; o: 0.25 }
        FontMetrics { id: mm; font: ft.font }
        function at(i) { return mm.advanceWidth(d.typed.slice(0, i)); }
        readonly property int a: d.field ? d.field.selectionStart : 0
        readonly property int b: d.field ? d.field.selectionEnd : 0
        readonly property var xs: (ft.font.pixelSize, d.typed, [at(a), at(b), at(d.field ? d.field.cursorPosition : 0)])
        Rectangle { visible: inp.b > inp.a; x: ft.x + inp.xs[0]; width: inp.xs[1] - inp.xs[0]; y: inp.capY - d.k(7); height: ft.capH + d.k(16); color: d.fg; opacity: 0.25 }
        Rectangle { id: caret; property real cx: inp.xs[2]; x: ft.x + cx + 1; Behavior on cx { enabled: d.live; NumberAnimation { duration: Fx.ms(70); easing.type: Easing.OutCubic } }
            visible: inp.b === inp.a && d.bar && d.bar.blinkOn; width: 3; y: inp.capY - d.k(4); height: ft.capH + d.k(10); color: d.fg }
    }
    // ---- список: весь словарь языка, по нему ездит белая полоса; слово, которого в нём нет, встаёт на своё место ----
    property bool browsing: false        // ходим стрелками по недавним словам
    property var hist: []                // недавние — снимок: пока ходим, порядок не меняется
    readonly property bool recents: blank || browsing
    onTypedChanged: { if (!moving) browsing = false; }
    property bool moving: false
    readonly property var list: ds ? ds.list : null
    readonly property string aim: recents ? (browsing ? q : "") : q      // на каком слове полоса: сразу за набранным, ответа переводчика не ждёт
    readonly property string target: !list || recents ? aim : (Dp.place(list, aim).own && ds.resolve(aim)) || aim
    readonly property var spot: list && !recents && aim ? Dp.place(list, q || aim) : { i: 0, own: false }
    readonly property bool own: !recents && !!list && spot.own && q !== ""          // набранного нет в списке: вставлено
    readonly property int n: recents ? hist.length : list ? list.words.length + (own ? 1 : 0) : 0
    function wordAt(i) { return recents ? hist[i] || "" : !list ? "" : !own ? list.words[i] || "" : i === spot.i ? q : list.words[i < spot.i ? i : i - 1] || ""; }
    readonly property int cur: {
        if (recents) return browsing ? hist.findIndex(w => w.toLowerCase() === q.toLowerCase()) : -1;
        if (!list || !aim) return -1;
        if (own && target === q) return spot.i;
        const p = Dp.place(list, target);
        return p.own ? (own ? spot.i : -1) : p.i + (own && p.i >= spot.i ? 1 : 0);
    }
    readonly property int listY: k(76)
    readonly property int rows: Math.max(4, Math.round((height - listY) / k(33)))
    readonly property real rowH: (height - listY) / rows
    property real pos: 0                 // верхняя строка
    property real barI: 0
    NumberAnimation { id: posA; target: d; property: "pos"; duration: Fx.ms(200); easing.type: Easing.OutCubic }
    NumberAnimation { id: barA; target: d; property: "barI"; duration: Fx.ms(160); easing.type: Easing.OutCubic }
    function glide(to) {
        to = Math.max(0, Math.min(Math.max(0, n - rows), to));
        if (Math.abs(to - pos) > 9) pos = to + (to > pos ? -5 : 5);      // далеко: перелистнули, последние строки видно
        posA.stop(); posA.from = pos; posA.to = to; posA.restart();
    }
    function settle() {
        if (cur < 0) { if (recents) glide(0); return; }
        const near = Math.abs(cur - barI) < rows;
        barA.stop();
        if (near) { barA.from = barI; barA.to = cur; barA.restart(); } else barI = cur;
        // стрелкой — список стоит, пока полоса внутри; нашли слово — оно в верхней трети
        const top = posA.running ? posA.to : pos;
        if (moving && cur >= top + 1 && cur <= top + rows - 2) return;
        glide(moving ? (cur < top + 1 ? cur - 1 : cur - rows + 2) : recents ? top : cur - Math.round(rows * 0.25));
    }
    onCurChanged: settle()
    onRowsChanged: {                     // окно стало ниже — полоса остаётся на виду
        const top = posA.running ? posA.to : pos;
        if (cur >= 0 && (cur < top || cur > top + rows - 1)) glide(cur < top ? cur - 1 : cur - rows + 2);
    }
    onListChanged: Qt.callLater(settle)
    onRecentsChanged: { if (recents && !browsing) hist = root ? root.dictHistory.slice(0, 60) : []; Qt.callLater(settle); }
    readonly property var marks: { const o = {}; for (const w of root ? root.dictHistory : []) o[w.toLowerCase()] = true; return o; }
    function go(w) {                     // слово из списка — на страницу
        pick = ""; moving = true; browsing = recents;
        root.dictForceSl = recents ? "" : ds.lang; root.dictForceQ = w;
        bar.pickDict(w); root.dictPasted = true; Qt.callLater(() => d.moving = false);
    }
    function step(v) { const i = Math.max(0, Math.min(n - 1, (cur < 0 ? (v > 0 ? -1 : 0) : cur) + v)), w = wordAt(i); if (w && i !== cur) go(w); }

    Item {
        id: lst
        y: d.listY; width: d.leftW; height: parent.height - y; clip: true
        Rectangle { visible: d.cur >= 0; x: 1; width: parent.width - 1; y: Math.round((d.barI - d.pos) * d.rowH); height: Math.ceil(d.rowH); color: d.paperC }
        Repeater {
            model: d.rows + 1
            Item {
                id: rw
                required property int index
                readonly property int i: Math.floor(d.pos) + index
                readonly property string w: i < d.n ? d.wordAt(i) : ""
                readonly property bool on: d.cur >= 0 && Math.abs(i - d.barI) < 0.5
                readonly property bool known: !!d.marks[w.toLowerCase()]
                readonly property bool starts: !d.recents && d.q !== "" && Dp.key(w).startsWith(Dp.key(d.q))
                y: Math.round((i - d.pos) * d.rowH); width: d.leftW; height: d.rowH
                T { x: d.k(20); cap: Math.round((rw.height - capH) / 2); width: d.leftW - d.k(44); elide: Text.ElideRight; text: rw.w; lang: d.recents ? "" : d.ds ? d.ds.lang : ""; color: rw.on ? d.paper : d.fg; o: rw.on || d.recents || rw.known || hov.hovered ? 1 : rw.starts ? 0.8 : 0.5 }
                Rectangle { visible: rw.known && !d.recents && rw.w !== ""; anchors.right: parent.right; anchors.rightMargin: d.k(14); y: Math.round((parent.height - height) / 2); width: d.k(5); height: width; color: rw.on ? d.paper : d.fg }
                HoverHandler { id: hov; enabled: rw.w !== ""; cursorShape: Qt.PointingHandCursor }
                TapHandler { enabled: rw.w !== ""; onTapped: d.go(rw.w) }
            }
        }
        M { visible: d.n === 0; x: d.k(20); y: d.k(8); width: d.leftW - 2 * x; wrapMode: Text.Wrap; o: 0.5
            text: d.recents ? "words you look up will be listed here" : d.ds && d.ds.getting ? "getting the " + Dp.langName(d.ds.getting) + " word list" : "no word list for this language" }
        WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: w => d.glide((posA.running ? posA.to : d.pos) - w.angleDelta.y / 40) }
    }
    Rectangle { x: d.leftW; width: 1; height: parent.height; color: d.fg; opacity: 0.18 }

    // ================= справа: буквы на обрезе =================
    readonly property var thumbs: list && !(recents && !hist.length && !list) ? Dp.thumbs(list) : []
    readonly property var heat: { const o = {}; if (list) for (const w of root ? root.dictHistory : []) { const p = Dp.place(list, w); if (p.own) continue; let j = 0; while (j + 1 < thumbs.length && thumbs[j + 1].i <= p.i) j++; o[j] = (o[j] || 0) + 1; } return o; }
    Item {
        id: rail
        visible: d.railW > 0
        x: d.width - d.railW; width: d.railW; height: parent.height
        readonly property int at: { const i = d.recents ? -1 : d.pos + d.rows * 0.25 - (d.own && d.pos > d.spot.i ? 1 : 0) + 0.5; let j = -1; for (let z = 0; z < d.thumbs.length && d.thumbs[z].i <= i; z++) j = z; return j; }
        Repeater {
            model: d.thumbs
            Rectangle {
                id: tb
                required property var modelData
                required property int index
                readonly property bool on: index === rail.at
                readonly property int ya: Math.round(index * rail.height / d.thumbs.length)
                y: ya; width: rail.width; height: Math.round((index + 1) * rail.height / d.thumbs.length) - ya
                color: on ? d.paperC : Qt.rgba(d.fg.r, d.fg.g, d.fg.b, Math.min(0.34, 0.06 + 0.05 * (d.heat[index] || 0) + (railM.hoverI === index ? 0.12 : 0)))
                M { anchors.centerIn: parent; font.pixelSize: d.fsS; text: tb.modelData.c; color: tb.on ? d.paper : d.fg; o: tb.on ? 1 : 0.7 }
            }
        }
        MouseArea {      // нажать или вести — листать словарь
            id: railM
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            readonly property int hoverI: containsMouse ? Math.max(0, Math.min(d.thumbs.length - 1, Math.floor(mouseY / height * d.thumbs.length))) : -1
            function jump() {
                const f = Math.max(0, Math.min(d.thumbs.length - 0.001, mouseY / height * d.thumbs.length)), j = Math.floor(f);
                const a = d.thumbs[j].i, b = j + 1 < d.thumbs.length ? d.thumbs[j + 1].i : d.list.words.length, i = Math.floor(a + (pressedMoved ? (f - j) * (b - a) : 0));
                if (d.recents) { d.go(d.list.words[i]); return; }
                d.glide(i - Math.round(d.rows * 0.25));
            }
            property bool pressedMoved: false
            onPressed: { pressedMoved = false; jump(); }
            onPositionChanged: if (pressed) { pressedMoved = true; jump(); }
        }
    }

    // ================= посередине: статья =================
    Item {
        id: mid
        x: d.midX; width: d.midW; height: parent.height
        readonly property real shown: d.sheet ? 0 : d.stale ? 0.4 : 1
        property real dim: shown
        Behavior on dim { enabled: d.live; NumberAnimation { duration: Fx.ms(160) } }

        M { visible: d.st === "error" && !d.sheet; x: d.pad; y: d.k(30); text: "no connection"; o: 0.8 }

        Item {   // ---- слово и перевод ----
            id: head
            visible: !!d.data_ && !d.phrase && mid.dim > 0; opacity: mid.dim
            width: parent.width; height: d.headH
            readonly property int pw: Math.round(Math.min(parent.width * 0.46, Math.max(d.k(194), tw.advanceWidth + d.k(46))))
            TM { id: tw; sz: 2; lang: d.dst; text: d.said }
            TM { id: hw; lang: d.src; text: d.word }
            readonly property int free: width - pw - d.pad - d.k(20)
            T {
                id: hd
                readonly property int mul: [4, 3, 2, 1].find(z => hw.advanceWidth * z <= head.free) || 1
                x: d.pad - (mul > 2 ? 2 : 0); cap: mul === 4 ? d.k(26) : mul === 3 ? d.k(34) : d.k(44); sz: mul; lang: d.src
                width: head.free; elide: Text.ElideRight
                text: Fx.scramble(d.word, Math.min(1, d.appear * 1.6), "dict")
            }
            M {
                x: d.pad + 3; y: d.k(100); width: head.free; elide: Text.ElideRight; o: 0.55
                readonly property string ipa: Dp.say(d.data_, d.src)
                text: [!ipa || d.src === "ru" || Dp.key(ipa) === Dp.key(d.word) ? "" : Dp.faceOfScript(d.word) ? ipa.toLowerCase() : "/" + ipa + "/", Dp.langName(d.src).toLowerCase(), Dp.often(d.ds && d.ds.lang === d.src ? d.list : null, d.word), d.data_ && d.data_.via ? d.data_.via : ""].filter(s => s).join("   ")
            }
            Rectangle {
                id: plate
                x: parent.width - width; width: head.pw; height: d.k(123); color: d.paperC
                readonly property bool large: tw.advanceWidth <= width - d.k(40)
                T {
                    x: d.k(22); width: parent.width - d.k(40); cap: large ? d.k(52) : lineCount > 1 ? d.k(30) : d.k(54)
                    readonly property bool large: plate.large
                    sz: large ? 2 : 1; lang: d.dst; color: d.paper; wrapMode: large ? Text.NoWrap : Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                    lineHeightMode: Text.FixedHeight; lineHeight: large ? 46 : 24
                    text: Fx.scramble(d.said, Math.min(1, d.appear * 1.4), "dict")
                }
                M {
                    readonly property string lat: { const t = (d.data_ && d.data_[0] || []).find(z => z[2] && !z[0]); return t && !["ru", "uk", "sr", "en"].includes(d.dst) ? t[2] : ""; }
                    x: d.k(24); y: parent.height - d.k(28); width: parent.width - d.k(40); elide: Text.ElideRight; color: d.paper; o: 0.7
                    text: d.root && d.root.dictNote ? d.root.dictNote.replace(/^copied: .*$/, "copied") : (lat ? lat : "enter copies")
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: d.bar.dictCopy() }
            }
        }

        Item {   // ---- фраза: сверху оригинал, под ним перевод во всю ширину ----
            id: phr
            visible: !!d.data_ && d.phrase && mid.dim > 0; opacity: mid.dim
            width: parent.width; height: pt.y + pt.height
            T { id: po; x: d.pad; y: d.k(14); width: parent.width - 2 * d.pad; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight; lineHeightMode: Text.FixedHeight; lineHeight: 24 * d.px(1) / 32; text: d.word; o: 0.65 }
            Rectangle {
                id: pt
                y: po.y + po.height + d.k(14); width: parent.width; height: ptx.height + d.k(56); color: d.paperC
                T { id: ptx; readonly property bool large: d.said.length < 64
                    x: d.pad; y: d.k(12); width: parent.width - 2 * d.pad; color: d.paper; wrapMode: Text.Wrap; sz: large ? 2 : 1; lang: d.dst
                    maximumLineCount: large ? 3 : 9; elide: Text.ElideRight; lineHeightMode: Text.FixedHeight; lineHeight: (large ? 46 : 24) * d.px(1) / 32; text: d.said }
                M { x: d.pad + 2; y: parent.height - d.k(28); width: parent.width - 2 * d.pad; elide: Text.ElideRight; color: d.paper; o: 0.7
                    text: d.root && d.root.dictNote ? d.root.dictNote.replace(/^copied: .*$/, "copied") : [Dp.langName(d.src).toLowerCase(), d.data_ && d.data_.via || "", "enter copies"].filter(s => s).join("   ") }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: d.bar.dictCopy() }
            }
        }

        // ---- значения ----
        property var lines: body.lines
        Item {
            id: body
            visible: !!d.data_ && mid.dim > 0; opacity: mid.dim
            y: d.headH + d.k(4); width: parent.width; height: d.used; clip: true
            FontMetrics { id: fm; font.family: d.serif; font.pixelSize: d.px(1) }
            readonly property int tx: d.k(112)
            readonly property int colW: width - tx - d.pad
            function rowsOf(t, max) { return t ? Math.min(max, Math.ceil(fm.advanceWidth(t) * 1.04 / colW)) : 0; }
            readonly property int lh: Math.round(24 * d.px(1) / 32)
            readonly property var lines: {
                const out = [], h1 = d.k(33);
                const put = o => out.push(o);
                if (d.phrase) {
                    Dp.others(d.data_, 4).forEach((w, i) => put({ n: i + 1, pos: i ? "" : "or", words: [w], h: h1 + (rowsOf(w, 3) - 1) * lh, wrap: true, flat: true }));
                    const ws = d.word.split(/[^A-Za-zÀ-žА-Яа-яЁёЇїІіЄєҐґ'-]+/).filter((w, i, a) => w.length > 2 && !Dp.minor(w) && a.indexOf(w) === i).slice(0, 12);
                    if (ws.length) put({ tags: ws, pos: "words", h: 0, line: out.length > 0 });
                    return out;
                }
                const gs = d.groups.filter(g => g.rows.length || g.more.length);
                gs.forEach((g, gi) => {
                    g.rows.forEach((r, i) => {
                        const first = gi === 0 && i === 0, def = first || !r.ex ? r.def : "", dn = rowsOf(def, first ? 2 : 1), en = rowsOf(r.ex, 2);
                        put({ n: i + 1, pos: i ? "" : Dp.part(g.pos), lang: r.en ? "en" : d.dst, words: r.words, back: r.back.join(", "), f: r.f, def: def, dn: dn, ex: r.ex, en: en, h: h1 + (dn + en) * lh + (dn + en ? d.k(4) : 0), line: gi > 0 && i === 0 });
                    });
                    g.more.slice(0, g.rows.length ? 1 : 3).forEach((m, i) => { const dn = rowsOf(m.def, 2), en = rowsOf(m.ex, 1); put({ n: 0, pos: g.rows.length || i ? "" : Dp.part(g.pos), words: [], def: m.def, dn: dn, ex: m.ex, en: en, h: (dn + en) * lh + d.k(8), line: gi > 0 && !i && !g.rows.length, extra: true }); });
                });
                if (!gs.length) Dp.others(d.data_, 5).forEach((w, i) => put({ n: i + 1, pos: i ? "" : "or", words: [w], h: h1 }));
                const ex = Dp.examples(d.data_, 9).filter(e => fm.advanceWidth(e) < colW - 10 && !out.some(o => o.ex && (o.ex + " ").toLowerCase().startsWith(e.toLowerCase().replace(/[.!?]$/, ""))));
                ex.slice(0, 3).forEach((e, i) => put({ pos: i ? "" : "used", words: [], def: "", dn: 0, ex: e, en: 1, h: lh + d.k(4), line: !i, extra: true }));
                const cl = Dp.close(d.data_, 9);
                if (cl.length) put({ tags: cl, pos: "close", h: 0, line: true, extra: true });
                return out;
            }
            readonly property int gapL: d.k(13)
            // сколько влезает: без запаса лишнего — сначала уходят примеры и близкие слова, потом дальние значения
            readonly property var fit: {
                const H = o => (o.tags ? d.k(36) : o.h) + (o.line ? gapL : 0), all = lines.map((o, i) => i), sum = a => a.reduce((s, i) => s + H(lines[i]), 0);
                let keep = all.slice();
                const cut = [];
                for (let i = lines.length - 1; i >= 0; i--) if (lines[i].extra) cut.push(i);
                // дальше — по одному из самой длинной части речи
                const part = []; let g = -1; lines.forEach((o, i) => { if (o.pos && !o.extra) g++; part[i] = g; });
                while (sum(keep) > d.room && keep.length > 1) {
                    if (cut.length) { const c = cut.shift(); keep = keep.filter(i => i !== c); continue; }
                    const cnt = {}; keep.forEach(i => cnt[part[i]] = (cnt[part[i]] || 0) + 1);
                    let p = part[keep[keep.length - 1]]; for (const z in cnt) if (cnt[z] > cnt[p]) p = +z;
                    const c = keep.filter(i => part[i] === p).pop(); keep = keep.filter(i => i !== c);
                }
                let y = 0;
                return keep.map(i => { const o = lines[i], r = { o: o, y: y + (o.line ? gapL : 0) }; y += H(o); return r; });
            }
            readonly property int need: fit.length ? fit[fit.length - 1].y + (fit[fit.length - 1].o.tags ? d.k(36) : fit[fit.length - 1].o.h) + d.k(8) : 0

            Repeater {
                model: body.fit
                Item {
                    id: ln
                    required property var modelData
                    required property int index
                    readonly property var o: modelData.o
                    readonly property real show: Math.max(0, Math.min(1, d.appear * 2.2 - 0.12 * index))
                    y: modelData.y; width: body.width; height: o.tags ? d.k(36) : o.h; opacity: show
                    Line { visible: !!ln.o.line && ln.index > 0; x: d.pad; y: -d.k(8); width: body.width - d.pad - (d.railW ? 0 : d.pad) }
                    M { x: d.pad + 2; y: ln.o.en && !(ln.o.words && ln.o.words.length) ? d.k(4) : d.k(9); text: ln.o.pos || ""; o: 0.5; width: d.k(56); elide: Text.ElideRight }
                    T { visible: !!ln.o.n; x: d.k(82); cap: d.k(4); sz: 2; text: ln.o.n || ""; o: 0.35 }
                    Row {   // переводы: щелчок — найти это слово
                        id: wr
                        visible: !ln.o.wrap
                        x: body.tx; spacing: d.k(7)
                        Repeater {
                            model: ln.o.wrap ? [] : ln.o.words || []
                            T { id: wt; lang: ln.o.lang || d.dst; required property string modelData; required property int index; cap: d.k(9); text: modelData + (index < ln.o.words.length - 1 ? "," : ""); font.underline: wh.hovered
                                HoverHandler { id: wh; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: d.bar.dictFollow("w:" + (ln.o.lang || d.dst) + ":" + encodeURIComponent(wt.modelData)) } }
                        }
                    }
                    T { visible: !!ln.o.wrap; x: body.tx; y: d.k(4); width: body.colW; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; lineHeightMode: Text.FixedHeight; lineHeight: body.lh; text: ln.o.wrap ? ln.o.words[0] : "" }
                    M { visible: !!ln.o.back; anchors.right: bars.left; anchors.rightMargin: d.k(12); y: d.k(9); width: Math.min(implicitWidth, bars.x - wr.x - wr.width - d.k(30)); elide: Text.ElideRight; text: ln.o.back || ""; o: 0.45 }
                    Row { id: bars; visible: !!ln.o.f; x: body.width - d.pad - width; y: d.k(12); spacing: d.k(3); Repeater { model: 3; Rectangle { required property int index; width: d.k(5); height: d.k(9); color: d.fg; opacity: index < (ln.o.f || 0) ? 1 : 0.25 } } }
                    T { id: df; visible: !!ln.o.dn; x: body.tx; y: ln.o.words && ln.o.words.length ? d.k(29) : 0; width: body.colW; wrapMode: Text.Wrap; maximumLineCount: ln.o.dn || 1; elide: Text.ElideRight; lineHeightMode: Text.FixedHeight; lineHeight: body.lh; text: ln.o.def || ""; o: 0.75 }
                    T { visible: !!ln.o.en; x: body.tx; y: (ln.o.words && ln.o.words.length ? d.k(29) : 0) + (ln.o.dn || 0) * body.lh; width: body.colW; maximumLineCount: Math.max(1, ln.o.en || 1); wrapMode: Text.Wrap; lineHeightMode: Text.FixedHeight; lineHeight: body.lh; elide: Text.ElideRight; text: Dp.cap(ln.o.ex || ""); o: 0.5 }
                    Row {
                        visible: !!ln.o.tags; x: body.tx - d.k(2); y: d.k(4); spacing: d.k(6)
                        Repeater {
                            model: ln.o.tags || []
                            Rectangle { id: tg; required property string modelData; visible: x + width <= body.colW; width: tt.implicitWidth + d.k(18); height: d.k(24); color: th.hovered ? d.paperC : Qt.rgba(d.fg.r, d.fg.g, d.fg.b, 0.1)
                                M { id: tt; anchors.centerIn: parent; text: tg.modelData; color: th.hovered ? d.paper : d.fg }
                                HoverHandler { id: th; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: d.bar.dictFollow("w:" + d.src + ":" + encodeURIComponent(tg.modelData)) } }
                        }
                    }
                }
            }
        }

        // ---- это же слово на других языках: щелчок — переводить туда ----
        Item {
            id: oth
            visible: d.otherRows > 0 && !!d.data_ && mid.dim > 0; opacity: mid.dim
            y: parent.height - d.barH - d.otherH; width: parent.width; height: d.otherH
            Line { x: d.pad; width: parent.width - d.pad - (d.railW ? 0 : d.pad) }
            Repeater {
                model: d.others
                Item {
                    id: ot
                    required property var modelData
                    required property int index
                    readonly property int cw: Math.floor((oth.width - 2 * d.pad + d.k(16)) / 3)
                    x: d.pad + (index % 3) * cw; y: d.k(10) + Math.floor(index / 3) * d.k(30); width: cw - d.k(16); height: d.k(30)
                    M { x: 2; y: d.k(7); text: Dp.short(ot.modelData[0]); o: oh.hovered ? 1 : 0.5 }
                    T { id: ow; lang: ot.modelData[0]; x: d.k(34); cap: d.k(9); width: Math.min(implicitWidth, ot.width - x - og.implicitWidth - d.k(8)); elide: Text.ElideRight; text: ot.modelData[1] || "..."; o: ot.modelData[1] ? 1 : 0.25; font.underline: oh.hovered }
                    M { id: og; x: ow.x + ow.width + d.k(7); y: d.k(7); text: ot.modelData[2]; o: 0.45 }
                    HoverHandler { id: oh; enabled: ot.modelData[1] !== ""; cursorShape: Qt.PointingHandCursor }
                    TapHandler { enabled: ot.modelData[1] !== ""; onTapped: d.root.dictSetTarget(ot.modelData[0]) }
                }
            }
        }

        // ---- выбор языка: сам по себе, пока слова нет, или по Tab ----
        Item {
            id: sh
            visible: opacity > 0; opacity: d.sheet ? 1 : 0
            Behavior on opacity { enabled: d.live; NumberAnimation { duration: Fx.ms(140) } }
            x: 1; width: parent.width - 1; height: parent.height - d.barH
            readonly property var all: ["auto"].concat(Dp.codes)
            readonly property int capH2: d.k(40)
            readonly property real cellH: (height - 2 * capH2 - d.k(14)) / 10
            Repeater {
                model: ["sl", "tl"]
                Item {
                    id: blk
                    required property string modelData
                    required property int index
                    readonly property string now: !d.root ? "" : modelData === "sl" ? d.root.dictSource : d.root.dictTarget
                    y: index * (sh.capH2 + 5 * sh.cellH + d.k(4)); width: sh.width; height: sh.capH2 + 5 * sh.cellH
                    M { x: d.pad; y: d.k(18); text: blk.index ? "translate to" : "the word is in"; o: d.pick === "" || d.pick === blk.modelData ? 0.8 : 0.45 }
                    M { anchors.right: parent.right; anchors.rightMargin: d.pad; y: d.k(18); o: 0.45
                        text: blk.now !== "auto" ? "" : blk.index ? "any: Russian to English, the rest to Russian" : "any: it is found out by itself" }
                    Repeater {
                        model: sh.all
                        Rectangle {
                            id: cl
                            required property string modelData
                            required property int index
                            readonly property bool on: modelData === blk.now
                            readonly property bool aimed: d.pick === blk.modelData && d.pickI === index
                            readonly property int cw: Math.floor((sh.width - 2 * d.pad) / 5)
                            x: d.pad + (index % 5) * cw; y: sh.capH2 + Math.round(Math.floor(index / 5) * sh.cellH); width: cw - d.k(4); height: Math.round(sh.cellH) - d.k(4)
                            color: on ? d.paperC : Qt.rgba(d.fg.r, d.fg.g, d.fg.b, ch.hovered || aimed ? 0.2 : 0.06)
                            border.width: aimed ? 1 : 0; border.color: d.fg
                            T { x: d.k(10); cap: Math.round((cl.height - capH) / 2); text: Dp.langName(cl.modelData); color: cl.on ? d.paper : d.fg; width: cl.width - d.k(32); elide: Text.ElideRight }
                            M { anchors.right: parent.right; anchors.rightMargin: d.k(8); anchors.verticalCenter: parent.verticalCenter; font.pixelSize: d.fsS; text: cl.modelData === "auto" ? "" : Dp.short(cl.modelData); color: cl.on ? d.paper : d.fg; o: 0.5 }
                            HoverHandler { id: ch; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: d.choose(blk.modelData, cl.modelData) }
                        }
                    }
                }
            }
        }

        // ---- действия ----
        Row {
            id: acts
            y: parent.height - d.barH; width: parent.width; height: d.barH
            readonly property var l: [["copy", "enter", 0.17], ["listen", "ctrl l", 0.2], [Dp.langName(d.srcShown), "", 0.2], ["swap", "alt s", 0.18], [Dp.langName(d.dstShown), "tab", 0.25]]
            Repeater {
                model: acts.l.length
                Rectangle {
                    id: ac
                    required property int index
                    readonly property var a: acts.l[index]
                    readonly property bool can: index > 1 || !d.blank && !!d.data_
                    readonly property bool on: index === 0 && can || index === 2 && d.pick === "sl" || index === 4 && d.pick === "tl"
                    readonly property color ink: on || ah.hovered && can ? d.paper : d.fg
                    width: index === 4 ? acts.width - x : Math.round(acts.width * a[2]); height: d.barH
                    color: on || ah.hovered && can ? d.paperC : Qt.rgba(d.fg.r, d.fg.g, d.fg.b, index % 2 ? 0.1 : 0.14)
                    opacity: can ? 1 : 0.5
                    Row {
                        anchors.centerIn: parent; spacing: d.k(9)
                        M { anchors.verticalCenter: parent.verticalCenter; text: ac.index === 1 && d.ds && d.ds.speaking ? "speaking" : ac.a[0]; color: ac.ink }
                        Key { visible: ac.a[1] !== ""; anchors.verticalCenter: parent.verticalCenter; t: ac.a[1]; inv: ac.ink === d.paper }
                    }
                    HoverHandler { id: ah; cursorShape: ac.can ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler { enabled: ac.can; onTapped: ac.index === 0 ? d.bar.dictCopy() : ac.index === 1 ? d.speak(false) : ac.index === 2 ? d.openSheet("sl") : ac.index === 3 ? d.bar.dictFlip() : d.openSheet("tl") }
                }
            }
        }
    }
    readonly property string srcShown: root && root.dictSource !== "auto" ? root.dictSource : !blank && src ? src : "auto"
    readonly property string dstShown: !blank && dst ? dst : root ? root.dictTarget : "auto"

    // ================= клавиши =================
    property int pickI: 0
    function openSheet(w) { if (pick === w) { pick = ""; return; } pick = w; pickI = Math.max(0, sh.all.indexOf(w === "sl" ? root.dictSource : root.dictTarget)); }
    function choose(w, c) { pick = ""; if (w === "sl") root.dictSetSource(c); else root.dictSetTarget(c); }
    function speak(other) { if (other) ds.say(dst, said); else ds.say(src, word); }
    function press(ev) {
        const K = ev.key, ctrl = ev.modifiers & Qt.ControlModifier, alt = ev.modifiers & Qt.AltModifier;
        if (K === Qt.Key_Tab) { openSheet(pick === "tl" ? "sl" : "tl"); return true; }
        if (K === Qt.Key_Backtab) { openSheet(pick === "sl" ? "tl" : "sl"); return true; }
        if (pick !== "") {
            if (K === Qt.Key_Escape) { pick = ""; return true; }
            if (K === Qt.Key_Return || K === Qt.Key_Enter) { choose(pick, sh.all[pickI]); return true; }
            const v = K === Qt.Key_Left ? -1 : K === Qt.Key_Right ? 1 : K === Qt.Key_Up ? -5 : K === Qt.Key_Down ? 5 : 0;
            if (v) { if (pickI + v >= 0 && pickI + v < sh.all.length) pickI += v; return true; }
            if (ev.text && ev.text.toLowerCase() !== ev.text.toUpperCase() && !ctrl && !alt) {      // буква — следующий язык на неё; русская раскладка тоже годится
                const ru = "йцукенгшщзфывапролдячсмить".indexOf(ev.text.toLowerCase()), t = ru < 0 ? ev.text.toLowerCase() : "qwertyuiopasdfghjklzxcvbnm"[ru], n = sh.all.length;
                for (let j = 1; j <= n; j++) { const i = (pickI + j) % n; if ((i ? Dp.langName(sh.all[i]) : "any").toLowerCase().startsWith(t)) { pickI = i; break; } }
                return true;
            }
            return K !== Qt.Key_Shift;
        }
        if (K === Qt.Key_Down) { step(1); return true; }
        if (K === Qt.Key_Up) { step(-1); return true; }
        if (K === Qt.Key_PageDown) { step(rows - 1); return true; }
        if (K === Qt.Key_PageUp) { step(1 - rows); return true; }
        if (ctrl && K === Qt.Key_L) { speak(ev.modifiers & Qt.ShiftModifier); return true; }
        return false;
    }
    Component.onCompleted: Qt.callLater(() => { if (d.ds) d.ds.page = d; if (d.recents) d.hist = d.root.dictHistory.slice(0, 60); d.hh = d.want; d.settle(); })
    Component.onDestruction: if (ds && ds.page === d) ds.page = null
    onDsChanged: if (ds) ds.page = d
}
