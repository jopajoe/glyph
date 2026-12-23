#!/bin/sh
# Обновления Glyph из git.
#   update.sh check  — git fetch и одна строка JSON: {"behind":N,"ahead":N,"dirty":bool,"log":[{"s":"тема","t":unix},...]}
#                      (не git-репозиторий или нет upstream — {"behind":0,"none":true})
#   update.sh apply [--quiet] — git pull --ff-only и перезапуск оболочки (qs-run поднимет её сам);
#                      --quiet: без терминала, начало и ошибки — уведомлениями;
#                      что вошло — в $XDG_STATE_HOME/glyph-updated.json (покажет лаунчер)
dir=$(cd "$(dirname "$0")/.." && pwd)
cd "$dir" || exit 1
none() { echo '{"behind":0,"none":true}'; exit 0; }
case "$1" in
check)
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || none
    git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1 || none
    timeout 30 git fetch --quiet 2>/dev/null
    behind=$(git rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)
    ahead=$(git rev-list --count '@{u}..HEAD' 2>/dev/null || echo 0)
    dirty=false; [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ] && dirty=true
    log=$(git log --format='%ct%x09%s' -n 12 'HEAD..@{u}' 2>/dev/null \
          | jq -R 'split("\t") | {t: (.[0] | tonumber), s: (.[1:] | join("\t"))}' | jq -sc .)
    printf '{"behind":%s,"ahead":%s,"dirty":%s,"log":%s}\n' "$behind" "$ahead" "$dirty" "${log:-[]}"
    ;;
apply)
    quiet=false; [ "$2" = "--quiet" ] && quiet=true
    note() { command -v notify-send >/dev/null && notify-send -a Glyph "$@"; }
    if $quiet; then
        note -t 4000 "Glyph: updating..." "the shell will restart in a moment"
        exec >/dev/null 2>&1
        export GIT_TERMINAL_PROMPT=0   # без терминала git не должен ждать пароль
    fi
    echo "== Glyph: update"
    git log --format='  - %s' 'HEAD..@{u}' 2>/dev/null
    old=$(git rev-parse HEAD 2>/dev/null)
    if out=$(timeout 60 git pull --ff-only 2>&1); then
        echo "$out"
        new=$(git rev-parse HEAD 2>/dev/null)
        # что вошло — для «что нового» после перезапуска (уведомление и карточка в лаунчере)
        if [ -n "$old" ] && [ "$old" != "$new" ]; then
            st=${XDG_STATE_HOME:-$HOME/.local/state}
            mkdir -p "$st"
            log=$(git log --format='%ct%x09%s' -n 30 "$old..$new" 2>/dev/null \
                  | jq -R 'split("\t") | {t: (.[0] | tonumber), s: (.[1:] | join("\t"))}' | jq -sc .)
            printf '{"from":"%s","to":"%s","t":%s,"log":%s}\n' "$old" "$new" "$(date +%s)" "${log:-[]}" > "$st/glyph-updated.json"
        fi
        # новые ярлыки Glyph в лаунчере (Glyph settings, Keybinds…) — как ставит install.sh
        apps=${XDG_DATA_HOME:-$HOME/.local/share}/applications
        [ -d applications ] && mkdir -p "$apps" && cp applications/*.desktop "$apps"/ 2>/dev/null
        echo; echo "done, restarting the shell"
        pkill -x qs
    else
        echo "$out"
        echo; echo "failed: local changes or diverged history."
        echo "check: cd $dir && git status"
        $quiet && note -u critical "Glyph: update failed" \
            "$(printf '%s\n\nlocal changes in the shell folder or diverged history.\ncheck: cd %s && git status' "$(printf '%s' "$out" | tail -n 3)" "$dir")"
        exit 1
    fi
    ;;
*) echo "usage: update.sh check|apply" >&2; exit 2 ;;
esac
