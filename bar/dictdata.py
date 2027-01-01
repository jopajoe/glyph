#!/usr/bin/env python3
# Данные словаря (bar/PicDict.qml), всё в кэше ~/.cache/glyph/dict:
#   dictdata.py words <язык>                  список слов языка по алфавиту: «слово<TAB>место по частоте»; печатает путь
#   dictdata.py other <англ. слово> <часть речи> <язык=слово|язык=слово>
#                                             это же слово на других языках (таблицы Викисловаря), JSON; последнее — что уже
#                                             известно: по нему из значений выбирается нужное (port — гавань, а не портвейн)
#   dictdata.py say <язык> <текст>            произнести: печатает путь к звуку
# Частоты — FrequencyWords (субтитры), проверка «это слово, а не имя и не опечатка» — словари hunspell
import concurrent.futures as cf
import hashlib
import json
import os
import re
import sys
import unicodedata
import urllib.parse
import urllib.request

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "glyph", "dict")
UA = "Glyph/1.0 (https://github.com/jopajoe/glyph)"
FREQ = "https://cdn.jsdelivr.net/gh/hermitdave/FrequencyWords@master/content/%s/%s/%s_50k.txt"
DIC = {"en": ["en", "en-gb"], "ru": ["ru"], "uk": ["uk"], "sr": ["sr"], "de": ["de"], "fr": ["fr"], "es": ["es"], "it": ["it"], "pt": ["pt"], "pl": ["pl"],
       "ko": ["ko"], "nl": ["nl"], "cs": ["cs"], "sv": ["sv"], "el": ["el"], "tr": ["tr"], "he": ["he"]}
FOLD = {"ł": "l", "ø": "o", "đ": "d", "ß": "ss", "ı": "i", "æ": "ae", "œ": "oe", "ё": "е", "ґ": "г\uffff", "є": "е\uffff", "і": "и\uffff", "ї": "и\uffff\uffff"}
CYR = dict(zip("абвгдђежзијклљмнњопрстћуфхцчџш", "a b v g d đ e ž z i j k l lj m n nj o p r s t ć u f h c č dž š".split()))


def get(url, timeout=25, ua=UA):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": ua}), timeout=timeout) as r:
        return r.read()


def soft(url):
    try:
        return get(url).decode("utf-8", "replace")
    except Exception:
        return ""


def key(w):
    s = "".join(FOLD.get(c, c) for c in w.lower())
    s = re.sub("[\u30a1-\u30f6]", lambda m: chr(ord(m.group()) - 0x60), s)
    if re.search("[а-яђјљњћџ]", s):
        return s
    return unicodedata.normalize("NFC", re.sub("[\u0300-\u036f]", "", unicodedata.normalize("NFD", s)))


def save(path, text):
    os.makedirs(CACHE, exist_ok=True)
    tmp = "%s.%d" % (path, os.getpid())
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def words(lang):
    path = os.path.join(CACHE, "words-%s.txt" % lang)
    if os.path.exists(path):
        return path
    code = "zh_cn" if lang.startswith("zh") else lang
    with cf.ThreadPoolExecutor(4) as ex:
        fr = ex.submit(lambda: soft(FREQ % ("2018", code, code)) or soft(FREQ % ("2016", code, code)))
        dc = [ex.submit(soft, "https://cdn.jsdelivr.net/npm/dictionary-%s/index.dic" % d) for d in DIC.get(lang, [])]
        known = set()
        for d in dc:
            for l in d.result().split("\n")[1:]:
                w = unicodedata.normalize("NFC", re.split(r"[/\t ]", l.strip(), maxsplit=1)[0])
                if lang == "sr":
                    w = "".join(CYR.get(c, c) for c in w)
                known.add(w)
        text = fr.result()
    if not text:
        return ""
    out, seen = [], set()
    cjk = {"zh-CN": "[\u4e00-\u9fff]+$", "ja": "(?![ーゝゞヽヾ])[\u3041-\u30ff\u4e00-\u9fff々]+$", "ko": "[\uac00-\ud7a3]+$"}.get(lang, "")
    for i, l in enumerate(text.split("\n")):
        w = unicodedata.normalize("NFC", l.rsplit(" ", 1)[0].strip())
        if w in seen or len(w) < (1 if cjk else 2) or not all(c.isalpha() or unicodedata.category(c).startswith("M") or c in "-'" for c in w):
            continue
        # в немецком существительные — с большой буквы: в частотах всё строчными
        if known and w not in known:
            if lang == "de" and w.capitalize() in known:
                w = w.capitalize()
            else:
                continue
        if cjk and not re.match(cjk, w):
            continue
        if not known and i > 24000:
            break
        seen.add(w)
        out.append((w, i))
    out.sort(key=lambda x: (key(x[0]), x[0]))
    if out:
        save(path, "".join("%s\t%d%s\n" % (w, i, "" if key(w) == w else "\t" + key(w)) for w, i in out))
    return path if out else ""


# ---------- другие языки: таблицы переводов английского Викисловаря ----------
CODE = {"sh": "sr", "sr": "sr", "cmn": "zh-CN", "zh": "zh-CN", "nb": "no"}


