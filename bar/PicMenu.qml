// Рама окон бара: фон, рамка с именем окна в разрыве (как у остальных меню), рост из кнопки, переезд к соседней кнопке со сменой содержимого.
// Содержимое — файлы Pic*.qml (kinds ниже); размеры берутся от него. Поверхность окна не двигается и покадрово не
// меняется: место под весь путь занято сразу (menuPopup.spanL/spanW), едет только рисунок.
import QtQuick
import QtQuick.Shapes
import "../common"

Item {
    id: pm
    property var host: null                // ModBar: звук, погода, цвета
    property var menu: null              // окно меню (ModBar.qml, menuPopup)
    property string kind: ""             // что должно быть показано
    property string cur: kind            // что показано сейчас: меняется посреди перехода
    property color bgColor: "black"
    property real p: 0                   // раскрытие 0..1
    property real btnX: 0                // кнопка в баре: левый край и ширина, от левого края рамы
    property real btnW: 60
    property bool live: false            // окно открыто и не закрывается — картинки двигаются
    // содержимое, которое лежит не в файле, а прямо в ModBar.qml (словарь): размеры даёт он
    default property alias ext: extBox.data
    readonly property bool isExt: cur === "dict"
    property real extW: 340
    property real extH: 300
    property bool corners: false         // уголки-скобки, как у лаунчера
    readonly property real fullW: isExt ? extW : load.item ? load.item.implicitWidth : 340
    readonly property real fullH: isExt ? extH : load.item ? load.item.implicitHeight : 300
    readonly property var content: load.item
    width: fullW
    height: head + boxH
    // имя окна стоит на верхней линии, поэтому над рамкой — полстроки
    readonly property int head: Math.round(name.height / 2)
    readonly property real totalH: head + fullH      // высота, когда всё доехало
    // вид -> [имя на рамке, файл]; у трея и плеера имя — от программы
    readonly property var kinds: ({ audio: ["AUDIO", "PicSound"], weather: ["WEATHER", "PicWeather"], calendar: ["CALENDAR", "PicCalendar"], power: ["SYSTEM", "PicSystem"],
        player: ["", "PicPlayer"], cpu: ["CPU", "PicCpu"], gpu: ["GPU", "PicGpu"], ram: ["MEMORY", "PicRam"], pomo: ["POMODORO", "PicPomo"], screen: ["SCREEN TIME", "PicScreen"],
        privacy: ["PRIVACY", "PicPrivacy"], theme: ["THEME", "PicTheme"], net: ["NETWORK", "PicNet"], bluetooth: ["BLUETOOTH", "PicBt"], tray: ["", "PicTray"], dict: ["", ""], lyrics: ["", "PicLyrics"] })
    property string own: ""
    readonly property string ownNow: menu && menu.menuKind === cur ? String(menu.title || "") : ""
    onOwnNowChanged: if (ownNow) own = ownNow
    // имя сменилось при открытом окне (другой трек): собирается заново, разрыв рамки плавно подстраивается
    property real nameP: 1
    onOwnChanged: if (live && p >= 1 && swap >= 1) nameAnim.restart()
    NumberAnimation { id: nameAnim; target: pm; property: "nameP"; from: 0; to: 1; duration: Fx.ms(360) }
    TextMetrics { id: nameM; font.family: nameT.font.family; font.pixelSize: nameT.font.pixelSize; text: "[ " + pm.title + " ]" }
    property real nameW: Math.ceil(nameM.advanceWidth)
    Behavior on nameW { enabled: pm.live && pm.p >= 1 && pm.swap >= 1; NumberAnimation { duration: Fx.ms(240); easing.type: Easing.OutCubic } }
    readonly property string title: (kinds[cur] || [""])[0] || own || cur.toUpperCase()

    property real boxH: fullH
    Behavior on boxH { enabled: pm.live && (pm.p >= 1 || pm.isExt && pm.p > 0); NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing } }
    readonly property real g: 1 - Math.pow(1 - Math.max(0, Math.min(1, p)), 3)
    readonly property real sx: Math.round(Math.max(0, btnX) * (1 - g))
    readonly property real sw: Math.round(Math.min(btnW, fullW) + (fullW - Math.min(btnW, fullW)) * g)
    readonly property real sh: Math.round(boxH * g)
    readonly property real rr: Math.min(Theme.hyprRounding, sw / 2, sh / 2)

    // смена содержимого: старое рассыпается, новое собирается, рама тем временем едет
    property real swap: 1
    onKindChanged: {
        if (kind === cur) { if (swap < 1) swapAnim.restart(); return; }
        if (!live || p < 0.05) { swapAnim.stop(); swap = 1; cur = kind; return; }
        swapAnim.restart();
    }
    function redraw() { if (live && p >= 1) { swap = 0; swapAnim.restart(); } }      // то же окно, но всё внутри новое
    SequentialAnimation {
        id: swapAnim
        NumberAnimation { target: pm; property: "swap"; to: 0; duration: Fx.ms(130) }
        ScriptAction { script: pm.cur = pm.kind }
        NumberAnimation { target: pm; property: "swap"; to: 1; duration: Fx.ms(260) }
    }

    Rectangle {
        x: pm.sx; y: pm.head; width: pm.sw; height: pm.sh
        visible: pm.sh > 1
        color: pm.bgColor
        radius: pm.rr
    }
    Item {
        id: holder
        y: pm.head
        width: pm.fullW; height: Math.max(1, Math.ceil(pm.boxH))
        clip: true
        visible: pm.p > 0
        Loader {
            id: load
            source: pm.kinds[pm.cur] && pm.kinds[pm.cur][1] ? pm.kinds[pm.cur][1] + ".qml" : ""
            onLoaded: { item.root = Qt.binding(() => pm.host); item.menu = Qt.binding(() => pm.menu); item.live = Qt.binding(() => pm.live && load.status === Loader.Ready);
                if (item.nameBox === undefined) return;      // старые Pic*.qml без PicBase
                item.kind = pm.cur;
                item.nameBox = Qt.binding(() => Qt.vector4d(name.x - 3, 0, name.width + 6, name.height - pm.head)); }
        }
        Item { id: extBox; anchors.fill: parent }
        layer.enabled: pm.p < 1 || pm.swap < 1 || pm.rr > 0.5
        layer.effect: ShaderEffect {
            readonly property real p: Math.min(Math.max(0, pm.p * 1.25 - 0.2), pm.swap) >= 1 ? 1 : Math.min(Math.max(0, pm.p * 1.25 - 0.2), pm.swap)
            readonly property real ox: pm.btnX + pm.btnW / 2
            readonly property real rr: pm.rr
            readonly property size size: Qt.size(width, height)
            readonly property rect shape: Qt.rect(pm.sx, 0, pm.sw, pm.sh)
            fragmentShader: Qt.resolvedUrl("picreveal.frag.qsb")
        }
    }
    // подложка имени — только над линией: ниже уже лежит фон окна, второй слой дал бы тёмную плашку
    Rectangle { visible: name.visible && frame.visible; x: pm.sx + name.x; width: name.width; height: pm.head; color: pm.bgColor }
    // рамка: линия с разрывом под имя. Прямые углы — прямоугольники, скруглённые (как у окон Hyprland) — Shape
    Item {
        id: frame
        x: pm.sx; y: pm.head; width: pm.sw; height: pm.sh
        visible: pm.sh > 1
        opacity: Fx.frameOpacity
        readonly property color col: pm.host ? pm.host.fgColor : "white"
        // имя проявляется в конце раскрытия, разрыв раздвигается вместе с ним
        readonly property real t: Math.max(0, Math.min(1, (pm.p - 0.45) / 0.55))
        readonly property real g0: Math.min(name.x - 3, width)
        readonly property real g1: Math.min(g0 + (name.width + 6) * t, width)
        Rectangle { visible: pm.rr < 0.5; width: frame.g0; height: 1; color: frame.col }
        Rectangle { visible: pm.rr < 0.5; x: frame.g1; width: frame.width - frame.g1; height: 1; color: frame.col }
        Rectangle { visible: pm.rr < 0.5; width: 1; height: frame.height; color: frame.col }
        Rectangle { visible: pm.rr < 0.5; x: frame.width - 1; width: 1; height: frame.height; color: frame.col }
        Rectangle { visible: pm.rr < 0.5; y: frame.height - 1; width: frame.width; height: 1; color: frame.col }
        Shape {
            visible: pm.rr >= 0.5
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: frame.col; strokeWidth: 1; fillColor: "transparent"
                startX: frame.g1; startY: 0.5
                PathPolyline { path: Theme.roundRectPath(0.5, 0.5, frame.width - 0.5, frame.height - 0.5, pm.rr, frame.g0, frame.g1) }
            }
        }
        Repeater {      // уголки — только у квадратных окон: при скруглении Hyprland их нет
            model: pm.corners && pm.rr < 0.5 ? 4 : 0
            Item {
                required property int index
                readonly property bool r: index % 2 === 1
                readonly property bool b: index > 1
                x: r ? frame.width - 14 : 0; y: b ? frame.height - 14 : 0
                width: 14; height: 14; opacity: frame.t; visible: frame.t > 0
                Rectangle { x: parent.r ? 12 : 0; width: 2; height: 14; color: Theme.ink("#ffffff") }
                Rectangle { y: parent.b ? 12 : 0; width: 14; height: 2; color: Theme.ink("#ffffff") }
            }
        }
        Item {
            id: name
            x: Math.round(pm.cw * 2); y: -pm.head
            width: pm.nameW * frame.t; height: nameT.implicitHeight + 3
            visible: frame.t > 0
            clip: width < nameT.implicitWidth
            PicText {
                id: nameT
                anchors.verticalCenter: parent.verticalCenter
                text: Fx.scramble("[ " + pm.title + " ]", Math.min(frame.t, pm.swap, pm.nameP), "barMenu")
                font.family: pm.host ? pm.host.fontName : ""; font.pixelSize: pm.host ? pm.host.menuFontSize : 14
                color: frame.col
            }
        }
    }
    readonly property real cw: nameM.advanceWidth / Math.max(1, nameM.text.length)     // ширина символа
}
