#!/usr/bin/env bash
# Glyph — установка оболочки (Quickshell + Hyprland).
# Запуск из склонированной папки:  ./install.sh
# Ничего не ставит и не перезаписывает без вопроса.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Не запускай через sudo: оболочка ставится в твою домашнюю папку."
  echo "Запусти просто:  ./install.sh   (пароль спросит сам, когда будет ставить пакеты)"
  exit 1
fi

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dst="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
hypr="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"

say()  { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m! %s\033[0m\n' "$*"; }
ask()  { local a; read -r -p "$1 [y/N] " a; [[ $a == [yYдД]* ]]; }

# ---------- 1. зависимости ----------
# команда:пакет (Arch). Обязательные — без них не работает часть оболочки.
req=(
  qs:quickshell hyprctl:hyprland wpctl:wireplumber pw-play:pipewire pw-dump:pipewire pactl:libpulse
  jq:jq wl-copy:wl-clipboard notify-send:libnotify python3:python flock:util-linux busctl:systemd
  fuser:psmisc nmcli:networkmanager
)
# желательные — без них пропадёт одна функция
opt=(
  grim:grim magick:imagemagick wf-recorder:wf-recorder   # скриншоты и запись экрана
  cava:cava                                              # визуализатор звука в баре
  wtype:wtype cliphist:cliphist                          # вставка эмодзи и история буфера в лаунчере
  bluetoothctl:bluez-utils                               # блютуз в баре (сам демон — пакет bluez)
)
fonts=("JetBrainsMono Nerd Font:ttf-jetbrains-mono-nerd")   # Terminus (TTF) лежит в fonts/ и ставится ниже

miss_req=() miss_opt=()
for p in "${req[@]}"; do command -v "${p%%:*}" >/dev/null 2>&1 || miss_req+=("${p#*:}"); done
for p in "${opt[@]}"; do command -v "${p%%:*}" >/dev/null 2>&1 || miss_opt+=("${p#*:}"); done
for f in "${fonts[@]}"; do fc-list : family | grep -qiF "${f%%:*}" || miss_req+=("${f#*:}"); done
# тема иконок: без неё иконки трея и приложений не находятся
ls /usr/share/icons/{Papirus,Papirus-Dark,breeze,breeze-dark,Adwaita}/index.theme >/dev/null 2>&1 \
  || miss_opt+=(papirus-icon-theme)
[ -e /usr/lib/xdg-desktop-portal-hyprland ] || command -v xdg-desktop-portal-hyprland >/dev/null 2>&1 \
  || miss_req+=(xdg-desktop-portal-hyprland)
mapfile -t miss_req < <(printf '%s\n' "${miss_req[@]}" | awk 'NF && !s[$0]++')
mapfile -t miss_opt < <(printf '%s\n' "${miss_opt[@]}" | awk 'NF && !s[$0]++')

say "== Зависимости"
if ((${#miss_req[@]} + ${#miss_opt[@]} == 0)); then
  echo "всё на месте"
else
  ((${#miss_req[@]})) && echo "нужно:       ${miss_req[*]}"
  ((${#miss_opt[@]})) && echo "желательно:  ${miss_opt[*]}"
  if command -v pacman >/dev/null 2>&1; then
    if ask "Поставить их через pacman?"; then
      sudo pacman -S --needed "${miss_req[@]}" "${miss_opt[@]}"
    fi
  else
    warn "не Arch: поставь эти пакеты своим менеджером пакетов (имена могут отличаться)"
  fi
fi

# версии
if command -v hyprctl >/dev/null 2>&1; then
  hv=$(hyprctl version 2>/dev/null | sed -n 's/^Hyprland \([0-9.]*\).*/\1/p' | head -n1)
  if [ -n "$hv" ] && [ "$(printf '%s\n0.57\n' "$hv" | sort -V | head -n1)" != "0.57" ]; then
    warn "Hyprland $hv: нужен 0.57+ с конфигом на Lua (hyprland.lua) — оболочка шлёт Lua-команды через hyprctl"
  fi
fi

# ---------- 2. файлы ----------
say "== Файлы"
if [ "$src" -ef "$dst" ]; then
  echo "уже в $dst"
else
  if [ -e "$dst" ]; then
    bak="$dst.bak-$(date +%F_%H-%M-%S)"
    warn "$dst уже есть"
    ask "Переложить его в $bak и поставить Glyph?" || { echo "отмена"; exit 1; }
    mv "$dst" "$bak"
  fi
  mkdir -p "$(dirname "$dst")"
  cp -a "$src" "$dst"
  # .git оставляем — по нему лаунчер находит обновления; личное не переносим: ключи ИИ, свои настройки
  rm -rf "$dst/secrets" "$dst/settings.json" "$dst/sharepicker/settings.json"
  echo "скопировано в $dst"
fi
chmod +x "$dst"/qs-run "$dst"/install.sh "$dst"/*/*.sh 2>/dev/null || true

# шрифт интерфейса Terminus (TTF) — свободный (SIL OFL), едет вместе с оболочкой
if ! fc-list : family | grep -qiF "Terminus (TTF)"; then
  fdir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/glyph"
  mkdir -p "$fdir" && cp "$dst"/fonts/terminus-ttf/* "$fdir"/ && fc-cache -f "$fdir" >/dev/null 2>&1
  echo "шрифт Terminus (TTF) поставлен в $fdir"
fi

# пункт «Glyph settings» в лаунчере
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$apps" && cp "$dst"/applications/*.desktop "$apps"/

# ---------- 3. выбор окна для демонстрации экрана ----------
say "== Демонстрация экрана"
xdph="$hypr/xdph.conf"
line="custom_picker_binary = $dst/sharepicker/pick.sh"
mkdir -p "$hypr"
if [ ! -e "$xdph" ]; then
  printf 'screencopy {\n    %s\n}\n' "$line" > "$xdph"
  echo "создан $xdph"
elif grep -q 'custom_picker_binary' "$xdph"; then
  grep -qF "$line" "$xdph" && echo "уже настроено" \
    || warn "в $xdph уже свой custom_picker_binary — замени его на: $line"
else
  warn "в $xdph нет custom_picker_binary — добавь в блок screencopy { }: $line"
fi
systemctl --user try-restart xdg-desktop-portal-hyprland.service 2>/dev/null || true

# ---------- 4. ИИ (по желанию) ----------
say "== ИИ-чат (Super+I)"
venv="${XDG_DATA_HOME:-$HOME/.local/share}/glyph/venv"
if [ -x "$venv/bin/python" ] && "$venv/bin/python" -c 'import anthropic' 2>/dev/null; then
  echo "SDK Claude уже стоит"
elif ask "Поставить Python SDK для Claude (в $venv)? Для локальной модели (Ollama и т.п.) не нужен"; then
  python3 -m venv "$venv" && "$venv/bin/pip" install -q --upgrade anthropic && echo "готово"
else
  echo "пропущено: локальные модели работают и так, Claude можно поставить позже этим же скриптом"
fi

# ---------- 5. Hyprland ----------
say "== Hyprland"
if grep -qs 'quickshell/qs-run\|quickshell/hypr/glyph.lua' "$hypr/hyprland.lua"; then
  echo "hyprland.lua уже подключает оболочку"
else
  cat <<EOF
Добавь в конец $hypr/hyprland.lua одну строку:

    dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/glyph.lua")

(или скопируй оттуда только нужное). Там автозапуск, бинды и правила блюра.
Если у тебя уже запущены другой бар, уведомления (mako, dunst, swaync) или hypridle —
выключи их, оболочка делает это сама.
EOF
fi

say "== Готово"
cat <<EOF
Запуск без перезахода:   setsid -f $dst/qs-run
Настройки:               Super+R → «glyph settings», или файл $dst/settings.json
Логи:                    ${XDG_CACHE_HOME:-$HOME/.cache}/glyph/qs.log
EOF
fc-list : family | grep -qi 'Pixelated Times New Roman' \
  || echo "Шрифт заголовков «Pixelated Times New Roman» не найден — будет обычный serif. Он не входит в комплект, поставь сам, если хочешь как на скриншотах."
