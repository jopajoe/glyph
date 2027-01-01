#!/bin/sh
# Сколько пакетов установлено — для окна системы в баре. Первый найденный менеджер; неизвестный — пусто
if command -v pacman >/dev/null 2>&1; then pacman -Qq 2>/dev/null | wc -l
elif command -v dpkg-query >/dev/null 2>&1; then dpkg-query -f '.\n' -W 2>/dev/null | wc -l
elif command -v rpm >/dev/null 2>&1; then rpm -qa 2>/dev/null | wc -l
elif command -v xbps-query >/dev/null 2>&1; then xbps-query -l 2>/dev/null | wc -l
elif command -v apk >/dev/null 2>&1; then apk info 2>/dev/null | wc -l
elif command -v eopkg >/dev/null 2>&1; then eopkg list-installed -N 2>/dev/null | wc -l
elif [ -d /run/current-system/sw ] && command -v nix-store >/dev/null 2>&1; then nix-store -q --requisites /run/current-system/sw 2>/dev/null | wc -l
elif [ -d /var/db/pkg ]; then ls -d /var/db/pkg/*/* 2>/dev/null | wc -l
elif [ -d /var/log/packages ]; then ls /var/log/packages | wc -l
fi
