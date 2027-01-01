import QtQuick

// Строка с числом: цифра, которая сменилась, прокатывается — стало больше, новая приезжает сверху, меньше — снизу.
// Остальные знаки стоят на месте. Если число меняется быстрее, чем крутится цифра (колесо громкости), прокрутка не
// начинается заново, а доезжает уже с новой цифрой. У краёв цифра тает (EdgeFade.qml). cap — высота верха цифр (см. bar/PicText.qml)
Item {
    id: r
    property string text: ""
    property color color: "white"
    property alias font: m.font
    property real cap: NaN
    property bool rolls: true            // false — менять сразу (строку сейчас рисует другая анимация)
    property int ms: Fx.ms(260)
    readonly property alias capH: m.capH
    implicitWidth: m.implicitWidth; implicitHeight: m.implicitHeight
    width: implicitWidth; height: implicitHeight
    baselineOffset: m.baselineOffset
    y: isNaN(cap) ? 0 : Math.round(cap - m.baselineOffset + m.capH)
    Text {
        id: m
        visible: false
        text: r.text; textFormat: Text.PlainText
        font.hintingPreference: Font.PreferFullHinting; font.kerning: false
        renderType: Text.NativeRendering
        property TextMetrics capTm: TextMetrics { font: m.font; text: "0" }
        readonly property int capH: Math.round(-capTm.tightBoundingRect.y)
    }
    FontMetrics { id: fm; font: m.font }
    // куда крутить: сравниваем числа целиком
    property int dir: 1
    property real was: NaN
    property string seen: ""
    function num(t) { const q = String(t).replace(":", "").match(/-?\d+(\.\d+)?/); return q ? parseFloat(q[0]) : NaN; }
    property bool ready: false
    Component.onCompleted: { was = num(text); ready = true; }
    onTextChanged: { const v = num(text); if (!isNaN(v) && !isNaN(was) && v !== was) dir = v > was ? 1 : -1; was = v; }
    Repeater {
        model: 12                                              // число постоянное: при смене модели Repeater пересоздал бы все знаки
        Item {
            id: c
            required property int index                       // считаем справа: единицы остаются единицами, когда 99 стало 100
            readonly property int at: r.text.length - 1 - index
            readonly property string ch: at >= 0 ? r.text[at] || "" : ""
            visible: ch !== ""
            property string cur: ""
            property string old: ""
            property real t: 1
            readonly property int pad: Math.ceil(m.font.pixelSize / 8)
            x: Math.round(fm.advanceWidth(r.text.slice(0, Math.max(0, at)))) - pad
            readonly property int ext: Math.max(4, Math.round(m.capH * 0.35))          // запас сверху и снизу, в котором цифра тает
            readonly property int tail: 2 + Math.ceil(m.font.pixelSize / 5)
            readonly property int step: m.capH + tail + ext              // на столько едет: старая уходит вся
            y: Math.round(m.baselineOffset) - m.capH - 2 - ext
            width: Math.ceil(fm.advanceWidth(cur || "0")) + 2 * pad
            height: m.capH + tail + 2 * ext
            layer.enabled: t < 1
            layer.effect: EdgeFade { band: c.ext + 2 }
            function digit(q) { return q.length === 1 && q >= "0" && q <= "9"; }
            function put() {
                if (ch === cur) return;
                const o = cur; cur = ch;
                if (!r.ready || !r.rolls || !digit(ch) || o !== "" && !digit(o)) { an.stop(); old = ""; t = 1; return; }
                if (an.running) return;
                old = o; an.restart();
            }
            onChChanged: put()
            Component.onCompleted: put()
            NumberAnimation { id: an; target: c; property: "t"; from: 0; to: 1; duration: r.ms; easing.type: Easing.OutCubic }
            readonly property int go: Math.round(step * (1 - t)) * r.dir
            component Ch: Text { x: c.pad; color: r.color; font: m.font; textFormat: Text.PlainText; renderType: Text.NativeRendering }
            Ch { text: c.cur; y: -c.y - c.go }
            Ch { visible: c.t < 1; text: c.old; y: -c.y - c.go + c.step * r.dir }
        }
    }
}
