#!/bin/sh
# Обновления Glyph из git.
#   update.sh check  — git fetch и одна строка JSON: {"behind":N,"ahead":N,"dirty":bool,"log":["тема коммита",...]}
#                      (не git-репозиторий или нет upstream — {"behind":0,"none":true})
#   update.sh apply  — git pull --ff-only и перезапуск оболочки (qs-run поднимет её сам)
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
    log=$(git log --format=%s -n 5 'HEAD..@{u}' 2>/dev/null | jq -R . | jq -sc .)
    printf '{"behind":%s,"ahead":%s,"dirty":%s,"log":%s}\n' "$behind" "$ahead" "$dirty" "${log:-[]}"
    ;;
apply)
    echo "== Glyph: обновление"
    git log --format='  - %s' 'HEAD..@{u}' 2>/dev/null
    if git pull --ff-only; then
        echo; echo "готово, перезапускаю оболочку"
        pkill -x qs
    else
        echo; echo "не вышло: есть свои правки или история разошлась."
        echo "посмотри: cd $dir && git status"
        exit 1
    fi
    ;;
*) echo "usage: update.sh check|apply" >&2; exit 2 ;;
esac
