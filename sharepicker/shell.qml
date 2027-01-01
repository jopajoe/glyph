// Quickshell: выбор экрана / окна для демонстрации (пикер xdg-desktop-portal-hyprland).
// Запускается порталом через pick.sh, вручную для проверки: qs -p ~/.config/quickshell/sharepicker/shell.qml
// Список окон приходит от портала в XDPH_WINDOW_SHARING_LIST: id[HC>]class[HT>]title[HE>]address[HA>]...
// Результат пишется в $XDG_RUNTIME_DIR/qs-sharepick: "[SELECTION]<флаги>/screen:DP-2" или ".../window:<id>".
// Клавиши: стрелки — выбор, Tab — экраны/окна, Enter — поделиться, R — запомнить выбор, Esc — отмена.

import QtQuick
import "../common"
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "common"

ShellRoot {
    id: root
    // клавиша по физическому положению: в русской раскладке Qt шлёт кириллицу (Key_Cyrillic_*),
    // поэтому сверяем ещё и скан-код (xkb keycode = evdev + 8)
    readonly property var evdevKeys: ({ Q: 16, W: 17, E: 18, R: 19, T: 20, Y: 21, U: 22, I: 23, O: 24, P: 25,
                                       A: 30, S: 31, D: 32, F: 33, G: 34, H: 35, J: 36, K: 37, L: 38,
                                       Z: 44, X: 45, C: 46, V: 47, B: 48, N: 49, M: 50 })
    function keyIs(ev, letter) { return ev.key === Qt["Key_" + letter] || ev.nativeScanCode === evdevKeys[letter] + 8; }


    // ---- стиль ----
    readonly property string fontName: Settings.mono
    readonly property color fgColor: "#e6e6e6"
    readonly property color dimColor: "#8a8a8a"
    readonly property color bgColor: "#cc000000"
    readonly property int cardW: 288
    readonly property int cardH: 162
    readonly property int gridCols: 3
    readonly property string glitch: "#%&@$*+=/\\<>01"
    function scramble(str, p) {
        return Fx.scramble(str, p, "sharepicker");   // общий пресет: common/Fx.qml
    }

    // ---- данные ----
    readonly property string outPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-sharepick"
    property string tab: Quickshell.env("SHAREPICK_TAB") || "screens"   // screens | windows
    property bool allowToken: false

    // окна от портала; превью ищем среди toplevel-ов Hyprland по адресу
    readonly property var windows: {
        const raw = Quickshell.env("XDPH_WINDOW_SHARING_LIST") || "";
        const out = [];
        for (const e of raw.split("[HA>]")) {
            if (!e.includes("[HC>]")) continue;
            const id = e.split("[HC>]")[0];
            const cls = e.split("[HC>]")[1].split("[HT>]")[0];
            const title = e.split("[HT>]")[1].split("[HE>]")[0];
            const addr = Number(e.split("[HE>]")[1]);
            const hl = Hyprland.toplevels.values.find(t => parseInt(t.address, 16) === addr);
            out.push({ id: id, cls: cls, title: title, toplevel: hl ? hl.wayland : null });
        }
        return out;
    }
    readonly property var screens: Quickshell.screens.map(s => ({ name: s.name, w: s.width, h: s.height, screen: s }))
    readonly property var items: tab === "screens" ? screens : windows

    FileView { id: outFile; path: root.outPath; blockWrites: true; preload: false }
    property bool done: false
    function choose(i) {
        const it = items[i];
        if (!it || done) return;
        done = true;
        const sel = tab === "screens" ? "screen:" + it.name : "window:" + it.id;
        outFile.setText("[SELECTION]" + (allowToken ? "r" : "") + "/" + sel + "\n");
        outroAnim.start();
    }
    function cancel() { if (!done) { done = true; outroAnim.start(); } }

    // ---- анимация ----
    property real intro: 0          // затемнение и рамка
    property real reveal: 0         // проявление подписей и карточек
    SequentialAnimation {
        running: true
        NumberAnimation { target: root; property: "intro"; to: 1; duration: 420; easing.type: Easing.InOutCubic }
    }
    NumberAnimation on reveal { from: 0; to: 1; duration: 700 }
    SequentialAnimation {
        id: outroAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "intro"; to: 0; duration: 260; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "reveal"; to: 0; duration: 260 }
        }
        ScriptAction { script: Qt.quit() }
    }
    onTabChanged: { tabReveal.restart(); }
    property real tabP: 1
    NumberAnimation { id: tabReveal; target: root; property: "tabP"; from: 0; to: 1; duration: 350 }

    component Label: Text {
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: 16
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }

    PanelWindow {
        id: win
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-sharepicker"
        // тема (common/Theme.qml): шейдер на всё окно; превью экранов/окон остаются в родных цветах (ThemeKeep)
        Component { id: winFx; ThemeFx { bgKind: ""; itemX: 0; screenW: win.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "transparent"

        MouseArea { anchors.fill: parent; onClicked: root.cancel() }   // клик мимо — отмена

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 6

        // ---------- окно пикера ----------
        Item {
            id: box
            readonly property int pad: 24
            readonly property int rowsShown: Math.min(2, Math.max(1, Math.ceil(root.items.length / root.gridCols)))
            width: root.gridCols * (root.cardW + 16) + 2 * pad
            height: header.height + rowsShown * (root.cardH + win.lh + 22) + footer.height + 2 * pad + 8
            anchors.centerIn: parent
            opacity: Math.min(1, root.intro * 1.5)
            scale: 0.96 + 0.04 * root.intro

            MouseArea { anchors.fill: parent }   // клики внутри не отменяют

            Rectangle { anchors.fill: parent; anchors.margins: 0.5; color: root.bgColor; radius: Theme.radiusFor(width, height) }

            // белая линия по периметру прорисовывается, разрыв под заголовок
            Shape {
                id: frame
                opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                Corners { x0: frame.x0; y0: frame.y0; x1: frame.x1; y1: frame.y1; on: root.intro }
                readonly property real x0: 0.5
                readonly property real y0: 0.5
                readonly property real x1: width - 0.5
                readonly property real y1: height - 0.5
                readonly property real tx0: 20
                readonly property real tx1: tx0 + titleTag.width + 8
                readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                ShapePath {
                    strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [frame.per + 2, frame.per + 2]
                    dashOffset: (frame.per + 2) * (1 - root.intro)
                    startX: frame.tx1; startY: frame.y0
                    // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                    PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
                }
            }
            // заголовок висит на линии рамки: над рамкой фона нет — даём ему свою подложку
            Rectangle {
                x: titleTag.x - 3
                y: titleTag.y
                width: titleTag.width + 6
                height: -titleTag.y
                topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius   // верх — по скруглению Hyprland
                color: root.bgColor
            }
            Label {
                id: titleTag
                x: 24
                y: -height / 2
                text: root.scramble("[ SHARE ]", root.reveal)
            }

            // ---- вкладки ----
            Row {
                id: header
                x: box.pad
                y: box.pad
                height: win.lh + 8
                spacing: 12
                Repeater {
                    model: [ { k: "screens", t: "SCREENS", n: root.screens.length },
                             { k: "windows", t: "WINDOWS", n: root.windows.length } ]
                    Rectangle {
                        required property var modelData
                        readonly property bool on: root.tab === modelData.k
                        width: tl.implicitWidth + 16
                        height: win.lh
                        color: on ? root.fgColor : (tm.containsMouse ? "#22ffffff" : "transparent")
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Label {
                            id: tl
                            anchors.centerIn: parent
                            text: root.scramble("[ " + modelData.t + " " + modelData.n + " ]", root.reveal)
                            color: parent.on ? "#000000" : root.fgColor
                        }
                        MouseArea {
                            id: tm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { root.tab = modelData.k; grid.currentIndex = 0; }
                        }
                    }
                }
            }

            // ---- карточки ----
            GridView {
                id: grid
                x: box.pad - 8
                y: header.y + header.height + 8
                width: root.gridCols * cellWidth
                height: box.rowsShown * cellHeight
                cellWidth: root.cardW + 16
                cellHeight: root.cardH + win.lh + 22
                clip: true
                focus: true
                model: root.items.length
                keyNavigationWraps: true
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 160
                highlight: Item {
                    z: 3
                    // рамка выбора: бегущие "муравьи"
                    Shape {
                        x: 3; y: 3
                        width: root.cardW + 10; height: root.cardH + win.lh + 16
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                            strokeStyle: ShapePath.DashLine; dashPattern: [4, 3]
                            NumberAnimation on dashOffset { from: 0; to: 7; duration: 500; loops: Animation.Infinite }
                            startX: 0.5; startY: 0.5
                            PathLine { x: root.cardW + 9.5; y: 0.5 }
                            PathLine { x: root.cardW + 9.5; y: root.cardH + win.lh + 15.5 }
                            PathLine { x: 0.5; y: root.cardH + win.lh + 15.5 }
                            PathLine { x: 0.5; y: 0.5 }
                        }
                    }
                }

                delegate: Item {
                    id: card
                    required property int index
                    readonly property var it: root.items[index] || ({})
                    readonly property bool sel: GridView.isCurrentItem
                    width: grid.cellWidth
                    height: grid.cellHeight
                    // карточки появляются по очереди
                    readonly property real p: Math.max(0, Math.min(1, root.reveal * 1.6 - Math.min(index, 4) * 0.12)) * root.tabP   // задержка ограничена: дальние карточки тоже доходят до 1
                    opacity: Math.min(1, p * 2)
                    transform: Translate { y: (1 - Math.min(1, card.p * 1.5)) * 12 }

                    Rectangle {   // превью
                        x: 8; y: 8
                        width: root.cardW; height: root.cardH
                        color: "#111111"
                        border.width: 1
                        border.color: card.sel ? root.fgColor : "#44ffffff"
                        clip: true
                        ScreencopyView {
                            id: scv
                            anchors.fill: parent
                            anchors.margins: 1
                            layer.enabled: Theme.fxActive
                            layer.effect: ThemeKeep { src: scv; screenW: win.width; full: 1 }
                            live: true
                            captureSource: root.tab === "screens" ? card.it.screen : card.it.toplevel
                            constraintSize: Qt.size(root.cardW, root.cardH)
                        }
                        Label {   // если превью нет
                            anchors.centerIn: parent
                            visible: root.tab === "windows" && !card.it.toplevel
                            text: "[ no preview ]"
                            color: root.dimColor
                        }
                    }
                    Label {
                        x: 8
                        y: 8 + root.cardH + 4
                        width: root.cardW
                        elide: Text.ElideRight
                        readonly property string full: root.tab === "screens"
                            ? card.it.name + "  " + card.it.w + "x" + card.it.h
                            : (card.it.cls || "?") + "  " + (card.it.title || "")
                        text: root.scramble(full, Math.min(1, card.p * 1.3))
                        color: card.sel ? root.fgColor : root.dimColor
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: grid.currentIndex = card.index
                        onClicked: root.choose(card.index)
                    }
                }

                Keys.onPressed: ev => {
                    if (ev.key === Qt.Key_Escape) root.cancel();
                    else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) root.choose(currentIndex);
                    else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Backtab) {
                        root.tab = root.tab === "screens" ? "windows" : "screens";
                        currentIndex = 0;
                    }
                    else if (root.keyIs(ev, "R")) root.allowToken = !root.allowToken;
                    else return;
                    ev.accepted = true;
                }

                Label {   // пусто
                    anchors.centerIn: parent
                    visible: root.items.length === 0
                    text: root.scramble("[ nothing to share ]", root.tabP)
                    color: root.dimColor
                }
            }

            // ---- низ: запомнить выбор + подсказка ----
            Row {
                id: footer
                x: box.pad
                y: grid.y + grid.height + 8
                height: win.lh
                spacing: 24
                Rectangle {
                    width: tk.implicitWidth + 8
                    height: win.lh
                    color: km.containsMouse ? "#22ffffff" : "transparent"
                    Label {
                        id: tk
                        anchors.centerIn: parent
                        text: root.scramble((root.allowToken ? "[x]" : "[ ]") + " remember (r)", root.reveal)
                    }
                    MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.allowToken = !root.allowToken }
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.scramble("enter: share   tab: screens/windows   esc: cancel", root.reveal)
                    color: root.dimColor
                }
            }
        }
    }
}
