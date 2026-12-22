#!/usr/bin/env bash
# Glyph — uninstaller. Undoes what install.sh did.
# One command:
#   bash <(curl -fsSL https://raw.githubusercontent.com/jopajoe/glyph/main/uninstall.sh)
# or:  bash ~/.config/quickshell/uninstall.sh
# Asks before every step; -y answers "yes" to every question. Packages are left installed.
set -euo pipefail

yes_all=0
for a in "$@"; do case $a in -y|--yes) yes_all=1 ;; esac; done

if [ "$(id -u)" -eq 0 ]; then
  echo "Do not run with sudo: the shell lives in your home folder."; exit 1
fi

cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
cache="${XDG_CACHE_HOME:-$HOME/.cache}"
dst="$cfg/quickshell"
hypr="$cfg/hypr"
stamp=$(date +%F_%H-%M-%S)

say()  { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m! %s\033[0m\n' "$*"; }
readin() { if [ -r /dev/tty ]; then read -r -p "$1" REPLY </dev/tty || REPLY=""; else read -r -p "$1" REPLY || REPLY=""; fi; }
ask()  { if ((yes_all)); then echo "$1 [y/N] y"; return 0; fi; readin "$1 [y/N] "; [[ $REPLY == [yY]* ]]; }

# the folder must really be Glyph: never delete someone else's Quickshell config
is_glyph=0
if [ -e "$dst/shell.qml" ] && { [ -e "$dst/qs-run" ] && [ -e "$dst/common/Theme.qml" ]; }; then is_glyph=1; fi

say "== Glyph uninstall"
echo "This removes the shell, its Hyprland keybinds, its files and saved state. Packages stay installed."
ask "Continue?" || { echo "cancelled"; exit 0; }

# ---------- 1. stop the shell ----------
say "== Stop"
pkill -f 'quickshell/qs-run' 2>/dev/null && echo "supervisor stopped" || true
pkill -x qs 2>/dev/null && echo "shell stopped" || echo "not running"

# ---------- 2. Hyprland ----------
say "== Hyprland"
hl="$hypr/hyprland.lua"
if [ -e "$hl" ] && grep -q '^-- >>> Glyph >>>' "$hl"; then
  cp -a "$hl" "$hl.bak-$stamp"
  sed -i '/^-- >>> Glyph >>>/,/^-- <<< Glyph <<</d' "$hl"
  echo "removed the Glyph block from $hl (backup: $hl.bak-$stamp)"
else
  echo "no Glyph block in $hl"
fi
if [ -e "$hypr/glyph.lua" ]; then
  rm -f "$hypr/glyph.lua"; echo "removed $hypr/glyph.lua"
fi
if [ -e "$hl" ] && grep -nE 'quickshell/qs-run|qs:(launcher|ai|windows|screenshot)|hypr/glyph\.lua' "$hl"; then
  warn "these lines in $hl still point at the shell (added by hand?): remove them yourself"
fi
xdph="$hypr/xdph.conf"
if [ -e "$xdph" ] && grep -q 'quickshell/sharepicker/pick.sh' "$xdph"; then
  sed -i '\#custom_picker_binary *= *.*quickshell/sharepicker/pick\.sh#d' "$xdph"
  # only the empty block the installer made is left: remove the file
  if [ -z "$(tr -d ' \t\n' < "$xdph" | sed 's/^screencopy{}$//')" ]; then rm -f "$xdph"; echo "removed $xdph"
  else echo "removed the screen-share picker from $xdph"; fi
  systemctl --user try-restart xdg-desktop-portal-hyprland.service 2>/dev/null || true
fi

# ---------- 3. app themes: matugen set up by Glyph -> back to what was before ----------
if [ -x "$dst/matugen/glyph-matugen.sh" ] && [ "$(sh "$dst/matugen/glyph-matugen.sh" status)" = glyph ]; then
  sh "$dst/matugen/glyph-matugen.sh" off >/dev/null && echo "app themes (kitty, GTK, Qt) restored to what they were before matugen"
fi
rm -rf "$state/glyph/matugen-backup"; rmdir "$state/glyph" 2>/dev/null || true

# ---------- 4. small files the installer and the shell put around ----------
say "== Files"
rm -f "$data/applications/glyph-settings.desktop"
if [ -d "$data/fonts/glyph" ]; then
  rm -rf "$data/fonts/glyph"; fc-cache -f >/dev/null 2>&1 || true; echo "removed the Terminus (TTF) font copy"
fi
rm -rf "$cache/glyph"
shopt -s nullglob
st=("$state"/qs-{dict,launcher,lyrics,screentime,sleep,theme,weather}* "$state"/glyph-*)
shopt -u nullglob
if ((${#st[@]})); then rm -rf "${st[@]}"; echo "removed saved state (${#st[@]} files: history, theme, screen time...)"; fi
if [ -d "$data/glyph" ] && ask "Remove the AI chat Python SDK ($data/glyph)?"; then rm -rf "$data/glyph"; echo "removed"; fi

# ---------- 5. the shell itself ----------
say "== Shell folder"
if ((is_glyph)); then
  if [ -e "$dst/settings.json" ] || [ -d "$dst/secrets" ]; then
    if ask "Keep a copy of your settings and AI keys in $HOME/glyph-settings-$stamp?"; then
      mkdir -p "$HOME/glyph-settings-$stamp"
      ( cd "$dst" && for f in settings.json secrets sharepicker/settings.json; do [ -e "$f" ] && cp -a --parents "$f" "$HOME/glyph-settings-$stamp/"; done ) || true
      echo "saved to $HOME/glyph-settings-$stamp"
    fi
  fi
  if ask "Delete $dst?"; then
    rm -rf "$dst"; echo "deleted"
    # the installer moved an older config aside: offer it back
    prev=$(ls -d "$dst".bak-* 2>/dev/null | sort | tail -n1 || true)
    if [ -n "$prev" ] && ask "Restore your previous config $prev?"; then mv "$prev" "$dst"; echo "restored"; fi
  else
    echo "kept"
  fi
else
  echo "$dst is not Glyph (or already gone): left alone"
fi

say "== Done"
echo "Log out and back in (or restart Hyprland) so the keybinds go away."
echo "Packages (quickshell, cava, grim...) are still installed: remove them with pacman if nothing else uses them."
