import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../common"

// ИИ-чат Glyph: окно выпадает слева под баром, как словарь.
// Открыть: Super+I | кнопка в баре | qs ipc call ai toggle
// Бэкенд: launcher/ai.py (Claude через официальный SDK или локальный сервер), ключ — secrets/ai.json (600).
// Клавиши: Enter отправить, Ctrl+V вставить, Ctrl+L новый диалог, Ctrl+P провайдер, Esc закрыть / назад.
Scope {
    id: root
    readonly property string fontName: Settings.mono
    readonly property string serif: Settings.serif
    readonly property color fgColor: "#e6e6e6"
    readonly property color dimColor: "#6e6e6e"
    readonly property int panelW: 660

    property bool open: false
    property real p: 0
    // анимация — как у меню бара (образец — bar/ModBar.qml menuPopup): открытие — окно разворачивается
    // сверху вниз, строки проявляются (rv), под конец дорисовывается рамка (p); закрытие — то же обратно
    property real roll: 1
    property real rv: 0
    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: root; property: "roll"; from: 0; to: 1; duration: Fx.revealMs }
        NumberAnimation { target: root; property: "rv"; from: 0; to: 1; duration: Fx.revealMs }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(Fx.revealMs * 0.8) }
            NumberAnimation { target: root; property: "p"; from: 0; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        }
    }
    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "roll"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "rv"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            NumberAnimation { target: root; property: "p"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
        }
        ScriptAction { script: { root.roll = 1; } }
    }
    function show() { if (open) return; open = true; hideAnim.stop(); roll = 0; rv = 0; p = 0; showAnim.restart(); refreshStatus(); }
    function hide() { if (!open) return; showAnim.stop(); hideAnim.restart(); open = false; }
    function toggle() { open ? hide() : show(); }

    GlobalShortcut { appid: "qs"; name: "ai"; onPressed: root.toggle() }
    IpcHandler {
        target: "ai"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
        function ask(q: string): void { root.show(); root.send(q); }
        function setup(): void { root.show(); root.startSetup(); }
        function state(): string { return JSON.stringify({ open: root.open, busy: root.busy, step: root.step, n: root.chat.length }); }
    }

    // ---------------- состояние ----------------
    property string input: ""
    property var chat: []              // [{role, content}] — что видно в окне (и уходит в историю)
    property string streaming: ""      // ответ, который сейчас печатается
    property string err: ""
    property bool busy: false
    property var status: ({})
    // мастер провайдера: "" | pick | key | host | model
    property string step: ""
    property var draft: ({})
    property var models: []
    property bool modelsBusy: false
    property string modelsErr: ""
    property int sel: 0
    property bool blinkOn: true
    Timer { interval: 530; running: root.open; repeat: true; onTriggered: root.blinkOn = !root.blinkOn }

    readonly property string provLabel: {
        const st = status;
        if (st.provider === "claude") return "Claude · " + (st.model || "claude-opus-5-5");
        if (st.provider === "local") return "local · " + (st.model || "?") + " @ " + (st.host || "127.0.0.1") + ":" + (st.port || "");
        return "not set up";
    }
    readonly property string script: Quickshell.shellDir + "/launcher/ai.py"
    function cmd(c) {
        return ["sh", "-c", 'P="$HOME/.local/share/glyph/venv/bin/python"; [ -x "$P" ] || P=python3; exec "$P" "$@"', "sh", script, c];
    }
    function refreshStatus() { statusProc.running = true; }

    // строки списка в мастере
    readonly property var stepRows: {
        const q = input.trim().toLowerCase();
        if (step === "pick") return [
            { v: "claude", label: "Claude API", desc: "Anthropic API key" },
            { v: "ollama", label: "Local — Ollama", desc: "host:port" },
            { v: "openai", label: "Local — OpenAI-compatible", desc: "llama.cpp · LM Studio · vLLM" } ];
        if (step === "model") return models.filter(m => !q || m.toLowerCase().includes(q)).map(m => ({ v: m, label: m, desc: m === "claude-opus-5-5" ? "default" : "" }));
        return [];
    }
    readonly property string stepText: {
        switch (step) {
        case "pick": return "1 / 3 · where answers come from.  ↑↓ choose, Enter.";
        case "key": return "2 / 3 · paste the Anthropic API key (Ctrl+V) and press Enter." + (status.provider === "claude" && status.hasKey ? "  Empty — keep the current key." : "")
                           + "\nStored only in ~/.config/quickshell/secrets/ai.json (600), sent only to the Anthropic API.";
        case "host": return "2 / 3 · host:port of the server, Enter.  Empty — " + defHost();
        case "model": return modelsBusy ? "3 / 3 · loading models…" : modelsErr ? "! " + modelsErr + "   (Esc — back)" : "3 / 3 · pick a model, type to filter.";
        }
        return "";
    }
    function defHost() { return "127.0.0.1:" + (draft.kind === "ollama" ? "11434" : "8080"); }

    function startSetup() { draft = ({}); step = "pick"; input = ""; sel = 0; modelsErr = ""; }
    function back() {
        if (step === "model") { step = draft.provider === "claude" ? "key" : "host"; input = ""; }
        else if (step === "key" || step === "host") { step = "pick"; input = ""; sel = 0; }
        else { step = ""; input = ""; }
    }
    function enter() {
        if (step === "pick") {
            const r = stepRows[sel]; if (!r) return;
            draft = r.v === "claude" ? { provider: "claude" } : { provider: "local", kind: r.v };
            step = r.v === "claude" ? "key" : "host"; input = "";
        } else if (step === "key") {
            draft = Object.assign({}, draft, { key: input.trim() }); loadModels();
        } else if (step === "host") {
            const q = input.trim() || defHost();
            const m = q.replace(/^https?:\/\//, "").match(/^([^:\/]+)(?::(\d+))?/);
            if (!m) return;
            draft = Object.assign({}, draft, { host: m[1], port: m[2] || defHost().split(":")[1] });
            loadModels();
        } else if (step === "model") {
            const r = stepRows[sel]; if (!r) return;
            const conf = Object.assign({}, draft, { model: r.v });
            saveProc.input = JSON.stringify(conf);
            saveProc.command = cmd("save");
            saveProc.running = true;
            Settings.set("launcher", "aiProvider", conf.provider);
            Settings.set("launcher", "aiModel", r.v);
            step = ""; draft = ({}); input = "";
        } else send(input);
    }
    function loadModels() {
        step = "model"; input = ""; sel = 0; models = []; modelsErr = ""; modelsBusy = true;
        modelsProc.input = JSON.stringify(draft);
        modelsProc.command = cmd("models");
        modelsProc.running = true;
    }
    function send(q) {
        q = String(q || "").trim();
        if (!q) return;
        if (!status.provider) { startSetup(); return; }
        if (busy) return;
        input = ""; err = ""; streaming = ""; busy = true;
        chat = chat.concat([{ role: "user", content: q }]);
        // история: последние 4 обмена, длинные ответы обрезаны
        const hist = chat.slice(-9).map(m => ({ role: m.role, content: String(m.content).slice(0, 20000) }));
        askProc.input = JSON.stringify({ messages: hist });
        askProc.command = cmd("ask");
        askProc.running = true;
    }
    function stop() { if (busy) askProc.running = false; }
    function newChat() { stop(); chat = []; streaming = ""; err = ""; }
    function paste() { pasteProc.running = true; }

    // ---------------- процессы ----------------
    AiProcess {
        id: askProc
        stdout: SplitParser {
            onRead: line => {
                let d; try { d = JSON.parse(line); } catch (e) { return; }
                if (d.t === "delta") root.streaming += d.text;
                else if (d.t === "error") { root.err = d.msg; if (d.setup) root.startSetup(); }
            }
        }
        onExited: {
            stdinEnabled = true;
            if (root.streaming) root.chat = root.chat.concat([{ role: "assistant", content: root.streaming }]);
            else if (root.chat.length && root.chat[root.chat.length - 1].role === "user")
                root.chat = root.chat.slice(0, -1);   // ответа не было — вопрос не держим в истории (виден в ошибке)
            root.streaming = ""; root.busy = false;
        }
    }
    AiProcess {
        id: modelsProc
        stdout: SplitParser {
            onRead: line => {
                let d; try { d = JSON.parse(line); } catch (e) { return; }
                if (d.t === "models") root.models = d.list || [];
                else if (d.t === "error") root.modelsErr = d.msg;
            }
        }
        onExited: {
            stdinEnabled = true; root.modelsBusy = false;
            if (!root.modelsErr && !root.models.length) root.modelsErr = "no models found";
            const i = root.models.indexOf("claude-opus-5-5"); if (i >= 0) root.sel = i;
        }
    }
    AiProcess { id: saveProc; onExited: { stdinEnabled = true; root.refreshStatus(); } }
    Process {
        id: statusProc
        command: root.cmd("status")
        stdout: SplitParser { onRead: line => { try { const d = JSON.parse(line); if (d.t === "status") root.status = d; } catch (e) {} } }
    }
    Process {   // вставка: только по Ctrl+V
        id: pasteProc
        command: ["wl-paste", "-n", "-t", "text"]
        stdout: StdioCollector { onStreamFinished: root.input += this.text.replace(/\r/g, "") }
    }

    // ---------------- окно ----------------
    PanelWindow {
        id: win
        visible: root.open || hideAnim.running
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-ai"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Component { id: winFx; ThemeFx { itemX: 0; screenW: win.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }
        color: "transparent"
        // окно ловит клики только по панели, остальное — сквозь (как меню бара: клик мимо закрывает)
        mask: Region { item: root.open ? fullArea : panel }
        Item { id: fullArea; anchors.fill: parent }

        MouseArea { anchors.fill: parent; onClicked: root.hide() }

        Item {
            id: keys
            focus: root.open
            Keys.onPressed: e => {
                if (!root.open) { e.accepted = true; return; }
                const k = e.key, ctrl = (e.modifiers & Qt.ControlModifier) !== 0;
                const list = root.step === "pick" || root.step === "model";
                if (k === Qt.Key_Escape) { if (root.step) root.back(); else if (root.busy) root.stop(); else root.hide(); }
                else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.enter();
                else if (ctrl && k === Qt.Key_V) root.paste();
                else if (ctrl && k === Qt.Key_L) root.newChat();
                else if (ctrl && k === Qt.Key_P) root.startSetup();
                else if (ctrl && k === Qt.Key_U) root.input = "";
                else if (list && (k === Qt.Key_Down || k === Qt.Key_Tab)) root.sel = Math.min(root.stepRows.length - 1, root.sel + 1);
                else if (list && (k === Qt.Key_Up || k === Qt.Key_Backtab)) root.sel = Math.max(0, root.sel - 1);
                else if (!list && (k === Qt.Key_Up || k === Qt.Key_PageUp)) chatFlick.contentY = Math.max(0, chatFlick.contentY - (k === Qt.Key_PageUp ? chatFlick.height * 0.8 : 40));
                else if (!list && (k === Qt.Key_Down || k === Qt.Key_PageDown)) chatFlick.contentY = Math.min(Math.max(0, chatFlick.contentHeight - chatFlick.height), chatFlick.contentY + (k === Qt.Key_PageDown ? chatFlick.height * 0.8 : 40));
                else if (k === Qt.Key_Backspace) root.input = ctrl ? root.input.replace(/\S*\s*$/, "") : root.input.slice(0, -1);
                else if (e.text && e.text.length === 1 && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                    if (root.step === "pick") return;
                    root.input += e.text;
                    if (root.step === "model") root.sel = 0;
                }
                else return;
                root.blinkOn = true;
                e.accepted = true;
            }
        }

        Item {
            id: panel
            x: 12
            y: 34
            width: root.panelW
            // высота под содержимое, но не больше 70% экрана; растёт плавно
            readonly property real wantH: Math.min(win.height * 0.7, head.y + head.height + 20 + body.wantH + inputBox.height + 22)
            property real openH: wantH
            Behavior on openH { NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing } }
            height: root.roll >= 1 ? openH : Math.max(2, Math.round(openH * root.roll))
            clip: root.roll < 1
            MouseArea { anchors.fill: parent; onClicked: keys.forceActiveFocus() }

            Rectangle { width: parent.width; height: parent.height; color: Theme.bg(0.6); radius: Theme.radiusFor(width, height) }
            Shape {
                id: frame
                opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                // разрыв в верхней линии под заголовок — как у словаря
                readonly property real tx0: 14
                readonly property real tx1: tx0 + titleTag.implicitWidth + 6
                readonly property real per: 2 * (width + height) - (tx1 - tx0)
                ShapePath {
                    strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: root.p >= 1 ? ShapePath.SolidLine : ShapePath.DashLine
                    dashPattern: [frame.per + 2, frame.per + 2]
                    dashOffset: (frame.per + 2) * (1 - root.p)
                    startX: frame.tx1; startY: 0.5
                    // контур со скруглением как у окон Hyprland (0 — прямые углы)
                    PathPolyline { path: Theme.roundRectPath(0.5, 0.5, frame.width - 0.5, frame.height - 0.5,
                                                             Theme.radiusFor(frame.width, frame.height), frame.tx0, frame.tx1) }
                }
            }
            Repeater {   // уголки-скобки
                model: Theme.hyprRounding > 0 ? 0 : 4   // уголки-скобки — только у квадратных окон: при скруглении Hyprland их нет
                Item {
                    required property int index
                    readonly property bool r: index % 2 === 1
                    readonly property bool b: index > 1
                    x: r ? panel.width - 12 : -2; y: b ? panel.height - 12 : -2
                    width: 14; height: 14
                    Rectangle { x: parent.r ? 12 : 0; y: 0; width: 2; height: 14; color: "#ffffff"; opacity: Fx.frameOpacity }
                    Rectangle { x: 0; y: parent.b ? 12 : 0; width: 14; height: 2; color: "#ffffff"; opacity: Fx.frameOpacity }
                }
            }

            // заголовок — вне обрезки окна: при разворачивании (roll) окно режется по своему краю,
            // а заголовок висит над ним на линии рамки (как у лаунчера)
            Item {
                parent: panel.parent
                x: panel.x; y: panel.y; z: panel.z + 5
                width: panel.width; height: panel.height
                opacity: panel.opacity; visible: panel.visible
                // заголовок на линии — как «[ RUN ]» у лаунчера: 16 px и своя подложка над рамкой
                Rectangle {
                    x: titleTag.x - 3
                    y: titleTag.y
                    z: 2
                    width: titleTag.width + 6
                    height: -titleTag.y
                    topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius   // верх — по скруглению Hyprland
                    color: Theme.bg(0.6)
                }
                Text {
                    id: titleTag
                    x: frame.tx0 + 3
                    y: -Math.round(implicitHeight / 2)
                    z: 3
                    text: Fx.scramble("[ " + (root.step ? "AI SETUP" : "AI  " + root.provLabel).toUpperCase() + " ]", root.rv, "aiTag")
                    color: root.fgColor
                    font.family: root.fontName; font.pixelSize: 16; font.bold: true
                    font.hintingPreference: Font.PreferFullHinting
                    renderType: Text.NativeRendering
                }
            }

            // поле ввода сверху, как у словаря: «>» + жирный Terminus 24
            Item {
                id: head
                x: 24; y: 20
                width: panel.width - 48
                height: 34
                Text {
                    id: promptT
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.step === "model" ? "filter" : root.step === "key" ? "key" : root.step === "host" ? "host" : ">"
                    color: root.dimColor
                    font.family: root.fontName; font.bold: true; font.pixelSize: 24
                    renderType: Text.NativeRendering
                }
                Text {
                    id: inText
                    x: promptT.implicitWidth + 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x
                    elide: Text.ElideLeft
                    color: "#ffffff"
                    font.family: root.fontName; font.bold: true; font.pixelSize: 24
                    renderType: Text.NativeRendering
                    // ключ при вводе скрыт
                    text: Fx.scramble(root.step === "key" ? "•".repeat(root.input.length) : root.input, root.rv, "aiIn")
                    Rectangle {   // курсор
                        visible: root.blinkOn && root.step !== "pick"
                        x: Math.min(inText.width - 2, inText.contentWidth + 2)
                        y: 4; width: 2; height: parent.height - 8
                        color: root.fgColor
                    }
                }
                Rectangle {   // тонкая линия под вводом
                    y: parent.height + 6
                    width: parent.width * root.p; height: 1
                    color: "#55ffffff"
                }
            }

            // ---- тело: диалог или шаг мастера ----
            Item {
                id: body
                x: 24
                y: head.y + head.height + 20
                width: panel.width - 48
                height: panel.openH - y - inputBox.height - 22
                readonly property real wantH: root.step ? setupCol.implicitHeight : Math.max(60, chatCol.implicitHeight)

                Flickable {
                    id: chatFlick
                    anchors.fill: parent
                    visible: !root.step
                    contentHeight: chatCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    property bool follow: true
                    onMovementEnded: follow = contentY >= contentHeight - height - 4
                    onContentHeightChanged: if (follow && contentHeight > height) contentY = contentHeight - height
                    Column {
                        id: chatCol
                        width: chatFlick.width
                        spacing: 12
                        Text {
                            visible: root.chat.length === 0 && !root.busy
                            width: parent.width
                            wrapMode: Text.Wrap
                            color: root.dimColor
                            font.family: root.fontName; font.pixelSize: 14
                            text: root.status.provider ? "ask anything. follow-up questions remember the conversation until ctrl+l."
                                                       : "AI is not set up yet — press Enter or ctrl+p to choose a provider."
                        }
                        Repeater {
                            model: root.chat
                            Text {
                                required property var modelData
                                readonly property bool me: modelData.role === "user"
                                width: chatCol.width
                                wrapMode: Text.Wrap
                                textFormat: me ? Text.PlainText : Text.MarkdownText
                                color: me ? "#ffffff" : root.fgColor
                                // вопрос — Terminus, как подписи словаря; ответ — пиксельный Times 32, как статья
                                font.family: me ? root.fontName : root.serif
                                font.bold: me
                                font.pixelSize: me ? 16 : 32
                                font.hintingPreference: Font.PreferFullHinting
                                renderType: Text.NativeRendering
                                lineHeightMode: Text.FixedHeight
                                lineHeight: me ? 20 : 24
                                text: me ? "> " + modelData.content : modelData.content
                                onLinkActivated: link => Quickshell.execDetached(["xdg-open", link])
                            }
                        }
                        Text {   // ответ, который сейчас печатается
                            visible: root.busy
                            width: chatCol.width
                            wrapMode: Text.Wrap
                            textFormat: Text.MarkdownText
                            color: root.fgColor
                            font.family: root.serif; font.pixelSize: 32
                            font.hintingPreference: Font.PreferFullHinting
                            renderType: Text.NativeRendering
                            lineHeightMode: Text.FixedHeight
                            lineHeight: 24
                            text: root.streaming ? root.streaming + (root.blinkOn ? " ▌" : "") : (root.blinkOn ? "thinking ▌" : "thinking")
                        }
                        Text {
                            visible: root.err !== ""
                            width: chatCol.width
                            wrapMode: Text.Wrap
                            color: "#ff7a7a"
                            font.family: root.fontName; font.pixelSize: 14
                            text: "! " + root.err
                        }
                    }
                }

                Column {
                    id: setupCol
                    visible: root.step !== ""
                    width: parent.width
                    spacing: 6
                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: root.dimColor
                        font.family: root.fontName; font.pixelSize: 14
                        text: root.stepText
                        bottomPadding: 6
                    }
                    Repeater {
                        model: root.stepRows.slice(0, 14)
                        Item {
                            id: sr
                            required property var modelData
                            required property int index
                            readonly property bool cur: index === root.sel
                            width: setupCol.width
                            height: 26
                            Rectangle {   // выбранная: плашка заезжает слева, текст чёрный
                                width: sr.cur ? parent.width : 0
                                height: parent.height
                                color: root.fgColor
                                Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                x: 8; anchors.verticalCenter: parent.verticalCenter
                                text: sr.modelData.label
                                color: sr.cur ? "#000000" : root.fgColor
                                font.family: root.fontName; font.pixelSize: 16
                            }
                            Text {
                                anchors.right: parent.right; anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: sr.modelData.desc
                                color: sr.cur ? "#333333" : root.dimColor
                                font.family: root.fontName; font.pixelSize: 13
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.sel = sr.index
                                onClicked: { root.sel = sr.index; root.enter(); }
                            }
                        }
                    }
                }
            }

            // ---- подсказка снизу, мелким Terminus ----
            Item {
                id: inputBox
                x: 24
                y: panel.openH - height - 10
                width: panel.width - 48
                height: 20
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.step ? "enter: choose   esc: back"
                                    : "enter: send   ctrl+v: paste   ctrl+l: new   ctrl+p: provider   esc: close"
                    color: root.dimColor
                    font.family: root.fontName; font.pixelSize: 12
                }
            }
        }
    }
}
