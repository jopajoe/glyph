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
# что красить (Look -> matugen): GLYPH_MATUGEN="kitty gtk qt"; выключенное возвращается как было до matugen
has() { case " ${GLYPH_MATUGEN-kitty gtk qt} " in *" $1 "*) return 0 ;; esac; return 1; }
restore_kitty() {
    if [ -f "$B/kitty-current-theme.conf" ]; then
        cmp -s "$B/kitty-current-theme.conf" "$conf/kitty/current-theme.conf" || { cp "$B/kitty-current-theme.conf" "$conf/kitty/current-theme.conf"; pkill -USR1 -x kitty; }
    elif [ -f "$B/kitty-no-theme" ] && [ -f "$conf/kitty/current-theme.conf" ]; then   # своей темы не было — снять и include
        rm -f "$conf/kitty/current-theme.conf"
        [ -f "$conf/kitty/kitty.conf" ] && sed -i '/^# BEGIN_KITTY_THEME/,/^# END_KITTY_THEME/d' "$conf/kitty/kitty.conf"
        pkill -USR1 -x kitty
    fi
}
restore_gtk() {
    for v in gtk-3.0 gtk-4.0; do
        f="$conf/$v/gtk.css"
        if [ -f "$f" ] && grep -q "$MARK" "$f"; then
            grep -v "$MARK" "$f" > "$f.tmp"; mv "$f.tmp" "$f"
            [ -s "$f" ] || [ -f "$B/$v-had-css" ] || rm -f "$f"
        fi
        rm -f "$conf/$v/colors.css"
    done
    g=$(cat "$B/gtk-color-scheme" 2>/dev/null)
    if [ -n "$g" ] && command -v gsettings >/dev/null; then
        [ "$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | tr -d "'")" = "$g" ] || gsettings set org.gnome.desktop.interface color-scheme "$g"
    fi
}
restore_qt() {
    [ -f "$B/kvantum.kvconfig" ] && { cmp -s "$B/kvantum.kvconfig" "$conf/Kvantum/kvantum.kvconfig" || cp "$B/kvantum.kvconfig" "$conf/Kvantum/kvantum.kvconfig"; }
    s=$(cat "$B/kde-scheme" 2>/dev/null)
    cur=$(sed -n 's/^ColorScheme=//p' "$conf/kdeglobals" 2>/dev/null | head -n1)
    [ -n "$s" ] && [ "$s" != "$cur" ] && command -v plasma-apply-colorscheme >/dev/null && plasma-apply-colorscheme "$s" >/dev/null 2>&1
    return 0
}

case "$1" in
status)
    if [ ! -f "$M/config.toml" ]; then echo none; elif ours; then echo glyph; else echo own; fi ;;
