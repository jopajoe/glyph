// Вся оболочка одним процессом: один Qt, один QML-движок, общие Theme/Fx.
// Запуск: qs (или ~/.config/quickshell/qs-run)   IPC: qs ipc call <target> <fn>
//   цели: launcher windows bar theme layout screenshot volume notifs desktop settings ai shell
// Модули живут в своих папках (launcher/ModLauncher.qml и т.д.); sharepicker — отдельно (qs -p ~/.config/quickshell/sharepicker/shell.qml).
import QtQuick
import Quickshell
import Quickshell.Io
import "launcher"
import "bar"
import "layoutpopup"
import "windows"
import "screenshot"
import "volume"
import "Notifications"
import "desktop"
import "settings"
import "ai"

ShellRoot {
    ModLauncher {}
    // бар можно выключать целиком (Super+X): qs ipc call shell toggleBar
    LazyLoader { id: barLoader; active: true; ModBar {} }
    ModLayout {}
    ModWindows {}
    ModScreenshot {}
    ModVolume {}
    ModNotifications {}
    ModDesktop {}
    ModSettings {}
    ModAi {}

    IpcHandler {
        target: "shell"
        function toggleBar(): void { barLoader.active = !barLoader.active; }
        function barOn(): bool { return barLoader.active; }
    }
}
