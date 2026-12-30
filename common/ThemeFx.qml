import QtQuick

// эффект для window.contentItem.layer: перекраска окна по Theme
// keep (необязательно): ShaderEffectSource картинки, которая остаётся в родных цветах
// (бар). Тогда фон окна в контенте не рисуется — его альфу даёт bgA, — а слои
// собираются в шейдере: фон -> картинка -> контент (common/themebar.frag).
ShaderEffect {
    property real itemX: 0                 // глобальный x окна на экране
    property real screenW: 2560
    readonly property real itemW: width
    readonly property real itemH: height
    readonly property real wipe: Theme.wipe
    readonly property real fromL: Theme.fromL
    readonly property real toL: Theme.toL
    readonly property real seed: Theme.seed
    readonly property real band: Theme.band
    property var keep: null
    property real bgA: 0                   // фон в шейдере (keep или ownBg): плотность старой темы
    property real bgATo: bgA               // … и новой — за волной
    property bool ownBg: false             // фон окна рисует шейдер (без keep-картинки)
    property color bgRgb: "black"          // цвет фона (оттенок бара), непрозрачный: старой темы
    property color bgRgbTo: bgRgb          // … и новой — за волной
    property rect keepRect: Qt.rect(0, 0, 0, 0)
    // чем нарисован фон окна: "win" — Theme.bg(), "bar" — Theme.bgBar(), "" — своим цветом (не трогать).
    // Во время перехода у каждой стороны волны своя плотность и свой оттенок (themewin.frag)
    property string bgKind: "win"
    property var spot: null                // своя авто-плотность окна (common/SpotDens.qml)
    readonly property real bgD: Theme.wiping && bgKind !== "" ? Theme.wipeDens(bgKind, spot) : 0
    readonly property real bgFrom: Theme.alphaAt(bgKind, Theme.fromL, spot)
    readonly property real bgTo: Theme.alphaAt(bgKind, Theme.toL, spot)
    readonly property color tintFrom: Theme.tintRgbAt(bgKind, Theme.fromL)
    readonly property color tintTo: Theme.tintRgbAt(bgKind, Theme.toL)
    fragmentShader: Qt.resolvedUrl(keep || ownBg ? "themebar.frag.qsb" : "themewin.frag.qsb")
}
