import QtQuick

// Размер окна без покадрового ресайза поверхности (иначе Wayland дёргается).
// target — желаемый размер (может анимироваться). value — то, что отдаём окну:
// рост — сразу, уменьшение — один раз, когда target перестал меняться (анимация закончилась).
QtObject {
    id: h
    property real target: 0
    property real value: 0
    property Timer _settle: Timer { interval: Fx.resizeSettleMs; onTriggered: h.value = h.target }
    onTargetChanged: {
        if (target >= value) { value = target; _settle.stop(); }
        else _settle.restart();
    }
    Component.onCompleted: value = target
}
