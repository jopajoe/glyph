import QtQuick
import "../common"

// Общая основа содержимого окон-картинок бара (bar/PicMenu.qml): размеры от кегля меню, цвета, шрифты
Item {
    property var root: null              // ModBar
    property var menu: null              // окно меню
    property bool live: false            // открыто и не закрывается
    property string kind: ""             // что показано
    readonly property int fs: root ? root.menuFontSize : 14
    readonly property int fsS: Math.max(10, fs - 2)
    readonly property real u: fs / 14
    function k(v) { return Math.round(v * u); }
    function px(n) { return 32 * Math.max(1, Math.round(n * u)); }       // пиксельный Times чёткий на кратных 32
    readonly property int m: k(20)
    readonly property color fg: root ? root.fgColor : "white"
    readonly property color paper: "#000000"   // текст на заливке; светлую тему делает шейдер окна (common/ThemeFx.qml), цвета здесь всегда «тёмные»
    readonly property string mono: root ? root.fontName : ""
    readonly property string serif: Settings.serif
    readonly property real neg: Theme.light ? 1 : 0
    readonly property bool moves: Settings.fx("weatherMenu") !== false
    function hole(t) { return t && t.text && t.visible ? Qt.vector4d(t.x - 6, t.cap - 6, t.width + 12, t.capH + 13) : Qt.vector4d(0, 0, 0, 0); }
    function hole2(a, b) { const x = Math.min(a.x, b.x) - 6, y = Math.min(a.cap, b.cap) - 6; return Qt.vector4d(x, y, Math.max(a.x + a.width, b.x + b.width) + 6 - x, Math.max(a.cap + a.capH, b.cap + b.capH) + 7 - y); }
    property vector4d nameBox: Qt.vector4d(0, 0, 0, 0)  // имя окна на рамке: картинка под ним пустая
    implicitWidth: 2 * k(170)
}
