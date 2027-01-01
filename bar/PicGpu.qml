// Видеокарта в окне бара: бублик (torus.frag) крутится тем быстрее, чем выше загрузка; память, питание, кто грузит
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var g: root ? root.gpuInfo : null
    readonly property int heroH: 2 * k(92)
    implicitHeight: g ? body.y + body.height + k(8) : heroH
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }
    property real spin: g ? (g.util || 0) / 100 : 0
    Behavior on spin { NumberAnimation { duration: 900 } }
    PicScene {
        id: sc
        w: pw; height: pw.heroH
        property vector2d rot: Qt.vector2d(0.9, 0.5)
        property vector3d at: Qt.vector3d(122, 46, 42)
        onTick: rot = Qt.vector2d((rot.x + 0.012 + 0.11 * pw.spin) % 6.28318, (rot.y + 0.007 + 0.06 * pw.spin) % 6.28318)
        hole0: pw.hole2(big, name)
        fragmentShader: Qt.resolvedUrl("torus.frag.qsb")
    }
    RollText { id: big; x: pw.m - 2; cap: pw.k(20); text: pw.g ? Math.round(pw.g.util || 0) : ""; font.family: pw.serif; font.pixelSize: pw.px(6); color: pw.fg }
    Mono { x: big.x + big.implicitWidth + pw.k(5); y: big.y + big.baselineOffset - baselineOffset; text: pw.g ? "%" : ""; opacity: 0.7 }
    PicText {
        id: name
        x: pw.m; cap: pw.k(pw.g ? 106 : 30); width: Math.min(implicitWidth, pw.k(150)); elide: Text.ElideRight
        text: pw.g ? String(pw.g.name).replace(/^(NVIDIA|AMD|Advanced Micro Devices.*?\])\s*/i, "").replace(/GeForce\s+|Radeon\s+/i, "") || "GPU" : "No data"
        font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg
    }
    Mono {
        x: pw.m; cap: pw.k(130)
        text: !pw.g ? "" : [pw.g.temp !== null ? Math.round(pw.g.temp) + "°" : "", pw.g.fan !== null ? "fan " + Math.round(pw.g.fan) + "%" : ""].filter(x => x).join("  ")
    }
    Mono { x: pw.m; cap: pw.k(150); text: pw.g && pw.g.clock !== null ? Math.round(pw.g.clock) + " MHz" : ""; opacity: 0.6 }
    Column {
        id: body
        visible: !!pw.g
        y: pw.heroH; width: pw.width
        PicMeter { w: pw; visible: !!pw.g && !!pw.g.memTotal; text: "memory"; v: visible ? pw.g.memUsed / pw.g.memTotal : 0; side: visible ? (pw.g.memUsed / 1024).toFixed(1) + " of " + Math.round(pw.g.memTotal / 1024) + "G" : "" }
        PicMeter { w: pw; visible: !!pw.g && !!pw.g.powerLimit; text: "power"; v: visible ? pw.g.power / pw.g.powerLimit : 0; side: visible ? Math.round(pw.g.power) + " of " + Math.round(pw.g.powerLimit) + "W" : "" }
        PicHistory { w: pw; hist: pw.root ? pw.root.gpuHist : []; span: pw.root ? pw.root.histLen : 60 }
        Repeater {
            model: pw.root ? pw.root.topGpu.length : 0
            PicRow {
                required property int index
                readonly property var q: pw.root.topGpu[index] || ({ name: "", load: 0, vram: 0 })
                w: pw; plain: true; height: pw.k(24); text: q.name; bar: q.load / 100
                side: Math.round(q.load) + "%  " + (q.vram >= 1024 ? (q.vram / 1024).toFixed(1) + "G" : Math.round(q.vram) + "M").padStart(5)
            }
        }
    }
}
