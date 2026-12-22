#!/usr/bin/env bash
# Glyph — shell installer (Quickshell + Hyprland).
# One command (downloads the shell itself):
#   bash <(curl -fsSL https://raw.githubusercontent.com/jopajoe/glyph/main/install.sh)
# or from a cloned folder:  bash install.sh
# Overwrites nothing without asking; -y answers "yes" to every question.
set -euo pipefail

yes_all=0
for a in "$@"; do case $a in -y|--yes) yes_all=1 ;; esac; done
repo="${GLYPH_REPO:-https://github.com/jopajoe/glyph}"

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
# questions come from the terminal even when the script itself arrives through curl
readin() { if [ -r /dev/tty ]; then read -r -p "$1" REPLY </dev/tty || REPLY=""; else read -r -p "$1" REPLY || REPLY=""; fi; }
ask()  { if ((yes_all)); then echo "$1 [y/N] y"; return 0; fi; readin "$1 [y/N] "; [[ $REPLY == [yY]* ]]; }

# ---------- 0. no clone yet (run through curl): download the shell, then continue from it ----------
if [ ! -e "$src/shell.qml" ]; then
  say "== Glyph"
  if ! command -v git >/dev/null 2>&1; then
    if command -v pacman >/dev/null 2>&1 && ask "git is needed to download the shell. Install it with pacman?"; then
      sudo pacman -S --needed git
    else
      echo "install git and run this command again"; exit 1
    fi
  fi
  origin=$(git -C "$dst" remote get-url origin 2>/dev/null || true)
  if [ -d "$dst/.git" ] && { [ "$origin" = "$repo" ] || [[ ${origin,,} == *glyph* ]]; }; then
    echo "already installed in $dst: updating"
    git -C "$dst" pull --ff-only
    exec bash "$dst/install.sh" "$@"
  fi
  if [ -e "$dst" ]; then
    # another config is there: download next to it, the files step offers to move the old one aside
    tmp=$(mktemp -d)
    git clone "$repo" "$tmp/glyph"
    exec bash "$tmp/glyph/install.sh" "$@"
  fi
  mkdir -p "$(dirname "$dst")"
  git clone "$repo" "$dst"
  exec bash "$dst/install.sh" "$@"
fi

# ---------- 1. dependencies ----------
# command:package (Arch). Required: without them part of the shell does not work.
req=(
  qs:quickshell hyprctl:hyprland wpctl:wireplumber pw-play:pipewire pw-dump:pipewire pactl:libpulse
  jq:jq wl-copy:wl-clipboard notify-send:libnotify python3:python flock:util-linux busctl:systemd
  fuser:psmisc nmcli:networkmanager git:git
)
# optional: without them one feature is missing
opt=(
  grim:grim magick:imagemagick wf-recorder:wf-recorder   # screenshots and screen recording
  cava:cava                                              # audio visualizer in the bar
  wtype:wtype cliphist:cliphist                          # emoji typing and clipboard history in the launcher
  bluetoothctl:bluez-utils                               # bluetooth in the bar (the daemon is the bluez package)
  ffmpeg:ffmpeg                                          # tint from a video wallpaper (a frame of it)
)
fonts=("JetBrainsMono Nerd Font:ttf-jetbrains-mono-nerd")   # Terminus (TTF) ships in fonts/ and is installed below

miss_req=() miss_opt=()
for p in "${req[@]}"; do command -v "${p%%:*}" >/dev/null 2>&1 || miss_req+=("${p#*:}"); done
for p in "${opt[@]}"; do command -v "${p%%:*}" >/dev/null 2>&1 || miss_opt+=("${p#*:}"); done
python3 -c "import PIL" >/dev/null 2>&1 || miss_opt+=(python-pillow)   # tint from the wallpaper's colours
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
  hv=$(hyprctl version 2>/dev/null | sed -n 's/^Hyprland \([0-9.]*\).*/\1/p' | head -n1 || true)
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
  systemctl --user try-restart xdg-desktop-portal-hyprland.service 2>/dev/null || true   # only when changed
elif grep -q 'custom_picker_binary' "$xdph"; then
  grep -qF "$line" "$xdph" && echo "already set up" \
    || warn "$xdph already has its own custom_picker_binary; replace it with: $line"
