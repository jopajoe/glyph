import QtQuick

// Текст окон-картинок бара (bar/PicMenu.qml): пиксельные шрифты без сглаживания.
// cap — на какой высоте верх заглавной буквы: у шрифтов сверху разный запас, по y строки ровно не встают
Text {
    id: t
    property real cap: NaN
    font.hintingPreference: Font.PreferFullHinting
    renderType: Text.NativeRendering
    textFormat: Text.PlainText
    property TextMetrics capTm: TextMetrics { font: t.font; text: "H" }
    readonly property real capH: Math.round(-capTm.tightBoundingRect.y)
    y: isNaN(cap) ? 0 : Math.round(cap - baselineOffset + capH)
}
