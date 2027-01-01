import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "../common"

Scope {
    id: root
    property string layoutName: ""
    property real cx: 0
    property real cy: 0
    property bool shown: false

    // короткие названия, подправь под свои раскладки
    readonly property var short: ({
        "English (US)": "EN",
        "Russian": "RU",
        "Serbian": "SR"
    })

    // activelayout приходит и когда подключается новое устройство (флешка, донгл и т.п.):
    // событие от только что появившейся "клавиатуры" и событие без смены раскладки — молчим
    property var knownKbs: []
    property string pendingKb: ""
    property string pendingLayout: ""
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            // поменяли kb_layout в конфиге и перечитали его — список раскладок плашки обновляется сразу
            if (event.name === "configreloaded") { layoutsProc.running = false; layoutsProc.running = true; return }
            if (event.name !== "activelayout") return
            const i = event.data.indexOf(",")
            root.pendingKb = event.data.slice(0, i)
            const name = event.data.slice(i + 1)
            root.pendingLayout = root.short[name] ?? name
            kbCheck.running = false
            kbCheck.running = true
        }
    }
    Process {
        id: kbCheck
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list
                try { list = JSON.parse(text).keyboards || [] } catch (e) { return }
                root.applyLayouts(list)
                const kbs = list.map(k => k.name)
                const known = root.knownKbs
                root.knownKbs = kbs
                if (!root.pendingKb) return
                const kb = root.pendingKb
                // имя раскладки — по её номеру из того же списка, что и плашка (EN/RU/UA...), а не по длинному названию
                const dev = list.find(k => k.name === kb)
                const name = dev && root.layouts[dev.active_layout_index] ? root.layouts[dev.active_layout_index] : root.pendingLayout
                root.pendingKb = ""
                if (known.length && !known.includes(kb)) return   // устройство только что подключили
                if (name === root.layoutName) return               // раскладка не сменилась
                root.layoutName = name
                root.showInput()
            }
        }
    }
    function showInput() {
        // мышь недавно двигалась — плашка у курсора, иначе — ASCII-окно снизу;
        // в полноэкранном окне (игры: мышь двигается всегда) плашки у курсора нет
        const fs = !!(ToplevelManager.activeToplevel && ToplevelManager.activeToplevel.fullscreen);
        if (!fs && Date.now() - root.lastMouseMove < root.mouseRecentMs && Date.now() > root.clickSwitchUntil) {
            hideTimer.restart()
            cursor.running = true
        } else {
            root.osdMode = "input"
            root.osdShown = true
            if (!osdHit.containsMouse) osdTimer.restart()
        }
    }

    // ---- следим, двигалась ли мышь ----
    readonly property int mouseRecentMs: 1500
    property real lastMouseMove: 0
    property string lastPos: ""
    Process {
        running: true
        command: ["sh", "-c", "while sleep 0.25; do hyprctl cursorpos; done"]
        stdout: SplitParser {
            onRead: data => {
                if (data !== root.lastPos) {
                    if (root.lastPos !== "") root.lastMouseMove = Date.now()
                    root.lastPos = data
                }
            }
        }
    }

    // ---- список раскладок основной клавиатуры (kb_layout = "us,ru") ----
    readonly property var codeShort: ({ "us": "EN", "ru": "RU", "rs": "SR" })
    property var layouts: []
    // основная клавиатура, а если Hyprland ни одну не пометил main — первая
    function applyLayouts(list) {
        const kb = list.find(k => k.main) || list[0]
        if (!kb || !kb.layout) return
        const l = kb.layout.split(",").map(c => root.codeShort[c.trim()] || c.trim().toUpperCase()).filter(c => c)
        if (JSON.stringify(l) !== JSON.stringify(root.layouts)) root.layouts = l
        if (!root.layoutName) root.layoutName = l[kb.active_layout_index] ?? (root.short[kb.active_keymap] ?? kb.active_keymap)
    }
    Process {
        id: layoutsProc
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.applyLayouts(JSON.parse(text).keyboards || []) } catch (e) {} }
        }
    }

    // проверка: qs ipc call layout osd
    //          qs ipc call layout tiling scrolling
    IpcHandler {
        target: "layout"
        function osd(): void { root.osdMode = "input"; root.osdShown = true; osdTimer.restart() }
        // зовётся из hyprland.lua (SUPER+W) с новым тайлинг-лейаутом
        function tiling(name: string): void {
            root.tilingName = name.toUpperCase()
            root.osdMode = "tiling"
            root.osdShown = true
            if (!osdHit.containsMouse) osdTimer.restart()
        }
    }

    // ---- тайлинг-лейауты (dwindle / scrolling) ----
    readonly property var tilingLayouts: ["DWINDLE", "SCROLLING"]
    property string tilingName: ""

    // ---- ASCII-окно снизу: раскладка клавиатуры (input) или тайлинг-лейаут (tiling) ----
    property string osdMode: "input"
    readonly property var osdItems: osdMode === "tiling" ? tilingLayouts : layouts
    readonly property string osdActive: osdMode === "tiling" ? tilingName : layoutName
    readonly property string osdTitle: osdMode === "tiling" ? "[ LAYOUT ]" : "[ INPUT ]"
    onOsdModeChanged: if (osdShown) osd.replay()
    property bool osdShown: false
    Timer { id: osdTimer; interval: 1400; onTriggered: root.osdShown = false }

    // окно [ LAYOUT ] открыто и сменился воркспейс — подтягиваем его настоящий лейаут
    Process {
        id: wsLayoutQuery
        command: ["hyprctl", "activeworkspace", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const l = JSON.parse(text).tiledLayout
                    if (l && root.tilingLayouts.includes(l.toUpperCase())) root.tilingName = l.toUpperCase()
                } catch (e) {}
            }
        }
    }
    function refreshTiling() { if (osdShown && osdMode === "tiling") { wsLayoutQuery.running = false; wsLayoutQuery.running = true } }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["workspacev2", "focusedmonv2", "moveworkspacev2"].includes(event.name)) root.refreshTiling()
        }
    }

    // клик по пункту в окне снизу: раскладка клавиатуры или тайлинг-лейаут активного воркспейса
    property real clickSwitchUntil: 0
    function pick(i) {
        if (osdMode === "tiling") {
            const name = tilingLayouts[i].toLowerCase()
            Quickshell.execDetached(["hyprctl", "eval",
                `local ws = hl.get_active_workspace(); if ws then hl.workspace_rule({ workspace = tostring(ws.name), layout = "${name}" }) end`])
            tilingName = tilingLayouts[i]
        } else {
            clickSwitchUntil = Date.now() + 1500   // курсор только что двигался, но показывать надо окно, а не плашку
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(i)])
        }
    }

    PanelWindow {
        id: osd
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { bottom: true }
        margins { bottom: 70 + Math.round(osdStack.lift) }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-layout-osd"
        // окно громкости стоит там же: кто показался раньше — плавно поднимается (common/OsdStack.qml)
        OsdStack {
            id: osdStack
            name: "layout"; peerName: "volume"
            on: osd.mapped
            active: root.osdShown
            h: osd.implicitHeight
        }
        // пока окно открыто — ловит мышь (клик по пунктам), при закрытии снова сквозное
        mask: Region { item: root.osdShown ? osdHit : null }
        color: "transparent"
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно
        Component { id: osdFx; ThemeFx { spot: osdSpot; itemX: (osd.screen.width - osd.width) / 2; screenW: osd.screen.width } }
        Binding { target: osd.contentItem.layer; property: "effect"; value: osdFx }
        Binding { target: osd.contentItem.layer; property: "enabled"; value: Theme.fxActive && osd.visible }
        // видимость держим сами, чтобы окно жило до конца анимации закрытия
        property bool mapped: false
        visible: mapped

        Text { id: probe; visible: false; text: "M".repeat(100); font.family: Settings.mono; font.pixelSize: 16; font.bold: true; renderType: Text.NativeRendering }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 10

        // средняя строка: "|  " + " EN " + "  " + " RU " + "  |"
        readonly property var items: root.osdItems
        readonly property int cell: 4 + items.reduce((m, l) => Math.max(m, l.length), 2)
        readonly property int gap: 2
        readonly property int cols: Math.max(20, 10 + items.length * cell + (items.length - 1) * gap)
        readonly property int activeIdx: Math.max(0, items.indexOf(root.osdActive))
        readonly property string mid: {
            const items = osd.items.map(l => ("  " + l + "  ").padEnd(cell)).join(" ".repeat(gap))
            const inner = cols - 2
            const left = Math.floor((inner - items.length) / 2)
            return "|" + " ".repeat(left) + items + " ".repeat(inner - left - items.length) + "|"
        }
        readonly property int itemsStart: 1 + Math.floor((cols - 2 - (items.length * cell + (items.length - 1) * gap)) / 2)
        readonly property var lines: [
            "+-" + root.osdTitle + "-".repeat(Math.max(1, cols - 3 - root.osdTitle.length)) + "+",
            mid,
            "+" + "-".repeat(cols - 2) + "+"
        ]

        implicitWidth: Math.ceil(cols * cw)
        implicitHeight: lines.length * lh
        // фон: плотность — по тому, что на экране ровно под окном (common/SpotDens.qml)
        SpotDens {
            id: osdSpot
            key: "layout"; screen: osd.screen
            on: root.osdShown
            rect: [(osd.screen.width - osd.implicitWidth) / 2, osd.screen.height - 70 - osdStack.target - osd.implicitHeight, osd.implicitWidth, osd.implicitHeight]
        }

        readonly property string glitch: "#%&@$*+=/\\<>01"
        function scramble(str, p) {
            return Fx.scramble(str, p, "layoutpopup")   // общий пресет: common/Fx.qml
        }

        // анимация: строки из шума, потом рамка -> белая линия
        property real shown: 0
        property real morph: 0
        function progress(i) { return Math.max(0, Math.min(1, (shown - i) / 3)) }
        // открыть заново с нуля (смена режима, пока окно показано)
        function replay() { closeAnim.stop(); openAnim.restart() }
        Connections {
            target: root
            function onOsdShownChanged() {
                if (root.osdShown) {
                    if (closeAnim.running) {
                        // закрытие прервано: доигрываем открытие с текущего места
                        closeAnim.stop()
                        resumeAnim.restart()
                    } else if (!osd.mapped) openAnim.restart()
                    osd.mapped = true
                } else {
                    openAnim.stop(); resumeAnim.stop()
                    closeAnim.restart()
                }
            }
        }
        SequentialAnimation {
            id: openAnim
            ScriptAction { script: { osd.shown = 0; osd.morph = 0 } }
            ParallelAnimation {
                NumberAnimation { target: osd; property: "shown"; to: 6; duration: Fx.revealMs }
                SequentialAnimation {
                    PauseAnimation { duration: Fx.revealMs * (6 - Fx.morphLead) / 6 }
                    NumberAnimation { target: osd; property: "morph"; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
                }
            }
        }
        SequentialAnimation {
            id: resumeAnim
            ParallelAnimation {
                NumberAnimation { target: osd; property: "shown"; to: 6; duration: Fx.revealMs * (6 - osd.shown) / 6 }
                SequentialAnimation {
                    PauseAnimation { duration: Math.max(0, Fx.revealMs * (6 - Fx.morphLead - osd.shown) / 6) }
                    NumberAnimation { target: osd; property: "morph"; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
                }
            }
        }
        // зеркало открытия: линия обратно в ASCII-рамку, потом строки уходят в шум
        SequentialAnimation {
            id: closeAnim
            // линия втягивается и строки уходят в шум одновременно
            ParallelAnimation {
                NumberAnimation { target: osd; property: "morph"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                NumberAnimation { target: osd; property: "shown"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            }
            ScriptAction { script: if (!root.osdShown) osd.mapped = false }
        }

        // пункт под курсором (-1 — мимо)
        function itemAt(x) {
            const c = x / cw - itemsStart
            const i = Math.floor(c / (cell + gap))
            return i >= 0 && i < items.length && c - i * (cell + gap) < cell ? i : -1
        }
        readonly property int hoverIdx: osdHit.containsMouse && osdHit.mouseY >= lh && osdHit.mouseY < 2 * lh ? itemAt(osdHit.mouseX) : -1

        Item {
            id: osdBox
            anchors.fill: parent

            Rectangle {   // фон ужимается до линии после морфинга
                readonly property real m: osd.morph
                x: (osd.cw / 2) * m; y: (osd.lh / 2) * m
                width: parent.width - 2 * x
                height: Math.min(3, Math.ceil(osd.shown)) * osd.lh - 2 * y
                color: Theme.bg(0.6, osdSpot)
                radius: Theme.radiusFor(width, height) * m    // скругление как у окон Hyprland
            }

            // плашка под активной раскладкой
            Rectangle {
                y: osd.lh + 3
                height: osd.lh - 6
                width: osd.cell * osd.cw
                x: (osd.itemsStart + osd.activeIdx * (osd.cell + osd.gap)) * osd.cw
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                color: Theme.ink("#e6e6e6")
                visible: osd.progress(1) >= 1
            }

            Column {
                Repeater {
                    model: osd.lines.length
                    Item {
                        required property int index
                        width: osd.width; height: osd.lh
                        readonly property real p: osd.progress(index)
                        readonly property string full: osd.lines[index]
                        visible: p > 0
                        // рамка (всё кроме букв) гаснет при морфинге
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: osd.scramble(index === 1 ? full.replace(/[A-Z]/g, " ") : full, p)
                            opacity: 1 - Fx.asciiFade(osd.morph)
                            color: Theme.ink("#e6e6e6")
                            font.family: Settings.mono; font.pixelSize: 16; font.bold: true
                            renderType: Text.NativeRendering
                        }
                        // буквы раскладок: активная чёрная на плашке
                        Repeater {
                            model: index === 1 ? osd.items : []
                            Text {
                                required property var modelData
                                required property int index
                                anchors.verticalCenter: parent.verticalCenter
                                x: (osd.itemsStart + index * (osd.cell + osd.gap) + 2) * osd.cw
                                text: osd.scramble(modelData, parent.p)
                                color: index === osd.activeIdx && parent.p >= 1 ? "#000000"
                                     : index === osd.hoverIdx && parent.p >= 1 ? Theme.ink("#e6e6e6") : Theme.ink("#8a8a8a")
                                Behavior on color { ColorAnimation { duration: 120 } }
                                font.family: Settings.mono; font.pixelSize: 16; font.bold: true
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }
            }

            // белая линия по периметру с разрывом под заголовком
            Shape {
                id: osdLine
                anchors.fill: parent
                visible: osd.morph > 0
                preferredRendererType: Shape.CurveRenderer
                Corners { x0: osdLine.x0; y0: osdLine.y0; x1: osdLine.x1; y1: osdLine.y1; on: osd.morph }
                readonly property real x0: Math.round(osd.cw / 2) + 0.5
                readonly property real y0: Math.round(osd.lh / 2) + 0.5
                readonly property real x1: osd.width - x0
                readonly property real y1: osd.height - y0
                readonly property real tx0: 2 * osd.cw - 3
                readonly property real tx1: tx0 + osdTitle.implicitWidth + 6
                readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                ShapePath {
                    strokeColor: Theme.ink("#e6e6e6"); strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [osdLine.per + 2, osdLine.per + 2]
                    dashOffset: (osdLine.per + 2) * (1 - osd.morph)
                    startX: osdLine.tx1; startY: osdLine.y0
                    // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                    PathPolyline { path: Theme.roundRectPath(osdLine.x0, osdLine.y0, osdLine.x1, osdLine.y1, Theme.radiusFor(osdLine.x1 - osdLine.x0, osdLine.y1 - osdLine.y0), osdLine.tx0, osdLine.tx1) }
                }
            }
            Rectangle {
                visible: osd.morph > 0
                opacity: osd.morph
                x: 2 * osd.cw
                width: osdTitle.implicitWidth; height: osd.lh
                color: "transparent"
                Rectangle {   // подложка только над рамкой: ниже уже есть фон, второй слой темнил бы половину подписи
                    width: parent.width; height: Math.round(osd.lh / 2)
                    color: Theme.bg(0.6, osdSpot)
                }
                Text {
                    id: osdTitle
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.osdTitle
                    color: Theme.ink("#e6e6e6")
                    font.family: Settings.mono; font.pixelSize: 16; font.bold: true
                    renderType: Text.NativeRendering
                }
            }
        }

        MouseArea {
            id: osdHit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: osd.hoverIdx >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            // пока курсор над окном — не прячем
            onContainsMouseChanged: if (containsMouse) osdTimer.stop(); else if (root.osdShown) osdTimer.restart()
            onClicked: if (osd.hoverIdx >= 0) root.pick(osd.hoverIdx)
        }
    }

    Process {
        id: cursor
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                // после срабатывания таймера скрытия позицию не трогаем
                if (!hideTimer.running) return
                const p = JSON.parse(text)
                const m = Hyprland.focusedMonitor
                root.cx = p.x - m.x
                root.cy = p.y - m.y
                root.shown = true
            }
        }
    }

    // через 0.8 с после последнего переключения начинаем гасить плашку
    Timer {
        id: hideTimer
        interval: 2400
        onTriggered: root.shown = false
    }

    // пока плашка показана, обновляем позицию курсора
    Timer {
        interval: 16
        repeat: true
        running: root.shown
        onTriggered: if (!cursor.running) cursor.running = true
    }

    PanelWindow {
        id: popup
        // окно живёт, пока идёт анимация закрытия
        property bool mapped: false
        visible: mapped
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; left: true }
        margins { left: root.cx + 14; top: root.cy + 14 }

        implicitWidth: label.implicitWidth + 24
        implicitHeight: label.implicitHeight + 10
        SpotDens {
            id: popupSpot
            key: "layoutTag"; screen: popup.screen
            on: root.shown
            rect: [root.cx + 14, root.cy + 14, popup.implicitWidth, popup.implicitHeight]
        }
        color: "transparent"
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно
        Component { id: popupFx; ThemeFx { spot: popupSpot; itemX: root.cx + 14; screenW: popup.screen.width } }
        Binding { target: popup.contentItem.layer; property: "effect"; value: popupFx }
        Binding { target: popup.contentItem.layer; property: "enabled"; value: Theme.fxActive && popup.visible }

        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        mask: Region {}   // пустая маска: окно не ловит клики и наведение

        // ---- стиль как у бара: Terminus, полупрозрачный чёрный, белая линия, "шум" ----
        readonly property string glitch: "#%&@$*+=/\\<>01"
        function scramble(str, p) {
            return Fx.scramble(str, p, "layoutpopup");   // общий пресет: common/Fx.qml
        }

        // shownName — то, что сейчас на плашке; prevName уезжает вверх при смене
        property string shownName: root.layoutName
        property string prevName: ""
        property real t: 1          // прогресс смены раскладки 0..1
        property real frame: 0      // прорисовка рамки 0..1
        onShownNameChanged: if (mapped) { switchAnim.restart(); } else prevName = ""
        NumberAnimation {
            id: switchAnim
            target: popup; property: "t"; from: 0; to: 1; duration: 300; easing.type: Easing.OutCubic
            onFinished: popup.prevName = popup.shownName
        }
        // при каждом новом появлении: рамка рисуется, буквы проявляются
        Connections {
            target: root
            function onShownChanged() {
                if (root.shown) {
                    if (outroAnim.running || !popup.mapped) {
                        outroAnim.stop(); popup.prevName = ""; introAnim.restart();
                    }
                    popup.mapped = true;
                } else {
                    introAnim.stop(); switchAnim.stop();
                    outroAnim.restart();
                }
            }
        }
        // закрытие: рамка стирается, буквы уходят в шум, фон сворачивается — всё разом
        ParallelAnimation {
            id: outroAnim
            NumberAnimation { target: popup; property: "frame"; to: 0; duration: 300; easing.type: Easing.InOutCubic }
            NumberAnimation { target: popup; property: "t"; to: 0; duration: 300 }
            onFinished: if (!root.shown) popup.mapped = false
        }
        ParallelAnimation {
            id: introAnim
            NumberAnimation { target: popup; property: "frame"; from: 0; to: 1; duration: 380; easing.type: Easing.InOutCubic }
            NumberAnimation { target: popup; property: "t"; from: 0; to: 1; duration: 320 }
        }

        Item {
            id: box
            anchors.fill: parent

            // фон разворачивается/сворачивается вместе с рамкой
            Rectangle {
                width: parent.width * Math.min(1, popup.frame * 1.6)
                height: parent.height
                color: Theme.bg(0.6, popupSpot)
                radius: Theme.radiusFor(width, height)    // скругление как у окон Hyprland
            }

            // белая линия по периметру прорисовывается (dash-трюк)
            Shape {
                id: frameShape
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                Corners { on: popup.frame }
                readonly property real w: width - 1
                readonly property real h: height - 1
                readonly property real per: 2 * (w + h)
                ShapePath {
                    strokeColor: Theme.ink("#e6e6e6")
                    strokeWidth: 1
                    fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [frameShape.per + 2, frameShape.per + 2]
                    dashOffset: (frameShape.per + 2) * (1 - popup.frame)
                    startX: 0.5 + Theme.radiusFor(frameShape.w, frameShape.h); startY: 0.5
                    PathPolyline { readonly property real rr: Theme.radiusFor(frameShape.w, frameShape.h)
                                   path: Theme.roundRectPath(0.5, 0.5, 0.5 + frameShape.w, 0.5 + frameShape.h, rr, 0.5 + rr, 0.5 + rr) }
                }
            }

            Item {
                anchors.fill: parent
                clip: true
                Text {   // старая раскладка уезжает вверх
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2 - popup.t * 14
                    text: popup.prevName
                    visible: switchAnim.running
                    opacity: 1 - popup.t
                    color: Theme.ink("#8a8a8a")
                    font.family: Settings.mono
                    font.pixelSize: 16
                    font.bold: true
                    renderType: Text.NativeRendering
                }
                Text {   // новая въезжает снизу из шума
                    id: label
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2 + (switchAnim.running ? (1 - popup.t) * 14 : 0)
                    text: popup.scramble(popup.shownName, popup.t)
                    color: Theme.ink("#e6e6e6")
                    font.family: Settings.mono
                    font.pixelSize: 16
                    font.bold: true
                    font.hintingPreference: Font.PreferFullHinting
                    renderType: Text.NativeRendering
                }
            }
        }
    }
}