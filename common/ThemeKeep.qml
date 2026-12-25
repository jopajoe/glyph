import QtQuick

// эффект для картинок/иконок: в светлой теме иконка сохраняет родные цвета, в том числе чёрно-белая;
// только светлый силуэт (белые значки трея) переворачивается вместе с темой — см. iconkeep.frag.
// использование: IconImage { layer.enabled: Theme.fxActive; layer.effect: ThemeKeep { src: <эта иконка>; winX: <x окна>; screenW: ... } }
ShaderEffect {
    property Item src
    property real winX: 0
    property real screenW: 2560
    // где иконка на экране — пересчитывается на каждом шаге перехода
    readonly property real gx: (Theme.wipe, src ? winX + src.mapToItem(null, src.width / 2, 0).x : 0)
    readonly property real inv: Theme.stateAt(gx, screenW)
    property real full: 0          // 1 — картинка целиком в родных цветах (превью окон), а не только цветные иконки
    fragmentShader: Qt.resolvedUrl("iconkeep.frag.qsb")
}
