import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../common"

// Активное окно в баре: иконка и заголовок. Длинный заголовок бегает туда-обратно, иконка стоит на месте.
// Смена окна — анимация style (Settings > Look > bar > window title):
//   curtain — плашка проезжает слева направо и оставляет за собой новый заголовок
//   roll    — старый уезжает вверх, новый выезжает снизу
//   typing  — старый стирается до общего начала, новый допечатывается с курсором
//   flip    — буквы перещёлкиваются волной, как табло
//   decode  — новый расшифровывается из ASCII-шума, иконка выпрыгивает
//   none    — сразу
// Окна листают быстро — анимация не сбрасывается: каждая смена кладёт новый слой, прошлые доигрывают под ним.
Item {
    id: wt
    property color fg: "#e6e6e6"
    property string fontName: ""
    property int fontSize: 12
    property real screenW: 2560
    property string style: "curtain"
    readonly property int maxW: 300
    readonly property int iconSize: 16
    readonly property int iconGap: 5

    // ---- что показывать ----
    readonly property var win: ToplevelManager.activeToplevel
    readonly property string appId: win ? (win.appId || "") : ""
    // обращение к applications.values нужно, чтобы поиск повторился, когда список .desktop догрузится
    readonly property var entry: appId && DesktopEntries.applications.values.length >= 0
                                 ? DesktopEntries.heuristicLookup(appId) : null
    readonly property string liveIcon: {
        const n = entry && entry.icon ? entry.icon : appId.toLowerCase();
        return n ? Quickshell.iconPath(n, true) : "";
    }
    // "(137) Видео - YouTube - Zen Browser" -> "Видео - YouTube"
    readonly property string liveTitle: {
        const t = (win ? win.title || "" : "").replace(/^\(\d+\)\s*/, "");
        const m = t.match(/^(.+?)\s+[-—–|]\s+([^-—–|]+)$/);
        if (m && entry && entry.name) {
            const tail = m[2].trim().toLowerCase(), an = entry.name.toLowerCase();
            if (an.indexOf(tail) >= 0 || tail.indexOf(an) >= 0 || tail.indexOf(an.split(" ")[0]) >= 0) return m[1];
        }
        return t;
    }

    // ---- смена окна ----
    // при смене активным на миг становится "ничего", а заголовок, иконка и само окно меняются по отдельности —
    // собираем всё в одно событие
    property bool switched: false
    property var shownWin: null
    onWinChanged: { switched = true; settle.restart(); }
    onLiveTitleChanged: if (!settle.running) settle.start()
    onLiveIconChanged: if (!settle.running) settle.start()
    Component.onCompleted: settle.start()
    Timer {
        id: settle
        interval: 12
        onTriggered: {
            const other = wt.switched && !(wt.win && wt.win === wt.shownWin);
            wt.switched = false;
            wt.shownWin = wt.win;
            if (other) wt.show(wt.liveTitle, wt.liveIcon);
            else wt.replace(wt.liveTitle, wt.liveIcon);      // у того же окна сменился заголовок
        }
    }

    // ---- слои: последний — текущее окно, под ним доигрывают прошлые ----
    ListModel { id: layers }
    property Item topLayer: null
    property int rev: 0            // слои добавились / убрались
    property int seq: 0
    readonly property bool run: (topLayer !== null && topLayer.p < 1) || posAnim.running
    readonly property int dur: Fx.ms({ curtain: 480, roll: 320, typing: 560, flip: 560, decode: 550 }[style] || 400)

    function ease(t) { t = Math.max(0, Math.min(1, t)); return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2; }
    function widthOf(title, icon) {
        meter.text = title;
        return (icon ? iconSize + iconGap : 0) + (title ? Math.min(Math.ceil(meter.implicitWidth), maxW) : 0);
    }
    function dropBelow(n) { while (layers.count > 1 && layers.get(0).n < n) layers.remove(0); }
    function add(o) { seq++; layers.append(Object.assign({ n: seq, title: "", icon: "", was: "", wasIcon: "", w: 0, p0: 0 }, o)); }

    function replace(title, icon) {
        if (!topLayer) { add({ title: title, icon: icon, p0: 1 }); pos = seq; return; }
        const i = layers.count - 1;
        layers.setProperty(i, "title", title);
        layers.setProperty(i, "icon", icon);
        if (run) { const w = widthOf(title, icon); layers.setProperty(i, "w", Math.max(layers.get(i).w, w)); fit(w); }
    }
    function show(title, icon) {
        const t = topLayer;
        if (!t || style === "none" || (!t.title && !t.icon && !title && !icon)) { replace(title, icon); return; }
        const w = widthOf(title, icon), bw = implicitWidth;
        // верхний слой ещё не показался (его шторка только закрывает старое) — просто меняем, что под ней будет
        if ((style === "curtain" && t.p < 0.3) || (style === "roll" && seq - pos > 0.95)) { replace(title, icon); return; }
        boxW = bw;
        if (style === "curtain" || style === "roll") add({ title: title, icon: icon, w: Math.max(bw, w) });
        else {   // печать, табло, шум: начинаем с того, что сейчас видно
            add({ title: title, icon: icon, was: t.seen(), wasIcon: t.iconNow,
                  p0: style === "decode" && t.p < 1 ? Math.min(t.p, 0.25) : 0 });
            dropBelow(seq);
        }
        if (style === "roll") { posAnim.stop(); posAnim.to = seq; posAnim.start(); } else pos = seq;
        fit(w);
    }
    // выбрали другую анимацию в настройках — показать её
    onStyleChanged: if (topLayer && (topLayer.title || topLayer.icon)) {
        posAnim.stop(); dropBelow(seq); pos = seq;
        show(topLayer.title, topLayer.icon);
    }

    // барабан: какой слой сейчас напротив окошка (дробное — между двумя)
    property real pos: 0
    NumberAnimation { id: posAnim; target: wt; property: "pos"; duration: wt.dur; easing.type: Easing.OutCubic
        onFinished: wt.dropBelow(wt.seq) }

    // место в баре: под длинный заголовок раздвигается сразу, под короткий сжимается в конце
    property real boxW: 0
    implicitWidth: Math.round(run || wAnim.running ? boxW : topLayer ? topLayer.fullW : 0)
    clip: true
    function fit(w) {
        wAnim.stop();
        wPause.duration = w < boxW ? dur * 0.6 : 0;
        wMove.to = w;
        wAnim.start();
    }
    SequentialAnimation {
        id: wAnim
        PauseAnimation { id: wPause }
        NumberAnimation { id: wMove; target: wt; property: "boxW"; duration: wt.dur * 0.4; easing.type: Easing.OutCubic }
    }

    readonly property string flipChars: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#%&*+=/"
    TextMetrics { id: chW; font.family: wt.fontName; font.pixelSize: wt.fontSize; font.bold: true; text: "0" }
    readonly property real cw: Math.max(1, chW.advanceWidth)
    TitleText { id: meter; visible: false }

    component TitleText: Text {
        color: wt.fg
        font.family: wt.fontName
        font.pixelSize: wt.fontSize
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering   // без этого Qt размывает пиксельный шрифт
        textFormat: Text.PlainText
    }

    Repeater {
        id: rep
        model: layers
        onItemAdded: { wt.topLayer = rep.itemAt(layers.count - 1); wt.rev++; }
        onItemRemoved: wt.rev++
        Item {
            id: ly
            required property int index
            required property int n
            required property string title
            required property string icon
            required property string was       // что было видно до смены (печать, табло)
            required property string wasIcon
            required property real w           // путь шторки
            required property real p0
            property real p: p0
            property real shift: 0
            readonly property bool isTop: wt.topLayer === ly
            readonly property real iconW: iconNow !== "" ? wt.iconSize + wt.iconGap : 0
            readonly property real over: Math.max(0, full.implicitWidth - wt.maxW)
            readonly property real fullW: (icon !== "" ? wt.iconSize + wt.iconGap : 0) + (title ? Math.min(Math.ceil(full.implicitWidth), wt.maxW) : 0)
            TitleText { id: full; visible: false; text: ly.title }
            onTitleChanged: shift = 0
            onOverChanged: if (marquee.running) marquee.restart()

            NumberAnimation {
                target: ly; property: "p"; to: 1; running: ly.p0 < 1
                duration: wt.dur * (1 - ly.p0)
                onFinished: if (wt.style !== "roll") wt.dropBelow(ly.n)
            }

            // ---- шторка: передний край уходит вперёд, задний догоняет ----
            readonly property bool curtain: wt.style === "curtain"
            property real way: w
            Behavior on way { NumberAnimation { duration: 120 } }
            readonly property real lead: curtain && p < 1 ? Math.round(way * wt.ease(p / 0.7)) : 0
            readonly property real tail: curtain && p < 1 ? Math.round(way * wt.ease((p - 0.3) / 0.7)) : 4000
            // докуда слой уже закрыт более новыми
            readonly property real cover: {
                let c = 0;
                if (curtain && wt.rev >= 0)
                    for (let i = index + 1; i < layers.count; i++) { const it = rep.itemAt(i); if (it) c = Math.max(c, it.p < 1 ? it.lead : 4000); }
                return c;
            }
            x: cover
            y: wt.style === "roll" ? Math.round((n - wt.pos) * wt.height) : 0
            width: Math.max(0, 4000 - cover)
            height: wt.height
            clip: cover > 0

            // ---- печать и табло ----
            readonly property int common: {
                let i = 0;
                while (i < was.length && i < title.length && was[i] === title[i]) i++;
                return i;
            }
            // доля времени на стирание: стирать мало — быстрее к делу
            readonly property real eraseEnd: 0.35 * Math.min(1, (was.length - common) / 10)
            readonly property string iconNow: p < 1 && ((wt.style === "typing" && p < eraseEnd) || (wt.style === "flip" && p < 0.2)) ? wasIcon : icon
            readonly property int visN: Math.ceil(wt.maxW / wt.cw)      // сколько букв помещается
            readonly property string drawn: {
                if (p >= 1) return title;
                if (wt.style === "typing") {
                    if (p < eraseEnd) return was.slice(0, Math.round(common + (was.length - common) * (1 - p / eraseEnd)));
                    const vis = Math.min(title.length, visN), c = Math.min(common, vis);
                    return title.slice(0, Math.round(c + (vis - c) * (p - eraseEnd) / (1 - eraseEnd)));
                }
                if (wt.style === "flip") return flipped(was, title);
                if (wt.style === "decode") return Fx.scramble(title, p, "barTitle");
                return title;
            }
            function flipped(a, b) {
                const len = Math.min(Math.max(a.length, b.length), visN), step = Math.floor(p * 18), ch = wt.flipChars;
                let o = "";
                for (let j = 0; j < len; j++) {
                    const c0 = a[j] || " ", c1 = b[j] || " ";
                    const t = (p - 0.6 * j / Math.max(1, len)) / 0.4;      // у каждой буквы своё время, волной слева направо
                    o += c0 === c1 || t >= 1 ? c1 : t <= 0 ? c0 : ch[(j * 31 + step * 17) % ch.length];
                }
                return o;
            }
            function seen() { const k = Math.round(shift / wt.cw); return drawn.slice(k, k + visN); }

            Item {
                x: -ly.cover
                width: ly.tail
                height: parent.height
                clip: ly.curtain && ly.p < 1
                IconImage {
                    id: ic
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: wt.iconSize
                    source: ly.iconNow
                    visible: ly.iconNow !== ""
                    readonly property bool pop: ly.p < 1 && wt.style === "decode"
                    scale: pop ? 0.3 + 0.7 * (1 - Math.pow(1 - Math.min(1, ly.p / 0.55), 3)) : 1
                    opacity: pop ? Math.min(1, ly.p / 0.36) : 1
                    // в светлой теме иконка остаётся в родных цветах
                    layer.enabled: Theme.fxActive
                    layer.effect: ThemeKeep { src: ic; screenW: wt.screenW }
                }
                Item {
                    x: ly.iconW
                    width: wt.maxW
                    height: parent.height
                    clip: true
                    TitleText {
                        id: tx
                        x: -Math.round(ly.shift)
                        anchors.verticalCenter: parent.verticalCenter
                        text: ly.drawn
                        opacity: ly.p < 1 && wt.style === "decode" ? 0.4 + 0.6 * ly.p : 1
                    }
                    Rectangle {   // курсор печати
                        visible: ly.p < 1 && wt.style === "typing"
                        x: tx.text ? tx.implicitWidth : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(wt.cw); height: wt.fontSize
                        color: wt.fg
                    }
                }
            }
            Rectangle {   // сама шторка — как заливка активного воркспейса
                visible: ly.curtain && ly.p < 1 && width > 0
                x: ly.tail - ly.cover
                width: ly.lead - ly.tail
                height: parent.height
                color: wt.fg
            }
            SequentialAnimation {
                id: marquee
                running: ly.over > 0 && ly.isTop && !wt.run
                loops: Animation.Infinite
                PropertyAction { target: ly; property: "shift"; value: 0 }
                PauseAnimation { duration: 2000 }
                NumberAnimation { target: ly; property: "shift"; to: ly.over; duration: ly.over * 28; easing.type: Easing.InOutSine }
                PauseAnimation { duration: 1500 }
                NumberAnimation { target: ly; property: "shift"; to: 0; duration: ly.over * 14; easing.type: Easing.InOutSine }
            }
        }
    }
}
