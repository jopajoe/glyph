// Карточки приватности (потом уходят в индикатор бара) и подключённых устройств,
// горячий угол (правый нижний): щелчок — пустой воркспейс "desk", ещё щелчок — назад.
// Часть общей оболочки (shell.qml, запуск qs-run)
// Проверка без железа:
//   qs ipc call desktop device "Kingston DataTraveler" flash add
//   qs ipc call desktop privacy '{"mic":["discord"],"cam":[],"screen":["zen"]}'

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import "../common"

Scope {
    id: root

    readonly property string fontName: Settings.mono
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property color dim: Theme.ink("#8a8a8a")
    readonly property color warn: "#ff7a7a"
    readonly property color ok: "#7dff9a"
    readonly property int barHeight: 28
    function scramble(str, p) { return Fx.scramble(str, p, "desktop"); }

    readonly property var screen0: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

    component Label: Text {
        color: root.fg
        font.family: root.fontName
        font.pixelSize: 16
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }

    // ASCII-карточка: строки проступают из шума, рамка превращается в белую линию; закрытие — всё разом
    component Card: Item {
        id: card
        property string title: ""
        property var rows: []                 // строки текста (без рамки)
        property var rowColors: []            // цвет строки (необязательно)
        property var rowLinks: []             // строка кликабельна, если тут что-то есть
        signal rowClicked(int i)
        property bool open: false
        property int minCols: 18
        property var spot: null               // авто-плотность окна карточки (common/SpotDens.qml)
        signal closed()

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 8
        readonly property int cols: Math.max(minCols, title.length + 6, rows.reduce((m, r) => Math.max(m, r.length), 0) + 4)
        readonly property var lines: {
            const out = ["+-" + title + "-".repeat(Math.max(1, cols - 3 - title.length)) + "+"];
            for (const r of rows) out.push("| " + r.padEnd(cols - 4) + " |");
            out.push("+" + "-".repeat(cols - 2) + "+");
            return out;
        }
        implicitWidth: Math.ceil(cols * cw)
        implicitHeight: lines.length * lh

        property real shown: 0        // 0..lines+3: строки проявляются по очереди
        property real morph: 0
        function progress(i) { return Math.max(0, Math.min(1, (shown - i) / 3)); }
        readonly property real full: lines.length + 3

        onOpenChanged: {
            if (open) { outAnim.stop(); inAnim.restart(); }
            else { inAnim.stop(); outAnim.restart(); }
        }
        Component.onCompleted: if (open) inAnim.restart()
        SequentialAnimation {
            id: inAnim
            NumberAnimation { target: card; property: "shown"; to: card.full; duration: Math.max(0, Fx.revealMs * (1 - card.shown / card.full)) }
            NumberAnimation { target: card; property: "morph"; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        }
        SequentialAnimation {
            id: outAnim
            ParallelAnimation {
                NumberAnimation { target: card; property: "morph"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                NumberAnimation { target: card; property: "shown"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            }
            ScriptAction { script: card.closed() }
        }

        Rectangle {   // фон: разворачивается со строками, потом ужимается до линии
            x: Math.round((card.cw / 2) * card.morph); y: Math.round(card.lh / 2) * card.morph   // целые пиксели: иначе шов с подложкой заголовка
            width: parent.width - 2 * x
            height: Math.min(card.lines.length, Math.ceil(card.shown)) * card.lh - 2 * y
            color: Theme.bg(0.6, card.spot)
            radius: Theme.radiusFor(width, height) * card.morph    // скругление как у окон Hyprland
        }
        // белая линия вместо ASCII-рамки; сверху — разрыв под заголовок (заголовок висит на линии)
        Shape {
            id: frame
            x: Math.round(card.cw / 2); y: Math.round(card.lh / 2)
            width: parent.width - 2 * x; height: parent.height - 2 * y
            opacity: card.morph
            preferredRendererType: Shape.CurveRenderer
            Corners { on: card.morph }
            readonly property real gapA: 2 * card.cw - 3 - x
            readonly property real gapB: gapA + card.title.length * card.cw + 6   // шрифт моноширинный
            // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
            ShapePath {
                strokeColor: root.fg; strokeWidth: 1; fillColor: "transparent"
                startX: frame.gapB; startY: 0.5
                PathPolyline { path: Theme.roundRectPath(0.5, 0.5, frame.width - 0.5, frame.height - 0.5,
                                                          Theme.radiusFor(frame.width, frame.height), frame.gapA, frame.gapB) }
            }
        }
        Column {
            Repeater {
                model: card.lines.length
                Item {
                    required property int index
                    width: card.width; height: card.lh
                    readonly property real p: card.progress(index)
                    readonly property string line: card.lines[index]
                    readonly property bool edge: index === 0 || index === card.lines.length - 1
                    visible: p > 0
                    // рамка (края строки) гаснет при морфинге
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.scramble(parent.edge ? parent.line : (parent.line[0] + " ".repeat(parent.line.length - 2) + parent.line[parent.line.length - 1]), parent.p)
                        color: root.dim
                        opacity: 1 - card.morph
                    }
                    Label {   // текст строки
                        visible: !parent.edge
                        x: 2 * card.cw
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.edge ? "" : root.scramble(card.rows[index - 1] || "", parent.p)
                        color: rowMouse.containsMouse ? Theme.ink("#ffffff") : (card.rowColors[index - 1] || root.fg)
                        font.underline: rowMouse.containsMouse
                    }
                    MouseArea {
                        id: rowMouse
                        enabled: !parent.edge && !!card.rowLinks[index - 1] && card.morph >= 1
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.rowClicked(index - 1)
                    }
                    Rectangle {   // заголовок поверх линии
                        visible: index === 0 && card.morph > 0
                        x: 2 * card.cw - 3
                        width: titleL.implicitWidth + 6; height: card.lh
                        color: "transparent"
                        // над рамкой фона карточки нет — своя подложка под верхнюю половину заголовка
                        Rectangle { anchors.fill: parent; anchors.bottomMargin: card.lh - Math.round(card.lh / 2); color: Theme.bg(0.6, card.spot); opacity: card.morph
                                    topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius }
                        Label { id: titleL; x: 3; anchors.verticalCenter: parent.verticalCenter; text: card.title; opacity: card.morph }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "desktop"
        function device(name: string, kind: string, action: string): void { root.pushDevice(name, kind, action === "add"); }
        // как настоящее событие udev: qs ipc call desktop fakeUsb /devices/.../1-3.2 add
        function fakeUsb(devpath: string, action: string): void {
            root.onUdev({ ACTION: action, DEVPATH: devpath, ID_MODEL: "Test", ID_VENDOR: "Test", ID_USB_INTERFACES: ":030102:" });
        }
        function privacy(json: string): void { root.privTestUntil = Date.now() + 6000; root.applyPrivacy(JSON.parse(json)); }
        function corner(): void { root.toggleDesk(); }
    }

    // ================= ВОРКСПЕЙС =================
    readonly property var activeWs: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.activeWorkspace : null
    readonly property bool wsEmpty: !!activeWs && !Hyprland.toplevels.values.some(t => t.workspace && t.workspace.id === activeWs.id)

    // горячий угол: пустой именованный воркспейс "desk" (в баре не виден — у именованных id < 0)
    property string lastWs: ""
    readonly property bool onDesk: !!activeWs && activeWs.name === "desk"
    function toggleDesk() {
        if (onDesk) {
            Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.focus({ workspace = ${JSON.stringify(lastWs || "1")} }))`]);
        } else {
            lastWs = activeWs ? (activeWs.id > 0 ? String(activeWs.id) : "name:" + activeWs.name) : "1";
            Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.focus({ workspace = "name:desk" }))`]);
        }
    }

    // ================= ПРИВАТНОСТЬ =================
    property var priv: ({ mic: [], cam: [], screen: [] })
    readonly property bool privActive: priv.mic.length + priv.cam.length + priv.screen.length > 0
    // карточка показывается развёрнутой 5 с при новом пишущем, потом уходит в индикатор бара
    property bool privExpanded: false
    Timer { id: privCollapse; interval: 5000; onTriggered: if (!privHover.hovered) root.privExpanded = false }
    // состояние для бара: $XDG_RUNTIME_DIR/qs-privacy.json
    FileView { id: privFile; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-privacy.json"; printErrors: false }
    onPrivChanged: if (privFile.path) privFile.setText(JSON.stringify(priv))
    function applyPrivacy(p) {
        p = { mic: p.mic || [], cam: p.cam || [], screen: p.screen || [] };
        const was = JSON.stringify(priv);
        if (JSON.stringify(p) === was) return;
        // кто-то новый — разворачиваем карточку
        const old = [].concat(priv.mic.map(a => "m" + a), priv.cam.map(a => "c" + a), priv.screen.map(a => "s" + a));
        const now = [].concat(p.mic.map(a => "m" + a), p.cam.map(a => "c" + a), p.screen.map(a => "s" + a));
        // карточку на рабочем столе больше не разворачиваем: о микрофоне/камере/экране сообщает только значок в баре
        priv = p;
    }
    property real privTestUntil: 0      // проверка через IPC: опрос не перетирает 6 с
    Process {
        id: privProc
        command: ["sh", Quickshell.shellDir + "/desktop/privacy.sh"]
        stdout: StdioCollector { onStreamFinished: { if (Date.now() < root.privTestUntil) return; try { root.applyPrivacy(JSON.parse(text)); } catch (e) {} } }
    }
    Timer { interval: 2000; repeat: true; running: true; triggeredOnStart: true; onTriggered: privProc.running = true }

    readonly property var privRows: {
        const r = [], c = [];
        const add = (tag, list) => { if (list.length) { r.push("● " + tag.padEnd(7) + list.join(", ").slice(0, 34)); c.push(root.warn); } };
        add("MIC", priv.mic); add("CAM", priv.cam); add("SCREEN", priv.screen);
        if (!r.length) { r.push(""); c.push(root.dim); }
        return { rows: r, colors: c };
    }

    // ================= УСТРОЙСТВА =================
    // карточка: что воткнули и куда (USB-версия, порт, для флешки — объём, метка, точка монтирования)
    ListModel { id: devModel }
    property int devSeq: 0
    readonly property var devTags: ({ flash: "FLASH", audio: "AUDIO", input: "INPUT", cam: "CAMERA", bt: "BLUETOOTH", phone: "PHONE", usb: "USB" })
    function pushDevice(rows, kind, added) {
        if (typeof rows === "string") rows = [(added ? "+ " : "- ") + rows];
        devModel.append({ uid: ++devSeq, tag: "[ " + (devTags[kind] || "USB") + " ]", text: rows.join("\n"), added: added });
        if (devModel.count > 5) devModel.setProperty(0, "uid", -Math.abs(devModel.get(0).uid));   // самая старая уходит
        return devSeq;
    }
    function battRow(p) {   // "battery ⣿⣿⣿⣿⣿⣿⣀⣀⣀⣀ 60%"
        const n = Math.round(Math.max(0, Math.min(100, p)) / 10);
        return (p <= 15 ? "! " : "") + "battery " + "⣿".repeat(n) + "⣀".repeat(10 - n) + " " + p + "%";
    }
    function updateDevice(uid, rows) {
        for (let i = 0; i < devModel.count; i++) if (devModel.get(i).uid === uid) { devModel.setProperty(i, "text", rows.join("\n")); return; }
    }
    function dropDevice(uid) {
        for (let i = 0; i < devModel.count; i++) if (Math.abs(devModel.get(i).uid) === uid) { devModel.remove(i); return; }
    }
    function usbVer(speed) {
        const v = { "1.5": "USB 1.0", "12": "USB 1.1", "480": "USB 2.0", "5000": "USB 3.0", "10000": "USB 3.1", "20000": "USB 3.2" };
        return v[String(speed)] || "USB";
    }
    function human(bytes) {
        const u = ["B", "K", "M", "G", "T"]; let i = 0, v = Number(bytes) || 0;
        while (v >= 1000 && i < u.length - 1) { v /= 1000; i++; }
        return (v >= 10 || i === 0 ? Math.round(v) : v.toFixed(1)) + u[i];
    }
    // "1-3.2" -> "порт 1-3.2 (через хаб)"
    function portText(devpath) {
        const id = devpath.split("/").pop();
        return "port " + id + (id.includes(".") ? " (via hub)" : "");
    }
    property var devCache: ({})          // DEVPATH -> { name, kind, port, ver } для карточки при извлечении
    Component {
        id: infoProc
        Process {
            id: ip
            property var done
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    try { ip.done(JSON.parse(text)); } catch (e) { console.log("devinfo:", e); }
                    Qt.callLater(() => ip.destroy());
                }
            }
        }
    }
    property var udevBlock: ({})
    function onUdev(b) {
        if (b.ACTION !== "add" && b.ACTION !== "remove") return;
        const model = (b.ID_MODEL_FROM_DATABASE || (b.ID_MODEL || "").replace(/_/g, " ")).trim();
        const vendor = (b.ID_VENDOR_FROM_DATABASE || (b.ID_VENDOR || "").replace(/_/g, " ")).trim();
        if (/hub/i.test(model)) return;
        const path = b.DEVPATH || "";
        if (b.ACTION === "remove") {
            const c = devCache[path];
            delete devCache[path];
            const name = c ? c.name : (vendor + " " + model).trim();
            if (!name) return;
            pushDevice(["- " + name, "  unplugged: " + (c ? c.ver + " · " : "") + portText(path)], c ? c.kind : "usb", false);
            return;
        }
        const ifs = b.ID_USB_INTERFACES || "";
        const kind = /:08/.test(ifs) ? "flash" : /:01/.test(ifs) ? "audio" : /:0e/.test(ifs) ? "cam"
                   : /:06|:ff4201/.test(ifs) ? "phone" : /:03/.test(ifs) ? "input" : "usb";
        let name = model.toLowerCase().includes(vendor.toLowerCase().split(" ")[0]) ? model : (vendor + " " + model).trim();
        const uid = pushDevice(["+ " + (name || "USB device"), "  " + portText(path)], kind, true);
        infoProc.createObject(root, {
            command: ["sh", Quickshell.shellDir + "/desktop/devinfo.sh", path, b.ID_SERIAL_SHORT || "", kind === "flash" ? "1" : "0"],
            done: info => {
                // производитель из самого устройства, если пусто — из базы USB ("Phison Electronics Corp." -> "Phison")
                const manu = (info.manu || "").trim() || vendor.replace(/,? (Inc\.?|Corp\.?|Co\.,? Ltd\.?|Ltd\.?|Electronics|Technology|International)\b/g, "").trim();
                if (info.product) name = ((manu && !info.product.toLowerCase().includes(manu.toLowerCase().split(" ")[0]) ? manu + " " : "") + info.product.trim()).trim();
                const ver = root.usbVer(info.speed);
                const rows = ["+ " + name, "  " + ver + " · " + root.portText(path)];
                if (info.disk) {
                    const parts = info.disk.parts.length ? info.disk.parts : [{ size: info.disk.size }];
                    for (const pt of parts.slice(0, 3))
                        rows.push("  " + root.human(pt.size) + (pt.label ? " «" + pt.label + "»" : "") + (pt.fstype ? " " + pt.fstype : "")
                                  + (pt.mount ? " → " + pt.mount : ""));
                }
                root.devCache[path] = { name: name, kind: kind, ver: ver };
                root.updateDevice(uid, rows);
            }
        });
    }
    Process {
        id: udev
        running: true
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb/usb_device"]   // без stdbuf события копятся в буфере трубы
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() === "") { const b = root.udevBlock; root.udevBlock = {}; root.onUdev(b); return; }
                const i = line.indexOf("=");
                if (i > 0) root.udevBlock[line.slice(0, i)] = line.slice(i + 1);
            }
        }
    }
    // Bluetooth: подключился / отключился (наушники и т.п.)
    Instantiator {
        model: Bluetooth.devices
        delegate: QtObject {
            id: btDev
            required property var modelData
            property bool armed: false
            property int uid: 0
            readonly property bool conn: modelData.connected
            // заряд — если устройство его отдаёт (наушники, мыши…); часто приходит через секунду после подключения
            readonly property int batt: modelData.batteryAvailable ? Math.round(modelData.battery * 100) : -1
            function rows() {
                const r = [(conn ? "+ " : "- ") + (modelData.name || modelData.deviceName || "device")];
                if (conn && batt >= 0) r.push(root.battRow(batt));
                return r;
            }
            onConnChanged: if (armed) uid = root.pushDevice(rows(), "bt", conn)
            onBattChanged: if (armed && conn && uid) root.updateDevice(uid, rows())
            Component.onCompleted: Qt.callLater(() => armed = true)
        }
    }

    // ================= ОКНО КАРТОЧЕК (справа сверху) =================
    PanelWindow {
        id: cards
        screen: root.screen0
        anchors { top: true; right: true }
        margins { top: 12; right: 12 }
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-desk-cards"
        color: "transparent"
        implicitWidth: Math.max(1, cardCol.implicitWidth)
        implicitHeight: Math.max(1, cardCol.implicitHeight)
        visible: privCard.shown > 0 || privCard.open || devModel.count > 0
        mask: Region { item: privCard.open ? privCard : null }
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно, как у остальных окон
        Component { id: cardsFx; ThemeFx { spot: cardsSpot; itemX: cards.screen.width - cards.width - 12; screenW: cards.screen.width } }
        Binding { target: cards.contentItem.layer; property: "effect"; value: cardsFx }
        Binding { target: cards.contentItem.layer; property: "enabled"; value: Theme.fxActive && cards.visible }

        SpotDens {
            id: cardsSpot
            key: "cards"; screen: cards.screen
            on: cards.visible
            rect: [cards.screen.width - 12 - cards.implicitWidth, (Theme.barHidden ? 0 : Theme.barPx) + 12, cards.implicitWidth, cards.implicitHeight]
        }
        Column {
            id: cardCol
            spacing: 8
            anchors.right: parent.right
            Card {
                id: privCard
                spot: cardsSpot
                anchors.right: parent.right
                title: "[ PRIVACY ]"
                open: root.privActive && root.privExpanded
                rows: root.privRows.rows
                rowColors: root.privRows.colors
                minCols: 14
                HoverHandler {
                    id: privHover
                    onHoveredChanged: if (hovered) { root.privExpanded = true; privCollapse.stop(); } else privCollapse.restart()
                }
            }
            Repeater {
                model: devModel
                Card {
                    id: dc
                    spot: cardsSpot
                    required property int uid
                    required property string tag     // не title: тот же required перекрыл бы заголовок карточки
                    required property string text
                    required property bool added
                    anchors.right: parent ? parent.right : undefined
                    title: tag
                    rows: text.split("\n")
                    rowColors: rows.map((r, i) => i === 0 ? (added ? root.fg : root.dim) : root.dim)
                    open: uid > 0
                    Component.onCompleted: open = true
                    Timer { running: true; interval: 5000; onTriggered: dc.open = false }
                    onClosed: root.dropDevice(Math.abs(uid))
                }
            }
        }
    }

    // ================= ГОРЯЧИЙ УГОЛ (правый нижний) =================
    PanelWindow {
        id: corner
        screen: root.screen0
        anchors { bottom: true; right: true }
        implicitWidth: 3; implicitHeight: 3
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-desk-corner"
        color: "transparent"
        MouseArea {
            id: cornerMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.toggleDesk()
        }
    }
    PanelWindow {   // подсказка у угла
        id: hintWin
        screen: root.screen0
        anchors { bottom: true; right: true }
        margins { bottom: 10; right: 10 }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-desk-cards"
        color: "transparent"
        mask: Region {}
        implicitWidth: hint.implicitWidth; implicitHeight: hint.implicitHeight
        visible: hint.open || hint.shown > 0
        SpotDens {
            id: hintSpot
            key: "corner"; screen: hintWin.screen
            on: hint.open
            rect: [hintWin.screen.width - 10 - hintWin.implicitWidth, hintWin.screen.height - 10 - hintWin.implicitHeight, hintWin.implicitWidth, hintWin.implicitHeight]
        }
        Component { id: hintFx; ThemeFx { spot: hintSpot; itemX: hintWin.screen.width - hintWin.width - 10; screenW: hintWin.screen.width } }
        Binding { target: hintWin.contentItem.layer; property: "effect"; value: hintFx }
        Binding { target: hintWin.contentItem.layer; property: "enabled"; value: Theme.fxActive && hintWin.visible }
        Card {
            id: hint
            spot: hintSpot
            title: root.onDesk ? "[ BACK ]" : "[ DESKTOP ]"
            rows: [root.onDesk ? "click: bring windows back" : "click: hide windows"]
            open: cornerMouse.containsMouse
        }
    }
}