on)
    if [ -f "$M/config.toml" ] && ! ours; then echo own; exit 0; fi
    # бэкап — один раз, до первой перекраски: повторное включение не затирает «как было»
    if [ ! -d "$B" ]; then
        mkdir -p "$B"
        [ -f "$conf/kitty/current-theme.conf" ] && cp "$conf/kitty/current-theme.conf" "$B/kitty-current-theme.conf"
        [ -f "$conf/kitty/current-theme.conf" ] || : > "$B/kitty-no-theme"   # своей темы не было: при off убрать и её, и include
        [ -f "$conf/Kvantum/kvantum.kvconfig" ] && cp "$conf/Kvantum/kvantum.kvconfig" "$B/kvantum.kvconfig"
        sed -n 's/^ColorScheme=//p' "$conf/kdeglobals" 2>/dev/null | head -n1 > "$B/kde-scheme"
        command -v gsettings >/dev/null && gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | tr -d "'" > "$B/gtk-color-scheme"
        for v in gtk-3.0 gtk-4.0; do [ -f "$conf/$v/gtk.css" ] && echo keep > "$B/$v-had-css"; done
    fi
    mkdir -p "$M" "$B"
    printf '%s\n' "${GLYPH_PALETTE:-}" > "$B/palette"   # все цвета обоев — kittyfix строит из них палитру терминала
    T="$here/templates"
    {
        printf '# %s: made by Glyph (Look -> windows -> matugen). Turning it off there brings back what was before.\n' "$MARK"
        printf '# Glyph runs: matugen color hex <wallpaper colour> -m light|dark\n[config]\n'
        # цвета терминала — с самих обоев (GLYPH_PALETTE от шелла), по оттенкам
        command -v python3 >/dev/null && python3 -I "$here/palette.py" "${GLYPH_PALETTE:-}"
        has kitty && cat <<EOF

[templates.kitty]
input_path = '$T/kitty-colors.conf'
output_path = '$conf/kitty/themes/Matugen.conf'
post_hook = 'python3 -I $here/kittyfix.py $conf/kitty/themes/Matugen.conf $B/palette; command -v kitten >/dev/null && kitten themes Matugen; pkill -USR1 -x kitty; true'
EOF
        has gtk && cat <<EOF

[templates.gtk3]
input_path = '$T/gtk-colors.css'
output_path = '$conf/gtk-3.0/colors.css'

[templates.gtk4]
input_path = '$T/gtk-colors.css'
output_path = '$conf/gtk-4.0/colors.css'
post_hook = '$here/glyph-matugen.sh gtk {{mode}}'
EOF
        has qt && cat <<EOF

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
        true
    } > "$M/config.toml.tmp"
    cmp -s "$M/config.toml.tmp" "$M/config.toml" && rm -f "$M/config.toml.tmp" || mv "$M/config.toml.tmp" "$M/config.toml"
    # GTK: одна строка с пометкой в gtk.css
    has gtk && for v in gtk-3.0 gtk-4.0; do
        f="$conf/$v/gtk.css"; mkdir -p "$conf/$v"
        grep -q "$MARK" "$f" 2>/dev/null || { { echo "@import 'colors.css'; /* $MARK */"; cat "$f" 2>/dev/null || true; } > "$f.tmp" && mv "$f.tmp" "$f"; }
    done
    # Kvantum: тема matugen
    if has qt && { [ -d "$conf/Kvantum" ] || [ "${QT_STYLE_OVERRIDE:-}" = kvantum ]; }; then
        mkdir -p "$conf/Kvantum"
        [ -f "$conf/Kvantum/kvantum.kvconfig" ] && grep -q "^theme=matugen" "$conf/Kvantum/kvantum.kvconfig" \
            || printf '[General]\ntheme=matugen\n' > "$conf/Kvantum/kvantum.kvconfig"
    fi
    # выключенное в настройках — как было до matugen
    has kitty || restore_kitty
    has gtk || restore_gtk
    has qt || restore_qt
    echo glyph ;;
opacity)   # opacity 0..1 [скругление px] — Qt-окна, меню и подсказки сплошные (прозрачность сквозь обои выглядела грязно;
           # первый аргумент оставлен ради совместимости), углы меню и подсказок — по decoration:rounding Hyprland (0 — квадратные)
    has qt || exit 0
    f="$conf/Kvantum/matugen/matugen.kvconfig"
    [ -f "$f" ] || exit 0
    python3 - "$f" "${2:-1}" "${3:-0}" <<'PY'
import re, sys
f, a, rd = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
red = 0   # без прозрачности
s = open(f).read()
def gen(k, v):   # ключ в [%General]
    global s
    s = re.sub(r"(?m)^" + re.escape(k) + r"=.*$", f"{k}={v}", s) if re.search(r"(?m)^" + re.escape(k) + "=", s) else s.replace("[%General]\n", f"[%General]\n{k}={v}\n", 1)
gen("composite", "true")                 # скруглённые углы меню рисуются только с ним
gen("translucent_windows", "false")
gen("reduce_window_opacity", red)
gen("reduce_menu_opacity", red)
# чередующиеся строки списков (Dolphin) сплошные — та же прозрачность, что у окна: #AARRGGBB
def alpha(k):
    global s
    m = re.search(r"(?m)^" + re.escape(k) + r"=#(?:[0-9a-fA-F]{2})?([0-9a-fA-F]{6})\s*$", s)
    if m: s = s[:m.start()] + f"{k}=#{round(255 * (1 - red / 100)):02x}{m.group(1)}" + s[m.end():]