else
  warn "$xdph has no custom_picker_binary; add to the screencopy { } block: $line"
fi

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

# ---------- 5. Hyprland: autostart, keybinds, blur rules ----------
say "== Hyprland"
hl="$hypr/hyprland.lua"
snip="$dst/hypr/glyph.lua"          # autostart, Super+R/A/D/I/X/W, Print, blur and animation rules
if grep -qs '>>> Glyph >>>\|hypr/glyph.lua\|qs:launcher' "$hl"; then
  echo "hyprland.lua already has the shell's keybinds"
elif [ ! -e "$hl" ]; then
  warn "$hl not found: Glyph needs Hyprland 0.57+ with a Lua config (hyprland.lua)"
  echo "then add the contents of $snip to it"
else
  part=$(mktemp)
  if grep -qs 'quickshell/qs-run' "$hl"; then
    # autostart is already there (an older manual setup): add only the keybinds and rules
    awk '/^-- autostart/ {skip=1; next} skip && /^end\)/ {skip=0; next} !skip' "$snip" > "$part"
    echo "autostart (qs-run) is already in your config: adding only the keybinds and rules"
  else
    cp "$snip" "$part"
  fi
  add=("$part")
  # keys that may already be taken in your config
  taken=()
  for k in R A D I X W; do
    grep -nE 'bind\(.*\+ *'"$k"'"' "$hl" | grep -vqE '(SHIFT|CTRL|ALT)' && taken+=("Super+$k")
  done
  grep -qE 'bind\(.*"[^"]*Print"' "$hl" && taken+=("Print")
  echo "This will be added:"
  echo "----------------------------------------"
  cat "${add[@]}" | grep -v '^--' | sed '/^$/d'
  echo "----------------------------------------"
  ((${#taken[@]})) && warn "possibly already taken in your config: ${taken[*]} (change the key in the Glyph part if so)"
  echo "  1) paste it into $hl"
  echo "  2) put it in its own file $hypr/glyph.lua and load it from $hl with one dofile line"
  echo "  3) skip, I will add it myself"
  if ((yes_all)); then REPLY=2; echo "choice: 2"; else readin "choice [1/2/3]: "; fi
  case $REPLY in
    1|2)
      cp -a "$hl" "$hl.bak-$(date +%F_%H-%M-%S)"
      if [ "$REPLY" = 1 ]; then
        { printf '\n-- >>> Glyph >>>\n'; cat "${add[@]}"; printf -- '-- <<< Glyph <<<\n'; } >> "$hl"
        echo "pasted into $hl (backup next to it)"
      else
        [ -e "$hypr/glyph.lua" ] && cp -a "$hypr/glyph.lua" "$hypr/glyph.lua.bak-$(date +%F_%H-%M-%S)"
        cat "${add[@]}" > "$hypr/glyph.lua"
        printf '\n-- >>> Glyph >>>\ndofile("%s")\n-- <<< Glyph <<<\n' "$hypr/glyph.lua" >> "$hl"
        echo "created $hypr/glyph.lua and loaded it from $hl (backup next to it)"
      fi ;;
    *) echo "skipped: add the contents of $snip to $hl yourself" ;;
  esac
fi
echo "If another bar, notification daemon (mako, dunst, swaync) or hypridle is running, turn it off: the shell does that itself."

# ---------- 6. start the shell right away ----------
say "== Start"
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
  if pgrep -f 'quickshell/qs-run' >/dev/null 2>&1; then
    pkill -x qs 2>/dev/null || true          # the supervisor brings it back up with the new files
    echo "restarted"
  else
    pkill -x qs 2>/dev/null || true          # another Quickshell config: Glyph replaces it
    setsid -f "$dst/qs-run" >/dev/null 2>&1 </dev/null
    echo "started"
  fi
else
  echo "not inside Hyprland now: the shell starts by itself when you log in"
fi

say "== Done"
cat <<EOF
Settings:   Super+R → "glyph settings", or the file $dst/settings.json
Logs:       ${XDG_CACHE_HOME:-$HOME/.cache}/glyph/qs.log
Update:     Super+R → "update", or run this installer again
EOF
fc-list : family | grep -qi 'Pixelated Times New Roman' \
  || echo "Heading font \"Pixelated Times New Roman\" not found: a regular serif is used. It is not bundled; install it yourself for the look in the screenshots."
