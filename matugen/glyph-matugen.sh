#!/bin/sh
# matugen для Glyph: on — поставить конфиг с готовыми шаблонами (kitty, GTK, Qt/KDE, Kvantum) и сохранить
# то, что было (тема kitty, Kvantum, цветовая схема KDE, color-scheme GTK); off — вернуть всё как было.
# Свой ~/.config/matugen/config.toml (без пометки glyph-matugen) не трогаем: Glyph только даёт matugen цвет обоев.
#   glyph-matugen.sh on|off|status
here=$(cd "$(dirname "$0")" && pwd)
conf=${XDG_CONFIG_HOME:-$HOME/.config}
M="$conf/matugen"
B="${XDG_STATE_HOME:-$HOME/.local/state}/glyph/matugen-backup"
MARK="glyph-matugen"
ours() { [ -f "$M/config.toml" ] && grep -q "$MARK" "$M/config.toml"; }

case "$1" in
status)
    if [ ! -f "$M/config.toml" ]; then echo none; elif ours; then echo glyph; else echo own; fi ;;
on)
    if [ -f "$M/config.toml" ] && ! ours; then echo own; exit 0; fi
    # бэкап — один раз, до первой перекраски: повторное включение не затирает «как было»
    if [ ! -d "$B" ]; then
        mkdir -p "$B"
        [ -f "$conf/kitty/current-theme.conf" ] && cp "$conf/kitty/current-theme.conf" "$B/kitty-current-theme.conf"
        [ -f "$conf/Kvantum/kvantum.kvconfig" ] && cp "$conf/Kvantum/kvantum.kvconfig" "$B/kvantum.kvconfig"
        sed -n 's/^ColorScheme=//p' "$conf/kdeglobals" 2>/dev/null | head -n1 > "$B/kde-scheme"
        command -v gsettings >/dev/null && gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | tr -d "'" > "$B/gtk-color-scheme"
        for v in gtk-3.0 gtk-4.0; do [ -f "$conf/$v/gtk.css" ] && echo keep > "$B/$v-had-css"; done
    fi
    mkdir -p "$M"
    T="$here/templates"
    cat > "$M/config.toml" <<EOF
# $MARK: made by Glyph (Look -> windows -> matugen). Turning it off there brings back what was before.
# Glyph runs: matugen color hex <wallpaper colour> -m light|dark
[config]

[templates.kitty]
input_path = '$T/kitty-colors.conf'
output_path = '$conf/kitty/themes/Matugen.conf'
post_hook = 'command -v kitten >/dev/null && kitten themes Matugen; pkill -USR1 -x kitty; true'

[templates.gtk3]
input_path = '$T/gtk-colors.css'
output_path = '$conf/gtk-3.0/colors.css'

[templates.gtk4]
input_path = '$T/gtk-colors.css'
output_path = '$conf/gtk-4.0/colors.css'
post_hook = '$here/glyph-matugen.sh gtk {{mode}}'

[templates.kde]
input_path = '$T/Matugen.colors'
output_path = '${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes/Matugen.colors'
post_hook = '$here/glyph-matugen.sh kde'

[templates.kvantum_kvconfig]
input_path = '$T/kvantum-colors.kvconfig'
output_path = '$conf/Kvantum/matugen/matugen.kvconfig'

[templates.kvantum_svg]
input_path = '$T/kvantum-colors.svg'
output_path = '$conf/Kvantum/matugen/matugen.svg'
EOF
    # GTK: одна строка с пометкой в gtk.css
    for v in gtk-3.0 gtk-4.0; do
        f="$conf/$v/gtk.css"; mkdir -p "$conf/$v"
        grep -q "$MARK" "$f" 2>/dev/null || { { echo "@import 'colors.css'; /* $MARK */"; cat "$f" 2>/dev/null || true; } > "$f.tmp" && mv "$f.tmp" "$f"; }
    done
    # Kvantum: тема matugen
    if [ -d "$conf/Kvantum" ] || [ "${QT_STYLE_OVERRIDE:-}" = kvantum ]; then
        mkdir -p "$conf/Kvantum"
        printf '[General]\ntheme=matugen\n' > "$conf/Kvantum/kvantum.kvconfig"
    fi
    echo glyph ;;
off)
    ours || { echo "not ours: nothing to undo"; exit 0; }
    if [ -d "$B" ]; then
        [ -f "$B/kitty-current-theme.conf" ] && cp "$B/kitty-current-theme.conf" "$conf/kitty/current-theme.conf" && pkill -USR1 -x kitty
        [ -f "$B/kvantum.kvconfig" ] && cp "$B/kvantum.kvconfig" "$conf/Kvantum/kvantum.kvconfig"
        s=$(cat "$B/kde-scheme" 2>/dev/null)
        [ -n "$s" ] && command -v plasma-apply-colorscheme >/dev/null && plasma-apply-colorscheme "$s" >/dev/null 2>&1
        g=$(cat "$B/gtk-color-scheme" 2>/dev/null)
        [ -n "$g" ] && command -v gsettings >/dev/null && gsettings set org.gnome.desktop.interface color-scheme "$g"
    fi
    for v in gtk-3.0 gtk-4.0; do
        f="$conf/$v/gtk.css"
        if [ -f "$f" ]; then
            grep -v "$MARK" "$f" > "$f.tmp"; mv "$f.tmp" "$f"
            [ -s "$f" ] || [ -f "$B/$v-had-css" ] || rm -f "$f"
        fi
        rm -f "$conf/$v/colors.css"
    done
    rm -rf "$conf/Kvantum/matugen" "$conf/kitty/themes/Matugen.conf" "${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes/Matugen.colors"
    rm -f "$M/config.toml"; rmdir "$M" 2>/dev/null
    rm -rf "$B"
    echo restored ;;
gtk)   # хук matugen: светлая/тёмная GTK — как у бара; переключение туда-обратно заставляет GTK4 перечитать тему
    mode=${2:-dark}
    command -v gsettings >/dev/null || exit 0
    gsettings set org.gnome.desktop.interface color-scheme "prefer-$([ "$mode" = light ] && echo dark || echo light)"
    gsettings set org.gnome.desktop.interface color-scheme "prefer-$mode" ;;
kde)   # хук matugen: ту же схему повторно plasma-apply-colorscheme не применяет — через соседнюю
    command -v plasma-apply-colorscheme >/dev/null || exit 0
    plasma-apply-colorscheme BreezeDark >/dev/null 2>&1
    plasma-apply-colorscheme Matugen >/dev/null 2>&1 ;;
*) echo "usage: glyph-matugen.sh on|off|status" >&2; exit 2 ;;
esac
