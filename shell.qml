// Вся оболочка одним процессом: один Qt, один QML-движок, общие Theme/Fx.
// Запуск: qs (или ~/.config/quickshell/qs-run)   IPC: qs ipc call <target> <fn>
//   цели: launcher windows bar theme layout screenshot volume notifs desktop settings ai keybinds shell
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
import "keybinds"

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
    ModKeybinds {}

    // ярлыки Glyph в лаунчере (applications/*.desktop): после обновления появляются сами, без install.sh
    Process {
        running: true
        command: ["sh", "-c", 'd="${XDG_DATA_HOME:-$HOME/.local/share}/applications"; mkdir -p "$d" && cp -u "$1"/applications/glyph-*.desktop "$d"/ 2>/dev/null; true',
                  "sh", Quickshell.shellDir]
    }

    IpcHandler {
        target: "shell"
        function toggleBar(): void { barLoader.active = !barLoader.active; }
        function barOn(): bool { return barLoader.active; }
    }
}
