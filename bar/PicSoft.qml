import QtQuick
import "../common"

// Строка, которая меняется мягко: старая гаснет, новая проступает
PicText {
    id: s
    property string say: ""
    property bool soft: true             // false — менять сразу (окно закрыто или только открывается)
    property real full: 1                // непрозрачность в покое
    property real t: 1
    opacity: full * t
    Component.onCompleted: text = say
    onSayChanged: { if (soft && text !== "") swap.restart(); else { swap.stop(); text = say; t = 1; } }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: s; property: "t"; to: 0; duration: Fx.ms(110) }
        ScriptAction { script: s.text = s.say }
        NumberAnimation { target: s; property: "t"; to: 1; duration: Fx.ms(240) }
    }
}
