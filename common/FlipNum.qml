// Число, которое меняется перелистыванием: старая цифра уезжает вниз, новая заезжает сверху.
// Листаются только изменившиеся цифры; пустая строка — число уехало и места не занимает.
// Высоту можно задать снаружи (высота строки) — цифры встанут по середине, как у Text с AlignVCenter.
import QtQuick

Item {
    id: fn
    property string text: ""
    property color color: "white"
    property font font
    implicitWidth: cells.implicitWidth
    implicitHeight: probe.implicitHeight
    Text { id: probe; visible: false; text: "0"; font: fn.font; renderType: Text.NativeRendering }
    Row {
        id: cells
        layoutDirection: Qt.RightToLeft     // разряды считаем справа: 9 -> 10 листает единицы, а не сдвигает их
        Repeater {
            model: 4
            Item {
                id: cell
                required property int index
                readonly property string ch: fn.text.charAt(fn.text.length - 1 - index)
                property string cur: ""
                property string old: ""
                property real t: 1
                readonly property real k: Math.max(0, Math.min(1, t))
                property bool ready: false          // первое значение — сразу, без анимации
                Component.onCompleted: { cur = ch; ready = true; }
                onChChanged: {
                    if (!ready || ch === cur) return;
                    if (t > 0.9) { old = cur; cur = ch; flip.restart(); }
                    else cur = ch;                  // меняется быстрее, чем листается: подменяем ту, что ещё едет
                }
                NumberAnimation { id: flip; target: cell; property: "t"; from: 0; to: 1; duration: Fx.ms(320); easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                // новый разряд раздвигает место, лишний — отдаёт
                width: Math.round(cur === "" ? was.implicitWidth * (1 - k)
                    : old === "" && t < 1 ? now.implicitWidth * k : now.implicitWidth)
                height: fn.height
                layer.enabled: t < 1                // у краёв цифра тает, а не режется по линии
                layer.effect: EdgeFade { band: Math.max(3, (cell.height - fn.font.pixelSize * 0.66) / 2) }
                Text {
                    id: was
                    text: cell.old; visible: cell.t < 1; opacity: 1 - cell.k
                    y: Math.round(cell.t * cell.height); height: cell.height; verticalAlignment: Text.AlignVCenter
                    color: fn.color; font: fn.font; renderType: Text.NativeRendering
                }
                Text {
                    id: now
                    text: cell.cur
                    y: Math.round((cell.t - 1) * cell.height); height: cell.height; verticalAlignment: Text.AlignVCenter
                    color: fn.color; font: fn.font; renderType: Text.NativeRendering
                }
            }
        }
    }
}
