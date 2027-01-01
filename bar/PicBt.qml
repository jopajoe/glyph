// Bluetooth в окне бара: радар (btorbit.frag) — подключённые плывут по орбитам, к ним бегут пакеты; луч крутится только во время поиска,
// квадратиков столько, сколько устройств нашлось; играет музыка — кольца качает басом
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
        property real on: pw.ad && pw.ad.enabled ? 1 : 0
        property real act: on && pw.ad.discovering ? 1 : 0
        property real n: on ? pw.con.length : 0
        property real seen: on ? pw.root.btDevices.filter(d => !d.paired && !d.connected && d.deviceName).length : 0
        property real pulse: { const a = n > 0 && pw.root.player && pw.root.player.isPlaying ? pw.root.cava : []; return !a || a.length < 4 ? 0 : Math.min(1, (a[0] + a[1] + a[2]) / 240); }
        Behavior on act { NumberAnimation { duration: Fx.ms(400) } }
        Behavior on pulse { NumberAnimation { duration: 90 } }
        rate: 1 + 0.9 * act
        gain: 0.5 + 0.5 * on
        Behavior on gain { NumberAnimation { duration: Fx.ms(300) } }
        hole0: pw.nameBox
        property vector3d at: Qt.vector3d(124, 38, 30)
        fragmentShader: Qt.resolvedUrl("btorbit.frag.qsb")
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
