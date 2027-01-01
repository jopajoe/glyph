import QtQuick
import Quickshell
import "../common"

// Белая плашка лаунчера (стиль big): выбранное крупно (BigFace.qml). Что показать, решает BigSpec.spec()
Item {
    id: pl
    property var app: null
    property var win: null
    property var sp: ({})
    property int line: 1
    clip: true
    readonly property color paper: sp.sw !== undefined && sp.sw !== null ? sp.sw : sp.red ? app.depsRed : Theme.ink("#e6e6e6")
    readonly property color ink: sp.sw && (sp.dark === true) !== Theme.light ? "#ffffff" : "#000000"     // образец цвета светлая тема не переворачивает, а текст на нём — да
    Rectangle { id: bg; anchors.fill: parent; color: pl.paper
        layer.enabled: Theme.fxActive && !!pl.sp.sw; layer.effect: ThemeKeep { src: bg; winX: 0; screenW: pl.win.width; full: 1 } }

    property bool brief: false           // подробности справа от списка: на плашке их не повторяем

    // сменилось выбранное: прежнее уходит точками ровно там, где проступает новое, — плашка не мигает.
    // Листают быстро — меняется сразу
    property int act: 0
    property var s0: ({})
    property var s1: ({})
    property string key: ""
    property real k: 1
    property real last: 0
    function put() {
        const nk = String(sp.key || "");
        if (nk !== key) {
            const t = Date.now(), quick = t - last < 130; last = t;
            act = 1 - act; key = nk; ka.stop();
            if (quick || !app || app.roll < 1) k = 1; else { k = 0; ka.restart(); }
        }
        if (act) s1 = sp; else s0 = sp;
    }
    onSpChanged: put()
    Component.onCompleted: put()
    NumberAnimation { id: ka; target: pl; property: "k"; to: 1; duration: Fx.ms(170); easing.type: Easing.OutQuad }
    readonly property real show: app ? app.rowP(line + 2) : 1

    Repeater {
        model: 2
        BigFace {
            id: fc
            required property int index
            on: index === pl.act
            anchors.fill: parent
            app: pl.app; win: pl.win; sp: index ? pl.s1 : pl.s0; ink: pl.ink; brief: pl.brief
            visible: on || pl.k < 1
            layer.enabled: pl.k < 1 || pl.show < 1
            layer.effect: ShaderEffect { property real k: fc.on ? Math.min(pl.k, pl.show) : pl.k; property size size: Qt.size(fc.width, fc.height); fragmentShader: Qt.resolvedUrl(fc.on ? "dissolve.frag.qsb" : "leave.frag.qsb") }
        }
    }
    MouseArea {
        anchors.fill: parent; z: -1
        enabled: pl.app !== null && pl.app.open
        cursorShape: Qt.PointingHandCursor
        onClicked: m => { pl.app.shiftLaunch = (m.modifiers & Qt.ShiftModifier) !== 0; pl.app.launch(pl.app.sel); pl.app.shiftLaunch = false; }
        onWheel: w => pl.app.wheelBy(w.angleDelta.y)
    }
}
