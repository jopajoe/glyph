// Quickshell: все окна сеткой с живыми превью, быстрый переход к окну.
// Часть общей оболочки (shell.qml, запуск qs-run)
// Показать/скрыть: qs ipc call windows toggle
//
// Окна идут в порядке недавнего использования; при открытии выбрано предыдущее окно
// (Super+A, Enter — вернуться назад).
// Набор текста подсвечивает подходящие окна (по приложению и заголовку), выбор прыгает на лучшее;
// русская раскладка тоже понимается: «ашкуащч» = firefox.
// Клавиши: стрелки — выбор, Tab / Shift+Tab — следующее/предыдущее совпадение, Enter — перейти,
// Backspace — стереть, Esc — очистить поиск, потом закрыть. Мышь: наведение выбирает, клик переходит.
// Закрыть окно: Del, средняя кнопка или [x] на карточке; убить процесс (kill -9): Shift+Del или Shift+клик по [x].
// Пока список открыт, он живой: закрытые окна растворяются, новые проявляются, остальные плавно переезжают.
//
// Скорость: список собирается из памяти (без hyprctl), порядок недавности ведётся по событиям,
// карточки с захватом экрана живут постоянно — при открытии они только встают на свои места.

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import "../common"

Scope {
    id: root

    // ---- стиль ----
    readonly property string fontName: Settings.mono
    readonly property color fgColor: Theme.ink("#e6e6e6")
    readonly property color dimColor: Theme.ink("#8a8a8a")
    readonly property color bgColor: Theme.bg(0.6)   // оттенок и прозрачность окон из настроек, авто-прозрачность
    readonly property int cardW: 300
    readonly property int cardH: 169
    readonly property int gridCols: 4
    readonly property int maxRows: 3
    readonly property int cellW: cardW + 16
    readonly property int cellH: cardH + 40
    readonly property string glitch: "#%&@$*+=/\\<>01"
    function scramble(str, p) {
        return Fx.scramble(str, p, "windows");   // общий пресет: common/Fx.qml
    }

    // ---- состояние ----
    property bool open: false
    property var list: []          // [{ addr, cls, name, icon, title, ws, tl }] в порядке показа
    property var slotOf: ({})      // адрес -> место в сетке
    property int sel: 0
    property string query: ""
    property var hoverPos: null    // первая точка мыши после открытия

    // ---- порядок недавнего использования ----
    property var mru: []           // адреса "0x...", первый — текущее окно
    function touch(a) {
        if (!a) return;
        mru = [a].concat(mru.filter(x => x !== a));
    }
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            const t = Hyprland.activeToplevel;
            if (t) root.touch("0x" + t.address);
        }
        function onRawEvent(event) {
            if (event.name === "closelayer" && event.data === "qs-windows") root.runPending();
        }
    }
    // при старте берём историю фокуса у Hyprland один раз
    Process {
        running: true
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(this.text).sort((a, b) => a.focusHistoryID - b.focusHistoryID);
                    const seen = root.mru.slice();
                    for (const c of arr) if (!seen.includes(c.address)) seen.push(c.address);
                    root.mru = seen;
                } catch (e) {}
            }
        }
    }

    // ---- поиск ----
    // набранное в русской раскладке -> латиница по тем же клавишам
    readonly property string ruKeys: "йцукенгшщзхъфывапролджэячсмитьбю"
    readonly property string enKeys: "qwertyuiop[]asdfghjkl;'zxcvbnm,."
    function ruToEn(s) {
        let o = "";
        for (const ch of s) { const i = ruKeys.indexOf(ch); o += i >= 0 ? enKeys[i] : ch; }
        return o;
    }
    // где совпало: { field: "name"|"title"|"cls", at, len } или null
    function matchOf(it, q) {
        if (!q) return null;
        const qs = [q.toLowerCase()];
        const alt = ruToEn(qs[0]);
        if (alt !== qs[0]) qs.push(alt);
        for (const f of ["name", "cls", "title"]) {
            const v = String(it[f] || "").toLowerCase();
            for (const x of qs) {
                const at = v.indexOf(x);
                if (at >= 0) return { field: f, at: at, len: x.length };
            }
        }
        return null;
    }
    readonly property var matches: list.map(it => matchOf(it, query))
    function isMatch(i) { return !query || matches[i] !== null; }
    // лучшее совпадение: начало имени приложения, потом любое в имени, потом заголовок; при равенстве — недавнее
    function bestMatch() {
        let best = -1, bestScore = 99;
        for (let i = 0; i < list.length; i++) {
            const m = matches[i];
            if (!m) continue;
            const s = (m.field === "title" ? 4 : 0) + (m.at === 0 ? 0 : 2);
            if (s < bestScore) { bestScore = s; best = i; }
        }
        return best;
    }
    onQueryChanged: {
        if (!query) return;
        const b = bestMatch();
        if (b >= 0) sel = b;
    }
    function stepMatch(d) {
        const n = list.length;
        if (!n) return;
        for (let k = 1; k <= n; k++) {
            const i = ((sel + d * k) % n + n) % n;
            if (isMatch(i)) { sel = i; return; }
        }
    }
    function moveSel(d) {
        const n = list.length;
        if (!n) return;
        if (query) { stepMatch(d > 0 ? 1 : -1); return; }
        sel = Math.max(0, Math.min(n - 1, sel + d));
    }
    function hoverAt(i, gx, gy) {
        if (!hoverPos) { hoverPos = { x: gx, y: gy }; return; }
        if (Math.abs(gx - hoverPos.x) + Math.abs(gy - hoverPos.y) < 4) return;
        hoverPos = { x: -1e6, y: -1e6 };   // дальше — всегда
        sel = i;
    }

    // имя и иконка из .desktop. Список .desktop грузится не сразу после старта:
    // когда он догрузится, имена в уже открытом списке обновятся
    function withApp(it) {
        const entry = DesktopEntries.heuristicLookup(it.cls);
        return Object.assign({}, it, {
            name: entry && entry.name ? entry.name : (it.cls || "?"),
            icon: entry && entry.icon ? entry.icon : it.cls.toLowerCase()
        });
    }
    readonly property int appCount: DesktopEntries.applications.values.length
    onAppCountChanged: if (list.length) list = list.map(withApp)

    // ---- список: мгновенно из памяти ----
    // keep: список уже на экране — сохраняем порядок, мёртвые убираем, новые дописываем в конец
    function buildList(keep) {
        const prev = {};
        if (keep) list.forEach((it, i) => prev[it.addr] = i);
        const selAddr = keep && list[sel] ? list[sel].addr : null;
        const mr = a => { const i = mru.indexOf(a); return i < 0 ? 1e6 : i; };
        const rank = a => keep ? (prev[a] !== undefined ? prev[a] : 1e7 + mr(a)) : mr(a);
        const tls = Hyprland.toplevels.values.filter(t => t.wayland && t.workspace && t.workspace.id !== -1);
        const items = tls.map(t => {
            const o = t.lastIpcObject || {};
            return withApp({
                addr: "0x" + t.address,
                cls: t.wayland.appId || o.class || "",
                title: t.title || t.wayland.title || "",
                ws: t.workspace.id > 0 ? String(t.workspace.id) : "S",
                tl: t
            });
        });
        items.sort((a, b) => rank(a.addr) - rank(b.addr));
        const so = {};
        items.forEach((it, i) => so[it.addr] = i);
        list = items;
        slotOf = so;
        if (keep) {
            // выбор остаётся на том же окне; если его закрыли — на том же месте (туда съедет следующее)
            sel = selAddr && so[selAddr] !== undefined ? so[selAddr] : Math.max(0, Math.min(sel, items.length - 1));
            gridArea.topRow = Math.min(gridArea.topRow, Math.max(0, Math.ceil(items.length / gridCols) - maxRows));
        }
    }
    // окна появляются/исчезают, пока список открыт — пересобираем (с задержкой: Hyprland шлёт события пачкой)
    Timer { id: rebuildT; interval: 60; onTriggered: if (root.open) root.buildList(true) }
    function scheduleRebuild() { if (open) rebuildT.restart(); }

    // ---- закрытие окон ----
    // force = false: вежливо, как Super+C; true: kill -9 процесса (pid берём у Hyprland в момент убийства)
    signal closeRequested(string addr)
    property var shots: ({})   // адрес -> снимок карточки на момент закрытия (ItemGrabResult), для анимации исчезновения
    function closeAt(i, force) {
        const it = list[i];
        if (!it) return;
        closeRequested(it.addr);
        if (force) killComp.createObject(root, { addr: it.addr });
        else if (it.tl && it.tl.wayland) it.tl.wayland.close();
    }
    Component {
        id: killComp
        Process {
            id: kp
            property string addr
            command: ["hyprctl", "clients", "-j"]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const c = JSON.parse(this.text).find(x => x.address === kp.addr);
                        if (c && c.pid > 0) Quickshell.execDetached(["kill", "-9", String(c.pid)]);
                    } catch (e) {}
                    kp.destroy();
                }
            }
        }
    }
    // карточка уничтожена (окно закрылось): на её месте призрак растворяется
    function cardGone(c) {
        const shot = shots[c.addr];
        delete shots[c.addr];
        scheduleRebuild();
        if (!open || c.slot < 0 || !c.onScreen || !Fx.glitchOn) return;   // глитч выключен — без призрака
        ghostComp.createObject(gridArea, {
            x: c.x, y: c.y, keep: shot || null, shot: shot ? shot.url : "",
            icon: c.it.icon || "", label: (c.it.name || "") + "  " + (c.it.title || "")
        });
    }
    Component {
        id: ghostComp
        Item {
            id: gh
            property var keep          // держит снимок живым, пока жив призрак
            property url shot
            property string icon
            property string label
            property real k: 1         // 1 -> 0
            z: 2
            width: root.cellW
            height: root.cellH
            // превью (снимок или иконка) рисуется скрыто и рассыпается шейдером на пиксели
            Rectangle {
                id: ghPv
                x: 8; y: 8
                width: root.cardW; height: root.cardH
                color: "#111111"
                border.width: 1
                border.color: "#44ffffff"
                clip: true
                Image {
                    id: ghShot
                    anchors.fill: parent; source: gh.shot; visible: gh.shot != ""
                    layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: ghShot; screenW: win.width; full: 1 }
                }
                IconImage {
                    id: ghIcon
                    layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: ghIcon; screenW: win.width }
                    anchors.centerIn: parent
                    implicitSize: 64
                    visible: gh.shot == "" && source != ""
                    source: gh.icon ? Quickshell.iconPath(gh.icon, true) : ""
                    opacity: 0.85
                }
            }
            ShaderEffectSource { id: ghSrc; sourceItem: ghPv; hideSource: true }
            // атлас символов для ASCII: шкала яркости тем же шрифтом, белым; в шейдере символ = клетка
            Text {
                id: ghAtlas
                readonly property string ramp: " .:-=+*#%@"
                text: ramp
                color: "#ffffff"
                font.family: root.fontName
                font.pixelSize: 12
                font.bold: true
                font.hintingPreference: Font.PreferFullHinting
                renderType: Text.NativeRendering
            }
            ShaderEffectSource { id: ghAtlasSrc; sourceItem: ghAtlas; hideSource: true; smooth: false }
            ShaderEffect {
                x: ghPv.x; y: ghPv.y
                width: ghPv.width
                height: ghPv.height * (1 + drop)
                property var source: ghSrc
                property var atlas: ghAtlasSrc
                property real t: 1 - gh.k
                property size px: Qt.size(width, height)
                property real drop: 0.45
                property size cellSz: Qt.size(Math.round(ghAtlas.implicitWidth / ghAtlas.ramp.length), Math.round(ghAtlas.implicitHeight))
                property real nGlyph: ghAtlas.ramp.length
                fragmentShader: Qt.resolvedUrl("ascii.frag.qsb")
            }
            Label {
                x: 8
                y: 8 + root.cardH + 4
                width: root.cardW
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.scramble(gh.label, Math.max(0, gh.k * 1.4 - 0.4))   // подпись рассыпается быстрее картинки
                color: root.dimColor
            }
            NumberAnimation { id: ghA; target: gh; property: "k"; from: 1; to: 0; duration: 950; onFinished: gh.destroy() }
            Component.onCompleted: ghA.start()
        }
    }

    function show() {
        if (open) return;
        runPending();
        buildList();
        query = "";
        hoverPos = null;
        sel = list.length > 1 ? 1 : 0;
        open = true;
    }
    function hide() { open = false; }
    function toggle() { if (open) hide(); else show(); }

    GlobalShortcut { appid: "qs"; name: "windows"; onPressed: root.toggle() }

    IpcHandler {
        target: "windows"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
    }

    // ---- переход к окну ----
    // выполняется после снятия слоя (событие closelayer), иначе Hyprland вернёт фокус прошлому окну
    property var pendingAction: null
    function runPending() {
        focusFallback.stop();
        const f = pendingAction;
        pendingAction = null;
        if (f) f();
    }
    Timer { id: focusFallback; interval: 320; onTriggered: root.runPending() }
    Component {
        id: luaComp
        Process {
            property string code
            command: ["hyprctl", "eval", code]
            running: true
            onExited: destroy()
        }
    }
    function choose(i) {
        const it = list[i];
        if (!it) return;
        const a = "address:" + it.addr;
        // фокус; в scrolling-лейауте ещё и вдвигаем колонку в кадр
        pendingAction = () => luaComp.createObject(root, { code:
            `local w = hl.get_window("${a}"); if w then hl.dispatch(hl.dsp.focus({ window = w })); `
            + `local ws = hl.get_active_workspace(); if ws and ws.tiled_layout == "scrolling" then `
            + `hl.dispatch(hl.dsp.layout("fit_into_view")) end end` });
        hide();
        focusFallback.restart();
    }

    // ---- анимация: как у лаунчера и меню бара (образец — bar/ModBar.qml menuPopup) ----
    // окно разворачивается сверху вниз, подписи и карточки проявляются из шума, под конец дорисовывается рамка;
    // закрытие — то же обратно. Тайминги общие: Fx.revealMs / Fx.morphMs / Fx.closeMs
    property real roll: 1      // высота окна 0..1
    property real reveal: 0    // подписи и карточки
    property real intro: 0     // белая рамка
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
        font.bold: true
        font.hintingPreference: Font.PreferFullHinting
        renderType: Text.NativeRendering
    }

    // мигающий курсор поиска
    property bool blinkOn: true
    Timer { interval: 530; repeat: true; running: root.open; onTriggered: root.blinkOn = !root.blinkOn }

    PanelWindow {
        id: win
        visible: root.open || hideAnim.running
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-windows"
        // тема (common/Theme.qml): шейдер на всё окно; превью и иконки остаются в родных цветах (ThemeKeep)
        Component { id: winFx; ThemeFx { itemX: 0; screenW: win.width } }
        Binding { target: win.contentItem.layer; property: "effect"; value: winFx }
        Binding { target: win.contentItem.layer; property: "enabled"; value: Theme.fxActive && win.visible }
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        MouseArea { anchors.fill: parent; onClicked: root.hide() }   // клик мимо — закрыть

        Label { id: probe; visible: false; text: "M".repeat(100) }
        readonly property real cw: probe.implicitWidth / 100
        readonly property int lh: probe.implicitHeight + 6

        // ---- клавиатура ----
        Item {
            id: keys
            focus: true
            Keys.onPressed: ev => {
                const k = ev.key;
                if (k === Qt.Key_Escape) { if (root.query) root.query = ""; else root.hide(); }
                else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.choose(root.sel);
                else if (k === Qt.Key_Delete) root.closeAt(root.sel, !!(ev.modifiers & Qt.ShiftModifier));
                else if (k === Qt.Key_Backtab || (k === Qt.Key_Tab && (ev.modifiers & Qt.ShiftModifier))) root.stepMatch(-1);
                else if (k === Qt.Key_Tab) root.stepMatch(1);
                else if (k === Qt.Key_Left) root.moveSel(-1);
                else if (k === Qt.Key_Right) root.moveSel(1);
                else if (k === Qt.Key_Up) root.moveSel(root.query ? -1 : -root.gridCols);
                else if (k === Qt.Key_Down) root.moveSel(root.query ? 1 : root.gridCols);
                else if (k === Qt.Key_Backspace) {
                    root.query = (ev.modifiers & Qt.ControlModifier) ? "" : root.query.slice(0, -1);
                }
                else if (ev.text && ev.text.length === 1 && ev.text >= " " && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier)))
                    root.query += ev.text;
                else return;
                root.blinkOn = true;
                ev.accepted = true;
            }
        }
        Connections {
            target: root
            function onOpenChanged() { if (root.open) keys.forceActiveFocus(); }
        }

        // ---------- рамка ----------
        Item {
            id: box
            readonly property int pad: 24
            readonly property int rowsAll: Math.max(1, Math.ceil(root.list.length / root.gridCols))
            readonly property int rowsShown: Math.min(root.maxRows, rowsAll)
            width: root.gridCols * root.cellW + 2 * pad
            readonly property real fullH: header.height + rowsShown * root.cellH + footer.height + 2 * pad + 8
            // разворачивается вниз от своего верхнего края (центр — по полной высоте)
            height: root.roll >= 1 ? fullH : Math.max(2, Math.round(fullH * root.roll))
            clip: root.roll < 1
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - fullH) / 2)
            // где окно — для авто-прозрачности (common/Theme.qml); только раскрытое до конца
            readonly property var ownRect: root.open && root.roll >= 1 && !hideAnim.running && (x + y + width + height >= 0)
                ? (p => [p.x, p.y, width, height])(mapToItem(null, 0, 0)) : null
            onOwnRectChanged: Theme.setOwnRect(win.screen ? win.screen.name : "", "windows", ownRect)
            Component.onDestruction: Theme.setOwnRect(win.screen ? win.screen.name : "", "windows", null)

            MouseArea { anchors.fill: parent }   // клики внутри не закрывают

            Rectangle { anchors.fill: parent; anchors.margins: 0.5; color: root.bgColor; radius: Theme.radiusFor(width, height) }

            // белая линия по периметру прорисовывается, разрыв под заголовок
            Shape {
                id: frame
                opacity: Fx.frameOpacity   // прозрачность рамок (Settings > Look)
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
                    // контур со скруглением как у окон Hyprland (0 — прямые углы); разрыв под заголовок
                    PathPolyline { path: Theme.roundRectPath(frame.x0, frame.y0, frame.x1, frame.y1, Theme.radiusFor(frame.x1 - frame.x0, frame.y1 - frame.y0), frame.tx0, frame.tx1) }
                }
            }
            // заголовок — вне обрезки окна: при разворачивании (roll) окно режется по своему краю,
            // а заголовок висит над ним на линии рамки (как у лаунчера)
            Item {
                parent: box.parent
                x: box.x; y: box.y; z: box.z + 5
                width: box.width; height: box.height
                opacity: box.opacity; visible: box.visible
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
                    text: root.scramble("[ WINDOWS " + root.list.length + " ]", root.reveal)
                }
            }

            // ---- строка поиска ----
            Item {
                id: header
                x: box.pad
                y: box.pad
                width: box.width - 2 * box.pad
                height: win.lh + 10
                Label {
                    id: prompt
                    anchors.verticalCenter: parent.verticalCenter
                    text: "> "
                    color: root.dimColor
                }
                Label {
                    id: qText
                    x: prompt.implicitWidth
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.query || "type to search"
                    color: root.query ? root.fgColor : Theme.ink("#555555")
                }
                Label { id: qMeasure; visible: false; text: root.query }
                Rectangle {   // блочный курсор
                    visible: root.blinkOn && root.open
                    x: prompt.implicitWidth + (root.query ? qMeasure.implicitWidth : 0)
                    Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }   // курсор доезжает, а не прыгает
                    anchors.verticalCenter: parent.verticalCenter
                    width: win.cw
                    height: probe.implicitHeight
                    color: root.fgColor
                }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.dimColor
                    text: {
                        if (!root.query) return "";
                        const n = root.matches.filter(m => m !== null).length;
                        return n ? n + " match" + (n > 1 ? "es" : "") : "no matches";
                    }
                }
            }

            // ---- карточки: постоянные, по одной на окно; место в сетке = порядок недавности ----
            Item {
                id: gridArea
                x: box.pad - 8
                y: header.y + header.height + 6
                width: root.gridCols * root.cellW
                height: box.rowsShown * root.cellH
                clip: true

                // прокрутка, если окон больше, чем влезает: выбранная строка всегда видна
                property int topRow: 0
                Connections {
                    target: root
                    function onSelChanged() {
                        const r = Math.floor(root.sel / root.gridCols);
                        if (r < gridArea.topRow) gridArea.topRow = r;
                        else if (r >= gridArea.topRow + root.maxRows) gridArea.topRow = r - root.maxRows + 1;
                    }
                    function onOpenChanged() { if (root.open) gridArea.topRow = Math.max(0, Math.floor(root.sel / root.gridCols) - root.maxRows + 1); }
                }
                property real scrollY: topRow * root.cellH
                Behavior on scrollY { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                WheelHandler {
                    onWheel: ev => {
                        const maxTop = Math.max(0, box.rowsAll - root.maxRows);
                        gridArea.topRow = Math.max(0, Math.min(maxTop, gridArea.topRow + (ev.angleDelta.y > 0 ? -1 : 1)));
                    }
                }

                Repeater {
                    model: Hyprland.toplevels
                    Item {
                        id: card
                        required property var modelData           // HyprlandToplevel
                        // адрес не меняется: берём один раз, чтобы при удалении окна он не слетел вместе с modelData
                        readonly property string addr: addr0
                        property string addr0: "0x" + modelData.address
                        Component.onCompleted: { addr0 = addr0; place(); root.scheduleRebuild(); }
                        readonly property int slot: root.slotOf[addr] !== undefined ? root.slotOf[addr] : -1
                        // list и slotOf обновляются не одновременно: на миг slot может указывать мимо списка
                        readonly property var it: (slot >= 0 && root.list[slot]) || ({})
                        readonly property bool sel: slot === root.sel
                        readonly property bool hit: slot >= 0 && root.isMatch(slot)
                        readonly property var m: slot >= 0 ? root.matches[slot] : null
                        readonly property int row: Math.floor(slot / root.gridCols)
                        readonly property bool onScreen: slot >= 0 && row >= gridArea.topRow - 1 && row <= gridArea.topRow + root.maxRows
                        visible: slot >= 0
                        width: root.cellW
                        height: root.cellH

                        // место в сетке: пока список на экране — переезд плавный, новое окно проявляется на месте
                        property real sx: 0
                        property real sy: 0
                        property int lastSlot: -1
                        property real born: 1            // 0 -> 1: появление нового окна
                        x: sx
                        y: sy - gridArea.scrollY
                        function place() {
                            if (slot < 0) { lastSlot = -1; return; }
                            const nx = (slot % root.gridCols) * root.cellW;
                            const ny = Math.floor(slot / root.gridCols) * root.cellH;
                            const live = root.open && root.reveal >= 1;
                            if (live && lastSlot >= 0) {
                                moveX.to = nx; moveY.to = ny;
                                moveAnim.restart();
                            } else {
                                moveAnim.stop();
                                sx = nx; sy = ny;
                                if (live) bornAnim.restart();
                            }
                            lastSlot = slot;
                        }
                        onSlotChanged: place()
                        ParallelAnimation {
                            id: moveAnim
                            NumberAnimation { id: moveX; target: card; property: "sx"; duration: 240; easing.type: Easing.OutCubic }
                            NumberAnimation { id: moveY; target: card; property: "sy"; duration: 240; easing.type: Easing.OutCubic }
                        }
                        NumberAnimation { id: bornAnim; target: card; property: "born"; from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }
                        // у нового окна wayland-хэндл приходит чуть позже — тогда оно и попадает в список
                        readonly property bool hasWl: !!(modelData && modelData.wayland)
                        onHasWlChanged: root.scheduleRebuild()
                        Component.onDestruction: root.cardGone(card)

                        // закрытие запрошено: снимок для призрака и приглушение, пока окно не ушло
                        // (если окно спросило «сохранить?» и не закрылось — через 2 с карточка вернётся)
                        property bool closing: false
                        Connections {
                            target: root
                            function onCloseRequested(a) {
                                if (a !== card.addr) return;
                                card.closing = true;
                                closingT.restart();
                                pv.grabToImage(r => root.shots[card.addr] = r);
                            }
                        }
                        Timer { id: closingT; interval: 2000; onTriggered: card.closing = false }

                        // карточки появляются по очереди (как в sharepicker)
                        readonly property real p: Math.max(0, Math.min(1, root.reveal * 1.6 - Math.min(slot, 4) * 0.12))   // задержка ограничена: дальние карточки тоже доходят до 1
                        readonly property real tp: Math.min(p, born)   // прогресс проявления подписи
                        opacity: Math.min(1, p * 2) * (hit ? 1 : 0.22) * born * (closing ? 0.45 : 1)
                        Behavior on opacity { enabled: root.reveal >= 1 && card.born >= 1; NumberAnimation { duration: 160 } }
                        scale: 0.88 + 0.12 * born
                        transform: Translate { y: (1 - Math.min(1, card.p * 1.5)) * 12 }

                        Rectangle {   // превью
                            id: pv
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
                                // источник постоянный — перепривязка ломает захват
                                captureSource: card.modelData.wayland
                                live: root.open && card.onScreen
                                paintCursor: false
                                constraintSize: Qt.size(root.cardW, root.cardH)
                                layer.enabled: Theme.fxActive
                                layer.effect: ThemeKeep { src: scv; screenW: win.width; full: 1 }
                            }
                            Timer {   // простаивающее окно кадр само не пришлёт: просим, пока пусто
                                interval: 300
                                repeat: true
                                triggeredOnStart: true
                                running: root.open && card.onScreen && !scv.hasContent
                                onTriggered: scv.captureFrame()
                            }
                            // нет превью — крупная иконка приложения
                            IconImage {
                                id: bigIcon
                                anchors.centerIn: parent
                                implicitSize: 64
                                visible: !scv.hasContent && source != ""
                                source: card.it.icon ? Quickshell.iconPath(card.it.icon, true) : ""
                                opacity: 0.85
                                layer.enabled: Theme.fxActive
                                layer.effect: ThemeKeep { src: bigIcon; screenW: win.width }
                            }
                            Label {
                                anchors.centerIn: parent
                                visible: !scv.hasContent && !bigIcon.visible
                                text: card.it.name || "?"
                                color: root.dimColor
                            }
                            // номер воркспейса — белая плашка в углу
                            Rectangle {
                                x: 6; y: 6
                                width: wsL.implicitWidth + 10
                                height: wsL.implicitHeight + 2
                                color: root.fgColor
                                Label { id: wsL; anchors.centerIn: parent; text: card.it.ws || ""; color: "#000000"; font.pixelSize: 14 }
                            }
                        }
                        // подпись: иконка, приложение, заголовок; совпавший кусок подчёркнут
                        IconImage {
                            id: ic
                            x: 8
                            y: 8 + root.cardH + 6
                            implicitSize: 16
                            source: card.it.icon ? Quickshell.iconPath(card.it.icon, true) : ""
                            visible: source != ""
                            layer.enabled: Theme.fxActive
                            layer.effect: ThemeKeep { src: ic; screenW: win.width }
                        }
                        Label {
                            x: ic.visible ? 30 : 8
                            y: 8 + root.cardH + 4
                            width: root.cardW - (x - 8)
                            elide: Text.ElideRight
                            textFormat: Text.StyledText
                            function esc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
                            function part(f, color) {
                                const v = String(card.it[f] || "");
                                const m = card.m;
                                if (!m || m.field !== f) return "<font color='" + color + "'>" + esc(v) + "</font>";
                                return "<font color='" + color + "'>" + esc(v.slice(0, m.at)) + "</font>"
                                     + "<u><font color='" + Theme.ink("#ffffff") + "'>" + esc(v.slice(m.at, m.at + m.len)) + "</font></u>"
                                     + "<font color='" + color + "'>" + esc(v.slice(m.at + m.len)) + "</font>";
                            }
                            readonly property string plain: (card.it.name || "") + "  " + (card.it.title || "")
                            text: card.tp < 1 ? esc(root.scramble(plain, card.tp))
                                  : part(card.m && card.m.field === "cls" ? "cls" : "name", card.sel ? root.fgColor : Theme.ink("#bbbbbb"))
                                    + "&nbsp;&nbsp;" + part("title", root.dimColor)
                        }
                        MouseArea {
                            id: cardMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => {
                                const g = mapToItem(null, mouse.x, mouse.y);
                                root.hoverAt(card.slot, g.x, g.y);
                            }
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton) root.closeAt(card.slot, false);
                                else root.choose(card.slot);
                            }
                        }
                        // [x] в углу превью при наведении: клик — закрыть, Shift+клик — kill -9
                        Rectangle {
                            visible: root.open && (cardMa.containsMouse || closeMa.containsMouse)
                            anchors.top: pv.top
                            anchors.right: pv.right
                            anchors.margins: 1
                            width: closeT.implicitWidth + 6
                            height: closeT.implicitHeight + 2
                            color: closeMa.containsMouse ? "#ff5555" : "#cc000000"
                            Label {
                                id: closeT
                                anchors.centerIn: parent
                                text: "[x]"
                                font.pixelSize: 14
                                color: closeMa.containsMouse ? "#000000" : root.fgColor
                            }
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => root.closeAt(card.slot, !!(mouse.modifiers & Qt.ShiftModifier))
                            }
                        }
                    }
                }

                // рамка выбора: бегущие "муравьи", плавно переезжает между карточками
                Item {
                    z: 3
                    visible: root.list.length > 0
                    x: (root.sel % root.gridCols) * root.cellW + 3
                    y: Math.floor(root.sel / root.gridCols) * root.cellH - gridArea.scrollY + 3
                    Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Shape {
                        width: root.cardW + 10; height: root.cellH - 6
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: root.fgColor; strokeWidth: 1; fillColor: "transparent"
                            strokeStyle: ShapePath.DashLine; dashPattern: [4, 3]
                            NumberAnimation on dashOffset { from: 0; to: 7; duration: 500; loops: Animation.Infinite; running: root.open }
                            startX: 0.5; startY: 0.5
                            PathLine { x: root.cardW + 9.5; y: 0.5 }
                            PathLine { x: root.cardW + 9.5; y: root.cellH - 6.5 }
                            PathLine { x: 0.5; y: root.cellH - 6.5 }
                            PathLine { x: 0.5; y: 0.5 }
                        }
                    }
                }

                Label {   // пусто
                    anchors.centerIn: parent
                    visible: root.list.length === 0
                    text: "[ no windows ]"
                    color: root.dimColor
                }
            }

            // ---- подсказка ----
            Item {
                id: footer
                x: box.pad
                y: gridArea.y + gridArea.height + 6
                width: box.width - 2 * box.pad
                height: win.lh
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "enter: go   del: close   shift+del: kill   tab: next match   arrows: move   esc: clear / close"
                    color: root.dimColor
                }
            }
        }
    }
}
