import QtQuick
import Quickshell
import Quickshell.Io
import "dictpage.js" as Dp

// Данные словаря, которые живут дольше его окна: списки слов по алфавиту, слово на других языках, звук,
// выбор языка. Качает и хранит всё bar/dictdata.py
Item {
    id: st
    property var host: null              // ModBar
    property var page: null              // открытое окно (bar/PicDict.qml): забирает клавиши, которые ему нужны
    readonly property string tool: Quickshell.shellDir + "/bar/dictdata.py"
    property string layout: host ? host.layout : ""

    // ---- язык списка слева: выбранный, или по буквам запроса, или тот, который определил переводчик ----
    property string query: ""            // что в поле
    readonly property string answered: host && host.dictData && host.dictData.asked === query.trim() ? Dp.codes.find(c => c.toLowerCase() === String(host.dictData.src || "").toLowerCase()) || "" : ""
    readonly property string lang: {
        if (host && host.dictSource !== "auto") return host.dictSource;
        if (answered) return answered;
        const q = query;
        if (/[\u3041-\u30ff]/.test(q)) return "ja";
        if (/[\uac00-\ud7a3]/.test(q)) return "ko";
        if (/[\u4e00-\u9fff]/.test(q)) return "zh-CN";
        if (/[\u0370-\u03ff]/.test(q)) return "el";
        if (/[\u0600-\u06ff]/.test(q)) return "ar";
        if (/[\u0590-\u05ff]/.test(q)) return "he";
        if (/[\u0900-\u097f]/.test(q)) return "hi";
        if (layout === "SR") return "sr";
        if (/[іїєґ]/i.test(q)) return "uk";
        if (/[а-яё]/i.test(q)) return layout === "UA" || layout === "UK" ? "uk" : "ru";
        return "en";
    }
    property var lists: ({})             // язык -> { words, keys, rank }
    readonly property var list: lists[lang] || null
    property string getting: ""          // какой список сейчас качается (первый раз — пара секунд)
    property var failed: ({})
    onLangChanged: want()
    onPageChanged: if (page) want()
    function want() {
        if (!page || lists[lang] || failed[lang] || wordsProc.running) return;
        getting = lang; wordsProc.command = ["python3", tool, "words", lang]; wordsProc.running = true;
    }
    Process {
        id: wordsProc
        stdout: StdioCollector { id: wordsOut }
        onExited: {
            const p = wordsOut.text.trim();
            if (p) { file.path = ""; file.path = p; }
            else { const f = Object.assign({}, st.failed); f[st.getting] = true; st.failed = f; st.getting = ""; st.want(); failAgain.restart(); }
        }
    }
    Timer { id: failAgain; interval: 60000; onTriggered: { st.failed = ({}); st.want(); } }       // не было сети — попробуем ещё
    FileView {
        id: file
        printErrors: false
        onLoaded: { const o = {}; o[st.getting] = Dp.parse(text()); const l = Object.assign({}, st.lists, o); st.lists = l; st.getting = ""; st.want(); }
        onLoadFailed: { st.getting = ""; }
    }
    // что искать: начало слова дополняется до самого частого, остальное — как набрано
    function resolve(t) {
        const q = String(t).trim();
        if (!list || !q || host.dictPasted || /\s/.test(t) || q.length < 2) return q;
        if (!Dp.place(list, q).own) return q;
        return Dp.best(list, q) || q;
    }

    // ---- это же слово на других языках ----
    property var other: ({})             // "слово / часть речи / что известно" -> { язык: [слово, род] }
    property string otherBusy: ""
    property string otherNext: ""
    function askOther(k) {
        const a = k.split("\n");
        if (!a[0] || other[k] || otherBusy === k) return;
        if (otherProc.running) { otherNext = k; return; }
        otherBusy = k; otherProc.command = ["python3", tool, "other"].concat(a); otherProc.running = true;
    }
    Process {
        id: otherProc
        stdout: StdioCollector { id: otherOut }
        onExited: {
            let d = {}; try { d = JSON.parse(otherOut.text); } catch (e) {}
            const o = Object.assign({}, st.other); o[st.otherBusy] = d; st.other = o; st.otherBusy = "";
            if (st.otherNext) { const p = st.otherNext; st.otherNext = ""; st.askOther(p); }
        }
    }

    // слово по-английски, когда переводят не с него и не на него
    property var pivots: ({})            // "язык:слово" -> английское слово или ""
    function askPivot(src, w) {
        const k = src + ":" + w;
        host.dictFetch(host.dictUrl(w, "en", src), d => { const p = Object.assign({}, st.pivots); p[k] = Dp.pivot(d, w, src, "en"); st.pivots = p; });
    }

    // ---- произнести ----
    readonly property bool speaking: sayProc.running
    function say(lang, text) {
        if (!text) return;
        sayProc.running = false;
        sayProc.command = ["sh", "-c", 'f=$(python3 "$1" say "$2" "$3") || exit 1; for p in "pw-play" "mpv --no-video --really-quiet" "ffplay -nodisp -autoexit -loglevel quiet"; do command -v ${p%% *} >/dev/null && exec $p "$f"; done', "say", tool, lang, text];
        sayProc.running = true;
    }
    Process { id: sayProc }

    // ---- клавиши поля ввода, которые нужны окну ----
    function press(ev) { return page ? page.press(ev) : false; }
}
