#!/usr/bin/env bash
# Зависимости Glyph: один список для install.sh и для проверки в самой оболочке.
#   deps.sh check   — одна строка JSON: {"missing":[{"pkg","what","req"}],"pkgs":"a b","cmd":"sudo pacman -S --needed a b"}
#   deps.sh list    — строки "req|пакет|для чего" — только того, чего нет (для install.sh)
# Проверки: cmd:имя (команда в PATH), py:модуль (импорт в python3), font:семейство (fc-list), path:путь[,путь…] (есть любой)

DEPS=(
  # req: без них часть оболочки не работает
  "req|cmd:qs|quickshell|the shell itself"
  "req|cmd:hyprctl|hyprland|the compositor"
  "req|cmd:wpctl|wireplumber|volume and microphone"
  "req|cmd:pw-play|pipewire|sounds"
  "req|cmd:pactl|libpulse|volume and microphone"
  "req|cmd:jq|jq|updates, settings"
  "req|cmd:wl-copy|wl-clipboard|copying"
  "req|cmd:notify-send|libnotify|notifications"
  "req|cmd:python3|python|bar menus, auto opacity"
  "req|cmd:flock|util-linux|the shell itself"
  "req|cmd:busctl|systemd|notifications"
  "req|cmd:fuser|psmisc|the shell itself"
  "req|cmd:nmcli|networkmanager|network menu"
  "req|cmd:git|git|updates"
  "req|font:JetBrainsMono Nerd Font|ttf-jetbrains-mono-nerd|icons in the bar"
  "req|path:/usr/lib/xdg-desktop-portal-hyprland,/usr/libexec/xdg-desktop-portal-hyprland|xdg-desktop-portal-hyprland|screen sharing"
  # opt: без них нет одной функции
  "opt|cmd:grim|grim|screenshots, auto opacity"
  "opt|cmd:magick|imagemagick|screenshots"
  "opt|cmd:wf-recorder|wf-recorder|screen recording"
  "opt|cmd:tesseract|tesseract|text from the screen"
  "opt|path:/usr/share/tessdata/eng.traineddata,/usr/share/tesseract-ocr/5/tessdata/eng.traineddata,/usr/share/tesseract/tessdata/eng.traineddata|tesseract-data-eng|text from the screen"
  "opt|cmd:cava|cava|audio visualizer"
  "opt|cmd:wtype|wtype|emoji typing"
  "opt|cmd:cliphist|cliphist|clipboard history"
  "opt|cmd:bluetoothctl|bluez-utils|bluetooth"
  "opt|py:PIL|python-pillow|wallpaper tint"
  "opt|cmd:ffmpeg|ffmpeg|tint from video wallpapers"
  "opt|cmd:matugen|matugen|app colours from the wallpaper"
  "opt|path:/usr/share/icons/Papirus/index.theme,/usr/share/icons/Papirus-Dark/index.theme,/usr/share/icons/breeze/index.theme,/usr/share/icons/breeze-dark/index.theme,/usr/share/icons/Adwaita/index.theme|papirus-icon-theme|tray and app icons"
)

has() {
  local c=$1 v=${1#*:}
  case $c in
    cmd:*)  command -v "$v" >/dev/null 2>&1 ;;
    py:*)   python3 -c "import $v" >/dev/null 2>&1 ;;
    font:*) fc-list : family 2>/dev/null | grep -qiF "$v" ;;
    path:*) local p IFS=,; for p in $v; do [ -e "$p" ] && return 0; done; return 1 ;;
    *) return 0 ;;
  esac
}

missing() {   # "req|пакет|для чего"; один пакет — одна строка, функции через запятую
  local d lvl chk pkg what
  declare -A seen=() lv=()
  local order=()
  for d in "${DEPS[@]}"; do
    IFS='|' read -r lvl chk pkg what <<<"$d"
    has "$chk" && continue
    if [ -z "${seen[$pkg]+x}" ]; then order+=("$pkg"); seen[$pkg]=$what; lv[$pkg]=$lvl
    else case ", ${seen[$pkg]}, " in *", $what, "*) ;; *) seen[$pkg]="${seen[$pkg]}, $what" ;; esac
         [ "$lvl" = req ] && lv[$pkg]=req; fi
  done
  for pkg in "${order[@]}"; do printf '%s|%s|%s\n' "${lv[$pkg]}" "$pkg" "${seen[$pkg]}"; done
}

case "${1:-check}" in
  list) missing ;;
  check)
    items=() pkgs=()
    while IFS='|' read -r lvl pkg what; do
      [ -n "$pkg" ] || continue
      pkgs+=("$pkg")
      items+=("{\"pkg\":\"$pkg\",\"what\":\"$what\",\"req\":$([ "$lvl" = req ] && echo true || echo false)}")
    done < <(missing)
    if command -v pacman >/dev/null 2>&1; then cmd="sudo pacman -S --needed ${pkgs[*]}"
    else cmd="install with your package manager: ${pkgs[*]}"; fi
    ((${#pkgs[@]})) || cmd=""
    printf '{"missing":[%s],"pkgs":"%s","cmd":"%s"}\n' "$(IFS=,; echo "${items[*]}")" "${pkgs[*]}" "$cmd"
    ;;
  *) echo "usage: deps.sh check|list" >&2; exit 2 ;;
esac
