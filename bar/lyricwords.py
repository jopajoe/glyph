#!/usr/bin/env python3
# Время каждого слова песни: lyricwords.py <исполнитель> <название> <длина, с>
# Источники: NetEase (yrc) и Kugou (krc). Ответ — JSON: [{ src, dur, lines: [{ t, s, marks: [[время, спето символов], ...] }] }], ближние по длине первыми.
# Сверяет с нашим текстом и переносит время bar/words.js
import base64, concurrent.futures, json, re, sys, urllib.parse, urllib.request, zlib

Q = urllib.parse.quote
KEY = [64, 71, 97, 119, 94, 50, 116, 71, 81, 54, 49, 45, 206, 210, 110, 105]
CREDIT = re.compile(r"^\s*[\u3400-\u9fff\s]{1,8}\s*[:\uff1a]|^\s*(written|composed|produced|lyrics|music) by\b", re.I)


def get(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=8) as r:
            return json.loads(r.read())
    except Exception:
        return {}


def parse(text, word, rel):
    out = []
    for line in text.splitlines():
        m = re.match(r"\[(\d+),(\d+)\](.*)", line)
        if not m:
            continue
        t0, s, marks = int(m[1]), "", []
        parts = re.split(word, m[3])[1:]                 # время, длина, слово, время, длина, слово...
        for a, d, w in zip(parts[0::3], parts[1::3], parts[2::3]):
            a = int(a) + (t0 if rel else 0)
            marks.append([a / 1000, len(s)])
            s += w
            marks.append([(a + int(d)) / 1000, len(s)])
        if s.strip() and not CREDIT.match(s):
            out.append({"t": t0 / 1000, "s": s, "marks": marks})
    return out


def netease(q, dur):
    d = get("https://music.163.com/api/search/get?type=1&limit=10&s=" + Q(q))
    songs = [(abs(x.get("duration", 0) / 1000 - dur), x["id"], x.get("duration", 0) / 1000) for x in (d.get("result") or {}).get("songs") or []]
    for diff, i, n in sorted(songs)[:3]:
        if diff > 3:
            break
        y = (get(f"https://music.163.com/api/song/lyric/v1?id={i}&cp=false&lv=0&tv=0&rv=0&kv=0&yv=0&ytv=0&yrv=0").get("yrc") or {}).get("lyric") or ""
        lines = parse(y, r"\((\d+),(\d+),-?\d+\)", False)
        if lines:
            yield {"src": "netease", "dur": n, "lines": lines}


def kugou(q, dur):
    d = get(f"https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword={Q(q)}&duration={int(dur * 1000)}&hash=")
    for x in sorted(d.get("candidates") or [], key=lambda x: abs(x["duration"] / 1000 - dur))[:3]:
        if abs(x["duration"] / 1000 - dur) > 3:
            break
        c = get(f"https://lyrics.kugou.com/download?ver=1&client=pc&id={x['id']}&accesskey={x['accesskey']}&fmt=krc&charset=utf8").get("content") or ""
        try:
            k = zlib.decompress(bytes(v ^ KEY[i % 16] for i, v in enumerate(base64.b64decode(c)[4:]))).decode("utf-8", "replace")
        except Exception:
            continue
        lines = parse(k, r"<(\d+),(\d+),-?\d+>", True)
        if lines:
            yield {"src": "kugou", "dur": x["duration"] / 1000, "lines": lines}


if __name__ == "__main__":
    artist, title, dur = sys.argv[1], sys.argv[2], float(sys.argv[3])
    with concurrent.futures.ThreadPoolExecutor(2) as p:
        a = p.submit(lambda: list(netease(f"{artist} {title}", dur)))
        b = p.submit(lambda: list(kugou(f"{artist} - {title}", dur)))
        res = a.result() + b.result()
    print(json.dumps(sorted(res, key=lambda x: round(abs(x["dur"] - dur))), ensure_ascii=False))
