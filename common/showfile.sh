#!/bin/sh
# Показать файл в файловом менеджере (выделенным): showfile.sh /путь/к/файлу
# Через стандартный D-Bus org.freedesktop.FileManager1 (Dolphin, Nautilus, Thunar, Nemo...),
# если его нет — просто открыть папку.
f=$1
uri=$(python3 -c 'import sys, pathlib; print(pathlib.Path(sys.argv[1]).absolute().as_uri())' "$f" 2>/dev/null) || uri="file://$f"
busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 \
    org.freedesktop.FileManager1 ShowItems ass 1 "$uri" "" >/dev/null 2>&1 \
    || exec xdg-open "$(dirname "$f")"
