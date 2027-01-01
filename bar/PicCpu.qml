// Процессор в окне бара: ночной город (skyline.frag), дом — поток, этажи горят по его загрузке. Наводишь на дом — его номер и процент
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var cores: root ? root.cores : []
    // больше 32 потоков — по несколько в доме
    readonly property int per: Math.max(1, Math.ceil(cores.length / 32))
    readonly property int n: Math.max(1, Math.ceil(cores.length / per))
    function load(i) { let s = 0, c = 0; for (let q = i * per; q < Math.min(cores.length, (i + 1) * per); q++) { s += cores[q]; c++; } return c ? s / c / 100 : 0; }
    readonly property int heroH: 2 * k(104)
    property int hot: -1
    implicitHeight: body.y + body.height + k(8)
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }

    Row {   // загрузка потоков для шейдера: пиксель на дом
        id: coreTex
        visible: false
        width: pw.n; height: 1
        layer.enabled: true; layer.smooth: false; layer.textureSize: Qt.size(pw.n, 1)
        Repeater {
            model: pw.n
            Rectangle { required property int index; property real v: pw.load(index); Behavior on v { NumberAnimation { duration: Fx.ms(700); easing.type: Easing.InOutCubic } } width: 1; height: 1; color: Qt.rgba(v, 0, 0, 1) }
        }
    }
    PicScene {
        w: pw; height: pw.heroH
        property var loads: coreTex
        property real n: pw.n
        property real hot: pw.hot
        property real maxh: pw.k(58)
        fragmentShader: Qt.resolvedUrl("skyline.frag.qsb")
    }
    RollText { id: big; x: pw.m - 2; cap: pw.k(20); text: pw.root ? pw.hot >= 0 ? Math.round(pw.load(pw.hot) * 100) : pw.root.cpu : ""; font.family: pw.serif; font.pixelSize: pw.px(4); color: pw.fg }
    Mono { x: big.x + big.implicitWidth + pw.k(5); y: big.y + big.baselineOffset - baselineOffset; text: "%"; opacity: 0.7 }
    Mono {
        x: pw.m; cap: pw.k(74); width: pw.k(220); elide: Text.ElideRight
        text: pw.hot >= 0 ? (pw.per > 1 ? "threads " + pw.hot * pw.per + "-" + Math.min(pw.cores.length, (pw.hot + 1) * pw.per - 1) : "thread " + pw.hot)
              : pw.root ? String(pw.root.cpuModel).replace(/\((R|TM)\)/gi, "").replace(/\s+(CPU|Processor)\b.*$/i, "").replace(/\s+\d+-Core.*$/i, "").replace(/^(AMD|Intel)\s+/i, "") : ""
    }
    MouseArea {
        y: pw.k(96); width: pw.width; height: pw.heroH - y; hoverEnabled: true
        onPositionChanged: e => pw.hot = Math.max(0, Math.min(pw.n - 1, Math.floor(e.x / width * pw.n)))
        onExited: pw.hot = -1
    }

    Column {
        id: body
        y: pw.heroH; width: pw.width
        PicPairs {
            w: pw
            readonly property var t: pw.root ? pw.root.cpuTemps : {}
            pairs: pw.root ? [["clock", (pw.root.cpuMhz / 1000).toFixed(2) + " GHz"], ["temp", (t.Tctl ?? Object.values(t)[0]) !== undefined ? Math.round(t.Tctl ?? Object.values(t)[0]) + "°" : "-"], ["load", pw.root.loadAvg[0] || "-"]] : []
        }
        PicHistory { w: pw; hist: pw.root ? pw.root.cpuHist : []; span: pw.root ? pw.root.histLen : 60 }
        Repeater {
            model: pw.root ? pw.root.topCpu.length : 0
            PicRow {
                required property int index
                readonly property var q: pw.root.topCpu[index] || ({ name: "", val: 0 })
                w: pw; plain: true; height: pw.k(24); text: q.name; side: q.val.toFixed(1) + "%"; bar: q.val / 100
            }
        }
    }
}
