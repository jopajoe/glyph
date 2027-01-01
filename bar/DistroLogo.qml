import QtQuick

// Картинка значка дистрибутива для шейдера (bar/logo3d.frag): по центру и во всю клетку. Значки в шрифте разного
// размера и шире своей клетки, поэтому меряем сам рисунок, а не строку.
Item {
    id: dl
    property string glyph: ""
    property string iconFont: "JetBrainsMono Nerd Font"
    width: 224; height: 224
    visible: false
    layer.enabled: true
    layer.smooth: true
    TextMetrics { id: tm; font.family: dl.iconFont; font.pixelSize: 100; text: dl.glyph }
    readonly property rect b: tm.tightBoundingRect
    readonly property real mag: b.width > 0 ? 2.12 * 100 / Math.max(b.width, b.height) : 1.6
    Text {
        text: dl.glyph; color: "white"
        font.family: dl.iconFont; font.pixelSize: Math.round(100 * dl.mag)
        x: (dl.width - dl.b.width * dl.mag) / 2 - dl.b.x * dl.mag
        y: (dl.height - dl.b.height * dl.mag) / 2 - dl.b.y * dl.mag - baselineOffset
    }
}
