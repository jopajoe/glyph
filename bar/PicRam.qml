// Память в окне бара: вода (tank.frag) стоит на уровне занятой памяти, редкие точки над ней — кэш, который отдадут по первой просьбе
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var mm: root && root.mem && root.mem.MemTotal ? root.mem : null
    readonly property real used: mm ? (mm.MemTotal - mm.MemAvailable) / mm.MemTotal : 0
    readonly property int heroH: 2 * k(92)
    implicitHeight: body.y + body.height + k(8)
    function gb(v) { return (v / 1048576).toFixed(1); }
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }
    PicScene {
        w: pw; height: pw.heroH
        property real used: 0
        property real cache: 0
        readonly property real u1: pw.live ? pw.used : 0
        onU1Changed: used = u1
        readonly property real c1: pw.live && pw.mm ? Math.min(1, pw.used + (pw.mm.Cached + pw.mm.Buffers) / pw.mm.MemTotal) : 0
        onC1Changed: cache = c1
        Behavior on used { NumberAnimation { duration: Fx.ms(900); easing.type: Easing.OutCubic } }
        Behavior on cache { NumberAnimation { duration: Fx.ms(1100); easing.type: Easing.OutCubic } }
        hole0: pw.hole2(big, big)
        hole1: pw.hole2(name, info)
        fragmentShader: Qt.resolvedUrl("tank.frag.qsb")
    }
    RollText { id: big; x: pw.m - 2; cap: pw.k(20); text: pw.mm ? pw.gb(pw.mm.MemTotal - pw.mm.MemAvailable) : "-"; font.family: pw.serif; font.pixelSize: pw.px(6); color: pw.fg }
    PicText { id: name; x: pw.m; cap: pw.k(106); text: pw.mm ? "of " + Math.round(pw.mm.MemTotal / 1048576) + " GB" : ""; font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg }
    Mono { id: info; x: pw.m; cap: pw.k(130); text: pw.mm ? Math.round(pw.used * 100) + "% used" : "" }
    Column {
        id: body
        y: pw.heroH; width: pw.width
        PicPairs { w: pw; pairs: pw.mm ? [["free", pw.gb(pw.mm.MemAvailable) + "G"], ["cache", pw.gb(pw.mm.Cached) + "G"], ["buffers", pw.gb(pw.mm.Buffers) + "G"]] : [] }
        PicMeter { w: pw; visible: !!pw.mm && pw.mm.SwapTotal > 0; text: "swap"; v: visible ? (pw.mm.SwapTotal - pw.mm.SwapFree) / pw.mm.SwapTotal : 0; side: visible ? pw.gb(pw.mm.SwapTotal - pw.mm.SwapFree) + " of " + pw.gb(pw.mm.SwapTotal) + "G" : "" }
        PicHistory { w: pw; hist: pw.root ? pw.root.ramHist : []; span: pw.root ? pw.root.histLen : 60 }
        Repeater {
            model: pw.root ? pw.root.topMem.length : 0
            PicRow {
                required property int index
                readonly property var q: pw.root.topMem[index] || ({ name: "", val: 0 })
                w: pw; plain: true; height: pw.k(24); text: q.name; side: pw.gb(q.val) + "G"; bar: pw.mm ? q.val / pw.mm.MemTotal : 0
            }
        }
    }
}
