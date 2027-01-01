// Приватность в окне бара (eye.frag): глаз открыт, пока кто-то пишет микрофон, камеру или экран, и следит за мышью
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var pr: root ? root.priv : ({ mic: [], cam: [], screen: [] })
    readonly property var list: [].concat(pr.mic.map(a => ["mic", "microphone", a]), pr.cam.map(a => ["cam", "camera", a]), pr.screen.map(a => ["screen", "screen", a]))
    readonly property int heroH: 2 * k(66)
    implicitHeight: body.y + body.height
    PicScene {
        id: eye
        w: pw; height: pw.heroH
        property real open: pw.list.length ? lid : 0
        Behavior on open { NumberAnimation { duration: Fx.ms(260); easing.type: Easing.InOutQuad } }
        property real lid: 1
        property vector2d look: Qt.vector2d(0, 0)
        // без мыши взгляд бродит сам
        onTick: {
            const t = ma.containsMouse ? Qt.vector2d((ma.mouseX / width - 0.5) * 2, (ma.mouseY / height - 0.5) * 2) : Qt.vector2d(0.8 * Math.sin(time * 0.7) * Math.cos(time * 0.31), 0.35 * Math.sin(time * 0.5));
            look = Qt.vector2d(look.x + (t.x - look.x) * 0.2, look.y + (t.y - look.y) * 0.2);
        }
        hole0: pw.nameBox
        fragmentShader: Qt.resolvedUrl("eye.frag.qsb")
        Timer { interval: 3800; repeat: true; running: pw.live && pw.moves; onTriggered: { eye.lid = 0; blink.restart(); interval = 2400 + Math.random() * 4200; } }
        Timer { id: blink; interval: 190; onTriggered: eye.lid = 1 }
    }
    MouseArea { id: ma; width: pw.width; height: pw.height; hoverEnabled: true; acceptedButtons: Qt.NoButton }
    Column {
        id: body
        y: pw.heroH; width: pw.width
        Rectangle { width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        Item { width: 1; height: pw.k(4) }
        Repeater {
            model: Math.max(1, pw.list.length)
            PicRow {
                required property int index
                readonly property var q: pw.list[index] || null
                w: pw; plain: true; icon: q ? q[0] : ""; text: q ? q[2] : "nobody is watching"; dim: !q; side: q ? q[1] : ""
            }
        }
        Item { width: 1; height: pw.k(6) }
    }
}
