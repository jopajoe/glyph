// Плеер в окне бара: обложка точками (coverart.frag) целиком, по своим пропорциям, под ней растворяется её нижний край; дышит вместе с басом; нет обложки — закат над морем (seascene.frag).
// Под ней название, перемотка, кнопки и строка песни, которая звучит сейчас.
import QtQuick
import "../common"

PicBase {
    id: pw
    readonly property var p: root ? root.player : null
    readonly property bool has: !!p && !!root.hasTrack
    // высота обложки: вся на ширину окна, но не выше квадрата — вертикальная вписывается целиком с пустыми боками
    property int artH: 0
    readonly property int fadeH: 2 * k(12)              // полоска под обложкой, где она растворяется
    readonly property int heroH: !has ? 2 * k(84) : artH > 0 ? artH + fadeH : 2 * k(120)
    function measure() {
        if (img.status === Image.Ready && img.sourceSize.width > 0) artH = 2 * Math.round(Math.max(k(96), Math.min(width, width * img.implicitHeight / Math.max(1, img.implicitWidth))) / 2);
        else if (img.status === Image.Null || img.status === Image.Error) artH = 0;
    }
    // всё под картинкой съезжает плавно; сама картинка сразу нужной высоты, иначе её сплющило бы на ходу
    property real bodyY: heroH
    Behavior on bodyY { enabled: pw.live; NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing } }
    implicitHeight: heroH + k(4) + body.height
    // позиция в MPRIS сама не тикает
    property real pos: 0
    readonly property real len: root && has ? root.playerLen : 0
    function sync() { pos = p ? p.position : 0; }
    onPChanged: sync()
    Timer { interval: 250; repeat: true; triggeredOnStart: true; running: pw.live && !!pw.p && !seek.dragging; onTriggered: pw.sync() }
    readonly property bool playing: !!p && p.isPlaying
    // бас: первые столбики cava
    readonly property real bass: { const a = root && playing ? root.cava : []; if (!a || a.length < 4) return 0; return Math.min(1, (a[0] + a[1] + a[2]) / 240); }

    component Mono: PicText { font.family: pw.mono; font.pixelSize: pw.fs; color: pw.fg }

    // ---- обложка: новая проявляется поверх растаявшей старой ----
    readonly property string art: has && p.trackArtUrl ? String(p.trackArtUrl) : ""
    property string shown: ""
    property real fade: 1
    onArtChanged: swap.restart()
    Component.onCompleted: { shown = art; sync(); }
    SequentialAnimation {
        id: swap
        PauseAnimation { duration: 120 }                     // плеер меняет название и обложку не разом
        NumberAnimation { target: pw; property: "fade"; to: 0; duration: Fx.ms(160) }
        ScriptAction { script: pw.shown = pw.art }
        NumberAnimation { target: pw; property: "fade"; to: 1; duration: Fx.ms(360) }
    }
    // картинка в слое: шейдер берёт уже обрезанный кадр, а не весь файл — иначе вертикальную обложку сплющило бы
    Item {
        id: artBox
        visible: false
        width: pw.width; height: Math.max(2, pw.heroH - pw.fadeH); clip: true
        layer.enabled: true; layer.smooth: true; layer.mipmap: true
    Image {
        id: img
        anchors.fill: parent
        source: pw.shown; asynchronous: true; cache: true
        fillMode: Image.PreserveAspectFit; sourceSize.width: 2 * pw.width
        onStatusChanged: pw.measure()
    }
    }
    readonly property bool pic: img.status === Image.Ready
    property real light: playing || !has ? 1 : 0.62         // пауза — тусклее
    Behavior on light { NumberAnimation { duration: Fx.ms(300) } }
    PicScene {
        w: pw; height: pw.heroH; visible: pw.pic; run: false
        property var src: artBox
        property real art: artBox.height
        property real pulse: pw.bass
        gain: pw.fade * pw.light * okT
        property real okT: pw.pic ? 1 : 0
        Behavior on okT { NumberAnimation { duration: Fx.ms(360) } }
        hole0: pw.nameBox
        fragmentShader: Qt.resolvedUrl("coverart.frag.qsb")
    }
    PicScene {
        w: pw; height: pw.heroH; visible: !pw.pic && img.status !== Image.Loading
        property real pulse: pw.bass
        rate: pw.playing ? 1.4 : 0.5
        gain: pw.fade * pw.light
        hole0: pw.nameBox
        fragmentShader: Qt.resolvedUrl("seascene.frag.qsb")
    }
    MouseArea { width: pw.width; height: pw.heroH; enabled: pw.has; cursorShape: Qt.PointingHandCursor; onClicked: if (pw.p.canRaise) pw.p.raise(); else pw.p.togglePlaying() }

    Column {
        id: body
        y: Math.round(pw.bodyY) + pw.k(4)
        width: pw.width
        // ---- название ----
        Item {
            width: parent.width; height: pw.k(pw.has ? 52 : 44)
            TextMetrics { id: tm; font.family: pw.serif; font.pixelSize: pw.px(2); text: title.text }
            PicText {
                id: title
                readonly property bool fits: tm.advanceWidth <= pw.width - 2 * pw.m
                x: pw.m; cap: pw.k(fits ? 4 : 10); width: pw.width - 2 * pw.m; elide: Text.ElideRight
                text: pw.has ? pw.root.trackTitleShown || pw.p.trackTitle || "" : "Nothing is playing"
                font.family: pw.serif; font.pixelSize: fits ? pw.px(2) : pw.px(1); color: pw.fg
            }
            Mono {
                x: pw.m; cap: pw.k(36); width: pw.width - 2 * pw.m - time.implicitWidth - pw.k(12); elide: Text.ElideRight
                text: pw.has ? pw.root.trackArtistShown || pw.p.trackAlbum || "" : ""; opacity: 0.75
            }
            Mono {
                id: time
                x: pw.width - pw.m - implicitWidth; cap: pw.k(36)
                readonly property real at: seek.hoverV >= 0 ? seek.hoverV * pw.len : pw.pos
                text: !pw.has ? "" : pw.len > 0 ? pw.root.fmtTime(at) + " / " + pw.root.fmtTime(pw.len) : pw.root.fmtTime(pw.pos)
                opacity: 0.75
            }
        }
        // ---- перемотка: во всю ширину ----
        PicSeek {
            id: seek
            w: pw; visible: pw.has && pw.len > 0
            width: parent.width; pos: pw.pos; len: pw.len; usable: !!pw.p && pw.p.canSeek
            onMoved: to => { pw.pos = to; pw.p.position = to; }
        }
        // ---- кнопки ----
        Row {
            visible: !!pw.p
            width: parent.width
            readonly property real bw: pw.width / 5
            PicTile { w: pw; width: parent.bw; icon: "shuffle"; usable: !!pw.p && pw.p.shuffleSupported; faint: !!pw.p && !pw.p.shuffle; onClicked: pw.p.shuffle = !pw.p.shuffle }
            PicTile { w: pw; width: parent.bw; icon: "prev"; usable: !!pw.p && pw.p.canGoPrevious; onClicked: pw.p.previous() }
            PicTile { w: pw; width: parent.bw; icon: pw.playing ? "pause" : "play"; on: true; usable: !!pw.p && pw.p.canTogglePlaying !== false; onClicked: pw.p.togglePlaying() }
            PicTile { w: pw; width: parent.bw; icon: "next"; usable: !!pw.p && pw.p.canGoNext; onClicked: pw.p.next() }
            PicTile {
                w: pw; width: parent.bw; icon: "loop"; usable: !!pw.p && pw.p.loopSupported; faint: !!pw.p && !pw.p.loopState
                onClicked: pw.p.loopState = (pw.p.loopState + 1) % 3
                Mono { visible: !!pw.p && pw.p.loopState === 1; x: parent.width / 2 + pw.k(15); y: pw.k(5); text: "1"; font.pixelSize: pw.fsS; color: parent.col }
            }
        }
        // ---- строка песни ----
        Item {
            id: lyr
            readonly property var ls: pw.root ? pw.root.lyrics : []
            readonly property int i: pw.root && pw.root.lyricsState === "ok" ? pw.root.lyricIdx : -1
            visible: pw.has && pw.root.lyricsState === "ok" && ls.length > 0
            width: parent.width; height: pw.k(54); clip: true
            property string a: ""
            property string b: ""
            function set() { a = (i >= 0 && ls[i] ? ls[i].s : "") || "..."; b = ls[i + 1] ? ls[i + 1].s : ""; roll.restart(); }
            onIChanged: set()
            onLsChanged: set()
            Component.onCompleted: set()
            NumberAnimation { id: roll; target: lyr; property: "t"; from: 0; to: 1; duration: Fx.ms(220); easing.type: Easing.OutCubic }
            property real t: 1
            PicText {
                id: la
                x: Math.round((parent.width - width) / 2); y: pw.k(8) + Math.round((1 - lyr.t) * pw.k(16)); opacity: lyr.t
                width: Math.min(implicitWidth, parent.width - 2 * pw.m); elide: Text.ElideRight
                text: lyr.a; font.family: pw.serif; font.pixelSize: pw.px(1); color: pw.fg
            }
            Mono {
                x: Math.round((parent.width - width) / 2); y: pw.k(32); width: Math.min(implicitWidth, parent.width - 2 * pw.m); elide: Text.ElideRight
                text: lyr.b; font.pixelSize: pw.fsS; opacity: 0.5
            }
        }
        Rectangle { visible: !!pw.p; width: parent.width; height: 2; color: pw.fg; opacity: 0.28 }
        PicRow { w: pw; visible: pw.has; height: pw.k(32); icon: "note"; text: "lyrics window"; side: pw.root && pw.root.lyricsOpen ? "on" : "off"; onClicked: pw.root.lyricsOpen = !pw.root.lyricsOpen }
        Repeater {
            model: pw.root && pw.root.players.length > 1 ? pw.root.players.length : 0
            PicRow {
                required property int index
                readonly property var q: pw.root.players[index]
                w: pw; mark: "radio"; on: q === pw.p; text: q ? q.identity || q.dbusName : ""; side: q && q.isPlaying ? "playing" : ""
                onClicked: pw.root.pinnedPlayer = q
            }
        }
        Item { width: 1; height: pw.root && pw.root.players.length > 1 ? pw.k(6) : 0 }
    }
}
