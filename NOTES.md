# Glyph — памятка

Оболочка — Quickshell, один процесс: `~/.config/quickshell/shell.qml` подключает модули из папок
(`bar/`, `launcher/`, `windows/`, `settings/`, `Notifications/`, `volume/`, `layoutpopup/`, `screenshot/`, `desktop/`).
Общие вещи: `common/` (Theme, Fx, Settings).

## Запуск и перезапуск
- Hyprland при входе запускает `~/.config/quickshell/qs-run` (строка `exec_cmd` в `~/.config/hypr/hyprland.lua`).
- `qs-run` следит за оболочкой: упала → через секунду поднимается снова. Падает >5 раз за минуту → уведомление и пауза 30 с.
- Перезапустить вручную: `pkill -x qs` — супервизор сам поднимет заново.
- Если супервизора нет (бар пропал совсем): `setsid -f ~/.config/quickshell/qs-run`
- Правки `.qml` подхватываются на лету. Новый шрифт, новый singleton в `common/qmldir` — нужен перезапуск (`pkill -x qs`).
- Иногда после горячей перезагрузки перестают отвечать `qs ipc call …` (Print, Super+X) — тоже `pkill -x qs`.

## Логи
- `~/.cache/glyph/qs.log` (старый — `qs.log.1`)
- живой лог: `qs log`

## Настройки
- Окно: «Glyph settings» в лаунчере, пункт в меню кнопки Arch, или `qs ipc call settings open`.
- Файл: `~/.config/quickshell/settings.json` (можно править руками, применяется сразу).
- Секреты (ключ DeepL и т.п.): `~/.config/quickshell/secrets/` — права 600, никому не отправлять.

## Демонстрация экрана
- Выбор окна рисует `sharepicker/shell.qml`, запускает его портал через `sharepicker/pick.sh`
  (`~/.config/hypr/xdph.conf`, `custom_picker_binary`).
- Не открывается → проверить вручную:
  `XDPH_WINDOW_SHARING_LIST='1[HC>]test[HT>]Test[HE>]' sh ~/.config/quickshell/sharepicker/pick.sh`
- После правки pick.sh или xdph.conf: `systemctl --user restart xdg-desktop-portal-hyprland`

## Quickshell и Qt
Quickshell из официального репозитория собран под чуть более старую Qt и пишет «may crash».
Пересобранная версия придёт обычным `sudo pacman -Syu`; до этого падения подстрахует `qs-run`.

## Бэкапы
- `~/.config/quickshell-backups/` — снимки конфига до крупных переделок.
- `~/.config/hypr/hyprland.lua.bak-*` — снимки конфига Hyprland.
