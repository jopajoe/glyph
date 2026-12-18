import QtQuick

// эффект для window.contentItem.layer: перекраска окна по Theme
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
    fragmentShader: Qt.resolvedUrl("themefx.frag.qsb")
}
