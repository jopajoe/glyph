// Quickshell: все бинды Hyprland с описаниями — большое окно по центру, с прокруткой.
// Часть общей оболочки (shell.qml). Открыть: приложение «Keybinds» в лаунчере или qs ipc call keybinds toggle
//
// Список и описания даёт launcher/binds.py: бинды — у самого Hyprland (hyprctl binds), что делают — по конфигу
// (hyprland.lua / hyprland.conf) и таблице правил. Перечитывается при каждом открытии: новый бинд виден сразу.
// Клавиши: набор текста — фильтр, Backspace — стереть, ↑↓ / PgUp PgDn / Home End / колесо — листать,
// Esc — очистить фильтр, потом закрыть. Клик мимо окна — закрыть.

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../common"

Scope {
    id: root

    // ---- стиль: как у остальных окон ----
    readonly property string fontName: Settings.mono
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#8a8a8a")
    readonly property color bgColor: Theme.bg(0.6)
    function scramble(str, p) { return Fx.scramble(str, p, "keybinds"); }

    // ---- состояние ----
    property bool open: false
    property var binds: []         // [{ keys, desc, cmd, group, submap }]
    property bool loaded: false
    property string query: ""
    readonly property var shown: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w);
        return binds.filter(b => {
            const hay = (b.keys + " " + b.desc + " " + b.cmd + " " + b.group + " " + b.submap).toLowerCase();
            return words.every(w => hay.includes(w));
        });
    }
    // строки списка: заголовок раздела, потом его бинды
    readonly property var rows: {
        const out = [];
        let g = null;
        for (const b of shown) {
            if (b.group !== g) { g = b.group; out.push({ head: true, label: g }); }
            out.push(b);
        }
        return out;
    }
    readonly property int keysW: Math.max(14, ...binds.map(b => b.keys.length)) + 3   // колонка клавиш, в символах

    Process {
        id: loadProc
        command: ["python3", Quickshell.shellDir + "/launcher/binds.py"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.binds = JSON.parse(this.text); } catch (e) { root.binds = []; } root.loaded = true; }
        }
    }

    function show() {
        if (open) return;
        query = "";
        loadProc.running = false;
        loadProc.running = true;     // перечитать: бинды могли поменяться
        open = true;
    }
    function hide() { open = false; }
    function toggle() { if (open) hide(); else show(); }

    IpcHandler {
        target: "keybinds"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
    }

    // ---- анимация: как у лаунчера и Win+A (тайминги Fx) ----
    property real roll: 1
    property real reveal: 0
    property real intro: 0
    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: root; property: "roll"; from: 0; to: 1; duration: Fx.revealMs }
        NumberAnimation { target: root; property: "reveal"; from: 0; to: 1; duration: Fx.revealMs }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(Fx.revealMs * 0.8) }
            NumberAnimation { target: root; property: "intro"; from: 0; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        }
    }
    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "roll"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "reveal"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "intro"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
        }
        ScriptAction { script: root.roll = 1 }
    }
    onOpenChanged: {
        if (open) { hideAnim.stop(); showAnim.restart(); }
        else { showAnim.stop(); hideAnim.restart(); }
    }

    component Label: Text {
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: 16
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }

    property bool blinkOn: true
    Timer { interval: 530; repeat: true; running: root.open; onTriggered: root.blinkOn = !root.blinkOn }

    PanelWindow {
        id: win
        visible: root.open || hideAnim.running
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-keybinds"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        Component { id: winFx; ThemeFx { itemX: 0; screenW: win.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }

        MouseArea { anchors.fill: parent; onClicked: root.hide() }   // клик мимо — закрыть

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 8

        // ---- клавиатура ----
        Item {
            id: keys
            focus: true
            Keys.onPressed: ev => {
                const k = ev.key, page = Math.max(1, list.height - 2 * win.lh);
                if (k === Qt.Key_Escape) { if (root.query) root.query = ""; else root.hide(); }
                else if (k === Qt.Key_Down) list.scrollBy(win.lh);
                else if (k === Qt.Key_Up) list.scrollBy(-win.lh);
                else if (k === Qt.Key_PageDown) list.scrollBy(page);
                else if (k === Qt.Key_PageUp) list.scrollBy(-page);
                else if (k === Qt.Key_Home) list.scrollTo(0);
                else if (k === Qt.Key_End) list.scrollTo(list.contentHeight);
                else if (k === Qt.Key_Backspace) root.query = (ev.modifiers & Qt.ControlModifier) ? "" : root.query.slice(0, -1);
                else if (ev.text && ev.text.length === 1 && ev.text >= " " && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier)))
                    root.query += ev.text;
                else return;
                root.blinkOn = true;
                ev.accepted = true;
            }
        }
        Connections {
            target: root
            function onOpenChanged() { if (root.open) { keys.forceActiveFocus(); list.contentY = 0; } }   // всегда сверху
            function onQueryChanged() { list.contentY = 0; }
        }

        // ---------- окно ----------
        Item {
            id: box
            readonly property int pad: 24
            width: Math.round(Math.min(win.width - 160, Math.max(760, 112 * win.cw)))
            readonly property real wantH: header.height + list.contentHeight + footer.height + 2 * pad + 16
            readonly property real fullH: Math.round(Math.min(win.height - 160, Math.max(240, wantH)))
            height: root.roll >= 1 ? fullH : Math.max(2, Math.round(fullH * root.roll))
            clip: root.roll < 1
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - fullH) / 2)
            // авто-прозрачность (common/Theme.qml): где окно
            readonly property var ownRect: root.open && root.roll >= 1 && !hideAnim.running && (x + y + width + height >= 0)
                ? (p => [p.x, p.y, width, height])(mapToItem(null, 0, 0)) : null
            onOwnRectChanged: Theme.setOwnRect(win.screen ? win.screen.name : "", "keybinds", ownRect)
            Component.onDestruction: Theme.setOwnRect(win.screen ? win.screen.name : "", "keybinds", null)

            MouseArea { anchors.fill: parent }   // клики внутри не закрывают

            Rectangle { anchors.fill: parent; anchors.margins: 0.5; color: root.bgColor; radius: Theme.radiusFor(width, height) }

            // белая линия по периметру прорисовывается, разрыв под заголовок
            Shape {
                id: frame
                opacity: Fx.frameOpacity
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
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
                    PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
                }
            }

            // ---- строка фильтра ----
            Item {
                id: header
                x: box.pad
                y: box.pad
                width: box.width - 2 * box.pad
                height: win.lh + 10
                opacity: root.reveal
                Label {
                    id: prompt
                    anchors.verticalCenter: parent.verticalCenter
                    text: ">"
                    color: root.dimColor
                }
                Label {
                    id: qText
                    x: prompt.width + win.cw
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.query || "type to filter"
                    color: root.query ? root.fgColor : Theme.ink("#555555")
                }
                Rectangle {
                    x: qText.x + (root.query ? qText.width : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(2, Math.round(win.cw)); height: win.lh - 8
                    color: root.fgColor
                    visible: root.open && root.blinkOn
                }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.loaded ? root.shown.length + " / " + root.binds.length : "loading..."
                    color: root.dimColor
                }
            }

            // ---- список ----
            Flickable {
                id: list
                x: box.pad
                y: header.y + header.height + 8
                width: box.width - 2 * box.pad - 14
                height: Math.max(0, box.fullH - y - footer.height - box.pad - 8)
                contentWidth: width
                contentHeight: col.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                opacity: root.reveal
                function scrollTo(v) { contentY = Math.max(0, Math.min(contentHeight - height, v)); }
                function scrollBy(d) { scrollTo(contentY + d); }

                Column {
                    id: col
                    width: list.width
                    Repeater {
                        model: root.rows
                        Item {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool head: !!modelData.head
                            width: col.width
                            height: head ? win.lh + (index ? 12 : 0) : win.lh
                            // заголовок раздела: имя и тонкая линия до края
                            Label {
                                visible: row.head
                                y: row.height - win.lh + 2
                                text: row.head ? row.modelData.label : ""
                                color: root.dimColor
                                id: headL
                            }
                            Rectangle {
                                visible: row.head
                                x: headL.width + win.cw
                                y: row.height - win.lh / 2 + 2
                                width: Math.max(0, row.width - x)
                                height: 1
                                color: root.dimColor
                                opacity: 0.35
                            }
                            Label {
                                visible: !row.head
                                x: 2 * win.cw
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.head ? "" : row.modelData.keys
                                font.bold: true
                            }
                            Label {
                                id: descL
                                visible: !row.head
                                x: (root.keysW + 2) * win.cw
                                width: Math.min(implicitWidth, row.width * 0.5)
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.head ? "" : row.modelData.desc
                                elide: Text.ElideRight
                            }
                            Label {
                                visible: !row.head
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, row.width - descL.x - descL.width - 3 * win.cw)
                                horizontalAlignment: Text.AlignRight
                                text: row.head ? "" : (row.modelData.submap ? "[" + row.modelData.submap + "] " : "") + row.modelData.cmd
                                color: root.dimColor
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
            // полоска прокрутки
            Rectangle {
                visible: list.contentHeight > list.height
                x: box.width - box.pad + 2
                y: list.y + list.visibleArea.yPosition * list.height
                width: 2
                height: Math.max(20, list.visibleArea.heightRatio * list.height)
                color: root.fgColor
                opacity: 0.6 * root.reveal
            }
            Label {
                visible: root.loaded && root.shown.length === 0
                x: list.x + 2 * win.cw
                y: list.y
                text: root.binds.length ? "nothing matches" : "no keybinds (hyprctl binds is empty)"
                color: root.dimColor
            }

            // ---- подсказка ----
            Label {
                id: footer
                x: box.pad
                y: box.fullH - box.pad - height
                opacity: root.reveal
                text: "type: filter    ↑↓ pgup pgdn wheel: scroll    esc: clear / close"
                color: root.dimColor
            }
        }

        // заголовок — вне обрезки окна (при разворачивании окно режется по своему краю)
        Item {
            parent: box.parent
            x: box.x; y: box.y; z: box.z + 5
            width: box.width; height: box.height
            Rectangle {
                x: titleTag.x - 3
                y: titleTag.y
                width: titleTag.width + 6
                height: -titleTag.y
                topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius
                color: root.bgColor
            }
            Label {
                id: titleTag
                x: 24
                y: -height / 2
                font.bold: true
                text: root.scramble("[ KEYBINDS " + root.binds.length + " ]", root.reveal)
            }
        }
    }
}
