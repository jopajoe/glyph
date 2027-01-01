// Система в окне бара (bar/PicMenu.qml): объёмный логотип дистрибутива (logo3d.frag, distros.js), нагрузка с историей, питание.
// Логотип поворачивается за мышью, щелчок крутит его. Процессор, память и видеокарта открывают свои меню.
// Выход, перезагрузка и выключение — со второго щелчка. Вторая страница — таймеры сна.
import QtQuick
import Quickshell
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
    readonly property int heroH: 2 * k(88)
    readonly property int bodyH: k(204)
    readonly property color fg: root ? root.fgColor : "white"
    readonly property color paper: Theme.light ? "#ffffff" : "#000000"
    readonly property string mono: root ? root.fontName : ""
    readonly property var distro: root && root.distro ? root.distro : ({ glyph: "", name: "Linux" })
    implicitWidth: 2 * k(170)
    implicitHeight: heroH + bodyH
    onRootChanged: if (root) root.fetchPkgs()
    onLiveChanged: if (!live) page = ""

    // ---- логотип ----
    DistroLogo { id: logo; glyph: hero.glyph; iconFont: w.root ? w.root.iconFont : "" }
    ShaderEffect {
        id: hero
        width: w.width; height: w.heroH
        blending: true
        property string glyph: w.distro.glyph
        property var src: logo
        property real time: 0
        readonly property size size: Qt.size(width, height)
        readonly property color ink: w.fg
        readonly property vector3d at: Qt.vector3d(122, 46, 37)
        property real gain: 1
        readonly property real neg: Theme.light ? 1 : 0
        readonly property vector4d hole0: Qt.vector4d(0, 0, w.m + w.k(146), height)
        // поворот: к мыши или сам покачивается; spin — оборот при открытии и по щелчку
        property real rx: -0.42
        property real ry: 0.1
        property real spin: 0
        readonly property vector2d rot: Qt.vector2d(rx + spin, ry)
        fragmentShader: Qt.resolvedUrl("logo3d.frag.qsb")
        readonly property bool moves: Settings.fx("weatherMenu") !== false
        function step() {
            if (moves) time += 0.05;
            const px = (122 - 170) * 2 + width, tx = ma.containsMouse ? Math.max(-0.9, Math.min(0.9, (ma.mouseX - px) / 150)) : moves ? -0.5 * Math.cos(time * 0.55) : -0.42;
            const ty = ma.containsMouse ? Math.max(-0.5, Math.min(0.5, (at.y * 2 - ma.mouseY) / 170)) : 0.1;
            rx += (tx - rx) * 0.16; ry += (ty - ry) * 0.16;
        }
        Timer { interval: 50; repeat: true; running: w.live && (hero.moves || ma.containsMouse); onTriggered: hero.step() }
        NumberAnimation { id: turn; target: hero; property: "spin"; to: 0; duration: Fx.ms(900); easing.type: Easing.OutCubic }
        function whirl(a) { turn.stop(); spin = a; turn.start(); }
        Connections { target: w; function onLiveChanged() { if (w.live && hero.moves) hero.whirl(-2.6); } }
    }
    MouseArea { id: ma; width: w.width; height: w.heroH; hoverEnabled: true; onClicked: hero.whirl(-2 * Math.PI) }
    PicText {
        id: name
        TextMetrics { id: nameM; font.family: Settings.serif; font.pixelSize: 32 * Math.max(1, Math.round(2 * w.u)); text: w.distro.name }
        readonly property bool fits: nameM.advanceWidth <= w.k(146)     // длинное имя — шрифтом помельче
        x: w.m; cap: fits ? w.k(22) : w.k(30)
        text: w.distro.name
        font.family: Settings.serif; font.pixelSize: fits ? nameM.font.pixelSize : 32 * Math.max(1, Math.round(w.u))
        color: w.fg
    }
    PicText {
        x: w.m; cap: w.k(62)
        width: Math.min(implicitWidth, w.k(146)); elide: Text.ElideRight
        text: w.root ? w.root.userHost : ""
        font.family: w.mono; font.pixelSize: w.fs; color: w.fg
    }
    Repeater {
        model: [["up", w.root ? w.root.fmtUptime(w.root.uptimeSec) : ""],
                ["kernel", w.root ? String(w.root.kernel).replace(/^(\d+(\.\d+)*).*/, "$1") : ""],
                ["packages", w.root && w.root.pkgCount > 0 ? w.root.pkgCount : ""]]
        Item {
            id: inf
            required property var modelData
            required property int index
            visible: String(modelData[1]) !== ""
            PicText { x: w.m; cap: w.k(88 + inf.index * 20); text: inf.modelData[0]; font.family: w.mono; font.pixelSize: w.fs; color: w.fg; opacity: 0.55 }
            PicText { x: w.m + w.k(66); cap: w.k(88 + inf.index * 20); text: inf.modelData[1]; font.family: w.mono; font.pixelSize: w.fs; color: w.fg }
        }
    }

    component Line: Rectangle { width: w.width; height: 2; color: w.fg; opacity: 0.28 }
    component Mono: PicText { font.family: w.mono; font.pixelSize: w.fs; color: w.fg }

    property string page: ""             // "" — нагрузка и питание, "sleep" — таймеры сна
    property real pageT: page === "sleep" ? 1 : 0
    Behavior on pageT { enabled: w.live; NumberAnimation { duration: Fx.ms(220); easing.type: Easing.InOutCubic } }

    // ---- нагрузка и питание ----
    Item {
        y: w.heroH; width: w.width; height: w.bodyH
        opacity: Math.max(0, 1 - w.pageT * 2); visible: opacity > 0
        x: -Math.round(w.k(24) * w.pageT)
        readonly property var loads: {
            const r = w.root; if (!r) return [];
            const t = r.cpuTemps || {}, c = t.Tctl ?? Object.values(t)[0], out = [];
            out.push({ kind: "cpu", label: "cpu", val: r.cpu, unit: "%", side: c ? Math.round(c) + "°" : "", hist: r.cpuHist });
            out.push({ kind: "ram", label: "memory", val: Number(r.ramUsedGb).toFixed(1), unit: "G", side: r.mem && r.mem.MemTotal ? "of " + Math.round(r.mem.MemTotal / 1048576) : "", hist: r.ramHist });
            if (r.gpuInfo && r.gpuInfo.util !== null) out.push({ kind: "gpu", label: "gpu", val: r.gpu, unit: "%", side: r.gpuInfo.temp ? Math.round(r.gpuInfo.temp) + "°" : "", hist: r.gpuHist });
            return out;
        }
        id: main
        Repeater {
            model: main.loads.length       // число, а не список: значения меняются каждые 2 с, плитки остаются
            Item {
                id: ld
                required property int index
                readonly property var q: main.loads[index] || ({ hist: [] })
                readonly property int gap: w.k(24)
                width: Math.floor((w.width - 2 * w.m - gap * (main.loads.length - 1)) / main.loads.length / 2) * 2; height: w.k(100)
                x: w.m + index * (width + gap)
                Mono { y: w.k(8); text: ld.q.label || ""; font.pixelSize: w.fsS; opacity: ldA.containsMouse ? 1 : 0.6 }
                Mono { y: w.k(8); x: parent.width - implicitWidth; text: ldA.containsMouse ? ">" : ld.q.side || ""; font.pixelSize: w.fsS; opacity: ldA.containsMouse ? 1 : 0.6 }
                RollText { id: ldV; cap: w.k(28); text: String(ld.q.val ?? ""); font.family: Settings.serif; font.pixelSize: 32 * Math.max(1, Math.round(2 * w.u)); color: w.fg }
                Mono { x: ldV.implicitWidth + w.k(4); y: ldV.y + ldV.baselineOffset - baselineOffset; text: ld.q.unit || ""; opacity: 0.7 }
                Canvas {
                    y: w.k(58); width: parent.width; height: 2 * w.k(16)
                    readonly property var hist: ld.q.hist || []
                    readonly property color fg: w.fg
                    onHistChanged: requestPaint()
                    onFgChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset(); c.fillStyle = fg;
                        const n = Math.floor(width / 2), R = Math.floor(height / 2), a = hist.slice(-n), x0 = n - a.length, b2 = (x, y) => 2 * Math.abs(x - y) + y;
                        c.globalAlpha = 0.28; c.fillRect(0, height - 2, x0 * 2, 2); c.globalAlpha = 1;
                        for (let i = 0; i < a.length; i++) {
                            const t = Math.round((1 - Math.max(0, Math.min(1, a[i]))) * (R - 1)), p = i ? Math.round((1 - Math.max(0, Math.min(1, a[i - 1]))) * (R - 1)) : t, X = x0 + i;
                            c.fillRect(X * 2, Math.min(t, p) * 2, 2, 2 * Math.max(1, Math.abs(t - p)));
                            for (let y = t + 1; y < R; y++) {
                                const th = (16 * b2(X & 1, y & 1) + 4 * b2((X >> 1) & 1, (y >> 1) & 1) + b2((X >> 2) & 1, (y >> 2) & 1) + 0.5) / 64;
                                if (0.72 * Math.pow(1 - y / R, 0.7) + 0.10 > th) c.fillRect(X * 2, y * 2, 2, 2);
                            }
                        }
                    }
                }
                MouseArea { id: ldA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (w.menu) w.menu.openNext(ld.q.kind) }
            }
        }
        Line { y: w.k(102) }
        property string armed: ""
        Timer { id: disarm; interval: 3000; onTriggered: main.armed = "" }
        Repeater {
            model: [["sleep", "moon", ["systemctl", "suspend"], false],
                    ["log out", "logout", ["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"], true],
                    ["restart", "restart", ["systemctl", "reboot"], true],
                    ["power off", "power", ["systemctl", "poweroff"], true]]
            Item {
                id: act
                required property var modelData
                required property int index
                readonly property bool armed: main.armed === modelData[0]
                readonly property bool on: actA.containsMouse || armed
                x: Math.round(index * w.width / 4); y: w.k(102) + 2
                width: Math.round((index + 1) * w.width / 4) - x; height: w.k(62)
                Rectangle { anchors.fill: parent; color: w.fg; opacity: act.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
                PixIcon { id: actI; name: act.modelData[1]; cell: 2 * Math.max(1, Math.round(w.u)); col: act.on ? w.paper : w.fg; x: Math.round((parent.width - width) / 2); y: w.k(8) }
                Mono {
                    x: Math.round((parent.width - implicitWidth) / 2); y: w.k(42)
                    text: act.armed ? "sure?" : act.modelData[0]; font.pixelSize: w.fsS
                    color: act.on ? w.paper : w.fg; opacity: act.on ? 1 : 0.65
                }
                MouseArea {
                    id: actA
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onEntered: actI.show()
                    onExited: if (act.armed) main.armed = ""
                    onClicked: {
                        if (act.modelData[3] && !act.armed) { main.armed = act.modelData[0]; disarm.restart(); actI.show(); return; }
                        main.armed = "";
                        if (w.menu) w.menu.hide();
                        Quickshell.execDetached(act.modelData[2]);
                    }
                }
            }
        }
        Line { y: w.k(102) + 2 + w.k(62) }
        Repeater {
            model: 2
            Item {
                id: lnk
                required property int index
                x: index * Math.round(w.width / 2); y: w.k(102) + 4 + w.k(62)
                width: Math.round(w.width / 2); height: w.bodyH - y
                Rectangle { anchors.fill: parent; color: w.fg; opacity: lnkA.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
                readonly property color col: lnkA.containsMouse ? w.paper : w.fg
                PixIcon { id: lnkI; name: lnk.index ? "clock" : "gear"; cell: Math.max(1, Math.round(w.u)); col: lnk.col; x: lnk.index ? w.k(4) : w.m; y: Math.round((parent.height - height) / 2) }
                Mono {
                    x: lnkI.x + lnkI.width + w.k(9); y: Math.round((parent.height - implicitHeight) / 2); color: lnk.col
                    text: !lnk.index ? "settings" : !w.root ? "" : w.root.caffeine ? "never sleeps" : w.root.suspendSec ? "sleep in " + w.root.sleepFmt(w.root.suspendSec) : "sleep timers"
                }
                MouseArea {
                    id: lnkA
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onEntered: lnkI.show()
                    onClicked: {
                        if (lnk.index) { w.page = "sleep"; return; }
                        if (w.menu) w.menu.hide();
                        Quickshell.execDetached(["qs", "ipc", "call", "settings", "open"]);
                    }
                }
            }
        }
    }

    // ---- таймеры сна ----
    Item {
        id: slp
        y: w.heroH; width: w.width; height: w.bodyH
        opacity: Math.max(0, w.pageT * 2 - 1); visible: opacity > 0
        x: Math.round(w.k(24) * (1 - w.pageT))
        component Steps: Item {
            id: st
            property string label
            property var steps: []
            property int value: 0
            signal picked(int v)
            x: w.m; width: w.width - 2 * w.m; height: w.k(40)
            readonly property int i: { let b = 0; for (let q = 0; q < steps.length; q++) if (Math.abs(steps[q] - value) < Math.abs(steps[b] - value)) b = q; return b; }
            Mono { text: st.label }
            Mono { x: parent.width - implicitWidth; text: w.root ? w.root.sleepFmt(st.value) : "" }
            PicSlider {
                y: w.k(19); width: parent.width; col: w.fg; off: st.value === 0
                value: st.i / Math.max(1, st.steps.length - 1)
                onMoved: v => { let n = Math.round(v * (st.steps.length - 1)); if (Math.abs(v - value) < 0.051 && n === st.i && v !== value) n += v > value ? 1 : -1; n = Math.max(0, Math.min(st.steps.length - 1, n)); if (n !== st.i) st.picked(st.steps[n]); }
            }
        }
        component Check: Item {
            id: ck
            property string label
            property bool on: false
            signal toggled()
            x: 0; width: w.width; height: w.k(26)
            Rectangle { anchors.fill: parent; color: w.fg; opacity: ckA.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
            readonly property color col: ckA.containsMouse ? w.paper : w.fg
            Rectangle {
                x: w.m; y: Math.round((parent.height - height) / 2); width: w.k(12); height: width; color: "transparent"; border.width: 2; border.color: ck.col
                Rectangle { anchors.centerIn: parent; width: ck.on ? parent.width - 8 : 0; height: width; color: ck.col; Behavior on width { NumberAnimation { duration: 110 } } }
            }
            Mono { x: w.m + w.k(22); y: Math.round((parent.height - implicitHeight) / 2); text: ck.label; color: ck.col }
            MouseArea { id: ckA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ck.toggled() }
        }
        Steps {
            y: w.k(8); label: "screen off"; steps: w.root ? w.root.screenOffSteps : []; value: w.root ? w.root.screenOffSec : 0
            onPicked: v => { w.root.screenOffSec = v; w.root.sleepSave(); }
        }
        Steps {
            y: w.k(48); label: "sleep"; steps: w.root ? w.root.suspendSteps : []; value: w.root ? w.root.suspendSec : 0
            onPicked: v => { w.root.suspendSec = v; w.root.sleepSave(); }
        }
        Check { y: w.k(88); label: "stay awake while media plays"; on: !!w.root && w.root.sleepMedia; onToggled: { w.root.sleepMedia = !w.root.sleepMedia; w.root.sleepSave(); } }
        Check { y: w.k(114); label: "never sleep"; on: !!w.root && w.root.caffeine; onToggled: { w.root.caffeine = !w.root.caffeine; w.root.sleepSave(); } }
        Mono {
            x: w.m; y: w.k(145); font.pixelSize: w.fsS; opacity: 0.55
            text: !w.root ? "" : w.root.caffeine ? "timers are off" : w.root.sleepMedia && w.root.mediaActive ? "media is playing, timers are paused" : "counting idle time"
        }
        Line { y: w.k(102) + 2 + w.k(62) }
        Item {
            id: back
            y: w.k(102) + 4 + w.k(62); width: w.width; height: w.bodyH - y
            Rectangle { anchors.fill: parent; color: w.fg; opacity: backA.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
            Mono { x: w.m; y: Math.round((parent.height - implicitHeight) / 2); text: "< back"; color: backA.containsMouse ? w.paper : w.fg }
            MouseArea { id: backA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.page = "" }
        }
    }
}
