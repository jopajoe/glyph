import QtQuick

// Доля полосой точек: подпись слева, числа справа
Item {
    id: r
    property var w: null
    property string text: ""
    property string side: ""
    property real v: 0
    width: w ? w.width : 0; height: w ? w.k(34) : 34
    readonly property color fg: w ? w.fg : "white"
    PicText { x: r.w ? r.w.m : 0; y: r.w ? r.w.k(4) : 0; text: r.text; font.family: r.w ? r.w.mono : ""; font.pixelSize: r.w ? r.w.fs : 14; color: r.fg; opacity: 0.55 }
    PicText { x: r.width - (r.w ? r.w.m : 0) - implicitWidth; y: r.w ? r.w.k(4) : 0; text: r.side; font.family: r.w ? r.w.mono : ""; font.pixelSize: r.w ? r.w.fs : 14; color: r.fg }
    Rectangle { x: r.w ? r.w.m : 0; y: r.height - 10; width: r.width - 2 * x; height: 6; color: r.fg; opacity: 0.2 }
    Rectangle { x: r.w ? r.w.m : 0; y: r.height - 10; width: Math.round((r.width - 2 * x) * Math.max(0, Math.min(1, r.v)) / 2) * 2; height: 6; color: r.fg; Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } } }
}
