// Звук в окне бара: волна во всю ширину и есть ползунок громкости (качается под музыку), справа выбор устройства,
// ниже микрофон с живым уровнем и приложения. ПКМ по любому ползунку, щелчок по значку — mute.
import QtQuick
import Quickshell.Services.Pipewire
import "../common"

Item {
    id: w
    property var root: null
    property var menu: null
    property bool live: false
    readonly property int fs: root ? root.menuFontSize : 14
    readonly property int fsS: Math.max(10, fs - 2)
    readonly property real u: fs / 14
    function k(v) { return Math.round(v * u); }
    readonly property int m: k(20)
    readonly property color fg: root ? root.fgColor : "white"
    readonly property string mono: root ? root.fontName : ""
    implicitWidth: 2 * k(170)
    implicitHeight: apps.y + apps.height + k(14)

    readonly property var sink: root ? root.sink : null
    readonly property var source: root ? root.source : null
    readonly property bool muted: root ? root.muted : false
    readonly property real vol: sink && sink.audio ? sink.audio.volume : 0
    // имя устройства без хвоста про формат («Analog Stereo»), если от этого имена не становятся одинаковыми
    function short(n, all) {
        const cut = q => root.nodeName(q).replace(/ (Analog|Digital) (Stereo|Mono|Surround).*$| Mono$/i, "");
        const s = cut(n);
        return all.filter(q => cut(q) === s).length > 1 ? root.nodeName(n) : s;
    }
    component Icon: PicText {
        id: ic
        property real cx: 0
        property real cy: 0
        property bool off: false
        signal hit()
        x: Math.round(cx - implicitWidth / 2); y: Math.round(cy - implicitHeight / 2)
        font.family: w.root ? w.root.iconFont : ""; font.pixelSize: w.k(17); color: w.fg
        opacity: 1 - 0.55 * cut
        // выключено — перечёркнут: черта проезжает из левого верхнего угла, включили — уезжает обратно
        property real cut: off ? 1 : 0
        Behavior on cut { enabled: w.live; NumberAnimation { duration: Fx.ms(260); easing.type: Easing.InOutQuad } }
        Item { visible: ic.cut > 0; anchors.centerIn: parent; width: ic.implicitHeight * 0.85; height: 2; rotation: 45; Rectangle { width: parent.width * ic.cut; height: 2; color: ic.color } }
        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: ic.hit() }
    }

    // число громкости; «mute» и возврат — мягкой сменой, само число при кручении — сразу
    component MuteNum: PicText {
        id: mn
        property bool off: false
        property int num: 0
        property bool shown: off             // что написано сейчас
        property real t: 1
        anchors.right: parent.right; y: w.k(1)
        text: shown ? "mute" : num
        opacity: t
        onOffChanged: if (w.live) swap.restart(); else { swap.stop(); shown = off; t = 1; }
        Component.onCompleted: shown = off
        SequentialAnimation {
            id: swap
            NumberAnimation { target: mn; property: "t"; to: 0; duration: Fx.ms(100) }
            ScriptAction { script: mn.shown = mn.off }
            NumberAnimation { target: mn; property: "t"; to: 1; duration: Fx.ms(200) }
        }
    }

    // ---- громкость ----
    RollText {
        id: big
        x: w.m - 2; cap: w.k(20)
        text: w.root ? w.root.volume : ""
        font.family: Settings.serif; font.pixelSize: 32 * Math.max(2, Math.round((text.length > 2 ? 5 : 6) * w.u))
        color: w.fg
        opacity: w.muted ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: 150 } }
        MouseArea { width: parent.implicitWidth; y: big.cap - big.y; height: big.capH; cursorShape: Qt.PointingHandCursor; onClicked: w.root.toggleMute(w.sink) }
    }
    PicText {
        opacity: w.muted ? 1 : 0
        Behavior on opacity { enabled: w.live; NumberAnimation { duration: Fx.ms(200) } }
        x: big.x + big.implicitWidth + w.k(4); y: big.cap + big.capH - implicitHeight + 2
        text: "mute"; font.family: w.mono; font.pixelSize: w.fs; color: w.fg
    }
    // устройства вывода: активное — на плашке
    Column {
        id: outs
        anchors.right: parent.right; anchors.rightMargin: w.m - w.k(8)
        y: w.k(17)
        spacing: 2
        readonly property real maxW: w.width - big.x - Math.max(big.implicitWidth, w.k(100)) - w.m - w.k(24)
        Repeater {
            model: w.root ? w.root.sinks : []
            Item {
                id: o
                required property var modelData
                readonly property bool on: modelData === w.sink
                anchors.right: parent.right
                width: oT.width + w.k(16); height: w.k(22)
                Rectangle { anchors.right: parent.right; width: o.on ? parent.width : 0; height: parent.height; color: w.fg; Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } }
                PicText {
                    id: oT
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, outs.maxW); elide: Text.ElideRight
                    text: w.short(o.modelData, w.root.sinks)
                    font.family: w.mono; font.pixelSize: w.fs
                    color: o.on ? "#000000" : w.fg
                    opacity: o.on || oM.containsMouse ? 1 : 0.6
                }
                MouseArea { id: oM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSink = o.modelData }
            }
        }
    }
    // ---- уровни музыки: те же числа, что у визуализатора бара, по одному на столбик волны ----
    component Wave: ShaderEffect {
        id: wv
        property var lv: []                  // уровни 0..1, по одному на столбик
        readonly property real pitch: Math.max(4, 2 * Math.ceil(width / 2 / 96))   // real: целое ShaderEffect пишет в float как есть
        readonly property int cols: Math.min(96, Math.floor(width / pitch))
        property real dim: 0.55
        property bool mute: false            // выключили — сплошное стекает к началу, остаются точки; включили — набегает обратно
        property real full: mute ? 0 : 1
        Behavior on full { enabled: w.live; NumberAnimation { duration: Fx.ms(340); easing.type: Easing.InOutCubic } }
        property real at: 0
        readonly property real pos: at * full
        readonly property real off: full > 0 ? 0 : 1
        function mat(o) {                    // столбец матрицы — четыре соседних числа (см. soundbars.frag)
            const a = lv, v = i => a[o + i] || 0;
            return Qt.matrix4x4(v(0), v(4), v(8), v(12), v(1), v(5), v(9), v(13), v(2), v(6), v(10), v(14), v(3), v(7), v(11), v(15));
        }
        readonly property matrix4x4 l0: mat(0)
        readonly property matrix4x4 l1: mat(16)
        readonly property matrix4x4 l2: mat(32)
        readonly property matrix4x4 l3: mat(48)
        readonly property matrix4x4 l4: mat(64)
        readonly property matrix4x4 l5: mat(80)
        readonly property size size: Qt.size(width, height)
        readonly property color ink: w.fg
        fragmentShader: Qt.resolvedUrl("soundbars.frag.qsb")
    }
    Item {
        id: wave
        y: Math.max(big.cap + big.capH + w.k(8), outs.y + outs.height + w.k(6))
        width: w.width; height: w.k(104)
        Wave {
            id: outWave
            y: w.k(4); width: parent.width; height: 4 * Math.floor((parent.height - w.k(8)) / 4)
            at: grip.at
            mute: w.muted
            // столбиков больше, чем полос у cava: между соседними — плавно
            lv: {
                const c = w.live && w.root ? w.root.cava : [], n = c.length, out = [];
                for (let i = 0; i < cols; i++) {
                    if (!n) { out.push(0); continue; }
                    const t = Math.max(0, Math.min(n - 1, (i + 0.5) * n / cols - 0.5)), a = Math.floor(t), b = Math.min(n - 1, a + 1), f = t - a;
                    out.push((c[a] + (c[b] - c[a]) * f * f * (3 - 2 * f)) / 100);
                }
                return out;
            }
        }
        Item {
            id: grip
            property real at: Math.max(0, Math.min(1, w.vol))
            Behavior on at { enabled: !wm.pressed; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            x: Math.max(4, Math.min(parent.width - 6, 4 * Math.round((parent.width * at - 1) / 4) + 1))
            opacity: w.muted ? 0.5 : 1
            Behavior on opacity { NumberAnimation { duration: Fx.ms(200) } }
            Rectangle { width: 2; height: wave.height; color: w.fg }
            Rectangle { x: -3; width: 8; height: 6; color: w.fg }
            Rectangle { x: -3; y: wave.height - 6; width: 8; height: 6; color: w.fg }
        }
        MouseArea {
            id: wm
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            function put(x) { w.root.setVol(w.sink, Math.max(0, Math.min(1, x / width))); }
            onPressed: e => e.button === Qt.RightButton ? w.root.toggleMute(w.sink) : put(e.x)
            onPositionChanged: e => { if (pressedButtons & Qt.LeftButton) put(e.x); }
            onWheel: e => w.root.setVol(w.sink, w.vol + (e.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }

    // ---- микрофон ----
    property bool srcOpen: false
    onLiveChanged: if (!live) srcOpen = false
    // Голос бежит от значка вправо, столбик — 33 мс. Шкала подстраивается: самое тихое за последнее время (шум комнаты) —
    // ровная линия, самое громкое — полная высота, иначе у тихого микрофона волны не видно
    property var mic: []
    property real micLo: 0                   // дБ: шум; 0 — ещё не знаем, берём с первого замера
    property real micHi: -25                 // дБ: громкий голос
    PwNodePeakMonitor { id: micMon; node: w.source; enabled: w.live && !!w.source && !micBox.off }
    Timer {
        interval: 33; repeat: true; running: w.live && !!w.source
        onTriggered: {
            // peak у Quickshell — кубический корень из амплитуды, поэтому 60, а не 20
            const p = micBox.off ? 0 : micMon.peak || 0, db = 60 * Math.log10(Math.max(p, 0.01));
            let v = 0;
            if (p > 0) {
                w.micLo = w.micLo === 0 ? db : db < w.micLo ? w.micLo + (db - w.micLo) * 0.3 : Math.min(-30, w.micLo + 0.04);
                w.micHi = Math.max(db, w.micHi - 0.05, w.micLo + 34);
                v = Math.max(0, Math.min(1, (db - w.micLo - 12) / (w.micHi - w.micLo - 12)));   // 12 дБ — сам шум дышит
            }
            w.mic = [Math.max(v, (w.mic[0] || 0) * 0.7)].concat(w.mic.slice(0, micWave.cols - 1));
        }
    }
    Item {
        id: micBox
        visible: !!w.source
        x: w.m; y: wave.y + wave.height + w.k(12)
        width: w.width - 2 * w.m; height: visible ? w.k(58) : 0
        readonly property real v: w.source && w.source.audio ? w.source.audio.volume : 0
        readonly property bool off: w.root ? w.root.micMuted : false
        Icon { cx: w.k(8); cy: w.k(9); text: String.fromCodePoint(0xF036C); off: micBox.off; onHit: w.root.toggleMute(w.source) }
        PicText {
            id: micName
            readonly property bool many: !!w.root && w.root.sources.length > 1
            x: w.k(26); y: w.k(1)
            width: Math.min(implicitWidth, parent.width - x - w.k(52)); elide: Text.ElideRight
            text: w.source ? w.short(w.source, w.root.sources) : ""
            font.family: w.mono; font.pixelSize: w.fs; color: w.fg
        }
        PicText {
            visible: micName.many
            x: micName.x + micName.width + w.k(7); y: micName.y
            text: w.srcOpen ? "-" : "+"; font.family: w.mono; font.pixelSize: w.fs; color: w.fg; opacity: 0.6
        }
        MouseArea { x: micName.x; width: micName.width + w.k(22); height: w.k(20); enabled: micName.many; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: w.srcOpen = !w.srcOpen }
        MuteNum { off: micBox.off; num: Math.round(micBox.v * 100); font.family: w.mono; font.pixelSize: w.fs; color: w.fg }
        Wave {
            id: micWave
            y: w.k(22); width: parent.width; height: 4 * Math.round(w.k(32) / 4)
            lv: w.mic
            at: Math.max(0, Math.min(1, micBox.v))
            dim: 0.5
            mute: micBox.off
        }
        MouseArea {
            y: w.k(21); width: parent.width; height: w.k(36)
            cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton
            function put(x) { w.root.setVol(w.source, Math.max(0, Math.min(1, x / width))); }
            onPressed: e => e.button === Qt.RightButton ? w.root.toggleMute(w.source) : put(e.x)
            onPositionChanged: e => { if (pressedButtons & Qt.LeftButton) put(e.x); }
            onWheel: e => w.root.setVol(w.source, micBox.v + (e.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }
    // другие микрофоны
    Column {
        id: srcs
        x: w.m; y: micBox.y + micBox.height + (h > 0 ? w.k(4) : 0)
        width: w.width - 2 * w.m
        clip: true
        readonly property bool open: w.srcOpen && !!w.root
        property real h: open ? w.root.sources.length * w.k(22) : 0
        Behavior on h { NumberAnimation { duration: Fx.ms(180); easing.type: Easing.OutCubic } }
        height: h
        Repeater {
            model: w.root ? w.root.sources : []
            Item {
                id: si
                required property var modelData
                readonly property bool on: modelData === w.source
                width: srcs.width; height: w.k(22)
                Rectangle { x: w.k(3); y: w.k(5); width: w.k(10); height: w.k(10); color: "transparent"; border.width: 1; border.color: w.fg; opacity: si.on || siM.containsMouse ? 1 : 0.5
                            Rectangle { visible: si.on; anchors.centerIn: parent; width: parent.width - 6; height: width; color: w.fg } }
                PicText { x: w.k(26); y: w.k(2); width: Math.min(implicitWidth, parent.width - x); elide: Text.ElideRight; text: w.short(si.modelData, w.root.sources)
                          font.family: w.mono; font.pixelSize: w.fs; color: w.fg; opacity: si.on || siM.containsMouse ? 1 : 0.6 }
                MouseArea { id: siM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSource = si.modelData }
            }
        }
    }

    // ---- приложения: несколько потоков одного — одной строкой ----
    readonly property var groups: {
        const g = {};
        if (root) for (const n of root.streams) { const q = root.streamName(n); (g[q] = g[q] || []).push(n); }
        return Object.keys(g).sort((a, b) => a.localeCompare(b)).map(q => ({ name: q, nodes: g[q] }));
    }
    function glyphOf(g) {
        const pr = g.nodes[0].properties || {}, c = [g.name, pr["application.process.binary"] || "", pr["application.id"] || "", g.name.split(" ")[0]].map(s => s.toLowerCase().split(".").pop());
        const hit = c.find(s => root.appGlyphs[s] !== undefined);
        return root.appGlyph(hit || c[1] || c[0]);
    }
    Rectangle { id: line; x: w.m; width: w.width - 2 * w.m; y: srcs.y + srcs.height + w.k(8); height: 2; color: w.fg; opacity: 0.28 }
    Column {
        id: apps
        x: w.m; y: line.y + w.k(14); width: w.width - 2 * w.m
        PicText { visible: !w.groups.length; text: "nothing is playing"; font.family: w.mono; font.pixelSize: w.fs; color: w.fg; opacity: 0.6; bottomPadding: w.k(4) }
        Repeater {
            model: w.groups.length
            Item {
                id: a
                required property int index
                readonly property var g: w.groups[index] || { name: "", nodes: [] }
                readonly property var n0: g.nodes[0] || null
                readonly property bool off: g.nodes.length > 0 && g.nodes.every(n => n.audio && n.audio.muted)
                readonly property string media: { const t = g.nodes.map(n => w.root.streamMedia(n)).find(t => t && !/^(playback|recordstream|audio ?stream)$/i.test(t)); return t && t !== g.name ? t : ""; }
                readonly property real v: n0 && n0.audio ? n0.audio.volume : 0
                function mute() { const q = !off; for (const n of g.nodes) if (n.audio) n.audio.muted = q; }
                width: apps.width; height: w.k(38)
                Icon { cx: w.k(8); cy: w.k(9); text: a.n0 ? w.glyphOf(a.g) : ""; off: a.off; onHit: a.mute() }
                PicText { id: aT; x: w.k(26); y: w.k(1); width: Math.min(implicitWidth, parent.width - x - w.k(40)); elide: Text.ElideRight; text: a.g.name; font.family: w.mono; font.pixelSize: w.fs; color: w.fg }
                PicText { x: aT.x + aT.width + w.k(10); y: w.k(1); width: Math.max(0, parent.width - x - w.k(40)); visible: width > w.k(30); elide: Text.ElideRight; text: a.media; font.family: w.mono; font.pixelSize: w.fs; color: w.fg; opacity: 0.5 }
                MuteNum { off: a.off; num: Math.round(a.v * 100); font.family: w.mono; font.pixelSize: w.fs; color: w.fg }
                PicSlider { y: w.k(18); width: parent.width; col: w.fg; value: a.v; off: a.off; onMoved: v => { for (const n of a.g.nodes) w.root.setVol(n, v); } onAlt: a.mute() }
            }
        }
    }
}
