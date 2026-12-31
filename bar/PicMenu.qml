// Рама окон-картинок бара (звук, погода): фон, рамка, рост из кнопки, переезд к соседней кнопке со сменой содержимого.
// Содержимое — PicSound.qml / PicWeather.qml; размеры берутся от него. Поверхность окна не двигается и покадрово не
// меняется: место под весь путь занято сразу (menuPopup.spanL/spanW), едет только рисунок.
import QtQuick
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
    readonly property real fullW: load.item ? load.item.implicitWidth : 340
    readonly property real fullH: load.item ? load.item.implicitHeight : 300
    readonly property var content: load.item
    width: fullW
    height: boxH

    property real boxH: fullH
    Behavior on boxH { enabled: pm.live && pm.p >= 1; NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing } }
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
    SequentialAnimation {
        id: swapAnim
        NumberAnimation { target: pm; property: "swap"; to: 0; duration: Fx.ms(130) }
        ScriptAction { script: pm.cur = pm.kind }
        NumberAnimation { target: pm; property: "swap"; to: 1; duration: Fx.ms(260) }
    }

    Rectangle {
        x: pm.sx; width: pm.sw; height: pm.sh
        visible: pm.sh > 1
        color: pm.bgColor
        radius: pm.rr
    }
    Item {
        id: holder
        width: pm.fullW; height: Math.max(1, Math.ceil(pm.boxH))
        clip: true
        visible: pm.p > 0
        Loader {
            id: load
            source: pm.cur === "weather" ? "PicWeather.qml" : pm.cur === "audio" ? "PicSound.qml" : ""
            onLoaded: { item.root = Qt.binding(() => pm.host); item.menu = Qt.binding(() => pm.menu); item.live = Qt.binding(() => pm.live && load.status === Loader.Ready); }
        }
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
    Rectangle {
        x: pm.sx; width: pm.sw; height: pm.sh
        visible: pm.sh > 1
        color: "transparent"
        radius: pm.rr
        border.width: 1; border.color: pm.host ? pm.host.fgColor : "white"
        opacity: Fx.frameOpacity
    }
}
