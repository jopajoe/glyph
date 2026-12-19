# Glyph

ASCII-style desktop shell for Hyprland, built on Quickshell: bar, launcher, dictionary, AI chat,
window overview, notifications, screenshots, screen-share picker, settings window.

**Quick start (Arch):** `git clone https://github.com/jopajoe/glyph ~/.config/quickshell && bash ~/.config/quickshell/install.sh` (no sudo),
then add one line to `~/.config/hypr/hyprland.lua` (the installer prints it) and log in again.
Needs Hyprland 0.57+ with a Lua config.

---

## Что нужно

- **Hyprland 0.57+ с конфигом на Lua** (`~/.config/hypr/hyprland.lua`). Оболочка управляет окнами
  через `hyprctl eval` с Lua-командами, со старым `hyprland.conf` часть функций работать не будет.
- **Quickshell 0.3+** (`pacman -S quickshell`).
- Arch Linux или производный. На другом дистрибутиве тоже заведётся, но пакеты ставишь сам,
  а поиск пакетов в лаунчере (pacman/AUR) работать не будет.

### Все зависимости одной командой (Arch)

```sh
sudo pacman -S --needed quickshell hyprland xdg-desktop-portal-hyprland pipewire wireplumber libpulse networkmanager jq wl-clipboard libnotify python psmisc ttf-jetbrains-mono-nerd grim imagemagick wf-recorder cava wtype cliphist bluez bluez-utils papirus-icon-theme
```

Всё из официальных репозиториев, AUR не нужен. `install.sh` тоже проверит пакеты и предложит поставить недостающие.

Что зачем:

| Обязательно | Для чего |
|---|---|
| quickshell, hyprland, xdg-desktop-portal-hyprland | сама оболочка, стрим экрана |
| pipewire, wireplumber, libpulse | звук, микрофон, индикаторы приватности |
| networkmanager | сеть в баре |
| jq, wl-clipboard, libnotify, python, psmisc | скрипты, буфер обмена, уведомления |
| ttf-jetbrains-mono-nerd | иконки (шрифт интерфейса Terminus TTF едет с оболочкой, `fonts/`) |

| Желательно | Без него пропадёт |
|---|---|
| grim, imagemagick, wf-recorder | скриншоты и запись экрана (Print) |
| cava | визуализатор звука в баре |
| wtype, cliphist | вставка символов и история буфера в лаунчере |
| bluez, bluez-utils | блютуз в баре |
| papirus-icon-theme (или любая полная тема: breeze, Adwaita) | иконки в трее, лаунчере и уведомлениях; без темы будут значки из шрифта |

**Шрифт заголовков** «Pixelated Times New Roman» в комплект не входит, у него своя лицензия.
Без него заголовки будут обычным serif. Хочешь как на скриншотах — поставь его сам в `~/.local/share/fonts`.
Шрифт Terminus (TTF) лежит в `fonts/terminus-ttf` под лицензией SIL OFL 1.1 (`OFL.txt`), установщик ставит его сам.

## Установка

```sh
git clone https://github.com/jopajoe/glyph ~/.config/quickshell
bash ~/.config/quickshell/install.sh
```

Запускай **без sudo**: пароль скрипт спросит сам, когда дойдёт до установки пакетов.

Скрипт:
1. проверяет зависимости и, если согласишься, ставит недостающие через `pacman`;
2. если клонировал в другую папку, переносит в `~/.config/quickshell`, а старый конфиг кладёт рядом в `.bak-<дата>`;
3. ставит шрифт Terminus (TTF) и пункт «Glyph settings» в лаунчер;
4. настраивает выбор окна для стрима (`~/.config/hypr/xdph.conf`);
5. по желанию ставит Python SDK для ИИ-чата с Claude;
6. подсказывает строку для Hyprland.

Потом добавь в конец `~/.config/hypr/hyprland.lua`:

```lua
dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/glyph.lua")
```

Там автозапуск, бинды и правила блюра ([hypr/glyph.lua](hypr/glyph.lua)). Если клавиши заняты,
поменяй их в этом файле. Перезайди в сессию или запусти сразу: `setsid -f ~/.config/quickshell/qs-run`.

**Выключи то, что оболочка заменяет**: другой бар (waybar и т.п.), демон уведомлений (mako, dunst, swaync)
и hypridle. В баре свой режим сна: гасит экран через 5 минут, засыпает через 15, меняется в меню кнопки Arch.

## Клавиши

| | |
|---|---|
| Super+R | лаунчер (приложения, файлы, калькулятор, символы, таймеры, `?` или `ai` — вопрос ИИ) |
| Super+D | словарь / переводчик |
| Super+I | ИИ-чат (Claude по API-ключу или локальная модель: Ollama, OpenAI-совместимый сервер) |
| Super+A | все окна сеткой |
| Super+W | тайлинг dwindle ↔ scrolling |
| Super+X | спрятать / показать бар |
| Print | скриншот, запись экрана |
| Super+Alt+D | аварийно включить экран |

## Настройки

- Окно: Super+R → «glyph settings», или меню кнопки Arch в баре.
- Файл: `~/.config/quickshell/settings.json` создаётся сам, можно править руками, применяется сразу.
- Ключ ИИ вводится в окне ИИ и хранится только в `~/.config/quickshell/secrets/ai.json` (права 600).
- Терминал для команд из лаунчера берётся из переменной `TERMINAL`, иначе первый найденный
  (kitty, foot, alacritty, wezterm, ghostty, konsole…).
- Погода определяет город по IP (ip-api.com) и берёт прогноз с open-meteo.com.
- GPU в баре: NVIDIA (nvidia-smi) и AMD. На Intel кнопки GPU не будет.

## Если что-то не так

- Перезапуск: `pkill -x qs`, супервизор `qs-run` поднимет оболочку сам.
- Бар пропал совсем: `setsid -f ~/.config/quickshell/qs-run`.
- Логи: `~/.cache/glyph/qs.log`, живой лог: `qs log`.
- Стрим не показывает выбор окна: `systemctl --user restart xdg-desktop-portal-hyprland`
  и проверь `custom_picker_binary` в `~/.config/hypr/xdph.conf`.

Подробнее о том, как всё устроено: [NOTES.md](NOTES.md).
