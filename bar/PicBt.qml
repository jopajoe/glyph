// Bluetooth в окне бара: радар (radio.frag) — точки это подключённые устройства, луч бежит, пока идёт поиск
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var ad: root ? root.btAdapter : null
    readonly property var con: root ? root.btDevices.filter(d => d.connected) : []
    readonly property int heroH: 2 * k(74)
    implicitHeight: body.y + body.height + k(6)
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }
    PicScene {
        w: pw; height: pw.heroH
        property real radar: 1
        property real n: pw.con.length
        property real act: pw.ad && pw.ad.discovering ? 1 : 0
        gain: pw.ad && pw.ad.enabled ? 1 : 0.4
        property vector3d at: Qt.vector3d(122, 37, 32)
        fragmentShader: Qt.resolvedUrl("radio.frag.qsb")
    }
    TextMetrics { id: tm; font.family: pw.serif; font.pixelSize: pw.px(2); text: name.text }
    PicText {
        id: name
        readonly property bool fits: tm.advanceWidth <= pw.k(150)
        x: pw.m; cap: pw.k(fits ? 22 : 30); width: Math.min(implicitWidth, pw.k(150)); elide: Text.ElideRight
        text: !pw.ad ? "No adapter" : !pw.ad.enabled ? "Off" : pw.con.length ? pw.con[0].name || pw.con[0].deviceName || "Device" : "Nobody here"
        font.family: pw.serif; font.pixelSize: fits ? pw.px(2) : pw.px(1); color: pw.fg
    }
    Mono { x: pw.m; cap: pw.k(62); text: !pw.ad || !pw.ad.enabled ? "" : pw.con.length > 1 ? "and " + (pw.con.length - 1) + " more" : pw.con.length ? "connected" : "nothing connected"; opacity: 0.6 }
    PicMeter { visible: pw.con.length > 0 && pw.con[0].batteryAvailable; w: pw; y: pw.k(84); width: pw.k(178); text: "battery"; v: visible ? pw.con[0].battery : 0; side: visible ? Math.round(pw.con[0].battery * 100) + "%" : "" }
    Column {
        id: body
        y: pw.heroH; width: pw.width
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        Item { width: 1; height: pw.k(4) }
        PicList { w: pw }
    }
}
