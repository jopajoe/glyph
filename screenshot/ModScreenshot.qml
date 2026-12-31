// Quickshell: скриншот области / окна / экрана.
// Работает фоном (в общей оболочке), снимок: qs ipc call screenshot shoot
// Оверлей создаётся по команде и целиком удаляется после снимка — без запуска qs с нуля каждый раз.
// Экран сначала "замораживается" (grim), выделение идёт по снимку.
//   наведение  — рамка плавно прилипает к окну под курсором, клик снимает окно
//   перетаскивание — своя область
//   Enter / Space — снять текущую рамку, F — весь экран, Esc / ПКМ — отмена
//   E (или Shift при отпускании выделения) — режим рисования: 1 карандаш, 2 прямоугольник, 3 стрелка,
//   C цвет, U / Ctrl+Z отмена штриха, Enter сохранить
//   T — режим текста: клик по окну или область — распознанный текст в буфер обмена (ocr.py, tesseract),
//   с Shift — ещё и открыть его в переводчике; T ещё раз — обратно к снимкам
// Результат: ~/Pictures/Screenshots/Screenshot_<дата>.png + буфер обмена + уведомление.
// Запись (wf-recorder): R — записать рамку (или экран), Shift+R — со звуком системы.
//   Остановка: Print ещё раз, клик по ● REC в баре или qs ipc call screenshot stopRec.
//   Видео: ~/Videos/Recordings/Rec_<дата>.mp4, путь к файлу — в буфер обмена (вставляется как файл).

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../common"

