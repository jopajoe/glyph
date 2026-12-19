#!/usr/bin/env bash
# Glyph — shell installer (Quickshell + Hyprland).
# Run from the cloned folder:  bash install.sh
# Installs or overwrites nothing without asking.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Do not run with sudo: the shell installs into your home folder."
  echo "Just run:  bash install.sh   (it asks for the password itself when installing packages)"
  exit 1
fi

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dst="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
hypr="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"

say()  { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m! %s\033[0m\n' "$*"; }
ask()  { local a; read -r -p "$1 [y/N] " a; [[ $a == [yY]* ]]; }

# ---------- 1. dependencies ----------
# command:package (Arch). Required: without them part of the shell does not work.
req=(
  qs:quickshell hyprctl:hyprland wpctl:wireplumber pw-play:pipewire pw-dump:pipewire pactl:libpulse
  jq:jq wl-copy:wl-clipboard notify-send:libnotify python3:python flock:util-linux busctl:systemd
  fuser:psmisc nmcli:networkmanager
)
# optional: without them one feature is missing
opt=(
  grim:grim magick:imagemagick wf-recorder:wf-recorder   # screenshots and screen recording
  cava:cava                                              # audio visualizer in the bar
  wtype:wtype cliphist:cliphist                          # emoji typing and clipboard history in the launcher
  bluetoothctl:bluez-utils                               # bluetooth in the bar (the daemon is the bluez package)
)
fonts=("JetBrainsMono Nerd Font:ttf-jetbrains-mono-nerd")   # Terminus (TTF) ships in fonts/ and is installed below

miss_req=() miss_opt=()
for p in "${req[@]}"; do command -v "${p%%:*}" >/dev/null 2>&1 || miss_req+=("${p#*:}"); done
for p in "${opt[@]}"; do command -v "${p%%:*}" >/dev/null 2>&1 || miss_opt+=("${p#*:}"); done
for f in "${fonts[@]}"; do fc-list : family | grep -qiF "${f%%:*}" || miss_req+=("${f#*:}"); done
# icon theme: without one, tray and app icons are not found
ls /usr/share/icons/{Papirus,Papirus-Dark,breeze,breeze-dark,Adwaita}/index.theme >/dev/null 2>&1 \
  || miss_opt+=(papirus-icon-theme)
[ -e /usr/lib/xdg-desktop-portal-hyprland ] || command -v xdg-desktop-portal-hyprland >/dev/null 2>&1 \
  || miss_req+=(xdg-desktop-portal-hyprland)
mapfile -t miss_req < <(printf '%s\n' "${miss_req[@]}" | awk 'NF && !s[$0]++')
mapfile -t miss_opt < <(printf '%s\n' "${miss_opt[@]}" | awk 'NF && !s[$0]++')

say "== Dependencies"
if ((${#miss_req[@]} + ${#miss_opt[@]} == 0)); then
  echo "all present"
else
  ((${#miss_req[@]})) && echo "required:  ${miss_req[*]}"
  ((${#miss_opt[@]})) && echo "optional:  ${miss_opt[*]}"
  if command -v pacman >/dev/null 2>&1; then
    if ask "Install them with pacman?"; then
      sudo pacman -S --needed "${miss_req[@]}" "${miss_opt[@]}"
    fi
  else
    warn "not Arch: install these with your package manager (names may differ)"
  fi
fi

# versions
if command -v hyprctl >/dev/null 2>&1; then
  hv=$(hyprctl version 2>/dev/null | sed -n 's/^Hyprland \([0-9.]*\).*/\1/p' | head -n1)
  if [ -n "$hv" ] && [ "$(printf '%s\n0.57\n' "$hv" | sort -V | head -n1)" != "0.57" ]; then
    warn "Hyprland $hv: 0.57+ with a Lua config (hyprland.lua) is required: the shell sends Lua commands via hyprctl"
  fi
fi

# ---------- 2. files ----------
say "== Files"
if [ "$src" -ef "$dst" ]; then
  echo "already in $dst"
else
  if [ -e "$dst" ]; then
    bak="$dst.bak-$(date +%F_%H-%M-%S)"
    warn "$dst already exists"
    ask "Move it to $bak and install Glyph?" || { echo "cancelled"; exit 1; }
    mv "$dst" "$bak"
  fi
  mkdir -p "$(dirname "$dst")"
  cp -a "$src" "$dst"
  # keep .git: the launcher finds updates through it; never copy personal files: AI keys, own settings
  rm -rf "$dst/secrets" "$dst/settings.json" "$dst/sharepicker/settings.json"
  echo "copied to $dst"
fi
chmod +x "$dst"/qs-run "$dst"/install.sh "$dst"/*/*.sh 2>/dev/null || true

# UI font Terminus (TTF): free (SIL OFL), ships with the shell
if ! fc-list : family | grep -qiF "Terminus (TTF)"; then
  fdir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/glyph"
  mkdir -p "$fdir" && cp "$dst"/fonts/terminus-ttf/* "$fdir"/ && fc-cache -f "$fdir" >/dev/null 2>&1
  echo "Terminus (TTF) font installed to $fdir"
fi

# "Glyph settings" entry in the launcher
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$apps" && cp "$dst"/applications/*.desktop "$apps"/

# ---------- 3. screen-share window picker ----------
say "== Screen sharing"
xdph="$hypr/xdph.conf"
line="custom_picker_binary = $dst/sharepicker/pick.sh"
mkdir -p "$hypr"
if [ ! -e "$xdph" ]; then
  printf 'screencopy {\n    %s\n}\n' "$line" > "$xdph"
  echo "created $xdph"
elif grep -q 'custom_picker_binary' "$xdph"; then
  grep -qF "$line" "$xdph" && echo "already set up" \
    || warn "$xdph already has its own custom_picker_binary; replace it with: $line"
else
  warn "$xdph has no custom_picker_binary; add to the screencopy { } block: $line"
fi
systemctl --user try-restart xdg-desktop-portal-hyprland.service 2>/dev/null || true

# ---------- 4. AI (optional) ----------
say "== AI chat (Super+I)"
venv="${XDG_DATA_HOME:-$HOME/.local/share}/glyph/venv"
if [ -x "$venv/bin/python" ] && "$venv/bin/python" -c 'import anthropic' 2>/dev/null; then
  echo "Claude SDK already installed"
elif ask "Install the Python SDK for Claude (into $venv)? Not needed for a local model (Ollama etc.)"; then
  python3 -m venv "$venv" && "$venv/bin/pip" install -q --upgrade anthropic && echo "done"
else
  echo "skipped: local models work without it, Claude can be added later by running this script again"
fi

# ---------- 5. Hyprland ----------
say "== Hyprland"
if grep -qs 'quickshell/qs-run\|quickshell/hypr/glyph.lua' "$hypr/hyprland.lua"; then
  echo "hyprland.lua already loads the shell"
else
  cat <<EOF
Add one line to the end of $hypr/hyprland.lua:

    dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/glyph.lua")

(or copy only what you need from it): autostart, keybinds and blur rules.
If another bar, notification daemon (mako, dunst, swaync) or hypridle is running,
turn it off: the shell does that itself.
EOF
fi

say "== Done"
cat <<EOF
Start without re-login:   setsid -f $dst/qs-run
Settings:                 Super+R → "glyph settings", or the file $dst/settings.json
Logs:                     ${XDG_CACHE_HOME:-$HOME/.cache}/glyph/qs.log
EOF
fc-list : family | grep -qi 'Pixelated Times New Roman' \
  || echo "Heading font \"Pixelated Times New Roman\" not found: a regular serif is used. It is not bundled; install it yourself for the look in the screenshots."
