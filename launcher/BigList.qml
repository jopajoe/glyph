import QtQuick
import "../common"

// Список лаунчера (стили big и card). Строки стоят на своих местах и прокручиваются плавно, по ним ездит одна белая полоса:
// что выбрано, видно всегда
Item {
    id: list
    property var app: null               // ModLauncher
    property var win: null
    property int rowH: 34
    property int rowW: width             // строки сразу по конечной ширине: иначе текст обрезался бы заново каждый кадр
    property real fullH: height          // высота, когда окно доехало
    property real winY: 0                // верх списка в окне — для появления
    property bool num: true
    property int capAt: -1               // перед какой строкой подпись
    property string cap: ""
    property int capH: rowH
    property bool thumb: true            // где мы в списке — полоска у правого края
    readonly property int n: app.results.length
    readonly property int slotsN: Math.max(1, Math.floor((fullH - (capAt > 0 ? capH : 0)) / rowH))
    Binding { target: list.app; property: "bigSlots"; value: list.slotsN }
    function absY(i) { return i * rowH + (capAt > 0 && i >= capAt ? capH : 0); }
    readonly property bool ride: !app.jump && app.roll >= 1
    property real scrollY: absY(app.top)
    Behavior on scrollY { enabled: list.ride; NumberAnimation { duration: Fx.scrollMs; easing.type: Fx.scrollEasing } }
    property real barY: absY(app.sel)
    Behavior on barY { enabled: list.ride; NumberAnimation { duration: Fx.ms(120); easing.type: Easing.OutCubic } }
    readonly property int first: {
        const y = scrollY, c = capAt;
        return Math.max(0, c > 0 && y >= c * rowH ? Math.max(c, Math.floor((y - capH) / rowH)) : Math.floor(y / rowH));
    }
    function lineAt(y) { return Math.max(0, Math.floor((winY + y) / win.lh)); }
    Item {
        anchors.fill: parent; clip: true
        Item {
            visible: list.capAt > 0; y: list.capAt * list.rowH - list.scrollY; width: list.rowW; height: list.capH
            BigText { id: cap; x: 16; anchors.verticalCenter: parent.verticalCenter; o: 0.45; text: list.app.scramble(list.cap, list.app.rowP(list.lineAt(parent.y))) }
            Rectangle { x: cap.x + cap.implicitWidth + 10; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 16; height: 1; color: Theme.ink("#e6e6e6"); opacity: 0.35 * Math.min(1, list.app.intro * 1.5) }
        }
        Repeater {
            id: rows
            model: list.slotsN + 2       // строки по кругу: при прокрутке меняется одна, а не все
            BigRow {
                required property int index
                readonly property int at: list.first + ((index - list.first) % rows.count + rows.count) % rows.count
                app: list.app; i: at < list.n ? at : -1
                num: list.num
                screenW: list.win ? list.win.width : 2560
                // раскрываются действия по Shift: они стоят на своих местах и открываются шторкой, строки ниже съезжают
                readonly property real gap: list.app.xCount * list.rowH * list.app.xReveal
                cut: xk ? Math.max(0, Math.min(list.rowH, Math.round(gap - (xk - 1) * list.rowH))) : list.rowH
                y: Math.round(list.absY(at) - list.scrollY - (list.app.xCount > 0 && at > list.app.shiftAt + list.app.xCount ? list.app.xCount * list.rowH - gap : 0)); width: list.rowW; height: list.rowH
                barY: list.barY - list.absY(at)
                line: list.lineAt(y)
            }
        }
    }
    Rectangle {
        visible: list.thumb && list.n > list.slotsN && list.app.roll >= 1
        x: parent.width - 1; width: 3; color: Theme.ink("#e6e6e6")
        height: Math.max(16, Math.round(parent.height * list.slotsN / Math.max(1, list.n)))
        y: Math.round((parent.height - height) * Math.min(1, list.scrollY / Math.max(1, list.absY(list.n - list.slotsN))))
    }
}
