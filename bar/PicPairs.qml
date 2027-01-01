import QtQuick
import "../common"

// Строка «подпись значение» окон-картинок: по краям и по центру, снизу линия
Item {
    id: r
    property var w: null
    property var pairs: []               // [[подпись, значение], ...] до трёх
    width: w ? w.width : 0; height: w ? w.k(34) : 34
    Repeater {
        model: r.pairs.length
        Row {
            id: one
            required property int index
            readonly property var q: r.pairs[index] || ["", ""]
            readonly property int last: r.pairs.length - 1
            x: index === 0 ? r.w.m : index === last ? r.width - r.w.m - width : Math.round((r.width - width) / 2)
            y: Math.round((r.height - 2 - height) / 2); spacing: r.w.k(6)
            PicText { text: one.q[0]; font.family: r.w.mono; font.pixelSize: r.w.fs; color: r.w.fg; opacity: 0.55 }
            RollText { text: one.q[1]; font.family: r.w.mono; font.pixelSize: r.w.fs; color: r.w.fg }
        }
    }
    Rectangle { y: r.height - 2; width: r.width; height: 2; color: r.w ? r.w.fg : "white"; opacity: 0.28 }
}
