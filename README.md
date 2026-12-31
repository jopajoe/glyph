# Glyph

ASCII-style desktop shell for Hyprland, built on Quickshell: bar, launcher, dictionary,
window overview, notifications, screenshots, screen-share picker and a settings window.

![Bar and launcher, dark theme](docs/launcher-dark.webp)

| | |
|:-:|:-:|
| ![Dictionary](docs/dictionary.webp)<br>Dictionary and translator | ![Weather](docs/weather.webp)<br>Weather |
| ![Notification centre](docs/notifications.webp)<br>Notification centre | ![Text from the screen](docs/text.webp)<br>Text from the screen |
| ![Light theme](docs/launcher-light.webp)<br>Light theme | ![Settings](docs/settings.webp)<br>Settings |

The pictures show the real windows with made-up data.

**Install (Arch), one command inside Hyprland:**

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/jopajoe/glyph/main/install.sh)
```

Run it without sudo. It downloads the shell, installs missing packages, adds the shell's keybinds to Hyprland
(it shows them and asks first) and starts the shell right away. Details: [Install](#install).

## Requirements

- **Hyprland 0.57+ with a Lua config** (`~/.config/hypr/hyprland.lua`). The shell controls windows through
  `hyprctl eval` with Lua commands; with an old `hyprland.conf` some features will not work.
- **Quickshell 0.3+** (`pacman -S quickshell`).
- Arch Linux or a derivative. Other distributions work too, but you install the packages yourself,
  and package search in the launcher (pacman/AUR) will not work.

### All dependencies in one command (Arch)

```sh
sudo pacman -S --needed git quickshell hyprland xdg-desktop-portal-hyprland pipewire wireplumber libpulse networkmanager jq wl-clipboard libnotify python psmisc ttf-jetbrains-mono-nerd grim imagemagick wf-recorder tesseract tesseract-data-eng cava wtype cliphist bluez bluez-utils papirus-icon-theme python-pillow ffmpeg matugen
```

Everything is in the official repositories, no AUR needed. You can skip this: the installer checks the packages and offers to install missing ones.
The shell checks the same list (`common/deps.sh`) on start: if something is missing, the launcher shows a red line at the top,
what stops working without it, and Enter copies the `pacman` command.

What each is for:

| Required | For |
|---|---|
| quickshell, hyprland, xdg-desktop-portal-hyprland | the shell itself, screen sharing |
| pipewire, wireplumber, libpulse | sound, microphone, privacy indicators |
| networkmanager | network in the bar |
| git | download and updates |
| jq, wl-clipboard, libnotify, python, psmisc | scripts, clipboard, notifications |
| ttf-jetbrains-mono-nerd | icons (the UI font Terminus TTF ships with the shell in `fonts/`) |

| Optional | Without it you lose |
|---|---|
| grim, imagemagick, wf-recorder | screenshots and screen recording (Print) |
| tesseract, tesseract-data-eng | text from the screen (Print, then T); for other languages add their packages, for example `tesseract-data-deu` |
| cava | audio visualizer in the bar |
| wtype, cliphist | typing symbols and clipboard history in the launcher |
| bluez, bluez-utils | bluetooth in the bar |
| papirus-icon-theme (or any full theme: breeze, Adwaita) | icons in the tray, launcher and notifications; without a theme, font glyphs are shown |
| python-pillow, ffmpeg | bar / window tint from the wallpaper (ffmpeg: video wallpapers) |
| matugen | kitty, GTK and Qt/KDE apps in the wallpaper's colours |
| cbonsai (AUR), cowsay + fortune-mod | the launcher toy: a bonsai that keeps growing from the day it was planted, or a cow with a fortune (Apps → launcher → toy; off by default, colours natural / mono / matugen) |

**Heading font** "Pixelated Times New Roman" is not bundled: it has its own license.
Without it, headings use a regular serif. For the look in the screenshots, install it yourself into `~/.local/share/fonts`.
The Terminus (TTF) font is in `fonts/terminus-ttf` under the SIL Open Font License 1.1 (`OFL.txt`); the installer sets it up.

## Install

One command, inside Hyprland (run it **without sudo**: the script asks for the password itself when it installs packages):

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/jopajoe/glyph/main/install.sh)
```

Or from a clone: `git clone https://github.com/jopajoe/glyph ~/.config/quickshell && bash ~/.config/quickshell/install.sh`.
Add `-y` to answer "yes" to every question.

The script:
1. downloads the shell into `~/.config/quickshell` (an existing Glyph is updated; any other config there is kept as `.bak-<date>`);
2. checks dependencies and, if you agree, installs the missing ones with `pacman`;
3. installs the Terminus (TTF) font and the "Glyph settings" launcher entry;
4. sets up the screen-share window picker (`~/.config/hypr/xdph.conf`);
5. shows what it adds to Hyprland ([hypr/glyph.lua](hypr/glyph.lua): autostart, Super+R/A/D/X/W and Print, blur and animation rules),
   warns about keys already taken in your config, and lets you choose: paste it into `hyprland.lua`,
   put it in its own `~/.config/hypr/glyph.lua` loaded with one `dofile` line, or skip. `hyprland.lua` is backed up first;
