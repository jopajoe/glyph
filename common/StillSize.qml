import QtQuick

// Высота окна-слоя, которая не меняется, пока окно показано. Hyprland анимирует размер слоя сам (animations: layers):
// окно, которое выросло, на ~0.1 с сплющивается вместе с содержимым и растягивается обратно. Поэтому поверхность
// сразу под максимум, растёт только нарисованное, а клики мимо него пропускает mask.
// pad — запас сверху (уходит за край экрана): середина поверхности остаётся на середине содержимого,
// иначе при появлении (popin — рост из середины) окно вылетало бы снизу.
// Окну: visible: still.mapped; margins.top: <отступ> - still.pad; implicitHeight: still.height; содержимое — с y: still.pad
QtObject {
    id: s
    property bool on: false           // показать
    property real need: 0             // высота содержимого при показе
    property real max: 0              // больше не бывает
    property bool mapped: false
    property int pad: 0
    readonly property int height: Math.max(1, pad + Math.ceil(max))
    function sync() {
        if (on && !mapped) pad = Math.max(0, Math.round(max - need));
        mapped = on;
    }
    onOnChanged: Qt.callLater(sync)   // позже: need считается по содержимому, а оно появляется вместе с on
    Component.onCompleted: Qt.callLater(sync)
}
