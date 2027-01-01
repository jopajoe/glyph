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
    readonly property string st: !root ? "" : root.hasTrack ? root.lyricsState : "idle"
    readonly property bool timed: st === "ok"
    readonly property var ls: root && (timed || st === "plain") ? root.lyrics : []
    readonly property int cur: timed ? root.lyricIdx : -1
    readonly property real len: root ? root.playerLen : 0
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
        }
    }
    readonly property real slow: Math.floor(pos * 4) / 4      // для бегунка и иглы: их анимация не успевает, если дёргать каждый кадр
    readonly property real at: pos + (root ? root.lyricsOffset : 0)      // место в тексте: с ручным сдвигом
    function seek(t) { if (!p || !p.canSeek) return; p.position = Math.max(0, t); seenPos = -1; pos = Math.max(0, t); }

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
    onLiveChanged: if (!live) browse = false
    onStChanged: { row = 0; browse = false; }

    MouseArea {
        anchors.fill: parent; acceptedButtons: Qt.NoButton
        // колесо — листать; Ctrl+колесо — подстроить время текста
        onWheel: e => {
            if (!(e.modifiers & Qt.ControlModifier)) { pw.browseBy(e.angleDelta.y > 0 ? -2 : 2); return; }
            if (pw.timed) pw.root.lyricsOffset = Math.round((pw.root.lyricsOffset + (e.angleDelta.y > 0 ? 0.25 : -0.25)) * 100) / 100;
        }
    }

    // ---- пластинка ----
    readonly property string art: p && root.hasTrack && p.trackArtUrl ? String(p.trackArtUrl) : ""
    readonly property int back: 2 * Math.round(k(85) * b)     // на сколько откатилась
    Item {
        id: cover
        width: 256; height: 256; visible: false
        layer.enabled: true; layer.smooth: true; layer.mipmap: true
        Image { id: img; anchors.fill: parent; source: pw.art; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 512 }
    }
    PicScene {
        id: rec
        w: pw; x: -pw.back; width: 2 * pw.k(193); height: pw.height
        property var src: cover
        property real has: img.status === Image.Ready ? 1 : 0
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
        property real needle: at.z * (pw.p ? 0.93 - 0.43 * frac : 1.10)
        Behavior on needle { NumberAnimation { duration: Fx.ms(500); easing.type: Easing.OutCubic } }
        readonly property var pose: {
            const px = pw.k(176), py = pw.k(13), dx = at.x - px, dy = at.y - py, d = Math.hypot(dx, dy), l = Math.max(pw.k(118), d - at.z * 0.50);
            const f = Math.atan2(dy, dx) - Math.acos(Math.max(-1, Math.min(1, (d * d + l * l - needle * needle) / (2 * d * l))));
            const ux = Math.cos(f), uy = Math.sin(f);
            return [px, py, px + ux * l * 0.62 - uy * -pw.k(10), py + uy * l * 0.62 + ux * -pw.k(10), px + ux * l, py + uy * l];
        }
        property vector4d arm: Qt.vector4d(pose[0], pose[1], pose[2], pose[3])
        property vector2d head: Qt.vector2d(pose[4], pose[5])
        hole0: Qt.vector4d(pw.nameBox.x + pw.back, pw.nameBox.y, pw.nameBox.z, pw.nameBox.w)
        fragmentShader: Qt.resolvedUrl("vinylrec.frag.qsb")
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
    readonly property string note: !root || timed || st === "plain" ? "" : st === "loading" ? "Looking for the words" : root.hasTrack ? "No words for this one" : "Nothing is playing"
    readonly property bool pause: timed && (cur < 0 || lineAt(cur) === "")      // вступление или проигрыш

    Item {
        id: now
        x: pw.tx + pw.back; y: 0; width: pw.tw; height: pw.low
        opacity: 1 - pw.b; visible: opacity > 0
        // смена строки: старая уходит вверх, новая поднимается снизу
        property real t: 1
        property int shown: -2
        function set() {
            if (pw.cur === shown && !pw.note) return;
            old.s = main.s; old.marks = main.marks; old.y = main.y;
            shown = pw.cur;
            main.s = pw.note || pw.lineAt(pw.cur);
            main.marks = pw.cur >= 0 ? pw.root.lineMarks(pw.cur) : [];
            if (pw.live) turn.restart();
        }
        Connections { target: pw; function onCurChanged() { now.set(); } function onNoteChanged() { now.shown = -2; now.set(); } function onLsChanged() {
            // пришло только точное время слов, текст тот же — строку заново не показываем
            if (now.shown === pw.cur && pw.cur >= 0 && main.s === pw.lineAt(pw.cur)) { main.marks = pw.root.lineMarks(pw.cur); return; }
            now.shown = -2; now.set();
        } }
        Component.onCompleted: set()
        NumberAnimation { id: turn; target: now; property: "t"; from: 0; to: 1; duration: Fx.ms(320); easing.type: Easing.OutCubic }
        readonly property int slide: Math.round((1 - t) * pw.k(22))

        readonly property int lh: pw.k(32)
        readonly property int prevH: pw.timed && pw.cur > 0 ? lh : 0
        readonly property string tr: pw.root && pw.root.lyricsTrState === "ok" && pw.cur >= 0 ? pw.root.lyricsTr[pw.cur] || "" : ""
        readonly property int mainH: pw.pause ? pw.k(54) : main.height + (tr ? trT.height + pw.k(4) : 0)
        readonly property int room: height - pw.k(16) - pw.footH
        readonly property int nexts: pw.timed ? Math.max(0, Math.min(4, Math.floor((room - prevH - mainH - pw.k(8)) / lh))) : 0
        readonly property int y0: pw.k(16) + Math.round((room - prevH - mainH - pw.k(8) - nexts * lh) / 2)

        PicText {
            visible: now.prevH > 0
            y: now.y0 + now.slide; width: parent.width; elide: Text.ElideRight
            text: pw.lineAt(pw.cur - 1) || "..."; font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg; opacity: 0.45 * now.t
        }
        Big { id: old; opacity: Math.max(0, 1 - now.t * 2.5); visible: opacity > 0 && !pw.note; transform: Translate { y: -now.t * pw.k(30) } }
        Big { id: main; y: now.y0 + now.prevH + pw.k(4) + now.slide; opacity: now.t; visible: !pw.pause || !!pw.note; sing: !pw.note }
        Mono { id: trT; visible: now.tr !== "" && !pw.pause; y: main.y + main.height + pw.k(2); width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: now.tr; opacity: 0.7 * now.t }
        // проигрыш: три квадрата заполняются до следующей строки
        Row {
            visible: pw.pause && !pw.note
            y: now.y0 + now.prevH + pw.k(20); spacing: pw.k(12)
            readonly property real t0: pw.cur >= 0 && pw.ls[pw.cur] ? pw.ls[pw.cur].t : 0
            readonly property real t1: pw.ls[pw.cur + 1] ? pw.ls[pw.cur + 1].t : pw.len
            readonly property real f: Math.max(0, Math.min(1, (pw.at - t0) / Math.max(0.1, t1 - t0)))
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: pw.k(20); height: width; color: "transparent"; border.width: 2; border.color: pw.fg
                    Rectangle { width: parent.width; height: Math.round(parent.height * Math.max(0, Math.min(1, parent.parent.f * 3 - parent.index))); y: parent.height - height; color: pw.fg }
                }
            }
        }
        Repeater {
            model: now.nexts
            PicText {
                required property int index
                y: now.y0 + now.prevH + now.mainH + pw.k(8) + index * now.lh + now.slide; width: parent.width; elide: Text.ElideRight
                text: pw.cur + 1 + index < pw.ls.length ? pw.lineAt(pw.cur + 1 + index) || "..." : ""
                font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg; opacity: Math.max(0.15, 0.65 - 0.18 * index) * now.t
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
            x: trTag.width + pw.k(14); y: Math.round(parent.height / 2 - mid); width: info.x - pw.k(14) - x
            pos: pw.slow; len: pw.len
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
