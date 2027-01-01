import QtQuick
import "../common"

// Обложка трека для окон плеера и текста: новую сначала догружает и только потом меняет ею старую (fade: 1 -> 0 -> 1).
// Пока обложка в пути, пустая картинка-заглушка не показывается: заглушка — когда обложки точно нет (picked и shown пусто)
Item {
    id: a
    property var w: null                 // PicBase
    property int px: 680                 // ширина для декодера: такая же у заготовки в ModBar.qml — тогда картинка берётся из кэша сразу
    property int fit: Image.PreserveAspectFit
    readonly property bool known: !!w && !!w.root
    readonly property string art: known && w.root.hasTrack && w.root.player.trackArtUrl ? String(w.root.player.trackArtUrl) : ""
    property string shown: ""
    property bool picked: false
    property real fade: 1
    property string next: ""
    visible: false
    Image { id: pre; visible: false; source: a.art; asynchronous: true; fillMode: a.fit; sourceSize.width: a.px; onStatusChanged: Qt.callLater(a.look) }
    onArtChanged: Qt.callLater(look)
    onKnownChanged: Qt.callLater(look)
    function look() {
        if (!known) return;
        none.stop();
        if (art && pre.status === Image.Ready) take(art);
        else if (art && pre.status === Image.Loading) return;
        else if (!picked || !w.root.hasTrack) take("");
        else none.restart();             // браузеры сначала меняют название, обложку дошлют позже
    }
    Timer { id: none; interval: 1200; onTriggered: a.take("") }
    function take(u) {
        if (swap.running ? u === next : picked && u === shown) return;
        next = u;
        if (!picked || !w.live) { swap.stop(); shown = u; picked = true; fade = 1; return; }
        swap.restart();
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: a; property: "fade"; to: 0; duration: Fx.ms(180) }
        ScriptAction { script: a.shown = a.next }
        NumberAnimation { target: a; property: "fade"; to: 1; duration: Fx.ms(380) }
    }
}
