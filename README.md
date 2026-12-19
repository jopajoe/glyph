# Glyph

ASCII-style desktop shell for Hyprland, built on Quickshell: bar, launcher, dictionary, AI chat,
window overview, notifications, screenshots, screen-share picker and a settings window.

**Quick start (Arch):**

```sh
git clone https://github.com/jopajoe/glyph ~/.config/quickshell && bash ~/.config/quickshell/install.sh
```

Run it without sudo, then add one line to `~/.config/hypr/hyprland.lua` (the installer prints it) and log in again.

## Requirements

- **Hyprland 0.57+ with a Lua config** (`~/.config/hypr/hyprland.lua`). The shell controls windows through
  `hyprctl eval` with Lua commands; with an old `hyprland.conf` some features will not work.
- **Quickshell 0.3+** (`pacman -S quickshell`).
- Arch Linux or a derivative. Other distributions work too, but you install the packages yourself,
  and package search in the launcher (pacman/AUR) will not work.

### All dependencies in one command (Arch)

```sh
sudo pacman -S --needed quickshell hyprland xdg-desktop-portal-hyprland pipewire wireplumber libpulse networkmanager jq wl-clipboard libnotify python psmisc ttf-jetbrains-mono-nerd grim imagemagick wf-recorder cava wtype cliphist bluez bluez-utils papirus-icon-theme
```

Everything is in the official repositories, no AUR needed. `install.sh` also checks the packages and offers to install missing ones.

What each is for:

| Required | For |
|---|---|
| quickshell, hyprland, xdg-desktop-portal-hyprland | the shell itself, screen sharing |
| pipewire, wireplumber, libpulse | sound, microphone, privacy indicators |
| networkmanager | network in the bar |
| jq, wl-clipboard, libnotify, python, psmisc | scripts, clipboard, notifications |
| ttf-jetbrains-mono-nerd | icons (the UI font Terminus TTF ships with the shell in `fonts/`) |

| Optional | Without it you lose |
|---|---|
| grim, imagemagick, wf-recorder | screenshots and screen recording (Print) |
| cava | audio visualizer in the bar |
| wtype, cliphist | typing symbols and clipboard history in the launcher |
| bluez, bluez-utils | bluetooth in the bar |
| papirus-icon-theme (or any full theme: breeze, Adwaita) | icons in the tray, launcher and notifications; without a theme, font glyphs are shown |

**Heading font** "Pixelated Times New Roman" is not bundled: it has its own license.
Without it, headings use a regular serif. For the look in the screenshots, install it yourself into `~/.local/share/fonts`.
The Terminus (TTF) font is in `fonts/terminus-ttf` under the SIL Open Font License 1.1 (`OFL.txt`); the installer sets it up.

## Install

```sh
git clone https://github.com/jopajoe/glyph ~/.config/quickshell
bash ~/.config/quickshell/install.sh
```

Run it **without sudo**: the script asks for the password itself when it installs packages.

The script:
1. checks dependencies and, if you agree, installs the missing ones with `pacman`;
2. if you cloned somewhere else, moves the shell to `~/.config/quickshell` and keeps an old config next to it as `.bak-<date>`;
3. installs the Terminus (TTF) font and the "Glyph settings" launcher entry;
4. sets up the screen-share window picker (`~/.config/hypr/xdph.conf`);
5. optionally installs the Python SDK for the Claude AI chat;
6. prints the line to add to Hyprland.

Then add to the end of `~/.config/hypr/hyprland.lua`:

```lua
dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/glyph.lua")
```

It holds autostart, keybinds and blur rules ([hypr/glyph.lua](hypr/glyph.lua)). If a key is already taken,
change it in that file. Log in again, or start right away: `setsid -f ~/.config/quickshell/qs-run`.

**Turn off what the shell replaces:** another bar (waybar etc.), a notification daemon (mako, dunst, swaync)
and hypridle. The bar has its own sleep mode: by default the screen never turns off by itself and the PC suspends after 15 minutes idle; change it in the Arch button menu.

## Keys

| | |
|---|---|
| Super+R | launcher (apps, files, calculator, symbols, timers, `?` search, `ai` question) |
| Super+D | dictionary / translator |
| Super+I | AI chat (Claude with an API key, or a local model: Ollama, OpenAI-compatible server) |
| Super+A | all windows in a grid |
| Super+W | tiling dwindle ↔ scrolling |
| Super+X | hide / show the bar |
| Print | screenshot, screen recording |
| Super+Alt+D | turn the screen back on |

Type `/` in the launcher for the list of prefixes.

## Settings

- Window: Super+R → "glyph settings", or the Arch button menu in the bar.
- File: `~/.config/quickshell/settings.json` is created automatically; you can edit it by hand, changes apply at once.
- The AI key is entered in the AI window and stored only in `~/.config/quickshell/secrets/ai.json` (mode 600).
- The terminal for launcher commands comes from `TERMINAL`, otherwise the first one found
  (kitty, foot, alacritty, wezterm, ghostty, konsole…).
- Weather finds your city by IP (several services) or uses the city set in Settings → Weather; the forecast comes from open-meteo.com.
- GPU in the bar: NVIDIA (nvidia-smi) and AMD. On Intel there is no GPU button.

## Updates

The launcher checks GitHub in the background (a minute after start, then every 6 hours). When there is a new
version, it shows "Glyph: update" at the top and "^ update available" in the search row; Enter pulls it and restarts the shell.
Type `update` to check by hand. Your `settings.json` and `secrets/` are not in the repository and are never overwritten.

## Troubleshooting

- Restart: `pkill -x qs`; the `qs-run` supervisor brings the shell back.
- The bar is gone completely: `setsid -f ~/.config/quickshell/qs-run`.
- Logs: `~/.cache/glyph/qs.log`, live log: `qs log`.
- Screen sharing shows no window picker: `systemctl --user restart xdg-desktop-portal-hyprland`
  and check `custom_picker_binary` in `~/.config/hypr/xdph.conf`.

Notes on how it all fits together (in Russian): [NOTES.md](NOTES.md).
