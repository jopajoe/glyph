import QtQuick
import "../common"

// Текст лаунчера в стиле big: s кратно 32 — пиксельный шрифт (чёткий только так), 14 — моноширинный из настроек
Text {
    property int s: 14
    property real o: 1
    readonly property bool px: s >= 32
    color: Theme.ink("#e6e6e6")
    opacity: o
    font.family: px ? Settings.serif : Settings.mono
    font.pixelSize: s
    font.hintingPreference: Font.PreferFullHinting
    renderType: Text.NativeRendering
    textFormat: Text.PlainText
    lineHeightMode: px ? Text.FixedHeight : Text.ProportionalHeight
    lineHeight: px ? Math.round(s * 0.75) : 1.2
}