Scope {
    id: shell
    property bool shooting: false
    function finish() { shooting = false; }
    IpcHandler {
        target: "screenshot"
        // Print во время записи — остановить запись
        function shoot(): void { if (shell.recording) shell.stopRec(); else if (!shell.shooting) shell.shooting = true; }
        function cancel(): void { shell.finish(); }
        function stopRec(): void { shell.stopRec(); }
        function recScreen(): void { if (!shell.recording) shell.startRec(0, 0, 0, 0, false); }
    }

    // ================= запись экрана =================
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    property bool recording: false
    property real recStart: 0
    property var recGeo: null          // { x, y, w, h } в общих координатах; w = 0 — весь экран
    property string recPath: ""
    property bool recAudio: false
    property var recPending: null
    // состояние для бара (● REC 0:42): файл в XDG_RUNTIME_DIR, бар следит за ним
    FileView { id: recStateFile; path: shell.runDir + "/qs-rec.json"; printErrors: false }
    function writeState() {
        recStateFile.setText(JSON.stringify(recording ? { rec: true, start: recStart, audio: recAudio } : { rec: false }));
    }
    Component.onCompleted: writeState()

    function startRec(x, y, w, h, audio) {
        if (recording || recProc.running) return;
        // libx264 хочет чётные размеры
        w = Math.floor(w / 2) * 2; h = Math.floor(h / 2) * 2;
        recGeo = w >= 16 && h >= 16 ? { x: Math.round(x), y: Math.round(y), w: w, h: h } : null;
        recAudio = audio;
        recPath = Quickshell.env("HOME") + "/Videos/Recordings/Rec_" + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") + ".mp4";
        recPending = true;
        recDelay.restart();   // оверлей должен успеть исчезнуть, иначе попадёт в запись
    }
    Timer {
        id: recDelay; interval: 280
        onTriggered: {
            const g = shell.recGeo;
            const args = ["-y", "-c", "libx264", "-p", "preset=veryfast", "-p", "crf=20", "-r", "60", "-f", shell.recPath];
            if (g) args.unshift("-g", g.x + "," + g.y + " " + g.w + "x" + g.h);
            const audio = shell.recAudio ? " --audio=\"$(pactl get-default-sink).monitor\"" : "";
            recProc.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && shift && exec wf-recorder" + audio + " \"$@\"",
                               "sh", shell.recPath].concat(args);
            recProc.running = true;
        }
    }
    function stopRec() { if (recProc.running) recProc.signal(2); }   // SIGINT — wf-recorder дописывает файл
    Process {
        id: recProc
        onStarted: { shell.recording = true; shell.recStart = Date.now(); shell.writeState(); }
        onExited: code => {
            const was = shell.recording;
            shell.recording = false;
            shell.writeState();
            if (!was) return;
            Quickshell.execDetached(["sh", "-c",
                "[ -s \"$1\" ] || { notify-send -a Recorder -u critical 'Recording failed' 'wf-recorder exited without a file'; exit; }; "
                + "printf 'file://%s\\n' \"$1\" | wl-copy --type text/uri-list; "
                + "notify-send -a Recorder 'Recording saved' \"$(basename \"$1\") — copied to clipboard\"", "sh", shell.recPath]);
        }
        stderr: StdioCollector { onStreamFinished: if (this.text.trim()) console.log("wf-recorder:", this.text.trim().split("\n").slice(-3).join(" | ")) }
    }

    // рамка вокруг записываемой области: слой без ввода, линия снаружи области — в запись не попадает
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: recWin
            required property var modelData
            screen: modelData
            visible: shell.recording && !!shell.recGeo
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-recframe"
            mask: Region {}
            readonly property var g: shell.recGeo || { x: 0, y: 0, w: 0, h: 0 }
            readonly property real fx: g.x - modelData.x
            readonly property real fy: g.y - modelData.y
            property real dash: 0
            NumberAnimation on dash { from: 0; to: 16; duration: 900; loops: Animation.Infinite; running: recWin.visible }
            Shape {
                anchors.fill: parent
                ShapePath {
                    strokeColor: Theme.ink("#e6e6e6"); strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine; dashPattern: [4, 4]; dashOffset: recWin.dash
                    startX: recWin.fx - 2; startY: recWin.fy - 2
                    PathLine { x: recWin.fx + recWin.g.w + 1; y: recWin.fy - 2 }
                    PathLine { x: recWin.fx + recWin.g.w + 1; y: recWin.fy + recWin.g.h + 1 }
                    PathLine { x: recWin.fx - 2; y: recWin.fy + recWin.g.h + 1 }
                    PathLine { x: recWin.fx - 2; y: recWin.fy - 2 }
                }
            }
            // метка над рамкой (если сверху нет места — под ней)
            Rectangle {
                id: recBox
                // тема: перекрашиваем только панель, застывший кадр экрана не трогаем
                layer.enabled: Theme.fxActive
                layer.effect: ThemeFx { bgKind: ""; itemX: recBox.x; screenW: recWin.width }
                readonly property bool above: recWin.fy >= height + 6
                x: Math.max(0, recWin.fx - 2)
                y: above ? recWin.fy - height - 4 : recWin.fy + recWin.g.h + 4
                width: recTag.implicitWidth + 10; height: recTag.implicitHeight + 4
                color: "#d9000000"
                Text {
                    id: recTag
                    anchors.centerIn: parent
                    property int sec: 0
                    Timer { running: recWin.visible; repeat: true; interval: 500; triggeredOnStart: true
                            onTriggered: recTag.sec = Math.floor((Date.now() - shell.recStart) / 1000) }
                    text: "[ " + (recTag.sec % 2 ? " " : "●") + " REC " + Math.floor(sec / 60) + ":" + String(sec % 60).padStart(2, "0")
                          + (shell.recAudio ? "  + audio" : "") + " ]   print: stop"
                    color: Theme.ink("#e6e6e6")
                    font.family: Settings.mono; font.pixelSize: 12; font.bold: true
                    renderType: Text.NativeRendering
                }
            }
        }
    }

    // всё ниже живёт только во время одного снимка
    LazyLoader {
    active: shell.shooting
    Scope {
    id: root
    // клавиша по физическому положению: в русской раскладке Qt шлёт кириллицу (Key_Cyrillic_*),
    // поэтому сверяем ещё и скан-код (xkb keycode = evdev + 8)
    readonly property var evdevKeys: ({ Q: 16, W: 17, E: 18, R: 19, T: 20, Y: 21, U: 22, I: 23, O: 24, P: 25,
                                       A: 30, S: 31, D: 32, F: 33, G: 34, H: 35, J: 36, K: 37, L: 38,
                                       Z: 44, X: 45, C: 46, V: 47, B: 48, N: 49, M: 50 })
    function keyIs(ev, letter) { return ev.key === Qt["Key_" + letter] || ev.nativeScanCode === evdevKeys[letter] + 8; }


    // ---- настройки ----
    readonly property string fontName: Settings.mono
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#8a8a8a")
    readonly property color shade: "#8c000000"     // затемнение вне рамки
    readonly property string outDir: Quickshell.env("HOME") + "/Pictures/Screenshots"
    readonly property string fullPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-screenshot-full.png"

    property bool ready: false     // снимок сделан, можно показывать оверлей
    property bool busy: false      // идёт сохранение
    property var clients: []       // окна на видимых воркспейсах: { x, y, w, h, title, cls, floating, focus }

    // "шум" символами, как в баре
    readonly property string glitch: "#%&@$*+=/\\<>01"
    function scramble(str, p) {
        return Fx.scramble(str, p, "screenshot");   // общий пресет: common/Fx.qml
    }

    // 1) замораживаем экран
    Process {
        running: true
        command: ["grim", "-l", "0", root.fullPath]   // PNG без сжатия — быстрее
        onExited: code => {
            if (code !== 0) { console.log("grim failed"); shell.finish(); return; }
            root.ready = true;
        }
    }

    // 2) окна на видимых воркспейсах (для прилипания рамки)
    Process {
        running: true
        command: ["sh", "-c", "hyprctl monitors -j; printf '\\036'; hyprctl clients -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split("\x1e");
                try {
                    const mons = JSON.parse(parts[0]);
                    const visible = mons.map(m => m.activeWorkspace.id);
                    root.clients = JSON.parse(parts[1])
                        .filter(c => c.mapped && !c.hidden && visible.includes(c.workspace.id))
                        .map(c => ({ x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1],
                                     title: c.title, cls: c.class, floating: c.floating, focus: c.focusHistoryID }));
                } catch (e) { root.clients = []; }
            }
        }
    }

    // стартовая позиция курсора: рамка сразу встаёт на окно под ним
    property var cursor: null
    Process {
        running: true
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { root.cursor = JSON.parse(this.text); } catch (e) {} } }
    }

    // окно под точкой (глобальные координаты): плавающие сверху, дальше по свежести фокуса
    function clientAt(gx, gy) {
        const hits = clients.filter(c => gx >= c.x && gx < c.x + c.w && gy >= c.y && gy < c.y + c.h);
        hits.sort((a, b) => (b.floating - a.floating) || (a.focus - b.focus));
        return hits.length ? hits[0] : null;
    }

    // 3) сохранение: вырезаем из замороженного снимка
    // $1 = полный снимок, $2 = геометрия WxH+X+Y, $3 = куда сохранить
    readonly property string saveScript:
        "mkdir -p \"$(dirname \"$3\")\" && magick \"$1\" -crop \"$2\" +repage \"$3\" && wl-copy --type image/png < \"$3\" "
        + "&& notify-send -a Screenshot -i \"$3\" 'Screenshot' \"$(basename \"$3\") — copied to clipboard\""
    // сохранение запускается отдельно от оверлея: wl-copy остаётся жить в фоне (держит буфер обмена),
    // и если ждать его завершения, оверлей "зависает"
    readonly property string copyScript:
        "wl-copy --type image/png < \"$1\" && notify-send -a Screenshot -i \"$1\" 'Screenshot' \"$(basename \"$1\") — copied to clipboard\""
    function outPath() { return outDir + "/Screenshot_" + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") + ".png"; }

    property var pendingCmd: null
    function capture(gx, gy, w, h) {
        if (busy || w < 2 || h < 2) return;
        busy = true;
        pendingCmd = ["sh", "-c", saveScript, "sh", root.fullPath,
                      Math.round(w) + "x" + Math.round(h) + "+" + Math.round(gx) + "+" + Math.round(gy), outPath()];
        flashDone.start();
    }
    // вспышка, потом сохранение и выход
    Timer {
        id: flashDone; interval: 260
        onTriggered: { Quickshell.execDetached(root.pendingCmd); shell.finish(); }
    }
    // режим рисования: снимаем отрисованный кусок (снимок + рисунок) средствами Qt
    function captureItem(item) {
        if (busy) return;
        busy = true;
        Qt.callLater(() => item.grabToImage(res => {
            const out = outPath();
            Quickshell.execDetached(["mkdir", "-p", outDir]);
            if (!res.saveToFile(out)) { console.log("save failed", out); shell.finish(); return; }
            Quickshell.execDetached(["sh", "-c", copyScript, "sh", out]);
            flashDone2.start();
        }));
    }
    Timer { id: flashDone2; interval: 260; onTriggered: shell.finish() }

    // 4) текст с куска снимка: пока tesseract читает, рамка стоит, по ней бежит строка
    property bool reading: false
    property bool ocrTranslate: false
    property string ocrMiss: ""        // «ничего не нашли» — на секунду вместо размера
    Timer { id: missTimer; interval: 1400; onTriggered: root.ocrMiss = "" }
    function readText(gx, gy, w, h, translate) {
        if (busy || reading || w < 4 || h < 4) return;
        ocrMiss = "";
        ocrTranslate = translate;
        ocrProc.command = ["python3", "-I", Quickshell.shellDir + "/screenshot/ocr.py", fullPath,
                           Math.round(w) + "x" + Math.round(h) + "+" + Math.round(gx) + "+" + Math.round(gy)];
        reading = true;
        ocrProc.running = true;
    }
    // $1 — текст, $2 — папка оболочки (пусто — не переводить). Словарь при открытии сам берёт выделенный текст (primary)
    readonly property string textScript:
        "printf %s \"$1\" | wl-copy; "
        + "if [ -n \"$2\" ]; then printf %s \"$1\" | tr '\\n' ' ' | wl-copy -p; exec qs -p \"$2\" ipc call bar dict; fi; "
        + "notify-send -a Screenshot -- 'Text copied' \"$(printf %s \"$1\" | head -c 400 | iconv -c -t utf-8 | sed 's/&/\\&amp;/g; s/</\\&lt;/g')\""
    Process {
        id: ocrProc
        property int code: -1              // выход и конец вывода приходят в любом порядке
        property bool ended: false
        onStarted: { code = -1; ended = false; }
        stdout: StdioCollector { id: ocrOut; onStreamFinished: { ocrProc.ended = true; ocrProc.finish(); } }
        onExited: c => { code = c; finish(); }
        function finish() {
            if (code < 0 || !ended || !root.reading) return;
            root.reading = false;
            const t = ocrOut.text.trim();
            if (code === 0 && t) {
                Quickshell.execDetached(["sh", "-c", root.textScript, "sh", t, root.ocrTranslate ? Quickshell.shellDir : ""]);
                shell.finish();
            } else if (code === 2) {
                Quickshell.execDetached(["notify-send", "-a", "Screenshot", "Can't read text",
                    "tesseract is not installed: sudo pacman -S tesseract tesseract-data-eng (and tesseract-data-… for other languages)"]);
                shell.finish();
            } else { root.ocrMiss = "no text here"; missTimer.restart(); }
        }
    }

    component Label: Text {
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: 12
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.ready
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-screenshot"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property real ox: modelData.x     // смещение монитора в общем пространстве
            readonly property real oy: modelData.y

            // ---- состояние рамки (локальные координаты экрана) ----
            property bool dragging: false
            property bool hasSel: false
            property real ax: 0; property real ay: 0     // точка начала перетаскивания
            property real mx: -1; property real my: -1   // курсор
            property real sx: 0; property real sy: 0; property real sw: 0; property real sh: 0
            property string selName: ""                  // класс окна, если рамка на окне
            property bool snap: true                     // рамка анимированно едет (режим окон)

            // ---- режим рисования ----
            property bool editing: false
            property string tool: "pen"                  // pen | rect | arrow
            readonly property var palette: ["#ff5555", "#ffd27a", "#7fcf78", "#6dceeb", "#e6e6e6"]
            property int colorIdx: 0
            property var shapes: []                      // { tool, color, pts: [{x,y}] } в координатах рамки
            property var cur: null
            function enterEdit() {
                if (!hasSel || sw < 8 || sh < 8) return;
                snap = false;
                editing = true;
                selName = "draw";
            }
            function undo() { shapes = shapes.slice(0, -1); canvas.requestPaint(); }

            function hover(x, y) {
                mx = x; my = y;
                if (dragging) {
                    snap = false;
                    sx = Math.min(ax, x); sy = Math.min(ay, y);
                    sw = Math.abs(x - ax); sh = Math.abs(y - ay);
                    selName = "";
                    hasSel = true;
                    return;
                }
                const c = root.clientAt(x + ox, y + oy);
                if (c) {
                    snap = true;
                    // окно может выходить за экран: обрезаем
                    const x0 = Math.max(0, c.x - ox), y0 = Math.max(0, c.y - oy);
                    const x1 = Math.min(width, c.x - ox + c.w), y1 = Math.min(height, c.y - oy + c.h);
                    sx = x0; sy = y0; sw = x1 - x0; sh = y1 - y0;
                    selName = c.cls;
                    hasSel = true;
                } else {
                    hasSel = false;
                }
            }
            // пока мышь не двигали, рамка стоит на окне под стартовой позицией курсора
            property bool userMoved: false
            function initHover() {
                if (userMoved || !root.ready || !root.cursor) return;
                const lx = root.cursor.x - ox, ly = root.cursor.y - oy;
                if (lx < 0 || ly < 0 || lx >= width || ly >= height) return;
                hover(lx, ly);
            }
            Connections {
                target: root
                function onReadyChanged() { win.initHover(); }
                function onCursorChanged() { win.initHover(); }
                function onClientsChanged() { win.initHover(); }
            }

            property bool texting: false                 // режим текста: рамка читается, а не снимается
            function shoot(translate) {
                if (!hasSel) return;
                if (texting) { root.readText(sx + ox, sy + oy, sw, sh, !!translate); return; }
                if (editing) root.captureItem(shot);
                else root.capture(sx + ox, sy + oy, sw, sh);
            }
            function shootScreen() { sx = 0; sy = 0; sw = width; sh = height; hasSel = true; root.capture(ox, oy, width, height); }

            // замороженный экран
            Image {
                x: -win.ox; y: -win.oy
                source: root.ready ? "file://" + root.fullPath : ""
                cache: false
                smooth: false
            }

            // ---- появление: затемнение наплывает ----
            property real intro: 0
            NumberAnimation on intro { running: root.ready; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }

            // рамка с плавным движением в режиме окон
            Item {
                id: sel
                x: win.sx; y: win.sy; width: win.sw; height: win.sh
                visible: win.hasSel
                Behavior on x { enabled: win.snap; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: win.snap; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: win.snap; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: win.snap; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }

            // снимок + рисунок в границах рамки
            Item {
                id: shot
                x: win.sx; y: win.sy; width: win.sw; height: win.sh
                visible: win.editing
                clip: true
                Image {
                    x: -win.sx - win.ox; y: -win.sy - win.oy
                    source: root.ready ? "file://" + root.fullPath : ""
                    cache: false
                    smooth: false
                }
                Canvas {
                    id: canvas
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.lineWidth = 3;
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        const all = win.cur ? win.shapes.concat([win.cur]) : win.shapes;
                        for (const sh of all) {
                            const p = sh.pts, a = p[0], b = p[p.length - 1];
                            ctx.strokeStyle = sh.color;
                            ctx.beginPath();
                            if (sh.tool === "pen") {
                                ctx.moveTo(a.x, a.y);
                                for (const q of p) ctx.lineTo(q.x, q.y);
                            } else if (sh.tool === "rect") {
                                ctx.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y));
                            } else if (sh.tool === "arrow") {
                                const ang = Math.atan2(b.y - a.y, b.x - a.x), hl = 16;
                                ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y);
                                ctx.moveTo(b.x, b.y); ctx.lineTo(b.x - hl * Math.cos(ang - 0.45), b.y - hl * Math.sin(ang - 0.45));
                                ctx.moveTo(b.x, b.y); ctx.lineTo(b.x - hl * Math.cos(ang + 0.45), b.y - hl * Math.sin(ang + 0.45));
                            }
                            ctx.stroke();
                        }
                    }
                }
            }

            // затемнение вокруг рамки (или всего экрана, если рамки нет)
            Item {
                anchors.fill: parent
                opacity: win.intro
                readonly property real x0: sel.visible ? sel.x : 0
                readonly property real y0: sel.visible ? sel.y : 0
                readonly property real x1: sel.visible ? sel.x + sel.width : 0
                readonly property real y1: sel.visible ? sel.y + sel.height : 0
                Rectangle { x: 0; y: 0; width: parent.width; height: parent.y0; color: root.shade }
                Rectangle { x: 0; y: parent.y1; width: parent.width; height: parent.height - parent.y1; color: root.shade }
                Rectangle { x: 0; y: parent.y0; width: parent.x0; height: parent.y1 - parent.y0; color: root.shade }
                Rectangle { x: parent.x1; y: parent.y0; width: parent.width - parent.x1; height: parent.y1 - parent.y0; color: root.shade }
            }

            // перекрестие за курсором
            Item {
                anchors.fill: parent
                visible: win.mx >= 0 && !win.dragging && !root.busy && !win.editing && !root.reading
                opacity: 0.35 * win.intro
                Rectangle { x: win.mx; y: 0; width: 1; height: parent.height; color: root.fgColor }
                Rectangle { x: 0; y: win.my; width: parent.width; height: 1; color: root.fgColor }
            }

            // "бегущие муравьи" по рамке + ASCII-уголки
            Shape {
                x: sel.x - 0.5; y: sel.y - 0.5
                width: sel.width + 1; height: sel.height + 1
                visible: sel.visible
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: ants
                    strokeColor: root.fgColor
                    strokeWidth: 1
                    fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [4, 4]
                    NumberAnimation on dashOffset { from: 0; to: 8; duration: 600; loops: Animation.Infinite; running: true }
                    startX: 0; startY: 0
                    PathLine { x: sel.width + 1; y: 0 }
                    PathLine { x: sel.width + 1; y: sel.height + 1 }
                    PathLine { x: 0; y: sel.height + 1 }
                    PathLine { x: 0; y: 0 }
                }
            }
            Repeater {
                model: [ { t: "+-", ax: 0, ay: 0 }, { t: "-+", ax: 1, ay: 0 }, { t: "+-", ax: 0, ay: 1 }, { t: "-+", ax: 1, ay: 1 } ]
                Label {
                    required property var modelData
                    visible: sel.visible && sel.width > 24 && sel.height > 24
                    text: modelData.t
                    x: sel.x + modelData.ax * sel.width - (modelData.ax ? implicitWidth - 1 : 0) - (modelData.ax ? -2 : 2)
                    y: sel.y + modelData.ay * sel.height - implicitHeight / 2
                }
            }

            // подпись размера: проявляется из шума при каждой новой цели
            Rectangle {
                id: tag
                // тема: перекрашиваем только панель, застывший кадр экрана не трогаем
                layer.enabled: Theme.fxActive
                layer.effect: ThemeFx { bgKind: ""; itemX: tag.x; screenW: win.width }
                visible: sel.visible
                property string full: root.ocrMiss || (root.reading ? "reading" + ".".repeat(scan.dots)
                    : (win.texting ? "text  " : "") + (win.selName ? win.selName + "  " : "") + Math.round(sel.width) + " x " + Math.round(sel.height))
                property real p: 1
                onFullChanged: if (!win.dragging && !root.reading) tagAnim.restart()
                NumberAnimation { id: tagAnim; target: tag; property: "p"; from: 0; to: 1; duration: 260 }
                width: tagText.implicitWidth + 12
                height: tagText.implicitHeight + 6
                color: "#d9000000"
                border.width: 1
                border.color: "#55ffffff"
                // под рамкой, а если не влезает — над ней / внутри
                x: Math.max(4, Math.min(win.width - width - 4, sel.x))
                y: sel.y + sel.height + 8 + height < win.height ? sel.y + sel.height + 8
                   : sel.y - height - 8 > 0 ? sel.y - height - 8 : sel.y + 8
                Label {
                    id: tagText
                    anchors.centerIn: parent
                    text: "[ " + root.scramble(tag.full, tag.p) + " ]"
                }
            }

            // чтение текста: по рамке сверху вниз ходит строка символов
            Item {
                id: scan
                x: sel.x; y: sel.y; width: sel.width; height: sel.height
                visible: root.reading
                clip: true
                property int dots: 1
                property int tick: 0
                property real pos: 0
                Timer { running: scan.visible; repeat: true; interval: 60; onTriggered: { scan.tick++; scan.dots = 1 + Math.floor(scan.tick / 5) % 3; } }
                SequentialAnimation on pos {
                    running: scan.visible; loops: Animation.Infinite
                    NumberAnimation { from: 0; to: 1; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1; to: 0; duration: 700; easing.type: Easing.InOutSine }
                }
                Rectangle { width: parent.width; y: scanLine.y; height: scanLine.height; color: "#b3000000" }
                Label {
                    id: scanLine
                    y: Math.round(scan.pos * Math.max(0, scan.height - height))
                    text: { scan.tick; let o = ""; const n = Math.ceil(scan.width / 6) + 1; for (let i = 0; i < n; i++) o += root.glitch[Math.floor(Math.random() * root.glitch.length)]; return o; }
                }
            }

            // панель инструментов режима рисования (ASCII), под подписью размера
            Rectangle {
                id: toolbar
                // тема: перекрашиваем только панель, застывший кадр экрана не трогаем
                layer.enabled: Theme.fxActive
                layer.effect: ThemeFx { bgKind: ""; itemX: toolbar.x; screenW: win.width }
                visible: win.editing && !root.busy
                width: toolRow.implicitWidth + 12
                height: toolRow.implicitHeight + 8
                color: "#d9000000"
                border.width: 1
                border.color: "#55ffffff"
                x: Math.max(4, Math.min(win.width - width - 4, tag.x + tag.width + 6))
                y: tag.y
                property real p: 0
                onVisibleChanged: if (visible) tbAnim.restart()
                NumberAnimation { id: tbAnim; target: toolbar; property: "p"; from: 0; to: 1; duration: 300 }
                Row {
                    id: toolRow
                    anchors.centerIn: parent
                    spacing: 6
                    Repeater {
                        model: [ { k: "pen", t: "1 pen" }, { k: "rect", t: "2 rect" }, { k: "arrow", t: "3 arrow" } ]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: win.tool === modelData.k
                            width: tl.implicitWidth + 8; height: tl.implicitHeight + 2
                            color: on ? root.fgColor : "transparent"
                            Label {
                                id: tl
                                anchors.centerIn: parent
                                text: root.scramble("[" + modelData.t + "]", toolbar.p)
                                color: parent.on ? "#000000" : root.fgColor
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.tool = modelData.k }
                        }
                    }
                    Label {   // цвет
                        text: root.scramble("[c ", toolbar.p)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        id: swatch
                        width: 10; height: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: win.palette[win.colorIdx]
                        // образец цвета показываем настоящим — каким будет рисунок
                        layer.enabled: Theme.fxActive
                        layer.effect: ThemeKeep { src: swatch; screenW: win.width }
                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.colorIdx = (win.colorIdx + 1) % win.palette.length }
                    }
                    Label { text: "]"; anchors.verticalCenter: parent.verticalCenter }
                    Label {
                        text: root.scramble("[u undo]", toolbar.p)
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.undo() }
                    }
                    Label {
                        text: root.scramble("[enter save]", toolbar.p)
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.shoot() }
                    }
                }
            }

            // координаты у курсора
            Label {
                id: coordTag
                // тема: перекрашиваем только панель, застывший кадр экрана не трогаем
                layer.enabled: Theme.fxActive
                layer.effect: ThemeFx { bgKind: ""; itemX: coordTag.x; screenW: win.width }
                visible: win.mx >= 0 && !root.busy && !win.editing
                x: Math.min(win.mx + 14, win.width - implicitWidth - 4)
                y: Math.min(win.my + 14, win.height - implicitHeight - 4)
                text: Math.round(win.mx + win.ox) + "," + Math.round(win.my + win.oy)
                color: root.dimColor
                opacity: win.intro
            }

            // подсказка снизу по центру
            Rectangle {
                id: hintBox
                // тема: перекрашиваем только панель, застывший кадр экрана не трогаем
                layer.enabled: Theme.fxActive
                layer.effect: ThemeFx { bgKind: ""; itemX: hintBox.x; screenW: win.width }
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 40
                width: hint.implicitWidth + 20
                height: hint.implicitHeight + 10
                color: "#d9000000"
                border.width: 1
                border.color: "#55ffffff"
                opacity: win.intro * (root.busy ? 0 : 1)
                Label {
                    id: hint
                    anchors.centerIn: parent
                    text: win.editing
                        ? "draw inside the frame   enter: save   u: undo   esc: cancel"
                        : win.texting
                        ? "copy text   click: window   drag: area   + shift: open in the translator   t: back to screenshots   esc: cancel"
                        : "click: window   drag: area   enter: shoot   e / shift+drag: draw   t: text   f: screen   r: record   shift+r: + sound   esc: cancel"
                    color: root.dimColor
                }
            }

            // вспышка при снимке
            Rectangle {
                id: flash
                x: sel.x; y: sel.y; width: sel.width; height: sel.height
                color: "#ffffff"
                opacity: 0
                SequentialAnimation {
                    running: root.busy
                    NumberAnimation { target: flash; property: "opacity"; to: 0.85; duration: 60 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 200; easing.type: Easing.OutQuad }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                enabled: !root.busy && !root.reading
                cursorShape: Qt.CrossCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property bool moved: false
                onPositionChanged: mouse => {
                    win.userMoved = true;
                    if (win.editing) {
                        if (win.cur) {
                            const q = { x: mouse.x - win.sx, y: mouse.y - win.sy };
                            const c = win.cur;
                            win.cur = { tool: c.tool, color: c.color, pts: c.tool === "pen" ? c.pts.concat([q]) : [c.pts[0], q] };
                            canvas.requestPaint();
                        }
                        return;
                    }
                    if (pressed && (Math.abs(mouse.x - win.ax) > 4 || Math.abs(mouse.y - win.ay) > 4)) {
                        moved = true;
                        win.dragging = true;
                    }
                    win.hover(mouse.x, mouse.y);
                }
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) { shell.finish(); return; }
                    if (win.editing) {
                        const q = { x: mouse.x - win.sx, y: mouse.y - win.sy };
                        win.cur = { tool: win.tool, color: win.palette[win.colorIdx], pts: [q, q] };
                        return;
                    }
                    win.ax = mouse.x; win.ay = mouse.y;
                    moved = false;
                }
                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton) return;
                    if (win.editing) {
                        if (win.cur) { win.shapes = win.shapes.concat([win.cur]); win.cur = null; canvas.requestPaint(); }
                        return;
                    }
                    win.dragging = false;
                    if (win.texting) win.shoot(mouse.modifiers & Qt.ShiftModifier);   // Shift: сразу в переводчик
                    else if (mouse.modifiers & Qt.ShiftModifier) win.enterEdit();     // Shift: в режим рисования
                    else win.shoot();   // и окно по клику, и область после перетаскивания
                }
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: ev => {
                    if (ev.key === Qt.Key_Escape) shell.finish();
                    else if (root.reading) return;
                    else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
                        if (win.hasSel) win.shoot(ev.modifiers & Qt.ShiftModifier); else if (!win.texting) win.shootScreen();
                    }
                    else if (win.editing) {
                        if (ev.key === Qt.Key_1) win.tool = "pen";
                        else if (ev.key === Qt.Key_2) win.tool = "rect";
                        else if (ev.key === Qt.Key_3) win.tool = "arrow";
                        else if (root.keyIs(ev, "C")) win.colorIdx = (win.colorIdx + 1) % win.palette.length;
                        else if (root.keyIs(ev, "U") || (root.keyIs(ev, "Z") && (ev.modifiers & Qt.ControlModifier))) win.undo();
                    }
                    else if (root.keyIs(ev, "T")) win.texting = !win.texting;
                    else if (win.texting) return;
                    else if (root.keyIs(ev, "E")) win.enterEdit();
                    else if (root.keyIs(ev, "F")) win.shootScreen();
                    else if (root.keyIs(ev, "R")) {   // запись рамки (нет рамки — весь экран), Shift — со звуком
                        if (win.hasSel) shell.startRec(win.sx + win.ox, win.sy + win.oy, win.sw, win.sh, !!(ev.modifiers & Qt.ShiftModifier));
                        else shell.startRec(0, 0, 0, 0, !!(ev.modifiers & Qt.ShiftModifier));
                        shell.finish();
                    }
                }
            }
        }
    }
}
    }
    }