for k in ("alt.base.color", "inactive.alt.base.color"): alpha(k)
# углы меню/подсказок — картинки, растянутые на ширину рамки: рамка ~ радиус (+ тень)
sh_m = 0 if rd <= 0 else 4
fr_m = 2 if rd <= 0 else int(max(4, min(20, rd + sh_m)))
fr_t = 2 if rd <= 0 else int(max(3, min(16, rd)))
gen("menu_shadow_depth", sh_m)
gen("tooltip_shadow_depth", 0 if rd <= 0 else 2)
def sect(name, kv):
    global s
    m = re.search(r"(?ms)^\[" + re.escape(name) + r"\]\n(.*?)(?=^\[|\Z)", s)
    if not m: return
    body = m.group(1)
    for k, v in kv.items():
        if re.search(r"(?m)^" + re.escape(k) + "=", body): body = re.sub(r"(?m)^" + re.escape(k) + r"=.*$", f"{k}={v}", body)
        else: body = f"{k}={v}\n" + body
    s = s[:m.start(1)] + body + s[m.end(1):]
sect("Menu", {"frame.top": fr_m, "frame.bottom": fr_m, "frame.left": fr_m, "frame.right": fr_m})
sect("ToolTip", {"frame.top": fr_t, "frame.bottom": fr_t, "frame.left": fr_t, "frame.right": fr_t, "frame.expansion": 0 if rd <= 0 else fr_t})
open(f, "w").write(s)
PY
    ;;