6. starts the shell right away.

Volume keys are not added: Hyprland's default config already has them (`wpctl`), the shell only draws the OSD.
If a key is taken, change it in the Glyph part of your config.

### Uninstall

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/jopajoe/glyph/main/uninstall.sh)
```

Stops the shell, removes the Glyph block from `hyprland.lua` (backed up first), the screen-share picker line,
the font copy, the launcher entry, saved state and logs. It asks before deleting the old AI chat SDK (if an earlier version installed it) and `~/.config/quickshell`,
offers to keep a copy of `settings.json` and `secrets/`, and to bring back a config the installer moved aside.
Packages stay installed.

## Keys

| | |
|---|---|
| Super+R | launcher (apps, files, calculator, symbols, timers, `?` search) |
| Super+D | dictionary / translator |
| Super+A | all windows in a grid |
| Super+W | tiling dwindle ↔ scrolling |
| Super+X | hide / show the bar |
| Print | screenshot, screen recording, text from the screen |

After Print: click a window or drag an area to save it; `E` draws on it, `R` records it. `T` switches to text: the window or area
is read (tesseract, on your computer) and the text is copied; with Shift it also opens in the translator.

Type `/` in the launcher for the list of prefixes.
The "Keybinds" app (Super+R → keybinds) lists all your Hyprland keybinds and what each one does, with a filter
and scrolling. The list comes from `hyprctl binds`, so a new bind shows up right away; the meaning is worked out from
the action in your config (`hyprland.lua` or `hyprland.conf`): a bind's own description (`bindd`,
`description = "…"`) wins, then a built-in rule for the action, then the comment at the end of the line.
If a shell keybind is missing (launcher, windows, dictionary, screenshot), the launcher says so in red;
Enter copies the lines to add to your Hyprland config.

## Settings

- Window: Super+R → "glyph settings", or the Arch button menu in the bar.
- File: `~/.config/quickshell/settings.json` is created automatically; you can edit it by hand, changes apply at once.
- The terminal for launcher commands comes from `TERMINAL`, otherwise the first one found
  (kitty, foot, alacritty, wezterm, ghostty, konsole…).
- Weather finds your city by IP (several services) or uses the city set in Settings → Weather; the forecast comes from open-meteo.com.
- GPU in the bar: NVIDIA (nvidia-smi) and AMD. On Intel there is no GPU button.
- Tint from the wallpaper (Look → tint → wallpaper): the wallpaper is found by itself (awww/swww, hyprpaper, swaybg,
  mpvpaper, waypaper, wpaperd, waywallen / Wallpaper Engine, video too), or set a file by hand.
  Live wallpapers (scenes, video, gif) can look different from their preview: when an empty workspace shows the
  wallpaper, Glyph reads the colours from the screen itself. Almost grey wallpapers get a monochrome matugen scheme.
- Text colour (Look → text → tint): off by default. wallpaper = the wallpaper's own hue, contrast = a hue that stands
  out from the bar (another wallpaper colour, or the opposite one), or a fixed / custom hue; strength is below it.
  Works in the dark and the light theme, for the bar and all windows. Warnings stay red. The screen share picker is not affected.
- Theme (button in the bar: click cycles, right click opens the menu): auto by schedule, light, dark, or by wallpaper —
  a bright wallpaper gives the light theme, a dark one the dark theme (light above 55% brightness, dark below 45%).
- matugen (Look → windows → matugen): paints kitty, GTK and Qt/KDE apps in the wallpaper's colours, light/dark like the bar.
  If you have no `~/.config/matugen/config.toml`, Glyph puts its own (templates from matugen-themes) and saves your
  kitty theme, Kvantum theme, KDE colour scheme and GTK colour scheme; turning it off brings them back.
  Your own matugen config is never touched: Glyph only gives it the wallpaper colour.
  Under it: terminal (kitty), GTK apps, Qt / KDE apps — switch any of them off and it goes back to what it was.
  It does not depend on the bar/window tint: on means the chosen apps follow the wallpaper.
  Palette: content (closest to the wallpaper, default), vibrant, expressive, fruit-salad, rainbow, fidelity or tonal-spot (calm).
  The terminal's colours come from the wallpaper itself: each ANSI colour takes the wallpaper colour of the nearest hue.
  What gets painted depends on your setup:
  - kitty: always (`kitten themes`, open windows update at once).
  - GTK4 / libadwaita apps: yes. GTK3 apps: partly; fully only with the adw-gtk3 theme.
  - Qt / KDE apps (Dolphin…): only with `QT_QPA_PLATFORMTHEME=kde`, the Kvantum style and `plasma-apply-colorscheme`
    (plasma-workspace). With qt6ct they keep their colours. Qt apps read Kvantum at start: restart them to see it.
    Qt windows stay solid; menu corners follow Hyprland `decoration:rounding`; "keep own colours" needs Kvantum too.
  - The wallpaper must be found (list above); if your daemon is not there, set the wallpaper file by hand.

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