def page(title):
    q = {"action": "parse", "page": title, "prop": "wikitext", "format": "json", "formatversion": 2, "redirects": 1}
    return json.loads(get("https://en.wiktionary.org/w/api.php?" + urllib.parse.urlencode(q), 10)).get("parse", {}).get("wikitext", "")


def clean(lang, w):
    w = re.sub(r"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]", r"\1", w)
    w = re.sub(r"\s*\([^)]*\)|'''?|\{\{.*", "", w).strip()
    if lang in ("ru", "uk"):
        return w.replace("\u0301", "")
    if lang == "ar":
        return re.sub("[\u064b-\u0652\u0670]", "", w)
    if lang == "he":
        return re.sub("[\u0591-\u05c7]", "", w)
    if lang == "sr":      # ударения над гласными — только для учебников
        d = re.sub("(?<![cC])\u0301|[\u0300\u0304\u030f\u0311]", "", unicodedata.normalize("NFD", w))
        return unicodedata.normalize("NFC", d)
    return w


def tables(text, pos, hints):
    # раздел нужной части речи; в нём — таблица, где есть уже известный перевод, а без него та, где языков больше всего
    en = re.split(r"\n==[^=]", text)
    en = next((x for x in en if x.startswith("English") or x.startswith(" English")), text)
    secs = re.split(r"\n(?====+\s*[A-Z][a-z]+)", en)
    best, top, sub = {}, 0, None
    want = [s for s in secs if re.match(r"===+\s*" + re.escape(pos.capitalize()), s)] if pos else []
    for group in (want, secs):
        # «Translations» — подраздел внутри части речи: берём всё до следующей части речи
        text2 = ""
        on = False
        for s in secs:
            name = re.match(r"(===+)\s*([A-Za-z ]+)", s)
            if s in group:
                on = True
            elif name and name.group(2).strip() not in ("Translations", "Synonyms", "Antonyms", "Derived terms", "Related terms", "Usage notes", "Alternative forms", "Quotations",
                                                        "Hyponyms", "Hypernyms", "Coordinate terms", "Descendants", "See also", "Meronyms", "Holonyms", "References", "Collocations"):
                on = False
            if on:
                text2 += "\n" + s
        if re.search(r"\{\{see translation subpage", text2):
            sub = True
        for m in re.finditer(r"\{\{trans-top(?:-see|-also)?\|(.*?)\}\}(.*?)\{\{trans-bottom", text2, re.S):
            got, sure = {}, 0
            for t in re.finditer(r"\{\{tt?\+?(?:-check|-needed)?\|([a-z-]+)\|((?:\[\[.*?\]\]|[^|{}])+)((?:\|[^{}]*)?)\}\}", m.group(2)):
                lang = CODE.get(t.group(1), t.group(1))
                w = clean(lang, t.group(2))
                if not w or len(w) > 24:
                    continue
                if lang == "sr" and re.search("[а-яА-Я]", w):
                    w = "".join(CYR.get(c, c) for c in w.lower())
                g = re.search(r"\|(m|f|n|c)(?:-p|-s)?(?=\||$)", t.group(3))
                got.setdefault(lang, [w, g.group(1) if g else ""])
                if key(w) in hints.get(lang, ()):
                    sure = 1000
            if sure + len(got) > top:
                best, top = got, sure + len(got)
        if top > 1000 or not hints and (best or sub):
            break
    see = re.search(r"\{\{trans-see\|([^|}]+)(?:\|([^|}]+))?", en)
    return best, top > 1000, sub, (see.group(2) or see.group(1)) if see else None


def other(word, pos, known=""):
    path = os.path.join(CACHE, "other-%s.json" % hashlib.sha1("|".join((word, pos, known)).encode()).hexdigest()[:16])
    hints = {}
    for h in known.split("|"):
        l, _, w = h.partition("=")
        if w:
            hints.setdefault(l, set()).update(key(x.strip()) for x in re.split("[,;]", w))
    if os.path.exists(path):
        return open(path).read()
    res = {}
    try:
        name, sub = word, False
        for _ in range(4):
            best, sure, needsub, see = tables(page(name + ("/translations" if sub else "")), pos, hints)
            if best and (sure or not res):
                res = best
            if sure or best and not (needsub and not sub or see and see != name):
                break
            if needsub and not sub:
                sub = True
            elif see and see != name:
                name, sub = see, False
            else:
                break
    except urllib.error.HTTPError as e:
        if e.code != 404:
            return "{}"
    except Exception:
        return "{}"
    out = json.dumps(res, ensure_ascii=False)
    save(path, out)
    return out


def say(lang, text):
    path = os.path.join(CACHE, "say-%s.mp3" % hashlib.sha1((lang + "|" + text).encode()).hexdigest()[:16])
    if not os.path.exists(path):
        q = urllib.parse.urlencode({"ie": "UTF-8", "client": "tw-ob", "tl": lang, "q": text[:190]})
        b = get("https://translate.google.com/translate_tts?" + q, 10, "Mozilla/5.0")
        os.makedirs(CACHE, exist_ok=True)
        with open(path + ".part", "wb") as f:
            f.write(b)
        os.replace(path + ".part", path)
    return path


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        print(words(a[1]) if a[0] == "words" else other(*a[1:4]) if a[0] == "other" else say(a[1], a[2]))
    except Exception as e:
        print("dictdata: %s" % e, file=sys.stderr)
        sys.exit(1)
