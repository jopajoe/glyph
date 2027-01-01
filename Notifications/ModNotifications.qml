// Quickshell: сервер уведомлений в стиле бара (ASCII-рамки, проявление из шума).
// Часть общей оболочки (shell.qml, запуск qs-run)
// Проверка: notify-send -a Test "Заголовок" "Текст уведомления" ; notify-send -u critical "Срочно" "..."
// ЛКМ по карточке — основное действие приложения + переход в его окно (или запуск), ПКМ — закрыть,
// наведение — пауза таймера.
// Центр уведомлений (история + «не беспокоить»): ПКМ по дате/времени в баре,
// или qs ipc call notifs toggleCenter

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "../common"

Scope {
    id: root

    // ---- настройки ----
    readonly property string fontName: Settings.mono
    readonly property int fontSize: 16            // Terminus чёткий на 12/14/16
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#8a8a8a")
    readonly property color warnColor: "#ff7a7a"
    readonly property int cols: 46              // ширина карточки в символах
    readonly property int maxBody: 4            // строк текста
    readonly property int defaultTimeout: 6000  // мс, если приложение не указало своё
    readonly property int maxShown: 5
    readonly property int topMargin: 34         // под баром
    readonly property string glitch: "#%&@$*+=/\\<>01"

    function scramble(str, p) {
        return Fx.scramble(str, p, "notifications");   // общий пресет: common/Fx.qml
    }
    function plain(t) {   // body может прийти с разметкой
        return (t || "").replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<")
                        .replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'").trim();
    }
    function wrap(text, width, maxLines) {
        const out = [];
        for (const para of text.split("\n")) {
            let line = "";
            for (let w of para.split(/\s+/).filter(x => x)) {
                while (w.length > width) {   // слишком длинное слово режем
                    if (line) { out.push(line); line = ""; }
                    out.push(w.slice(0, width)); w = w.slice(width);
                }
                if (!line) line = w;
                else if (line.length + 1 + w.length <= width) line += " " + w;
                else { out.push(line); line = w; }
            }
            if (line) out.push(line);
        }
        if (out.length > maxLines) {
            out.length = maxLines;
            out[maxLines - 1] = out[maxLines - 1].slice(0, width - 3).padEnd(width - 3) .replace(/\s+$/, "") + "...";
        }
        return out;
    }

    // ---- сервер ----
    property var list: []        // [{ n, t }] t — время прихода

    // сервер переживает горячую перезагрузку: иначе номера уведомлений начинаются снова с 1, а приложения
    // (Viber) ещё ждут клика по своим старым номерам и реагируют на клик по чужому уведомлению с тем же номером
    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true;
            const t = new Date();
            root.addHistory(n, t);
            if (root.dnd && n.urgency !== NotificationUrgency.Critical) return;   // «не беспокоить»: всплывают только срочные
            if (root.centerOpen) return;   // центр открыт — уведомление и так в списке
            root.list = [{ n: n, t: t }].concat(root.list);
        }
    }
    function drop(entry) { list = list.filter(e => e !== entry); }

    // ---- история и «не беспокоить» ----
    property var history: []     // [{ id, n, app, summary, body, icon, t, desktopEntry, appName }]
    property bool dnd: false
    property int histSeq: 0
    readonly property int maxHistory: 50
    function iconFor(n) {
        if (!n) return "";
        const img = n.image || "";
        if (img.startsWith("image://icon/")) return Quickshell.iconPath(img.slice(13), true);
        if (img.startsWith("/")) return "file://" + img;          // голый путь IconImage не грузит
        if (img) return img;
        if (!n.appIcon) return "";
        if (n.appIcon.startsWith("/")) return "file://" + n.appIcon;
        if (n.appIcon.startsWith("file:")) return n.appIcon;
        return Quickshell.iconPath(n.appIcon, true);
    }
    function addHistory(n, t) {
        const e = { id: ++histSeq, n: n, t: t,
                    app: n.appName || "notification", summary: plain(n.summary).replace(/\n/g, " "),
                    body: plain(n.body), icon: iconFor(n),
                    desktopEntry: n.desktopEntry, appName: n.appName };
        const all = [e].concat(history);
        history = all.slice(0, maxHistory);
        for (const old of all.slice(maxHistory)) { try { old.n.dismiss(); } catch (err) {} }   // вытесненные — закрыть у приложения
        if (centerOpen) seenSeq = histSeq;   // пришло при открытом центре — уже увидели
        syncState();
    }
    // убрать из истории = закрыть уведомление: приложение получает NotificationClosed и забывает его номер
    function removeHistory(e) { removeMany([e]); }
    function removeMany(es) {
        history = history.filter(x => !es.includes(x));
        syncState();
        for (const e of es) { try { if (e.n) e.n.dismiss(); } catch (err) {} }
    }
    function clearHistory() {
        for (const e of history) { try { e.n.dismiss(); } catch (err) {} }
        history = [];
        syncState();
    }
    function openEntry(e) {
        let acted = false;
        try {
            const a = e.n.actions.find(x => x.identifier === "default");
            if (a) { a.invoke(); acted = true; }
        } catch (err) {}   // уведомление уже закрыто приложением
        console.info("notif: open from center id=" + (e.n ? e.n.id : "-") + " app=" + e.appName + " entry=" + e.desktopEntry + " invoked=" + acted);
        focusApp(e, acted);
        removeHistory(e);
        closeCenter();
    }
    // клик по карточке: имя приложения берём ДО invoke() — после него уведомление может исчезнуть
    function clickCard(n) {
        if (!n) return;
        const who = { desktopEntry: n.desktopEntry, appName: n.appName };
        const a = n.actions.find(x => x.identifier === "default");
        // строка в лог на каждый клик: если откроется не то приложение — видно, кто его поднял
        console.info("notif: click id=" + n.id + " app=" + n.appName + " entry=" + n.desktopEntry + " invoke=" + !!a);
        if (a) a.invoke();
        focusApp(who, !!a);
    }
    // состояние для бара: число уведомлений и «не беспокоить»
    FileView { id: stateFile; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-notif-state"; blockLoading: true; printErrors: false }   // при первом запуске файла ещё нет
    property bool stateReady: false
    function syncState() {
        if (!stateReady) return;
        // area — где на экране сейчас уведомления: окна бара съезжают под них
        stateFile.setText(JSON.stringify({ count: history.length, unread: unread, dnd: dnd, center: centerOpen,
            area: { x: win.screen.width - 10 - win.width, y: topMargin, w: win.width, h: areaH } }));
    }
    onDndChanged: syncState()
    // высота занятой области: центр, если открыт, иначе стопка карточек (без уезжающих)
    readonly property real areaH: centerOpen ? center.fullH : (list.length > 0 ? win.fullH : 0)
    onAreaHChanged: syncState()
    onCenterOpenChanged: syncState()
    // «не беспокоить» переживает перезапуск сервера (до перезагрузки компьютера)
    Component.onCompleted: {
        try { dnd = !!JSON.parse(stateFile.text()).dnd; } catch (e) {}
        // после горячей перезагрузки сервер тот же — его уведомления возвращаем в историю (время прихода не сохранилось)
        for (const n of server.trackedNotifications.values) root.addHistory(n, new Date());
        stateReady = true;
        syncState();
    }

    // ---- центр: открытие / закрытие ----
    property bool centerOpen: false
    property real lastClosed: 0
    // непрочитанные: пришли после последнего открытия центра (и ещё лежат в истории)
    property int seenSeq: 0
    readonly property int unread: history.filter(e => e.id > seenSeq).length
    onUnreadChanged: syncState()
    function openCenter() {
        if (centerOpen) return;
        centerOpen = true;
        seenSeq = histSeq;
        list = [];   // всплывающие убираем, они есть в центре
    }
    function closeCenter() {
        if (!centerOpen) return;
        centerOpen = false;
        lastClosed = Date.now();
    }
    function toggleCenter() {
        if (centerOpen) closeCenter();
        // клик по бару сначала снимает фокус центра (он закрывается), а потом шлёт toggle —
        // не открываем заново сразу после такого закрытия
        else if (Date.now() - lastClosed > 300) openCenter();
    }
    IpcHandler {
        target: "notifs"
        function toggleCenter(): void { root.toggleCenter(); }
        function openCenter(): void { root.openCenter(); }
        function closeCenter(): void { root.closeCenter(); }
        function toggleDnd(): void { root.dnd = !root.dnd; }
        // прокрутить открытый центр на столько строк (вверх — отрицательное): можно повесить на клавишу
        function scroll(lines: int): void { if (root.centerOpen) center.scrollBy(lines * center.lh); }
        // при открытом центре — с той же анимацией, что у кнопки [ clear all ]
        function clear(): void { if (root.centerOpen) center.clearAll(); else root.clearHistory(); }
    }

    // перейти в окно приложения, приславшего уведомление; если окна нет — запустить приложение.
    // acted — приложение уже получило default-действие: тогда только фокус, без запуска.
    // Запускаем лишь то, что явно совпало по id / StartupWMClass / имени: heuristicLookup("")
    // совпадает с любым .desktop без StartupWMClass (так клик по Discord открывал Viber).
    function focusApp(n, acted) {
        if (!n) return;
        const keys = [n.desktopEntry, n.appName].map(k => String(k || "").trim().toLowerCase().replace(/\.desktop$/, "")).filter(k => k);
        if (!keys.length) return;
        const match = id => {
            id = (id || "").toLowerCase();
            return id && keys.some(k => id === k || id.endsWith("." + k) || k.endsWith("." + id) || id.includes(k));
        };
        const win = ToplevelManager.toplevels.values.find(t => match(t.appId));
        if (win) { console.info("notif: focus window " + win.appId); win.activate(); return; }
        if (acted) return;
        const same = en => !!en && keys.some(k => [en.id, en.startupClass, en.name].some(v => String(v || "").toLowerCase() === k));
        for (const k of keys) {
            const en = DesktopEntries.byId(k) || DesktopEntries.heuristicLookup(k);
            if (same(en)) { console.info("notif: launch " + en.id); en.execute(); return; }
        }
    }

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
        screen: Quickshell.screens[0]
        anchors { top: true; right: true }
        margins { top: root.topMargin - winStill.pad; right: 10 }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-notifications"
        color: "transparent"
        // высота поверхности постоянная: новая карточка не сплющивает остальные (common/StillSize.qml)
        StillSize {
            id: winStill
            on: root.list.length > 0 && !root.centerOpen
            need: win.fullH; max: root.maxShown * ((root.maxBody + 4) * win.lh + 8)
        }
        visible: winStill.mapped
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно
        Component { id: winFx; ThemeFx { spot: winSpot; itemX: win.screen.width - win.width - 10; screenW: win.screen.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }
        // фон: плотность — по тому, что на экране ровно под карточками (common/SpotDens.qml)
        SpotDens {
            id: winSpot
            key: "toasts"; screen: win.screen
            on: root.list.length > 0 && !root.centerOpen
            rect: [win.screen.width - 10 - win.implicitWidth, root.topMargin, win.implicitWidth, win.fullH]
        }
        readonly property color bgColor: Theme.bg(0.6, winSpot)   // в светлой теме плотнее, шейдер делает белым
        implicitWidth: Math.ceil(root.cols * cw) + 2
        implicitHeight: winStill.height
        mask: Region { item: stack }
        // итоговая высота стопки — без анимации появления/схлопывания карточек
        readonly property real fullH: {
            let h = 0;
            for (const c of stack.children)
                if (c.lineCount !== undefined && !c.collapsing) h += c.lineCount * lh + 8;
            return h;
        }

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 3

        Column {
            id: stack
            y: winStill.pad
            width: parent.width
            spacing: 0

            Repeater {
                model: ScriptModel { values: root.list.slice(0, root.maxShown) }

                Item {
                    id: card
                    required property var modelData
                    readonly property var n: modelData.n
                    readonly property bool critical: !!n && n.urgency === NotificationUrgency.Critical
                    // картинка/иконка: имена из темы проверяем, чтобы не рисовать заглушку
                    // карточка переживает своё уведомление на время ухода — n может быть уже null
                    readonly property string icon: root.iconFor(n)
                    readonly property bool hasIcon: icon !== ""
                    readonly property int iconCols: hasIcon ? 7 : 0
                    readonly property int inner: root.cols - 4               // между "| " и " |"
                    readonly property int textW: inner - iconCols
                    readonly property var actions: (n ? n.actions : []).filter(a => a.identifier !== "default" && a.text)

                    readonly property string app: ((n && n.appName) || "notification").toUpperCase().slice(0, root.cols - 20)
                    readonly property string time: Qt.formatTime(modelData.t, "HH:mm")
                    readonly property string summary: root.plain(n ? n.summary : "").replace(/\n/g, " ")
                    readonly property var bodyLines: root.wrap(root.plain(n ? n.body : ""), textW, root.maxBody)

                    // строки карточки (без нижней рамки — она таймер)
                    readonly property var lines: {
                        const out = [];
                        const head = "+-[ " + app + " ]";
                        const tail = " " + time + " -+";
                        out.push({ t: head + "-".repeat(Math.max(1, root.cols - head.length - tail.length)) + tail, k: "border" });
                        const s = summary.length > textW ? summary.slice(0, textW - 3) + "..." : summary;
                        out.push({ t: s, k: "summary" });
                        for (const b of bodyLines) out.push({ t: b, k: "body" });
                        // иконке нужно минимум 3 строки
                        while (hasIcon && out.length < 4) out.push({ t: "", k: "body" });
                        if (actions.length) out.push({ t: "", k: "actions" });
                        return out;
                    }
                    readonly property int lineCount: lines.length + 1

                    // ---- печатная машинка: где в общем потоке символов начинается каждая строка текста ----
                    readonly property var typeStart: {
                        const st = []; let pos = 0;
                        for (const l of lines) {
                            st.push(pos);
                            if (l.k === "summary" || l.k === "body") pos += l.t.length + 1;
                        }
                        return st;
                    }
                    readonly property int typeTotal: {
                        let pos = 0;
                        for (const l of lines) if (l.k === "summary" || l.k === "body") pos += l.t.length + 1;
                        return Math.max(0, pos - 1);
                    }
                    property real typed: 0          // сколько символов напечатано
                    property bool cursorOn: false   // блок-курсор █ у края текста
                    property bool typedDone: false
                    property int delDur: 200
                    property real slide: 0          // сдвиг вправо при закрытии
                    transform: Translate { x: card.slide }

                    width: stack.width
                    // при закрытии высота схлопывается, остальные подъезжают
                    property real grow: 1
                    height: (lineCount * win.lh + 8) * grow
                    clip: true

                    // ---- анимация появления / исчезновения ----
                    property real shown: 0
                    readonly property int scrambleRows: 4
                    property bool closing: false
                    property bool collapsing: false
                    Timer {
                        interval: 16; repeat: true
                        running: !card.closing && card.shown < card.lineCount + card.scrambleRows
                        onTriggered: card.shown = Math.min(card.lineCount + card.scrambleRows, card.shown + Fx.revealStep(card.lineCount + card.scrambleRows))
                    }
                    function progress(i) { return Math.max(0, Math.min(1, (shown - i) / scrambleRows)); }

                    // ASCII-рамка -> белая линия после развёртки (как в меню бара)
                    property real morph: 0
                    function tryMorph() {
                        if (!closing && typedDone && shown >= lineCount + scrambleRows - Fx.morphLead && morph === 0 && !morphAnim.running) morphAnim.start();
                    }
                    onShownChanged: {
                        // рамка нарисовалась сверху — начинаем печатать
                        if (!closing && !typedDone && !typeSeq.running && shown >= scrambleRows) typeSeq.start();
                        tryMorph();
                    }
                    SequentialAnimation {
                        id: typeSeq
                        ScriptAction { script: card.cursorOn = true }
                        NumberAnimation {
                            target: card; property: "typed"; from: 0; to: card.typeTotal
                            duration: Math.max(250, Math.min(900, card.typeTotal * 8))
                        }
                        PauseAnimation { duration: 220 }   // курсор стоит в конце
                        ScriptAction { script: { card.cursorOn = false; card.typedDone = true; card.tryMorph(); } }
                    }
                    NumberAnimation { id: morphAnim; target: card; property: "morph"; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
                    // срочное (таймер вышел и т.п.) — карточка красная целиком: рамка, текст, время, кнопки
                    readonly property color lineColor: critical ? root.warnColor : root.fgColor
                    readonly property color subColor: critical ? root.warnColor : root.dimColor

                    // закрытие: текст стирается backspace'ом, карточка уезжает вправо, потом схлопывается
                    SequentialAnimation {
                        id: closeAnim
                        ScriptAction { script: {
                            morphAnim.stop(); typeSeq.stop();
                            card.cursorOn = true;
                            card.delDur = Math.max(140, Math.min(420, card.typed * 4));
                        } }
                        ParallelAnimation {
                            NumberAnimation { target: card; property: "typed"; to: 0; duration: card.delDur }
                            SequentialAnimation {
                                PauseAnimation { duration: card.delDur * 0.6 }
                                NumberAnimation { target: card; property: "slide"; to: card.width + 20; duration: 320; easing.type: Easing.InCubic }
                            }
                        }
                        // место освобождается только сейчас — окна бара поднимаются вместе со схлопыванием
                        ScriptAction { script: card.collapsing = true }
                        NumberAnimation { target: card; property: "grow"; to: 0; duration: Fx.resizeMs; easing.type: Fx.resizeEasing }
                        ScriptAction { script: root.drop(card.modelData) }
                    }
                    function close(how) {
                        if (closing) return;
                        closing = true;
                        if (n && how === "dismiss") n.dismiss();
                        else if (n && how === "expire") n.expire();
                        closeAnim.start();
                    }
                    // закрыто приложением
                    Connections {
                        target: card.n
                        function onClosed() { card.close(""); }
                    }

                    // ---- таймер (нижняя рамка) ----
                    readonly property int timeout: critical ? 0 : (n && n.expireTimeout > 0 ? n.expireTimeout : root.defaultTimeout)
                    property real remain: 1        // 1..0 оставшаяся доля
                    readonly property bool hovered: hover.containsMouse
                    Timer {
                        interval: 50; repeat: true
                        running: card.timeout > 0 && !card.hovered && !card.closing && card.shown >= card.lineCount
                        onTriggered: {
                            card.remain -= 50 / card.timeout;
                            if (card.remain <= 0) card.close("expire");
                        }
                    }

                    Rectangle {   // фон разворачивается вместе со строками, потом ужимается до линии
                        x: (frame.x0 - 0.5) * card.morph
                        y: (frame.y0 - 0.5) * card.morph
                        width: parent.width - 2 * x
                        height: Math.min(card.lineCount, Math.ceil(card.shown)) * win.lh - 2 * y
                        color: win.bgColor
                        radius: Theme.radiusFor(width, height) * card.morph    // скругление как у окон Hyprland
                    }
                    Rectangle {   // подсветка при наведении
                        x: (frame.x0 - 0.5) * card.morph
                        y: (frame.y0 - 0.5) * card.morph
                        width: parent.width - 2 * x
                        height: card.lineCount * win.lh - 2 * y
                        color: "#14ffffff"
                        visible: card.hovered && !card.closing
                    }

                    Column {
                        Repeater {
                            model: card.lines.length
                            Item {
                                id: line
                                required property int index
                                readonly property var d: card.lines[index] || { t: "", k: "body" }
                                readonly property real p: card.progress(index)
                                width: card.width
                                height: win.lh
                                visible: p > 0

                                Label {   // верхняя рамка
                                    visible: line.d.k === "border"
                                    height: win.lh
                                    verticalAlignment: Text.AlignVCenter
                                    text: root.scramble(line.d.t, line.p)
                                    color: card.lineColor
                                    opacity: 1 - Fx.asciiFade(card.morph)
                                }
                                Label {   // текст строки (без боковых рамок)
                                    visible: line.d.k !== "border"
                                    x: 2 * win.cw
                                    height: win.lh
                                    verticalAlignment: Text.AlignVCenter
                                    text: {
                                        const pad = " ".repeat(card.iconCols);
                                        if (line.d.k === "actions") return "";
                                        const st = card.typeStart[line.index] ?? 0;
                                        const pos = Math.floor(card.typed);
                                        const k = Math.max(0, Math.min(line.d.t.length, pos - st));
                                        const cur = card.cursorOn && pos >= st && pos <= st + line.d.t.length;
                                        return pad + line.d.t.slice(0, k) + (cur ? "\u2588" : "");
                                    }
                                    color: line.d.k === "body" ? card.subColor : card.lineColor
                                }
                                // боковые "|", гаснут при морфинге
                                Label {
                                    visible: line.d.k !== "border"
                                    height: win.lh
                                    verticalAlignment: Text.AlignVCenter
                                    text: root.scramble("|", line.p)
                                    color: card.lineColor
                                    opacity: 1 - Fx.asciiFade(card.morph)
                                }
                                Label {
                                    visible: line.d.k !== "border"
                                    x: (root.cols - 1) * win.cw
                                    height: win.lh
                                    verticalAlignment: Text.AlignVCenter
                                    text: root.scramble("|", line.p)
                                    color: card.lineColor
                                    opacity: 1 - Fx.asciiFade(card.morph)
                                }

                                // кнопки действий
                                Row {
                                    visible: line.d.k === "actions" && line.p >= 1
                                    x: (2 + card.iconCols) * win.cw
                                    height: win.lh
                                    spacing: win.cw
                                    Repeater {
                                        model: card.actions
                                        Rectangle {
                                            required property var modelData
                                            width: al.implicitWidth
                                            height: win.lh
                                            color: am.containsMouse ? card.lineColor : "transparent"
                                            Label {
                                                id: al
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "[" + modelData.text.toLowerCase() + "]"
                                                color: am.containsMouse ? "#000000" : card.lineColor
                                            }
                                            MouseArea {
                                                id: am
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { modelData.invoke(); card.close(""); }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // нижняя рамка = таймер: "=" убывают
                        Label {
                            readonly property real p: card.progress(card.lineCount - 1)
                            visible: p > 0
                            height: win.lh
                            verticalAlignment: Text.AlignVCenter
                            readonly property int w: root.cols - 2
                            readonly property int fillN: card.timeout > 0 ? Math.max(0, Math.min(w, Math.round(card.remain * w))) : 0
                            text: root.scramble("+" + "=".repeat(fillN) + "-".repeat(w - fillN) + "+", p)
                            color: card.lineColor
                            opacity: 1 - Fx.asciiFade(card.morph)
                        }
                    }

                    // ---- белая линия по периметру с разрывами под приложение и время ----
                    Shape {
                        id: frame
                        opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                        width: card.width
                        height: card.lineCount * win.lh
                        visible: card.morph > 0
                        preferredRendererType: Shape.CurveRenderer
                        Corners { x0: frame.x0; y0: frame.y0; x1: frame.x1; y1: frame.y1; on: card.morph }
                        readonly property real x0: Math.round(win.cw / 2) + 0.5
                        readonly property real y0: Math.round(win.lh / 2) + 0.5
                        readonly property real x1: Math.round(width - win.cw / 2) - 0.5
                        readonly property real y1: Math.round(height - win.lh / 2) - 0.5
                        readonly property real tx0: 2 * win.cw - 3                       // разрыв под [ APP ]
                        readonly property real tx1: tx0 + appTag.width + 6
                        readonly property real tg1: x1 - 2 * win.cw + 3                  // разрыв под время
                        readonly property real tg0: tg1 - timeTag.width - 6
                        readonly property real per: (tg0 - tx1) + (x1 - tg1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                        ShapePath {
                            strokeColor: card.lineColor
                            strokeWidth: 1
                            fillColor: "transparent"
                            strokeStyle: ShapePath.DashLine
                            dashPattern: [frame.per + 2, frame.per + 2]
                            dashOffset: (frame.per + 2) * (1 - card.morph)
                            startX: frame.tx1; startY: frame.y0
                            PathLine { x: frame.tg0; y: frame.y0 }
                            PathMove { x: frame.tg1; y: frame.y0 }
                            // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                            PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tg1) }
                        }
                    }
                    // подписи на верхней линии
                    Rectangle {
                        id: appTag
                        visible: card.morph > 0
                        opacity: card.morph
                        x: 2 * win.cw
                        width: appText.implicitWidth; height: win.lh
                        color: "transparent"
                        Rectangle {   // подложка только над рамкой: ниже уже есть фон, второй слой темнил бы половину подписи
                            x: -3; width: parent.width + 6; height: Math.round(win.lh / 2)
                            topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius
                            color: win.bgColor
                        }
                        Label { id: appText; height: win.lh; verticalAlignment: Text.AlignVCenter; text: "[ " + card.app + " ]"; color: card.lineColor }
                    }
                    Rectangle {
                        id: timeTag
                        visible: card.morph > 0
                        opacity: card.morph
                        x: frame.x1 - 2 * win.cw - width + 0.5
                        width: timeText.implicitWidth; height: win.lh
                        color: "transparent"
                        Rectangle {   // подложка только над рамкой: ниже уже есть фон, второй слой темнил бы половину подписи
                            x: -3; width: parent.width + 6; height: Math.round(win.lh / 2)
                            topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius
                            color: win.bgColor
                        }
                        Label { id: timeText; height: win.lh; verticalAlignment: Text.AlignVCenter; text: card.time; color: card.subColor }
                    }
                    // таймер: тонкая полоска над нижней линией
                    Rectangle {
                        visible: card.morph > 0 && card.timeout > 0
                        opacity: card.morph * 0.7
                        x: frame.x0 + 3
                        y: frame.y1 - 4
                        height: 2
                        width: Math.max(0, (frame.x1 - frame.x0 - 6) * card.remain)
                        color: card.lineColor
                    }

                    // иконка приложения / картинка
                    IconImage {
                        id: cardIcon
                        visible: card.hasIcon && card.progress(2) >= 1
                        // в светлой теме картинка остаётся в родных цветах
                        layer.enabled: Theme.fxActive
                        layer.effect: ThemeKeep { src: cardIcon; winX: win.screen.width - win.width - 10; screenW: win.screen.width }
                        x: 2 * win.cw
                        y: win.lh + (3 * win.lh - 52) / 2
                        implicitSize: 52
                        source: card.icon
                        opacity: card.progress(3)
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        z: -1   // кнопки действий выше
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) {
                                root.clickCard(card.n);
                            }
                            card.close("dismiss");
                        }
                    }
                }
            }
        }
    }

    // ================= центр уведомлений =================
    PanelWindow {
        id: center
        screen: Quickshell.screens[0]
        anchors { top: true; right: true }
        margins { top: root.topMargin - centerStill.pad; right: 10 }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-notifications"
        color: "transparent"
        // тема (common/Theme.qml): светлая / переход — шейдер на всё окно
        Component { id: centerFx; ThemeFx { spot: centerSpot; itemX: center.screen.width - center.width - 10; screenW: center.screen.width } }
        Binding { target: center.contentItem.layer; property: "effect"; value: centerFx }
        Binding { target: center.contentItem.layer; property: "enabled"; value: Theme.fxActive && center.visible }
        // видимость держим сами: иначе в момент закрытия окно на кадр пропадает до старта анимации
        property bool mapped: false
        visible: centerStill.mapped
        SpotDens {
            id: centerSpot
            key: "center"; screen: center.screen
            on: root.centerOpen
            rect: [center.screen.width - 10 - center.implicitWidth, root.topMargin, center.implicitWidth, center.fullH]
        }
        readonly property color bgColor: Theme.bg(0.6, centerSpot)
        implicitWidth: Math.ceil(root.cols * cw) + 2
        readonly property real fullH: frameRows * lh
        // рамку ведёт содержимое: пока строки раздвигаются или сжимаются (flow), она идёт вместе с ними
        readonly property real frameH: Math.min((headRows + maxRows + 1) * lh, (headRows + 1) * lh + flow.contentH)
        // поверхность — сразу под максимум: раскрыли группу или пришло новое — растёт только рамка (common/StillSize.qml)
        StillSize { id: centerStill; on: center.mapped; need: center.fullH; max: (center.headRows + center.maxRows + 1) * center.lh }
        implicitHeight: centerStill.height
        mask: Region { y: centerStill.pad; width: center.width; height: center.drawH }
        readonly property real drawH: Math.max(0, Math.min(frameH, height - centerStill.pad))

        // ---- clear all: строки уходят в шум волной сверху вниз, потом пустой список проявляется ----
        property real clearOut: 0
        property real fresh: 1
        property var clearOnly: null    // не пусто — убираем только эти (кроме них ничего не осталось)
        function clearAll(only) {
            if (!root.history.length || clearAnim.running) return;
            clearOnly = only || null;
            clearAnim.restart();
        }
        SequentialAnimation {
            id: clearAnim
            NumberAnimation { target: center; property: "clearOut"; from: 0; to: 1; duration: Fx.clearOutMs; easing.type: Easing.InQuad }
            ScriptAction { script: { center.fresh = 0; flow.blank = true; if (center.clearOnly) root.removeMany(center.clearOnly); else root.clearHistory(); flow.blank = false; center.clearOnly = null; center.clearOut = 0; } }
            NumberAnimation { target: center; property: "fresh"; to: 1; duration: Fx.clearInMs; easing.type: Easing.OutQuad }
        }
        function contentP(i) {
            const n = frameRows;
            const q = Math.max(0, Math.min(1, (clearOut * (n + 4) - i) / 4));
            return Math.min(progress(i), 1 - q) * fresh;
        }

        // ---- do not disturb: кнопка перепроявляется, рамка плавно краснеет ----
        property real dndP: 1
        NumberAnimation { id: dndAnim; target: center; property: "dndP"; from: 0; to: 1; duration: 380; easing.type: Easing.OutQuad }
        Connections { target: root; function onDndChanged() { dndAnim.restart(); } }
        readonly property color lineColor: root.dnd ? root.warnColor : root.fgColor
        property color lineAnim: lineColor
        Behavior on lineAnim { ColorAnimation { duration: 400 } }

        Label { id: cprobe; visible: false; text: "M".repeat(100) }
        readonly property real cw: cprobe.implicitWidth / 100
        readonly property int lh: cprobe.implicitHeight + 3
        readonly property int inner: root.cols - 4

        // Шапка (заголовок, кнопки, черта) и рамка стоят на месте, список между ними прокручивается.
        // Три и больше уведомлений одного приложения — группа: одна строка с числом и последнее сообщение, по клику раскрывается.
        // Длинный текст обрезан до двух строк, [+] показывает целиком.
        property var expanded: ({})       // номер уведомления -> раскрыто
        property var openGroups: ({})     // приложение -> группа раскрыта
        // строка: key — для RowFlow, own — чьё это (подсветка и клики), es — его уведомления, grp — в какой группе, group — заголовок группы;
        // остальное — вид, см. NotifLine.qml
        readonly property var rows: {
            const h = root.history, out = [], by = {}, done = {};
            if (!h.length) return [{ key: "empty", t: "no notifications" }];
            const app = e => "g:" + e.app.toLowerCase();
            const time = e => Qt.formatTime(e.t, "HH:mm");
            const fit = (t, w) => t.length > w ? t.slice(0, w - 3) + "..." : t;
            const add = (e, grp) => {
                const own = "e" + e.id, full = !!expanded[e.id], ind = grp ? 2 : 0, w = inner - ind;
                const row = (k, o) => out.push(Object.assign({ key: own + k, own: own, es: [e], grp: grp, ind: ind }, o));
                // в группе время и [+] стоят в строке заголовка, поэтому он короче
                const title = root.wrap(e.summary || (grp ? e.app : ""), grp ? w - 10 : w, 6), text = root.wrap(e.body, w, 40);
                const mark = title.length > 1 || text.length > 2 ? (full ? "-" : "+") : "";
                if (!grp) row("app", { t: "> " + fit(e.app.toUpperCase(), inner - 12), bright: true, time: time(e), mark: mark });
                (full ? title : root.wrap(e.summary || (grp ? e.app : ""), grp ? w - 10 : w, 1)).forEach((t, i) =>
                    row("s" + i, { t: t, bright: true, time: grp && !i ? time(e) : "", mark: grp && !i ? mark : "" }));
                (full ? text : root.wrap(e.body, w, 2)).forEach((t, i) => row("b" + i, { t: t }));
            };
            for (const e of h) (by[app(e)] = by[app(e)] || []).push(e);
            for (const e of h) {
                const g = app(e), es = by[g], open = !!openGroups[g];
                const grouped = es.length > 2 || (open && es.length > 1);
                if (done[g]) continue;
                if (out.length) out.push({ key: "gap" + (grouped ? g : "e" + e.id) });
                if (!grouped) { add(e, ""); continue; }
                done[g] = true;
                const n = " (" + es.length + ")";
                out.push({ key: g, own: g, es: es, group: g, bright: true, time: time(e), mark: open ? "-" : "+",
                           t: "> " + fit(e.app.toUpperCase(), inner - 12 - n.length) + n });
                if (open) es.forEach((x, i) => { if (i) out.push({ key: "gapi" + x.id }); add(x, g); });
                else out.push({ key: g + "last" + e.id, own: g, es: es, group: g,
                                t: fit([e.summary, e.body.replace(/\s+/g, " ")].filter(x => x).join(": "), inner) });
            }
            return out;
        }
        // раскрыть / свернуть; own — уведомление "e<номер>" или группа "g:<приложение>"
        function toggle(own) {
            flow.foldAlign = 0; flow.foldLast = own.startsWith("g:") && !openGroups[own];
            if (own.startsWith("g:")) openGroups = Object.assign({}, openGroups, { [own]: !openGroups[own] });
            else expanded = Object.assign({}, expanded, { [own.slice(1)]: !expanded[own.slice(1)] });
            flow.foldAlign = 0.5; flow.foldLast = false;
            // раскрытое не должно уйти за край: подкручиваем, но начало держим на виду
            const a = rows.findIndex(x => x.own === own);
            if (a < 0) return;
            let b = a;
            for (let i = a; i < rows.length; i++) if (rows[i].own === own || rows[i].grp === own) b = i;
            scrollTo = clampY(Math.min(a * lh, Math.max((b + 1) * lh - maxRows * lh, scrollTo)));
        }
        // убрать уведомления (ПКМ): строки рассыпаются в шум, место сжимается
        function drop(es) {
            if (root.history.every(x => es.includes(x))) clearAll(es);
            else root.removeMany(es);
        }
        RowFlow {
            id: flow
            rows: center.rows; lh: center.lh
            still: !center.mapped
            scroll: center.drawY
            onShift: d => { center.scrollTo = center.clampY(center.scrollTo + d); center.scrollY = center.clampY(center.scrollY + d); }
            onSettled: { center.scrollTo = center.clampY(center.scrollTo); center.scrollY = center.clampY(center.scrollY); }
        }
        readonly property int headRows: 3
        readonly property int maxRows: Math.max(8, Math.floor(center.screen.height * 0.6 / lh) - headRows - 1)   // строк списка на экране
        readonly property int viewRows: Math.min(flow.list.length, maxRows)
        readonly property int frameRows: headRows + viewRows + 1

        // ---- прокрутка: колесо двигает scrollTo, scrollY плавно его догоняет (без рывка, если крутить дальше) ----
        property real scrollTo: 0
        property real scrollY: 0
        readonly property real maxScroll: Math.max(0, flow.contentH - maxRows * lh)
        readonly property int drawY: Math.round(Math.min(scrollY, maxScroll))      // целые пиксели: иначе Terminus мылится
        readonly property bool scrollable: maxScroll > 0.5
        readonly property int firstRow: flow.firstAt(drawY)     // верхняя видимая строка (счёт без тех, что в шторках)
        // пока строки раздвигаются, прокрутить можно уже до будущего конца
        function clampY(y) { return Math.max(0, Math.min(Math.max(flow.contentH, flow.list.length * lh) - maxRows * lh, y)); }
        function scrollBy(d) { scrollTo = clampY(scrollTo + d); }
        function jump(y) { scrollTo = scrollY = clampY(y); }
        FrameAnimation {
            running: center.mapped && center.scrollY !== center.scrollTo
            onTriggered: {
                const left = center.scrollTo - center.scrollY;
                center.scrollY = Math.abs(left) < 0.5 ? center.scrollTo
                    : center.scrollY + left * (1 - Math.exp(-frameTime * 1000 / (Fx.scrollMs / 5)));
            }
        }
        onMaxRowsChanged: jump(scrollY)

        // ---- анимация: строки из шума -> рамка в линию; закрытие одновременно назад ----
        property real shown: 0
        property bool ready: false       // проявилось целиком: дальше высота меняется без шума (им заведует flow)
        property real morph: 0
        readonly property int scrambleRows: 4
        function progress(i) { return ready ? 1 : Math.max(0, Math.min(1, (shown - i) / scrambleRows)); }
        Timer {
            interval: 16; repeat: true
            running: root.centerOpen && !center.ready
            onTriggered: {
                center.shown = Math.min(center.frameRows + center.scrambleRows, center.shown + Fx.revealStep(center.frameRows + center.scrambleRows));
                if (center.shown >= center.frameRows + center.scrambleRows - Fx.morphLead && center.morph === 0 && !morphAnim.running) morphAnim.start();
                if (center.shown >= center.frameRows + center.scrambleRows) center.ready = true;
            }
        }
        NumberAnimation { id: morphAnim; target: center; property: "morph"; to: 1; duration: Fx.morphMs; easing.type: Fx.morphEasing }
        SequentialAnimation {
            id: closeAnim
            ScriptAction { script: morphAnim.stop() }
            ParallelAnimation {
                NumberAnimation { target: center; property: "shown"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
                NumberAnimation { target: center; property: "morph"; to: 0; duration: Fx.closeMs; easing.type: Fx.closeEasing }
            }
            ScriptAction { script: if (!root.centerOpen) center.mapped = false }
        }
        Connections {
            target: root
            function onCenterOpenChanged() {
                if (root.centerOpen) {
                    closeAnim.stop();
                    center.shown = 0; center.ready = false; center.morph = 0;
                    center.expanded = {}; center.openGroups = {}; center.jump(0);     // открывается всегда свёрнутым и сверху
                    center.mapped = true; grabDelay.restart();
                }
                else {
                    grab.active = false;
                    if (center.ready) { center.shown = center.frameRows + center.scrambleRows; center.ready = false; }
                    closeAnim.restart();
                }
            }
        }

        // клик мимо — закрыть (включаем чуть позже, когда окно уже появилось)
        HyprlandFocusGrab {
            id: grab
            windows: [center]
            // сразу после включения Hyprland может ложно сбросить grab, когда меню бара отдаёт свой —
            // клика мимо не было, включаем заново; настоящий клик мимо закрывает центр
            property real armedAt: 0
            onActiveChanged: if (active) armedAt = Date.now()
            onCleared: {
                if (root.centerOpen && Date.now() - armedAt < 500) { grabDelay.restart(); return; }
                root.closeCenter();
            }
        }
        Timer { id: grabDelay; interval: 120; onTriggered: if (root.centerOpen) grab.active = true }

        Item {
            id: body
            focus: true                                       // клавиатуру центру отдаёт grab
            Keys.onEscapePressed: root.closeCenter()
            y: centerStill.pad
            width: parent.width; height: parent.height - y

            Rectangle {   // фон: разворачивается со строками, потом ужимается до линии
                x: (frame.x0 - 0.5) * center.morph
                y: (frame.y0 - 0.5) * center.morph
                width: parent.width - 2 * x
                // ограничиваем анимированной высотой рамки
                height: (center.ready ? center.drawH : Math.min(center.drawH, Math.ceil(center.shown) * center.lh)) - 2 * y
                color: center.bgColor
                radius: Theme.radiusFor(width, height) * center.morph    // скругление как у окон Hyprland
            }

            WheelHandler {   // над любым местом окна; щелчок колеса — 4 строки, примерно одно уведомление
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: ev => center.scrollBy(-ev.angleDelta.y / 120 * 4 * center.lh)
            }

            // ASCII-рамка: верх/низ/разделитель и боковые "|", гаснут при морфинге
            Column {
                Repeater {
                    model: center.headRows + center.maxRows + 1    // постоянное: удаление не пересоздаёт строки
                    Item {
                        id: edge
                        required property int index
                        readonly property real p: center.progress(index)
                        readonly property bool sep: index === center.headRows - 1
                        width: center.width
                        height: center.lh
                        visible: p > 0 && index < center.frameRows
                        Label {
                            opacity: 1 - Fx.asciiFade(center.morph)
                            height: center.lh; verticalAlignment: Text.AlignVCenter
                            color: edge.sep ? root.dimColor : root.fgColor
                            text: {
                                const c = root.cols, i = edge.index;
                                let t;
                                if (i === 0) { const h = "+-[ NOTIFICATIONS " + root.history.length + " ]"; t = h + "-".repeat(c - h.length - 1) + "+"; }
                                else if (i === center.frameRows - 1) t = "+" + "-".repeat(c - 2) + "+";
                                else if (edge.sep) t = "|" + "-".repeat(c - 2) + "|";
                                else t = "|" + " ".repeat(c - 2) + "|";
                                return root.scramble(t, edge.p);
                            }
                        }
                        // разделитель в режиме линии: тонкая серая черта
                        Rectangle {
                            visible: edge.sep
                            opacity: center.morph
                            x: Math.round((0.5 + Fx.sepInset) * center.cw); width: parent.width - 2 * x
                            y: Math.round(parent.height / 2); height: 1
                            color: "#44ffffff"
                        }
                    }
                }
            }

            // кнопки: [ dnd ] и [ clear ]
            Row {
                id: ctl
                readonly property real p: center.progress(1)
                visible: p > 0
                x: 2 * center.cw; y: center.lh
                height: center.lh
                spacing: center.cw * 2
                Repeater {
                    // модель постоянная: при переключении меняется только текст, кнопки не пересоздаются
                    model: ["dnd", "clear"]
                    Rectangle {
                        required property var modelData
                        readonly property string label: modelData === "dnd"
                            ? (root.dnd ? "[x] do not disturb" : "[ ] do not disturb") : "[ clear all ]"
                        width: bl.implicitWidth; height: center.lh
                        color: bm.containsMouse ? root.fgColor : "transparent"
                        Label {
                            id: bl
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.scramble(parent.label, Math.min(ctl.p, modelData === "dnd" ? center.dndP : 1))
                            color: bm.containsMouse ? "#000000" : (modelData === "dnd" && root.dnd ? root.warnColor : root.fgColor)
                        }
                        MouseArea {
                            id: bm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: modelData === "dnd" ? (root.dnd = !root.dnd) : center.clearAll()
                        }
                    }
                }
            }

            // ---- список: строк-элементов столько, сколько видно (+1 на неполную); ушедшая за край
            // переезжает на другой конец, поэтому 50 уведомлений стоят столько же, сколько 8 ----
            Item {
                id: listBox
                y: center.headRows * center.lh
                width: parent.width
                height: Math.max(0, Math.min(flow.contentH, center.maxRows * center.lh, center.drawH - y - center.lh))
                clip: true
                Repeater {
                    id: pool
                    model: center.maxRows + 1
                    NotifLine {
                        id: row
                        required property int index
                        width: center.width; cw: center.cw; lh: center.lh; cols: root.cols
                        fg: root.fgColor; dim: root.dimColor; font: cprobe.font
                        readonly property int n: center.maxRows + 1
                        readonly property int o: center.firstRow + ((index - center.firstRow) % n + n) % n   // какая по счёту строка
                        readonly property int r: flow.rowOf(o)                                               // её номер в списке
                        readonly property int at: center.headRows + o - center.firstRow                      // место в окне — для анимаций
                        d: flow.list[r] || {}
                        cp: center.contentP(at)
                        hot: listMa.on(d)
                        markHot: listMa.onMark(d)
                        y: flow.rowY(r) - center.drawY
                        visible: center.progress(at) > 0 && !!d.t
                    }
                }
                Repeater {   // шторки: строки проявляются из шума, пока место раздвигается, и рассыпаются, пока сжимается
                    model: flow.runs
                    Item {
                        id: run
                        required property var modelData
                        required property int index
                        readonly property var s: flow.spots[index] || { h: 0, full: 0, align: 0, k: 0 }
                        readonly property real shiftY: Math.round((s.h - s.full) * s.align)
                        y: flow.runY(index) - center.drawY
                        width: center.width
                        height: s.h
                        clip: true
                        // из длинной шторки рисуем только то, что видно, — как в основном списке
                        readonly property int n: Math.min(modelData.rows.length, center.maxRows + 1)
                        readonly property int first: Math.max(0, Math.min(modelData.rows.length - n, Math.floor((-y - shiftY) / center.lh)))
                        Repeater {
                            model: run.n
                            NotifLine {
                                required property int index
                                readonly property int i: run.first + ((index - run.first) % run.n + run.n) % run.n
                                width: center.width; cw: center.cw; lh: center.lh; cols: root.cols
                                fg: root.fgColor; dim: root.dimColor; font: cprobe.font
                                y: run.shiftY + i * center.lh
                                d: run.modelData.rows[i] || {}
                                cp: Math.max(0, run.s.k * 1.4 - 0.4) * center.fresh
                            }
                        }
                    }
                }
                // ЛКМ — открыть приложение (по группе или [+] — раскрыть), ПКМ — убрать (группу — целиком), колёсико — раскрыть / свернуть
                MouseArea {
                    id: listMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    // строка под курсором: считаем по месту, чтобы при прокрутке подсветка не отставала
                    readonly property var at: containsMouse ? flow.hit(mouseY + center.drawY) : null
                    readonly property bool atMark: !!at && !!at.mark && overMark(mouseX)
                    function overMark(x) { return x >= (root.cols - 12) * center.cw && x < (root.cols - 7) * center.cw; }
                    function on(d) { return !!at && !!d.own && d.own === at.own; }
                    function onMark(d) { return on(d) && !!d.mark && (atMark || !!at.group); }
                    property var press: null
                    property real pressY: 0
                    cursorShape: at && at.own ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPressed: m => { press = at && at.own ? { d: at, mark: atMark } : null; pressY = m.y; }
                    onClicked: mouse => {
                        // то, на что нажали, даже если список за это время подвинулся; увели мышь — передумали
                        if (!press || Math.abs(mouse.y - pressY) > center.lh) return;
                        const d = press.d, es = d.es.filter(e => root.history.includes(e));
                        if (!es.length) return;
                        const more = !!d.group || flow.list.some(x => x.own === d.own && x.mark);
                        if (mouse.button === Qt.RightButton) center.drop(es);
                        else if (d.group || press.mark || mouse.button === Qt.MiddleButton) { if (more) center.toggle(d.own); }
                        else root.openEntry(es[0]);
                    }
                }
            }

            // белая линия по периметру, разрыв под заголовок
            Shape {
                id: frame
                opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
                width: parent.width
                height: center.drawH
                visible: center.morph > 0
                preferredRendererType: Shape.CurveRenderer
                Corners { x0: frame.x0; y0: frame.y0; x1: frame.x1; y1: frame.y1; on: center.morph }
                readonly property real x0: Math.round(center.cw / 2) + 0.5
                readonly property real y0: Math.round(center.lh / 2) + 0.5
                readonly property real x1: Math.round(width - center.cw / 2) - 0.5
                readonly property real y1: Math.round(height - center.lh / 2) - 0.5
                readonly property real tx0: 2 * center.cw - 3
                readonly property real tx1: tx0 + titleTag.width + 6
                readonly property real per: (x1 - tx1) + 2 * (y1 - y0) + (x1 - x0) + (tx0 - x0)
                ShapePath {
                    strokeColor: center.lineAnim; strokeWidth: 1; fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [frame.per + 2, frame.per + 2]
                    dashOffset: (frame.per + 2) * (1 - center.morph)
                    startX: frame.tx1; startY: frame.y0
                    // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                    PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
                }
            }
            // ---- ползунок прокрутки: утолщение правой линии рамки, с уголками как в настройках ----
            Item {
                id: sbar
                readonly property bool hot: sbMa.containsMouse || sbMa.pressed
                readonly property real over: Math.max(1, center.maxScroll)
                readonly property real thumbH: Math.max(24, Math.round(height * Math.min(1, center.maxRows * center.lh / Math.max(1, flow.contentH))))
                readonly property real thumbY: Math.round((height - thumbH) * Math.min(1, center.drawY / over))
                x: (root.cols - 1.75) * center.cw
                y: listBox.y; width: parent.width - x; height: listBox.height
                opacity: center.scrollable ? center.morph : 0
                Behavior on opacity { enabled: root.centerOpen && center.morph === 1; NumberAnimation { duration: 200 } }
                visible: opacity > 0.01
                Item {
                    x: Math.floor(frame.x1) - 3 - sbar.x; y: sbar.thumbY
                    width: 7; height: sbar.thumbH
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: sbar.hot ? 5 : 3; height: parent.height
                        color: center.lineAnim
                    }
                    Rectangle { width: parent.width; height: 1; color: center.lineAnim }
                    Rectangle { y: parent.height - 1; width: parent.width; height: 1; color: center.lineAnim }
                }
                MouseArea {
                    id: sbMa
                    anchors.fill: parent
                    enabled: center.scrollable
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    property real grabY: -1       // где схватили ползунок; -1 — клик мимо, листаем страницу
                    onPressed: m => {
                        if (m.y >= sbar.thumbY && m.y <= sbar.thumbY + sbar.thumbH) grabY = m.y - sbar.thumbY;
                        else { grabY = -1; center.scrollBy((m.y < sbar.thumbY ? -1 : 1) * (center.viewRows - 2) * center.lh); }
                    }
                    onPositionChanged: m => { if (pressed && grabY >= 0) center.jump((m.y - grabY) / Math.max(1, sbar.height - sbar.thumbH) * sbar.over); }
                }
            }
            Rectangle {
                id: titleTag
                visible: center.morph > 0
                opacity: center.morph
                x: 2 * center.cw
                width: tt.implicitWidth; height: center.lh
                color: "transparent"
                Rectangle {   // подложка только над рамкой: ниже уже есть фон, второй слой темнил бы половину подписи
                    x: -3; width: parent.width + 6; height: Math.round(center.lh / 2)
                    topLeftRadius: Math.min(Theme.hyprRounding, height); topRightRadius: topLeftRadius
                    color: center.bgColor
                }
                Row {
                    id: tt
                    Label { height: center.lh; verticalAlignment: Text.AlignVCenter; color: center.lineAnim
                            text: "[ " + (root.dnd ? "DO NOT DISTURB " : "NOTIFICATIONS ") }
                    FlipNum { height: center.lh; font: cprobe.font; color: center.lineAnim; text: String(root.history.length) }
                    Label { height: center.lh; verticalAlignment: Text.AlignVCenter; color: center.lineAnim; text: " ]" }
                }
            }
        }
    }
}
