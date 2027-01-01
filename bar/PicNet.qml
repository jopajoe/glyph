// Сеть в окне бара: волны (radio.frag) тем ярче и гуще, чем больше трафика; адрес, пинг, скорость с историей, Wi-Fi и VPN строками
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var mn: root ? root.netMain : null
    readonly property int heroH: 2 * k(74)
    implicitHeight: body.y + body.height + k(6)
    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }
    PicScene {
        w: pw; height: pw.heroH
        property real radar: 0
        property real n: 0
        // 10 КБ/с — чуть заметно, 10 МБ/с — в полную силу
        property real act: pw.mn && pw.root ? Math.max(0, Math.min(1, Math.log(Math.max(1, (pw.root.netRx + pw.root.netTx) / 10000)) / 6.9)) : 0
        Behavior on act { NumberAnimation { duration: 800 } }
        rate: 0.6 + 1.6 * act
        gain: pw.mn ? 1 : 0.35
        property vector3d at: Qt.vector3d(122, 38, 34)
        hole0: pw.hole2(name, ip)
        hole1: pw.hole2(pub, ping)
        fragmentShader: Qt.resolvedUrl("radio.frag.qsb")
    }
    TextMetrics { id: tm; font.family: pw.serif; font.pixelSize: pw.px(2); text: name.text }
    PicText {
        id: name
        readonly property bool fits: tm.advanceWidth <= pw.k(160)
        x: pw.m; cap: pw.k(fits ? 22 : 30); width: Math.min(implicitWidth, pw.k(160)); elide: Text.ElideRight
        text: !pw.mn ? "Offline" : pw.mn.type === "wifi" ? pw.mn.conn : "Ethernet"
        font.family: pw.serif; font.pixelSize: fits ? pw.px(2) : pw.px(1); color: pw.fg
    }
    Mono { id: ip; x: pw.m; cap: pw.k(62); text: pw.root && pw.mn ? pw.root.netIp : "" }
    // публичный адрес скрыт (экран могут видеть другие): показывается по щелчку, прячется вторым щелчком и при закрытии окна
    property bool pubOpen: false
    onLiveChanged: if (!live) pubOpen = false
    Mono {
        id: pub
        x: pw.m; cap: pw.k(82)
        readonly property var q: pw.root ? pw.root.netPub : null
        text: !pw.mn ? "" : !pw.pubOpen ? "show public ip" : q ? q.ip + (q.country ? "  " + q.country : "") : "no answer yet"
        opacity: pubA.containsMouse ? 1 : 0.6
        MouseArea { id: pubA; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; enabled: !!pw.mn; cursorShape: Qt.PointingHandCursor; onClicked: pw.pubOpen = !pw.pubOpen }
    }
    Mono {
        id: ping
        x: pw.m; cap: pw.k(108); text: pw.root && pw.mn ? "ping " + (pw.root.netPing >= 0 ? pw.root.netPing + " ms" : "-") + "  " + pw.root.pingLabel : ""
        opacity: pA.containsMouse ? 1 : 0.8
        MouseArea { id: pA; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pw.root.pingNext() }
    }
    Column {
        id: body
        y: pw.heroH; width: pw.width
        Item {
            visible: !!pw.mn
            width: parent.width; height: pw.k(66)
            Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
            Repeater {
                model: 2
                Item {
                    id: io
                    required property int index
                    readonly property var h: pw.root ? index ? pw.root.netTxHist : pw.root.netRxHist : []
                    x: index ? pw.width - pw.m - width : pw.m; width: Math.floor((pw.width - 2 * pw.m - pw.k(20)) / 4) * 2; height: parent.height
                    Mono { y: pw.k(8); text: io.index ? "up" : "down"; font.pixelSize: pw.fsS; opacity: 0.6 }
                    Mono { x: parent.width - implicitWidth; y: pw.k(7); text: pw.root ? pw.root.fmtRate(io.index ? pw.root.netTx : pw.root.netRx) : "" }
                    PicGraph { y: pw.k(26); width: parent.width; height: 2 * pw.k(17); hist: io.h; span: pw.root ? pw.root.histLen : 60; max: Math.max(20000, ...(io.h.length ? io.h : [0])); fg: pw.fg }
                }
            }
        }
        PicList { w: pw }
    }
}
