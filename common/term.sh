#!/bin/sh
# Запускает команду в терминале пользователя: term.sh [--hold] 'скрипт' [аргументы...]
# Терминал: $TERMINAL, иначе первый найденный из списка. --hold — ждать Enter перед закрытием.
hold=; [ "$1" = --hold ] && { hold=1; shift; }
script=$1; shift
[ -n "$hold" ] && script="$script
printf '\n[ enter ] '; read _"
for t in "${TERMINAL:-}" kitty foot alacritty wezterm ghostty konsole gnome-terminal xfce4-terminal xterm; do
    [ -n "$t" ] && command -v "$t" >/dev/null 2>&1 || continue
    case "${t##*/}" in
        kitty|foot)      exec "$t" sh -c "$script" sh "$@" ;;
        wezterm)         exec "$t" start -- sh -c "$script" sh "$@" ;;
        gnome-terminal)  exec "$t" -- sh -c "$script" sh "$@" ;;
        *)               exec "$t" -e sh -c "$script" sh "$@" ;;
    esac
done
notify-send "Glyph" "Терминал не найден: задай переменную TERMINAL"
exit 1
