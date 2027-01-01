// Quickshell: OSD громкости (PipeWire) в стиле бара. Появляется снизу по центру при смене громкости или mute.
// Часть общей оболочки (shell.qml, запуск qs-run)
// Появление: строки проявляются из шума, ASCII-рамка превращается в белую линию с заголовком.
// Шкала — точки Брайля с градиентом от серого к белому (выше 100% — янтарная), число докручивается.
// Проверка: wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+   или   qs ipc call volume test

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import "../common"

Scope {
    id: root

    // ---- настройки ----
    readonly property string fontName: Settings.mono
    readonly property int fontSize: 16
    readonly property int hideAfter: 1300           // мс до скрытия после последнего изменения
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color warnColor: "#ff7a7a"
    readonly property color overColor: "#ffb347"
    readonly property int cells: 24                 // ширина шкалы в символах (по 2 столбика точек)
    readonly property string glitch: "#%&@$*+=/\\<>01"

    function scramble(str, p) {
        return Fx.scramble(str, p, "volume");   // общий пресет: common/Fx.qml
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: (sink && sink.audio) ? sink.audio.volume : 0
    readonly property bool muted: (sink && sink.audio) ? sink.audio.muted : false

    property bool shown: false
    property bool armed: false      // не показывать при старте и при смене устройства вывода

    // Без трекера PipeWire не отдаёт свойства узла
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    onSinkChanged: {
        armed = false;
        armTimer.restart();
    }

    Timer {
        id: armTimer
        interval: 700
        running: true
        onTriggered: root.armed = true
    }

    Timer {
        id: hideTimer
        interval: root.hideAfter
        onTriggered: if (volHit.dragging) restart(); else root.shown = false   // шкалу держат мышкой — не прячем
    }

    function poke() {
        if (!armed) return;
        shown = true;
        if (!volHit.containsMouse) hideTimer.restart();   // курсор над окном — не прячем
    }

    Connections {
        target: root.sink ? root.sink.audio : null
        function onVolumeChanged() { root.volChangedAt = Date.now(); root.poke(); }
        function onMutedChanged() { root.poke(); muteFx.restart(); }
    }

    IpcHandler {
        target: "volume"
        function test(): void { root.shown = true; hideTimer.restart(); }
        // клавиша «громче» (второй бинд рядом с wpctl, hypr/glyph.lua): на 100% wpctl ничего не меняет —
        // если громкость за 120 мс не сдвинулась, значит упёрлись: показываем удар об стенку
        function nudge(): void { root.nudge(1); }
        function nudgeDown(): void { root.nudge(-1); }      // то же для клавиши «тише» на нуле
        function bumpTest(): void { root.shown = true; hideTimer.restart(); root.bump(1); }
        function bumpTestDown(): void { root.shown = true; hideTimer.restart(); root.bump(-1); }
    }

    // ---- упор в 100% (правая стенка) и в 0% (левая): тянется, как резинка, и светится, пока жмёшь/крутишь; отпустил — отскок ----
    property int bumpDir: 1         // 1 — вправо (MAX), -1 — влево (MIN)
    property real bumpX: 0          // насколько уехала стенка, px
    readonly property real bumpR: bumpDir > 0 ? bumpX : 0
    readonly property int bumpL: bumpDir < 0 ? Math.round(bumpX) : 0   // целые px: заголовок рамки стоит на месте и не дрожит
    readonly property color bumpColor: Qt.tint(fgColor, bumpDir > 0 ? Qt.rgba(1, 0.42, 0.42, bumpK) : Qt.rgba(0.4, 0.72, 1, bumpK))
    property real bumpK: 0          // 1 — вспышка, гаснет к 0
    property real bumpT: 0          // куда стенка тянется сейчас
    property real volChangedAt: 0
    readonly property real bumpMax: win.pad - 2
    function atWall(dir) { return dir > 0 ? volume >= 0.995 : volume <= 0.005; }
    function nudge(dir) {
        if (!atWall(dir)) return;
        if (Date.now() - volChangedAt < 150) return;   // этот шаг только что довёл до края — это ещё не упор
        bump(dir);
    }
    function bump(dir) {
        if (!armed) return;
        bumpTurn(dir);
        poke();
        bumpBack.stop();
        // резинка: чем дальше растянута, тем меньше поддаётся
        bumpT = Math.min(bumpMax, Math.max(0, bumpT) + 6 * (1 - Math.max(0, bumpT) / bumpMax));
        bumpIn.restart();
        bumpRelease.restart();   // пока щелчки идут (колесо, повтор клавиши) — держим
    }
    function bumpTurn(dir) {
        if (dir === bumpDir) return;
        bumpIn.stop(); bumpBack.stop();
        bumpX = 0; bumpT = 0; bumpK = 0; bumpDir = dir;
    }
    // шкалу тянут мышкой за край: стенка едет за курсором (px — насколько он ушёл за край), чем дальше, тем туже;
    // держат — стоит растянутой, отпустили — letGo()
    function pull(dir, px) {
        if (!armed) return;
        poke();
        bumpIn.stop(); bumpBack.stop(); bumpRelease.stop();
        if (px > 0) bumpTurn(dir);
        bumpT = bumpX = bumpMax * (1 - Math.exp(-px / (bumpMax * 1.6)));
        bumpK = Math.min(1, px / 14);
    }
    function letGo() {
        if (bumpT <= 0) return;
        bumpT = 0;
        bumpBack.restart();
    }
    // запас на медленные щелчки и на перехват колёсика пальцем (200–350 мс между щелчками)
    Timer { id: bumpRelease; interval: 360; onTriggered: root.letGo() }
    ParallelAnimation {
        id: bumpIn
        NumberAnimation { target: root; property: "bumpX"; to: root.bumpT; duration: 70; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "bumpK"; to: 1; duration: 40 }
    }
    ParallelAnimation {
        id: bumpBack
        SequentialAnimation {
            NumberAnimation { target: root; property: "bumpX"; to: -3; duration: 110 + root.bumpX * 3; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "bumpX"; to: 1.5; duration: 80; easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "bumpX"; to: 0; duration: 70; easing.type: Easing.OutQuad }
        }
        SequentialAnimation {
            PauseAnimation { duration: 60 }
            NumberAnimation { target: root; property: "bumpK"; to: 0; duration: 420; easing.type: Easing.InQuad }
        }
    }

    // число докручивается к текущему значению
    // VOL / MUTE перепроявляется из шума при переключении; число при этом не меняется никак
    property real muteP: 1
    NumberAnimation { id: muteFx; target: root; property: "muteP"; from: 0; to: 1; duration: 320 }

    component Label: Text {
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: root.fontSize
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }

    PanelWindow {
        id: win
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { bottom: true }
        margins { bottom: 70 + Math.round(osdStack.lift) }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "volume-osd"
        // окно раскладки стоит там же: кто показался раньше — плавно поднимается (common/OsdStack.qml)
        OsdStack {
            id: osdStack
            name: "volume"; peerName: "layout"
            on: win.mapped
            active: root.shown
            h: win.implicitHeight
        }
        // пока окно открыто — ловит мышь: клик/тяга по шкале, колесо, клик по VOL — mute
        mask: Region { item: root.shown ? volHit : null }
        color: "transparent"
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно
        Component { id: winFx; ThemeFx { spot: winSpot; itemX: (win.screen.width - win.width) / 2; screenW: win.screen.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 8
        // "| VOL  ⣿⣿...⣀  100% |"
        readonly property int cols: 2 + 4 + 2 + root.cells + 2 + 4 + 2
        readonly property int bodyW: Math.ceil(cols * cw) + 2
        readonly property int pad: Math.round(8 * cw)   // с каждой стороны: запас под уезжающую стенку (упор в 100% и в 0%)
        // фон: плотность — по тому, что на экране ровно под окном (common/SpotDens.qml)
        SpotDens {
            id: winSpot
            key: "volume"; screen: win.screen
            on: root.shown
            rect: [(win.screen.width - win.bodyW) / 2, win.screen.height - 70 - osdStack.target - 3 * win.lh, win.bodyW, 3 * win.lh]
        }
        readonly property color bgColor: Theme.bg(0.6, winSpot)   // в светлой теме плотнее, шейдер делает белым
        implicitWidth: bodyW + 2 * pad
        implicitHeight: 3 * lh

        // ---- показ / скрытие ----
        // видимость держим сами, чтобы окно не пропадало до конца анимации закрытия
        property bool mapped: false
        visible: mapped
        property real shownRows: 0       // проявление строк (0..3 + запас на шум)
        property real morph: 0           // ASCII-рамка -> белая линия
        readonly property int scrambleRows: 3
        function progress(i) { return Math.max(0, Math.min(1, (shownRows - i) / scrambleRows)); }

        Timer {
            interval: 16; repeat: true
            running: root.shown && win.shownRows < 3 + win.scrambleRows
            onTriggered: {
                win.shownRows = Math.min(3 + win.scrambleRows, win.shownRows + Fx.revealStep(3 + win.scrambleRows));
                if (win.shownRows >= win.morphAt && win.morph < 1 && !morphAnim.running) morphAnim.start();
            }
        }
        // тайминги — из общего пресета common/Fx.qml
        readonly property real morphAt: 3 + scrambleRows - Fx.morphLead
        readonly property real asciiFade: Fx.asciiFade(morph)
        NumberAnimation { id: morphAnim; target: win; property: "morph"; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        SequentialAnimation {
            id: closeAnim
            ScriptAction { script: morphAnim.stop() }
            ParallelAnimation {
                NumberAnimation { target: win; property: "morph"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                NumberAnimation { target: win; property: "shownRows"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            }
            ScriptAction { script: if (!root.shown) win.mapped = false }
        }
        Connections {
            target: root
            function onShownChanged() {
                if (root.shown) {
                    if (closeAnim.running) { closeAnim.stop(); }
                    if (!win.mapped) { win.shownRows = 0; win.morph = 0; }
                    win.mapped = true;
                    // закрытие прервали на полпути: рамка застряла между ASCII и линией — дотягиваем её до конца
                    // (проверка «morph === 0» оставляла её так, с двумя заголовками друг на друге)
                    if (win.morph < 1 && win.shownRows >= win.morphAt && !morphAnim.running) morphAnim.start();
                } else closeAnim.restart();
            }
        }

        // ---- шкала: точки Брайля, каждая клетка — 2 столбика ----
        readonly property string meterHtml: {
            const v = Math.max(0, root.volume);
            const full = Math.min(1, v) * root.cells * 2;           // в столбиках
            const over = Math.max(0, Math.min(0.5, v - 1)) * 2;     // доля сверх 100% (до 150%)
            let o = "";
            for (let i = 0; i < root.cells; i++) {
                const l = full >= i * 2 + 1, r = full >= i * 2 + 2;
                const ch = l && r ? 0x28FF : (l ? 0x2847 : 0x28C0);   // ⣿ / ⡇ / ⣀
                let c;
                if (!l) c = Theme.ink("#3a3a3a");
                else if (root.muted) c = Theme.ink("#5a5a5a");
                else if (over > 0 && i >= root.cells * (1 - over)) c = root.overColor;
                else {
                    const g = Math.round(0x50 + (0xff - 0x50) * (i + 1) / root.cells);
                    const h = g.toString(16).padStart(2, "0");
                    c = Theme.ink("#" + h + h + h);
                }
                o += "<font color='" + c + "'>" + String.fromCharCode(ch) + "</font>";
            }
            return o;
        }

        // всё видимое — в обёртке: по бокам запас под уезжающую стенку, окно остаётся по центру
        Item {
            x: win.pad
            width: win.bodyW
            height: parent.height
            // фон: разворачивается со строками, потом ужимается до линии
            Rectangle {
                readonly property real x0: (frame.x0 - 0.5) * win.morph
                x: x0 - Math.max(0, root.bumpL) * win.morph
                y: (frame.y0 - 0.5) * win.morph
                width: win.bodyW - 2 * x0 + Math.max(0, root.bumpR, root.bumpL) * win.morph
                height: Math.min(3, Math.ceil(win.shownRows)) * win.lh - 2 * y
                color: win.bgColor
                radius: Theme.radiusFor(win.bodyW - 2 * x0, height) * win.morph    // скругление как у окон Hyprland
            }

            // ASCII-рамка (гаснет при морфинге)
            Column {
                opacity: 1 - win.asciiFade
                Repeater {
                    model: 3
                    Label {
                        required property int index
                        height: win.lh
                        verticalAlignment: Text.AlignVCenter
                        visible: win.progress(index) > 0
                        color: root.muted ? root.warnColor : root.fgColor
                        text: {
                            const c = win.cols;
                            let t;
                            if (index === 0) { const h = "+-[ VOLUME ]"; t = h + "-".repeat(c - h.length - 1) + "+"; }
                            else if (index === 2) t = "+" + "-".repeat(c - 2) + "+";
                            else t = "|" + " ".repeat(c - 2) + "|";
                            return root.scramble(t, win.progress(index));
                        }
                    }
                }
            }

            // средняя строка: метка, шкала, число
            Row {
                y: win.lh
                x: 2 * win.cw
                height: win.lh
                visible: win.progress(1) > 0
                Label {
                    width: 6 * win.cw
                    height: win.lh
                    transform: Translate { x: -root.bumpL }   // упор в 0%: метка едет вместе с левой стенкой
                    verticalAlignment: Text.AlignVCenter
                    text: root.scramble(root.muted ? "MUTE" : "VOL", Math.min(win.progress(1), root.muteP))
                    color: root.muted ? root.warnColor : root.fgColor
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
                Label {
                    height: win.lh
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.StyledText
                    text: win.progress(1) >= 1 ? win.meterHtml : root.scramble("-".repeat(root.cells), win.progress(1))
                }
                // упор: шкала стоит, а место до уехавшей стенки заполняется её же точками
                Item {
                    width: Math.max(0, root.bumpR)
                    height: win.lh
                    clip: true
                    Label {
                        height: win.lh
                        verticalAlignment: Text.AlignVCenter
                        text: String.fromCharCode(0x28FF).repeat(10)
                        color: root.bumpColor
                    }
                }
                Label {
                    id: volNum
                    width: 6 * win.cw
                    height: win.lh
                    horizontalAlignment: Text.AlignRight
                    readonly property bool roll: win.progress(1) >= 1 && root.bumpK <= 0.5
                    // цифры прокатываются (common/RollText.qml); шум появления и MAX/MIN — обычной строкой
                    RollText {
                        visible: volNum.roll; rolls: root.shown
                        x: volNum.width - width; y: Math.round((volNum.height - height) / 2)
                        text: Math.round(root.volume * 100) + "%"; color: volNum.color; font: volNum.font
                    }
                    verticalAlignment: Text.AlignVCenter
                    text: roll ? "" : root.bumpK > 0.5 ? (root.bumpDir > 0 ? "MAX" : "MIN")
                                           : root.scramble(Math.round(root.volume * 100) + "%", win.progress(1))
                    color: root.bumpK > 0.05 ? root.bumpColor : root.volume > 1 ? root.overColor : root.fgColor
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }

            // то же слева: пустые точки шкалы тянутся за уехавшей меткой
            Item {
                visible: root.bumpL > 0 && win.progress(1) >= 1
                x: 8 * win.cw - width
                y: win.lh
                width: Math.max(0, root.bumpL)
                height: win.lh
                clip: true
                Label {
                    anchors.right: parent.right
                    height: win.lh
                    verticalAlignment: Text.AlignVCenter
                    text: String.fromCharCode(0x28C0).repeat(10)
                    color: root.bumpColor
                }
            }

            // белая линия по периметру с разрывом под заголовок; при mute — красная
            Shape {
                id: frame
                opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                anchors.fill: parent
                anchors.rightMargin: -root.bumpR
                anchors.leftMargin: -root.bumpL
                visible: win.morph > 0
                preferredRendererType: Shape.CurveRenderer
                Corners { x0: frame.x0; y0: frame.y0; x1: frame.x1; y1: frame.y1; on: win.morph; col: root.muted ? root.warnColor : Theme.ink("#ffffff") }
                readonly property real x0: Math.round(win.cw / 2) + 0.5
                readonly property real y0: Math.round(win.lh / 2) + 0.5
                readonly property real x1: Math.round(width - win.cw / 2) - 0.5
                readonly property real y1: Math.round(height - win.lh / 2) - 0.5
                readonly property real tx0: 2 * win.cw - 3 + root.bumpL
                readonly property real tx1: tx0 + titleTag.width + 6
                readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                ShapePath {
                    strokeColor: root.bumpK > 0.02 ? root.bumpColor : root.muted ? root.warnColor : root.fgColor
                    strokeWidth: 1
                    fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [frame.per + 2, frame.per + 2]
                    dashOffset: (frame.per + 2) * (1 - win.morph)
                    startX: frame.tx1; startY: frame.y0
                    // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                    PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0 - root.bumpR - root.bumpL, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
                }
            }
            Rectangle {
                id: titleTag
                visible: win.morph > 0
                opacity: win.morph
                x: 2 * win.cw
                width: tt.implicitWidth
                height: win.lh
                color: "transparent"
                Rectangle {   // подложка только над рамкой: ниже уже есть фон, второй слой темнил бы половину подписи
                    width: parent.width; height: Math.round(win.lh / 2)
                    color: win.bgColor
                }
                Label {
                    id: tt
                    height: win.lh
                    verticalAlignment: Text.AlignVCenter
                    text: "[ " + (root.sink ? (root.sink.description || root.sink.nickname || "VOLUME") : "VOLUME").toUpperCase().slice(0, 28) + " ]"
                    color: root.muted ? root.warnColor : root.fgColor
                }
            }

            MouseArea {
                id: volHit
                anchors.fill: parent
                hoverEnabled: true
                // шкала: от "| VOL  " (8 символов) на root.cells символов
                readonly property real mx0: 8 * win.cw
                readonly property real mx1: mx0 + root.cells * win.cw
                readonly property bool onMeter: mouseX >= mx0 - win.cw && mouseX <= mx1 + win.cw && mouseY >= win.lh && mouseY < 2 * win.lh
                readonly property bool onLabel: mouseX < mx0 - win.cw && mouseY >= win.lh && mouseY < 2 * win.lh
                cursorShape: onMeter || onLabel || pressed ? Qt.PointingHandCursor : Qt.ArrowCursor
                function setAt(x) {
                    if (root.sink && root.sink.audio)
                        root.sink.audio.volume = Math.round(Math.max(0, Math.min(1, (x - mx0) / (mx1 - mx0))) * 100) / 100;
                }
                property bool dragging: false
                function drop() { if (dragging) { dragging = false; root.letGo(); } }
                onPressed: mouse => { dragging = onMeter; if (dragging) setAt(mouse.x); }
                onPositionChanged: mouse => {
                    if (!dragging) return;
                    setAt(mouse.x);
                    // курсор ушёл за край шкалы — тянем стенку за ним (первый символ за краем не в счёт)
                    const far = mouse.x - mx1 - win.cw, near = mx0 - win.cw - mouse.x;
                    if (far > 0) root.pull(1, far);
                    else if (near > 0) root.pull(-1, near);
                    else if (root.bumpT > 0) root.pull(root.bumpDir, 0);
                }
                onReleased: drop()
                onCanceled: drop()
                onClicked: if (onLabel && root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted
                onWheel: wheel => {
                    if (!root.sink || !root.sink.audio) return;
                    const dir = wheel.angleDelta.y > 0 ? 1 : -1;
                    if (root.atWall(dir)) { root.bump(dir); return; }   // упор
                    const v = root.sink.audio.volume + dir * 0.05;
                    root.sink.audio.volume = Math.round(Math.max(0, Math.min(1, v)) * 100) / 100;
                }
                onContainsMouseChanged: if (containsMouse) hideTimer.stop(); else if (root.shown) hideTimer.restart()
            }
        }
    }
}
