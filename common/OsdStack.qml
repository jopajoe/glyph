import QtQuick
import Quickshell
import Quickshell.Io

// Нижние OSD (громкость, раскладка) — разные процессы, а место на экране одно.
// Каждое пишет о себе файл в XDG_RUNTIME_DIR и читает соседа:
// более старое окно плавно поднимается над более новым (как меню бара под уведомлениями).
// Окну: margins.bottom: <база> + Math.round(stack.lift)
QtObject {
    id: s
    property string name            // свой файл: qs-osd-<name>
    property string peerName        // файл соседа
    property bool on: false         // окно на экране (до конца анимации закрытия)
    property bool active: false     // начался показ
    property real h: 0              // своя высота
    readonly property int gap: 8
    property real since: 0          // когда начался показ — кто позже, тот внизу
    property var peer: null
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-osd-"

    readonly property real target: on && peer && peer.on && peer.t > since ? peer.h + gap : 0
    property real lift: target
    Behavior on lift {
        enabled: s.on
        NumberAnimation { duration: Fx.resizeMs; easing.type: Fx.resizeEasing }
    }

    function save() { mine.setText(JSON.stringify({ on: on, t: since, h: h })); }
    onActiveChanged: if (active) { since = Date.now(); theirs.reload(); save(); }
    onOnChanged: save()
    onHChanged: if (on) save()

    property FileView mine: FileView { path: s.dir + s.name; preload: false }
    property FileView theirs: FileView {
        path: s.dir + s.peerName
        printErrors: false   // соседа может ещё не быть — это нормально
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { s.peer = JSON.parse(text()); } catch (e) {} }
    }
    // если файла соседа ещё не было, слежка за ним не включилась — пока окно на экране, перечитываем сами
    property Timer poll: Timer { interval: 200; repeat: true; running: s.on; onTriggered: s.theirs.reload() }
    Component.onCompleted: save()
}
