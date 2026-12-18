#!/bin/sh
# Пикер для xdg-desktop-portal-hyprland: окно рисует Quickshell (sharepicker/shell.qml), и печатает выбор в формате XDPH.
# Подключён в ~/.config/hypr/xdph.conf (screencopy:custom_picker_binary).
#
# Некоторые приложения (Vesktop/Discord, Chromium) за одну демонстрацию открывают у портала
# несколько сессий подряд, и каждая просит выбор. Поэтому если пикер вызван снова в течение
# REUSE_SEC секунд после выбора, сразу отдаём тот же выбор без окна.
REUSE_SEC=15
dir="${XDG_RUNTIME_DIR:-/tmp}"
out="$dir/qs-sharepick"
last="$dir/qs-sharepick-last"

if [ -s "$last" ]; then
    age=$(( $(date +%s) - $(stat -c %Y "$last") ))
    if [ "$age" -lt "$REUSE_SEC" ]; then
        cat "$last"
        touch "$last"   # серия запросов продлевает окно
        exit 0
    fi
fi

rm -f "$out"
# отдельный процесс Quickshell по пути: именованный конфиг (qs -c) не находится,
# потому что в ~/.config/quickshell лежит корневой shell.qml общей оболочки
qs -p "$HOME/.config/quickshell/sharepicker/shell.qml" >/dev/null 2>&1
if [ -s "$out" ]; then
    cp "$out" "$last"
    cat "$out"
fi
exit 0
