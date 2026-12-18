import QtQuick

// Сдвигает всё содержимое окна вниз на target пикселей — плавно, без движения самой поверхности:
// окно сразу вырастает на room (сверху пустое место), содержимое съезжает анимацией,
// при возврате окно ужимается один раз после анимации (как HeldSize).
// Окну нужно: implicitHeight: <своя высота> + push.room, и маска начинать с y: push.value.
QtObject {
    id: p
    property var window: null
    property real target: 0
    // пока окно скрыто — без анимации: открывается сразу на своём месте
    property real value: target
    Behavior on value {
        enabled: !!p.window && p.window.visible
        NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing }
    }
    readonly property real room: held.value
    property HeldSize held: HeldSize { target: Math.ceil(Math.max(p.target, p.value)) }
    property Binding shiftBinding: Binding {
        target: p.window ? p.window.contentItem : null
        property: "y"
        value: Math.round(p.value)
    }
}