skip)  # skip dark|light "app1 app2": этим программам — не цвета обоев, а своя тема Kvantum (тёмная — твоя прежняя, светлая — KvAdapta)
    ours && has qt || exit 0
    [ -f "$conf/Kvantum/kvantum.kvconfig" ] || exit 0
    mode=${2:-dark}; apps=$(printf '%s' "$3" | tr ', ' '\n\n' | grep -v '^$' | paste -sd, -)
    own=$(sed -n 's/^theme=//p' "$B/kvantum.kvconfig" 2>/dev/null | head -n1)
    # прежняя тема светлая или тёмная — по цвету окна в её kvconfig
    kvc=""; for d in "$conf/Kvantum/$own" "/usr/share/Kvantum/$own"; do [ -f "$d/$own.kvconfig" ] && { kvc="$d/$own.kvconfig"; break; }; done
    wc=$(sed -n 's/^window.color=#\?\([0-9a-fA-F]\{6\}\).*/\1/p' "$kvc" 2>/dev/null | head -n1)
    ownDark=1
    if [ -n "$wc" ]; then
        l=$(( (0x${wc%????} * 2126 + 0x$(printf '%s' "$wc" | cut -c3-4) * 7152 + 0x${wc#????} * 722) / 10000 ))
        [ "$l" -gt 128 ] && ownDark=0
    fi
    if [ "$mode" = light ]; then t=$([ "$ownDark" = 0 ] && [ -n "$own" ] && echo "$own" || echo KvAdapta)
    else t=$([ "$ownDark" = 1 ] && [ -n "$own" ] && echo "$own" || echo KvAdaptaDark); fi
    f="$conf/Kvantum/kvantum.kvconfig"
    { printf '[General]\ntheme=matugen\n'; [ -n "$apps" ] && printf '\n[Applications]\n%s=%s\n' "$t" "$apps"; } > "$f.tmp"
    cmp -s "$f.tmp" "$f" && rm -f "$f.tmp" || mv "$f.tmp" "$f"
    ;;
plain)  # plain dark|light: тинт не по обоям — цветов обоев нигде нет, только светлая/тёмная.
        # Прежние темы (из бэкапа) — если подходят по светлоте; если нет — Breeze + KvGnome. kitty — своя тема.
        # matugen включается обратно тем же on + matugen color: всё снова получает цвета обоев
    ours || exit 0
    mode=${2:-dark}
    # светлая ли схема/тема: по цвету фона окна (#rrggbb или r,g,b)
    isLight() { v=$(printf '%s' "$1" | tr -d ' #'); case "$v" in
        *,*) r=${v%%,*}; v=${v#*,}; g=${v%%,*}; b=${v#*,}; b=${b%%,*} ;;
        ??????*) r=$((0x$(printf %s "$v" | cut -c1-2))); g=$((0x$(printf %s "$v" | cut -c3-4))); b=$((0x$(printf %s "$v" | cut -c5-6))) ;;
        *) return 2 ;; esac
        [ $(( (r * 2126 + g * 7152 + b * 722) / 10000 )) -gt 128 ]; }
    want() { if [ "$mode" = light ]; then isLight "$1"; else ! isLight "$1"; fi; }
    # своя схема KDE и своя тема Kvantum той же светлоты — если есть
    own=$(cat "$B/kde-scheme" 2>/dev/null); s=""
    if [ -n "$own" ] && [ "$own" != Matugen ]; then
        for d in "${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes" /usr/share/color-schemes; do
            f="$d/$own.colors"; [ -f "$f" ] || continue
            bg=$(sed -n '/^\[Colors:Window\]/,/^\[/s/^BackgroundNormal=//p' "$f" | head -n1)
            want "$bg" && s=$own; break
        done
    fi
    hasKv=""; [ -f "$conf/Kvantum/kvantum.kvconfig" ] && hasKv=1
    ownK=$(sed -n 's/^theme=//p' "$B/kvantum.kvconfig" 2>/dev/null | head -n1); t=""
    for d in "$conf/Kvantum/$ownK" "/usr/share/Kvantum/$ownK"; do
        [ -n "$ownK" ] && [ -f "$d/$ownK.kvconfig" ] || continue
        wc=$(sed -n 's/^window.color=//p' "$d/$ownK.kvconfig" | head -n1)
        want "$wc" && t=$ownK; break
    done
    [ -n "$s" ] || s=$([ "$mode" = light ] && echo BreezeLight || echo BreezeDark)
    # своей темы нужной светлоты нет — обычная нейтральная (Adwaita-подобная), а не цветастая KvAdapta
    if [ -z "$t" ]; then
        t=$([ "$mode" = light ] && echo KvGnome || echo KvGnomeDark)
        [ -d "/usr/share/Kvantum/$t" ] || [ -d "$conf/Kvantum/$t" ] || t=$([ "$mode" = light ] && echo KvAdapta || echo KvAdaptaDark)
    fi
    # kitty — как было до matugen (своих светлой/тёмной у него нет)
    restore_kitty
    # GTK: без своих цветов (colors.css пустой), светлая/тёмная — color-scheme; выключен — как было
    if has gtk; then
        for v in gtk-3.0 gtk-4.0; do [ -f "$conf/$v/colors.css" ] && : > "$conf/$v/colors.css"; done
        "$0" gtk "$mode"
    else restore_gtk; fi
    # Qt/KDE: выключен — как было
    if ! has qt; then restore_qt; echo "plain $mode"; exit 0; fi
    cur=$(sed -n 's/^ColorScheme=//p' "$conf/kdeglobals" 2>/dev/null | head -n1)
    if [ "$cur" != "$s" ]; then command -v plasma-apply-colorscheme >/dev/null && plasma-apply-colorscheme "$s" >/dev/null 2>&1; fi
    if [ -n "$hasKv" ]; then
        f="$conf/Kvantum/kvantum.kvconfig"
        printf '[General]\ntheme=%s\n' "$t" > "$f.tmp"
        cmp -s "$f.tmp" "$f" && rm -f "$f.tmp" || mv "$f.tmp" "$f"
    fi
    echo "plain $mode $s $t" ;;
off)
    ours || { echo "not ours: nothing to undo"; exit 0; }
    if [ -d "$B" ]; then
        [ -f "$B/kitty-current-theme.conf" ] && cp "$B/kitty-current-theme.conf" "$conf/kitty/current-theme.conf" && pkill -USR1 -x kitty
        if [ -f "$B/kitty-no-theme" ]; then   # тему kitty поставил только matugen — снять её целиком
            rm -f "$conf/kitty/current-theme.conf"
            [ -f "$conf/kitty/kitty.conf" ] && sed -i '/^# BEGIN_KITTY_THEME/,/^# END_KITTY_THEME/d' "$conf/kitty/kitty.conf"
            pkill -USR1 -x kitty
        fi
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
*) echo "usage: glyph-matugen.sh on|off|status|plain dark|light" >&2; exit 2 ;;
esac
