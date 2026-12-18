import Quickshell.Io

// процесс, которому входные данные передаются через stdin (ключ ИИ не светится в списке процессов)
Process {
    property string input: ""
    stdinEnabled: true
    onStarted: { write(input); stdinEnabled = false; }
}
