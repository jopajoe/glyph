// Текст песни (окно lyricsWin в ModBar.qml): слева пластинка с обложкой на ярлыке, справа строка, которую поют, — крупно,
// слова заливаются голосом. Колесо — текст становится списком, пластинка откатывается; щелчок по строке — играть с неё.
import QtQuick
import QtQuick.Window
import "../common"

PicBase {
    id: pw
    implicitWidth: 2 * Math.round(Math.min(k(900), (Screen.width > 0 ? Screen.width : 1920) - 40) / 2)
    implicitHeight: b1 ? tall : low
    readonly property int low: 2 * k(150)
    readonly property int tall: 2 * k(222)
    readonly property var p: root ? root.player : null
    readonly property bool playing: !!p && p.isPlaying
    readonly property bool timed: st === "ok"
    readonly property real len: root ? root.playerLen : 0

    // ---- что показано: снимок трека ----
    // Плеер меняет время, название и обложку не разом, потом ещё ищется текст. Поэтому старое один раз рассыпается целиком,
    // и новое собирается, когда готово; долго нет — честно пишем, что ищем
    property string st: ""               // loading | ok | plain | none | idle
    property var ls: []
    property int cur: -1                 // строка, которую поют
    property string title: ""            // имя на рамке
    readonly property string want: !root ? "" : !root.hasTrack ? "|idle" : root.trackKey + "|" + (root.lyricsKey === root.trackKey ? root.lyricsState : "loading")
    property string got: ""
    property real txt: 1                 // текст: 0 рассыпался .. 1 на месте
    readonly property bool lost: want !== got && got !== "" && live      // уже другой трек
    onWantChanged: if (live) settle.restart()
    Timer { id: settle; interval: 40; onTriggered: pw.swapTrack() }
    Timer { id: wait; interval: 900; onTriggered: { pw.apply(); turnIn.restart(); } }
    NumberAnimation { id: turnOut; target: pw; property: "txt"; to: 0; duration: Fx.ms(200); onFinished: pw.emptied() }
    NumberAnimation { id: turnIn; target: pw; property: "txt"; to: 1; duration: Fx.ms(420) }
    function swapTrack() {
        if (!live) return;
        if (want === got) { if (txt < 1 && !turnIn.running) { wait.stop(); turnOut.stop(); turnIn.restart(); } return; }
        if (turnOut.running) return;
        if (txt > 0) { turnIn.stop(); turnOut.restart(); } else emptied();
    }
    function emptied() {
        if (want.endsWith("|loading") || want === "|idle") { if (!wait.running) wait.restart(); return; }
        wait.stop(); apply(); turnIn.restart();
    }
    function apply() {
        got = want; st = want.slice(want.lastIndexOf("|") + 1);
        ls = st === "ok" || st === "plain" ? root.lyrics : [];
        title = root && root.hasTrack ? root.trackLabel : "";
        row = 0; browse = false; backLater.stop();
        cur = timed ? root.lyricIdx : -1;
        if (p) voice = pos = p.position;
        now.put();
    }
    function follow() {
        if (!live || !timed || got !== want) return;
        const i = root.lyricIdx;
        if (i === cur) backLater.stop();
        // назад — это перемотка или плеер обнулил время перед новым треком: чуть ждём, чтобы не мелькнуло начало старой песни
        else if (i < cur && Date.now() - jumpAt > 700) backLater.restart();
        else { backLater.stop(); cur = i; }
    }
    property real jumpAt: 0
    Timer { id: relabel; interval: 120; onTriggered: if (pw.got === pw.want && pw.root.hasTrack) pw.title = pw.root.trackLabel }
    Timer { id: backLater; interval: 300; onTriggered: if (pw.got === pw.want && pw.timed) pw.cur = pw.root.lyricIdx }
    Connections {
        target: pw.root
        function onLyricIdxChanged() { pw.follow(); }
        function onTrackLabelChanged() { relabel.restart(); }
        // пришло точное время слов, текст тот же
        function onLyricsChanged() { if (pw.timed && pw.got === pw.want) { pw.ls = pw.root.lyrics; now.remark(); } }
    }
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }

    // позиция плеера приходит раз в четверть секунды; между опросами досчитываем сами, иначе заливка дёргается
    property real pos: 0
    property real seenPos: -1
    property real seenAt: 0
    FrameAnimation {
        running: pw.live && !!pw.p
        onTriggered: {
            const q = pw.p, now = Date.now();
            if (q.position !== pw.seenPos) { pw.seenPos = q.position; pw.seenAt = now; }
            pw.pos = Math.min(pw.seenPos + (q.isPlaying ? (now - pw.seenAt) / 1000 : 0), pw.seenPos + 0.4);
            if (!backLater.running && !pw.lost) pw.voice = pw.pos;
        }
    }
    readonly property real slow: Math.floor(pos * 4) / 4      // для бегунка и иглы: их анимация не успевает, если дёргать каждый кадр
    property real voice: 0               // то же, но замирает, пока плеер переключает трек: старая строка не гаснет раньше времени
    readonly property real at: voice + (root ? root.lyricsOffset : 0)      // место в тексте: с ручным сдвигом
    function seek(t) { if (!p || !p.canSeek) return; jumpAt = Date.now(); p.position = Math.max(0, t); seenPos = -1; pos = Math.max(0, t); voice = pos; }

    // ---- прокрутка: строка сжимается в список, через 4 с покоя всё возвращается ----
    property bool browse: false
    property real row: 0                 // верхняя строка списка
    readonly property int rows: 9
    readonly property bool b1: browse || st === "plain"      // текст без времени — сразу списком
    property real b: b1 ? 1 : 0
    Behavior on b { enabled: pw.live; NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing } }
    function browseBy(d) {
        if (!ls.length) return;
        if (!b1) { row = Math.max(0, cur - Math.floor(rows / 2)); browse = true; }
        row = Math.max(0, Math.min(Math.max(0, ls.length - rows), Math.round(row) + d));
        calm.restart();
    }
    Timer { id: calm; interval: 4000; onTriggered: pw.browse = false }
    onLiveChanged: {
        for (const a of [settle, wait, turnOut, turnIn]) a.stop();
        txt = 1;
        if (live) apply(); else browse = false;
    }

    MouseArea {
        anchors.fill: parent; acceptedButtons: Qt.NoButton
        // колесо — листать; Ctrl+колесо — подстроить время текста
        onWheel: e => {
            if (!(e.modifiers & Qt.ControlModifier)) { pw.browseBy(e.angleDelta.y > 0 ? -2 : 2); return; }
            if (pw.timed) pw.root.lyricsOffset = Math.round((pw.root.lyricsOffset + (e.angleDelta.y > 0 ? 0.25 : -0.25)) * 100) / 100;
        }
    }

    // ---- пластинка ----
    PicArt { id: cov; w: pw; px: 512; fit: Image.PreserveAspectCrop }
    readonly property int back: 2 * Math.round(k(85) * b)     // на сколько откатилась
    Item {
        id: cover
        width: 256; height: 256; visible: false
        layer.enabled: true; layer.smooth: true; layer.mipmap: true
        Image { id: img; anchors.fill: parent; source: cov.shown; asynchronous: true; fillMode: cov.fit; sourceSize.width: cov.px }
    }
    PicScene {
        id: rec
        w: pw; x: -pw.back; width: 2 * pw.k(193); height: pw.height
        property var src: cover
        property real has: img.status === Image.Ready ? 1 : 0
        property real fade: cov.fade
        property real cy: pw.implicitHeight / 4
        Behavior on cy { enabled: pw.live; NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing } }
        property vector3d at: Qt.vector3d(pw.k(45), cy, pw.k(120))
        property real pulse: { const a = pw.playing ? pw.root.cava : []; return !a || a.length < 4 ? 0 : Math.min(1, (a[0] + a[1] + a[2]) / 240); }
        Behavior on pulse { NumberAnimation { duration: 90 } }
        // останавливается и разгоняется плавно, как настоящая
        rate: pw.playing ? 1 : 0
        Behavior on rate { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
        run: rate > 0.01
        gain: pw.root && pw.root.hasTrack ? 1 : 0.6
        // рука поворачивается вокруг стойки так, чтобы головка встала на нужный радиус: край — начало песни, у ярлыка — конец
        property real frac: seekBar.dragging ? seekBar.v : pw.len > 0 ? Math.min(1, pw.slow / pw.len) : 0
        property real needle: at.z * (pw.p && !pw.lost ? 0.93 - 0.43 * frac : 1.10)      // смена трека: рука снимается с пластинки
        Behavior on needle { NumberAnimation { duration: Fx.ms(600); easing.type: Easing.InOutCubic } }
        readonly property var pose: {
            const px = pw.k(176), py = pw.k(13), dx = at.x - px, dy = at.y - py, d = Math.hypot(dx, dy), l = Math.max(pw.k(118), d - at.z * 0.50);
            const f = Math.atan2(dy, dx) - Math.acos(Math.max(-1, Math.min(1, (d * d + l * l - needle * needle) / (2 * d * l))));
            const ux = Math.cos(f), uy = Math.sin(f);
            return [px, py, px + ux * l * 0.62 - uy * -pw.k(10), py + uy * l * 0.62 + ux * -pw.k(10), px + ux * l, py + uy * l];
        }
        property vector4d arm: Qt.vector4d(pose[0], pose[1], pose[2], pose[3])
        property vector2d head: Qt.vector2d(pose[4], pose[5])
        hole0: Qt.vector4d(pw.nameBox.x + pw.back, pw.nameBox.y, pw.nameBox.z, pw.nameBox.w)
        fragmentShader: Qt.resolvedUrl("lyricdisc.frag.qsb")
        MouseArea { width: parent.width; height: parent.height; enabled: !!pw.p; cursorShape: Qt.PointingHandCursor; onClicked: pw.p.togglePlaying() }
    }

    // ---- строка крупно: самый большой размер, при котором она влезает ----
    readonly property int tx: 2 * k(193) + k(4) - back      // левый край текста
    readonly property int tw: width - 2 * k(193) - k(4) - m
    readonly property int footH: k(34)
    FontMetrics { id: f4; font.family: pw.serif; font.pixelSize: pw.px(4); font.hintingPreference: Font.PreferFullHinting }
    FontMetrics { id: f3; font.family: pw.serif; font.pixelSize: pw.px(3); font.hintingPreference: Font.PreferFullHinting }
    FontMetrics { id: f2; font.family: pw.serif; font.pixelSize: pw.px(2); font.hintingPreference: Font.PreferFullHinting }
    FontMetrics { id: f1; font.family: pw.serif; font.pixelSize: pw.px(1); font.hintingPreference: Font.PreferFullHinting }
    readonly property var cjk: /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/
    // раскладка: { s: кегль, rh: строка, n: строк, words: [{ t, c0, c1, x, r, w }] }. Иероглифы крупнее букв того же кегля — для них свои размеры
    function layout(s) {
        const big = cjk.test(s), re = big ? /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]|[^\s\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]+/g : /\S+/g, ws = [];
        let m;
        while ((m = re.exec(s)) !== null) ws.push({ t: m[0], c0: m.index, c1: m.index + m[0].length, sp: m.index > 0 && /\s/.test(s[m.index - 1]) });
        const tries = big ? [[f2, 2], [f1, 4]] : [[f4, 2], [f3, 2], [f2, 3], [f1, 5]];
        for (let i = 0; i < tries.length; i++) {
            const f = tries[i][0], size = f.font.pixelSize, sp = f.advanceWidth(" "), out = [];
            let x = 0, r = 0, over = false;
            for (const q of ws) {
                const w = Math.ceil(f.advanceWidth(q.t)), gap = x > 0 && q.sp ? sp : 0;
                if (x > 0 && x + gap + w > tw) { r++; x = 0; } else x += gap;
                if (w > tw) over = true;
                out.push({ t: q.t, c0: q.c0, c1: q.c1, x: Math.round(x), r: r, w: w });
                x += w;
            }
            if (i === tries.length - 1 || !over && r < tries[i][1]) return { s: size, rh: Math.round(size * (big ? 1.2 : 0.62)), base: Math.round(size * (big ? 0.95 : 0.50)), n: r + 1, words: out };
        }
        return { s: 32, rh: 20, base: 16, n: 0, words: [] };
    }
    component Big: Item {
        id: bg
        property string s: ""
        property var marks: []
        property bool sing: true         // заливать голосом; иначе строка просто белая
        readonly property var lay: pw.layout(s)
        readonly property real done: sing ? pw.root.karaokeChars(marks, pw.at) : 1e6
        width: pw.tw; height: lay.n * lay.rh
        Repeater {
            model: bg.lay.words
            Item {
                id: wd
                required property var modelData
                readonly property real f: Math.max(0, Math.min(1, (bg.done - modelData.c0) / Math.max(1, modelData.c1 - modelData.c0)))
                x: modelData.x; y: modelData.r * bg.lay.rh + Math.round(bg.lay.base - a.baselineOffset) - 2 * lift
                property real lift: f > 0 && f < 1 && bg.sing ? 1 : 0      // слово, которое поют, чуть приподнято
                Behavior on lift { NumberAnimation { duration: Fx.ms(120) } }
                PicText { id: a; text: wd.modelData.t; font.family: pw.serif; font.pixelSize: bg.lay.s; color: pw.fg; opacity: 0.34; visible: wd.f < 1 }
                Item {
                    width: wd.f >= 1 ? wd.modelData.w + 4 : Math.round(wd.modelData.w * wd.f); height: a.height; clip: wd.f < 1
                    PicText { text: wd.modelData.t; font.family: pw.serif; font.pixelSize: bg.lay.s; color: pw.fg }
                }
            }
        }
    }
    function lineAt(i) { return i >= 0 && i < ls.length ? ls[i].s : ""; }
    readonly property string note: timed || st === "plain" ? "" : st === "loading" ? "Looking for the words" : st === "none" ? "No words for this one" : st === "idle" ? "Nothing is playing" : ""

    // весь текст рассыпается точками и собирается от пластинки
    Item {
        anchors.fill: parent
        layer.enabled: pw.txt < 1
        layer.effect: ShaderEffect {
            readonly property real p: pw.txt
            readonly property real ox: pw.tx
            readonly property real rr: 0
            readonly property size size: Qt.size(width, height)
            readonly property rect shape: Qt.rect(0, 0, width, height)
            fragmentShader: Qt.resolvedUrl("picreveal.frag.qsb")
        }

    Item {
        id: now
        x: pw.tx + pw.back; y: 0; width: pw.tw; height: pw.low
        opacity: 1 - pw.b; visible: opacity > 0
        // смена строки: спетая уходит вверх и мельчает, следующие едут за ней
        property real t: 1
        property int shown: -1
        function put() {
            turn.stop(); t = 1; old.s = "";
            shown = pw.cur;
            main.s = pw.note || pw.lineAt(pw.cur); remark();
        }
        function remark() { main.marks = pw.cur >= 0 ? pw.root.lineMarks(pw.cur) : []; }
        function step() {
            if (pw.cur === shown) return;
            old.s = main.s; old.marks = main.marks; old.y = main.y;
            t = 0; shown = pw.cur;
            main.s = pw.lineAt(pw.cur); remark();
            turn.restart();
        }
        Connections { target: pw; function onCurChanged() { if (pw.live && pw.got === pw.want) now.step(); } }
        NumberAnimation { id: turn; target: now; property: "t"; from: 0; to: 1; duration: Fx.ms(340); easing.type: Easing.OutCubic }
        readonly property int slide: Math.round((1 - t) * pw.k(22))

        readonly property int lh: pw.k(32)
        readonly property int prevH: pw.timed && shown > 0 ? lh : 0
        readonly property bool pause: pw.timed && (shown < 0 || pw.lineAt(shown) === "")      // вступление или проигрыш
        readonly property string tr: pw.root && pw.root.lyricsTrState === "ok" && shown >= 0 ? pw.root.lyricsTr[shown] || "" : ""
        readonly property int mainH: pause ? pw.k(54) : main.height + (tr ? trT.height + pw.k(4) : 0)
        readonly property int room: height - pw.k(16) - pw.footH
        readonly property int nexts: pw.timed ? Math.max(0, Math.min(4, Math.floor((room - prevH - mainH - pw.k(8)) / lh))) : 0
        readonly property int y0: pw.k(16) + Math.round((room - prevH - mainH - pw.k(8) - nexts * lh) / 2)
        // перевод пришёл позже строки — она подвигается, а не прыгает
        property real my: y0 + prevH + pw.k(4)
        Behavior on my { enabled: pw.live && now.t >= 1 && pw.txt >= 1; NumberAnimation { duration: Fx.ms(260); easing.type: Easing.OutCubic } }

        // мелкие строки: у каждой своё место, на смене строки они едут туда, а не появляются заново
        Repeater {
            model: pw.timed ? pw.ls.length : 0
            PicText {
                id: sm
                required property int index
                readonly property int rel: index - now.shown
                readonly property bool near: rel >= -2 && rel <= 6
                readonly property bool moves: near && pw.live && pw.txt >= 1
                y: rel < 0 ? now.y0 + (rel + 1) * now.lh : rel === 0 ? now.y0 + now.prevH + pw.k(8) : now.y0 + now.prevH + now.mainH + pw.k(8) + (rel - 1) * now.lh
                opacity: rel === -1 ? 0.45 : rel > 0 && rel <= now.nexts ? Math.max(0.15, 0.65 - 0.18 * (rel - 1)) : 0
                Behavior on y { enabled: sm.moves; NumberAnimation { duration: Fx.ms(340); easing.type: Easing.OutCubic } }
                Behavior on opacity { enabled: sm.moves; NumberAnimation { duration: Fx.ms(sm.rel === 0 ? 110 : 260) } }
                visible: near && opacity > 0
                width: now.width; elide: Text.ElideRight
                text: near ? pw.lineAt(index) || "..." : ""; font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg
            }
        }
        Big { id: old; opacity: Math.max(0, 1 - now.t * 2.5); visible: opacity > 0 && s !== ""; transform: Translate { y: -now.t * pw.k(30) } }
        Big { id: main; y: Math.round(now.my) + now.slide; opacity: now.t; visible: !now.pause; sing: !pw.note }
        Mono {
            id: trT
            property real on: now.tr !== "" ? 1 : 0
            Behavior on on { enabled: pw.live && now.t >= 1; NumberAnimation { duration: Fx.ms(260) } }
            visible: now.tr !== "" && !now.pause; y: main.y + main.height + pw.k(2); width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: now.tr; opacity: 0.7 * now.t * on
        }
        // проигрыш: три квадрата заполняются до следующей строки
        Row {
            opacity: now.pause && !pw.note ? 1 : 0; visible: opacity > 0
            Behavior on opacity { enabled: pw.live && pw.txt >= 1; NumberAnimation { duration: Fx.ms(160) } }
            y: Math.round(now.my) + pw.k(16); spacing: pw.k(12)
            readonly property real t0: now.shown >= 0 && pw.ls[now.shown] ? pw.ls[now.shown].t : 0
            readonly property real t1: pw.ls[now.shown + 1] ? pw.ls[now.shown + 1].t : pw.len
            readonly property real f: !now.pause ? 1 : Math.max(0, Math.min(1, (pw.at - t0) / Math.max(0.1, t1 - t0)))
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: pw.k(20); height: width; color: "transparent"; border.width: 2; border.color: pw.fg
                    Rectangle { width: parent.width; height: Math.round(parent.height * Math.max(0, Math.min(1, parent.parent.f * 3 - parent.index))); y: parent.height - height; color: pw.fg }
                }
            }
        }
    }

    // ---- список: колесо ----
    readonly property bool trOn: !!root && root.lyricsTrState === "ok"
    Item {
        id: list
        readonly property int rh: Math.floor((pw.tall - pw.footH - pw.k(14)) / pw.rows)
        x: pw.tx - pw.k(18); y: pw.k(12); width: pw.width - x; height: pw.rows * rh; clip: true
        opacity: pw.b; visible: opacity > 0
        property real first: pw.row
        Behavior on first { enabled: pw.b > 0.5; NumberAnimation { duration: Fx.ms(220); easing.type: Easing.OutCubic } }
        Repeater {
            model: pw.b > 0 ? Math.min(pw.ls.length, pw.rows + 2) : 0
            Item {
                id: li
                required property int index
                // строк на две больше видимых: при прокрутке они ходят по кругу
                readonly property int n: pw.rows + 2
                readonly property int i: { const f = Math.floor(list.first); return f + ((index - f) % n + n) % n; }
                readonly property var l: pw.ls[i] || null
                readonly property bool can: pw.timed && !!pw.p && pw.p.canSeek && !!l
                readonly property bool on: lm.containsMouse && can
                readonly property bool sung: i === pw.cur
                visible: !!l
                y: Math.round((i - list.first) * list.rh); width: list.width; height: list.rh
                Rectangle { anchors.fill: parent; color: pw.fg; opacity: li.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
                Rectangle { visible: li.sung; width: pw.k(6); height: parent.height; color: pw.fg }
                PicText {
                    id: lt
                    x: pw.k(20); y: Math.round((parent.height - (sub.visible ? sub.height : 0)) / 2 - baselineOffset + capH / 2)
                    width: parent.width - x - pw.k(76); elide: Text.ElideRight
                    text: li.l ? li.l.s || "..." : ""; font.family: pw.serif; font.pixelSize: pw.px(1); color: li.on ? pw.paper : pw.fg; opacity: li.on || li.sung || !pw.timed ? 1 : 0.6
                }
                Mono { id: sub; visible: pw.trOn && text !== ""; x: lt.x; y: parent.height - height - pw.k(2); width: lt.width; elide: Text.ElideRight; text: pw.trOn ? pw.root.lyricsTr[li.i] || "" : ""; font.pixelSize: pw.fsS; color: lt.color; opacity: 0.7 }
                Mono { visible: pw.timed; x: parent.width - pw.m - implicitWidth; cap: Math.round((parent.height - capH) / 2); text: li.l && li.l.t >= 0 ? pw.root.fmtTime(li.l.t) : ""; color: lt.color; opacity: li.on ? 1 : 0.45 }
                MouseArea {
                    id: lm
                    anchors.fill: parent; hoverEnabled: true; enabled: li.can; cursorShape: Qt.PointingHandCursor
                    onPositionChanged: if (pw.browse) calm.restart()
                    onClicked: { pw.seek(li.l.t - pw.root.lyricsOffset + 0.05); pw.browse = false; }
                }
            }
        }
    }
    }

    // ---- низ: перевод, перемотка, время ----
    Item {
        x: pw.tx; y: pw.height - pw.footH; width: pw.width - pw.m - x; height: pw.footH
        visible: !!pw.p
        Item {      // перевод: щелчок — вкл/выкл, правой — следующий язык
            id: trTag
            readonly property bool on: !!pw.root && pw.root.lyricsTrLang !== "off"
            width: trI.width + (on ? trL.implicitWidth + pw.k(6) : 0); height: parent.height
            opacity: on || trM.containsMouse ? 1 : 0.5
            PicText { id: trI; y: Math.round((parent.height - height) / 2); text: String.fromCodePoint(0xF05CA); font.family: pw.root ? pw.root.iconFont : ""; font.pixelSize: pw.fs + 2; color: pw.fg }
            Mono {
                id: trL
                visible: trTag.on; x: trI.width + pw.k(6); cap: Math.round((parent.height - capH) / 2)
                text: !trTag.on ? "" : pw.root.dictLangLabel(pw.root.lyricsTrLang) + ({ loading: "...", same: " =", error: " !" }[pw.root.lyricsTrState] || "")
            }
            MouseArea { id: trM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: e => e.button === Qt.RightButton ? pw.root.lyricsTrCycle() : pw.root.lyricsTrToggle() }
        }
        PicSeek {
            id: seekBar
            w: pw; visible: pw.len > 0; usable: !!pw.p && pw.p.canSeek
            x: trW + pw.k(14); y: Math.round(parent.height / 2 - mid); width: info.x - pw.k(14) - x
            pos: pw.slow; len: pw.len
            property real trW: trTag.width
            Behavior on trW { enabled: pw.live; NumberAnimation { duration: Fx.ms(200); easing.type: Easing.OutCubic } }
            onMoved: to => pw.seek(to)
        }
        Mono {
            id: info
            x: parent.width - implicitWidth; cap: Math.round((parent.height - capH) / 2); opacity: 0.7
            readonly property real off: pw.root ? pw.root.lyricsOffset : 0
            text: !pw.root ? "" : (off !== 0 ? (off > 0 ? "+" : "") + off.toFixed(2) + "s   " : "")
                + pw.root.fmtTime(seekBar.hoverV >= 0 ? seekBar.hoverV * pw.len : pw.pos) + (pw.len > 0 ? " / " + pw.root.fmtTime(pw.len) : "")
        }
    }
    Mono { visible: pw.st === "plain" && text !== ""; x: pw.width - pw.m - implicitWidth; y: pw.height - pw.footH - height; text: pw.root ? pw.root.lyricsNote : ""; font.pixelSize: pw.fsS; opacity: 0.5 }
}
