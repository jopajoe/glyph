#!/usr/bin/env python3
"""ИИ для лаунчера Glyph.

Команды (всё общение — JSON, по строке на событие в stdout):
  ai.py ask      stdin: {"messages": [{"role": "user"|"assistant", "content": "..."}]}
                 stdout: {"t":"delta","text":...} ... {"t":"done"} | {"t":"error","msg":...}
  ai.py models   stdin: конфиг (как в save, необязательно) -> {"t":"models","list":[...]} | error
  ai.py save     stdin: {"provider":"claude","key":...,"model":...}
                     или {"provider":"local","host":...,"port":...,"kind":"ollama"|"openai","model":...}
                 -> {"t":"saved"}
  ai.py status   -> {"t":"status","provider":...,"model":...,"hasKey":bool,"host":...,"port":...,"kind":...}

Конфиг с ключом лежит в ~/.config/quickshell/secrets/ai.json (каталог 700, файл 600).
Ключ никуда не печатается и не уходит, кроме самого API Anthropic.
"""
import json
import os
import sys
import urllib.error
import urllib.request

SECRETS_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "secrets")   # <папка шелла>/secrets
CONF = os.path.join(SECRETS_DIR, "ai.json")
DEFAULT_CLAUDE_MODEL = "claude-opus-5-5"
SYSTEM = ("You are an assistant in a desktop launcher. Answer briefly and to the point, in the language of the question. "
          "Plain text; markdown only for lists and code blocks.")
# модели, у которых есть серверный fallback при отказе (refusal)
FALLBACK_MODELS = {"claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5"}


def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def load_conf():
    try:
        with open(CONF) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_conf(conf):
    os.makedirs(SECRETS_DIR, mode=0o700, exist_ok=True)
    os.chmod(SECRETS_DIR, 0o700)
    tmp = CONF + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(conf, f, indent=2)
    os.replace(tmp, CONF)
    os.chmod(CONF, 0o600)


def read_stdin():
    raw = sys.stdin.read()
    if not raw.strip():
        return {}
    return json.loads(raw)


# ---------------- Claude (официальный SDK) ----------------

def claude_client(conf):
    try:
        import anthropic
    except ImportError:
        raise RuntimeError("Python SDK anthropic is not installed (~/.local/share/glyph/venv)")
    key = conf.get("key") or None   # без ключа — SDK возьмёт ANTHROPIC_API_KEY или вход `ant auth login`
    return anthropic, anthropic.Anthropic(api_key=key, timeout=120.0)


def claude_errors(anthropic, fn):
    try:
        return fn()
    except anthropic.AuthenticationError:
        emit({"t": "error", "msg": "invalid API key"})
    except anthropic.PermissionDeniedError:
        emit({"t": "error", "msg": "this key has no access to the model"})
    except anthropic.NotFoundError:
        emit({"t": "error", "msg": "model not found"})
    except anthropic.RateLimitError:
        emit({"t": "error", "msg": "rate limited, try again in a bit"})
    except anthropic.BadRequestError as e:
        emit({"t": "error", "msg": "request rejected: " + str(e.message)})
    except anthropic.APIStatusError as e:
        emit({"t": "error", "msg": "API error: " + str(e.type or e.status_code)})
    except anthropic.APIConnectionError:
        emit({"t": "error", "msg": "cannot reach the API"})
    return None


def claude_ask(conf, messages):
    anthropic, client = claude_client(conf)
    model = conf.get("model") or DEFAULT_CLAUDE_MODEL
    kw = dict(model=model, max_tokens=16000, system=SYSTEM, messages=messages)
    if model.startswith(("claude-opus-5", "claude-sonnet-5", "claude-haiku-5", "claude-fable-5", "claude-mythos-5")):
        kw["thinking"] = {"type": "adaptive"}
        kw["output_config"] = {"effort": "low"}   # лаунчер: быстрый короткий ответ
    if model in FALLBACK_MODELS:
        kw["betas"] = ["server-side-fallback-2026-07-01"]
        kw["fallbacks"] = "default"
        stream_fn = client.beta.messages.stream
    else:
        stream_fn = client.messages.stream

    def run():
        with stream_fn(**kw) as stream:
            for text in stream.text_stream:
                emit({"t": "delta", "text": text})
            final = stream.get_final_message()
        if final.stop_reason == "refusal":
            emit({"t": "error", "msg": "the model declined to answer this request"})
        else:
            emit({"t": "done", "model": final.model})
        return True

    claude_errors(anthropic, run)


def claude_models(conf):
    anthropic, client = claude_client(conf)

    def run():
        ids = [m.id for m in client.models.list(limit=100)]
        emit({"t": "models", "list": ids, "default": DEFAULT_CLAUDE_MODEL})
        return True

    claude_errors(anthropic, run)


# ---------------- локальный сервер (Ollama / OpenAI-совместимый) ----------------

def base(conf):
    host = (conf.get("host") or "127.0.0.1").strip()
    port = str(conf.get("port") or "11434").strip()
    return "http://%s:%s" % (host, port)


def http_json(url, body=None, timeout=10):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
    return urllib.request.urlopen(req, timeout=timeout)


def local_models(conf):
    kind = conf.get("kind") or "ollama"
    try:
        if kind == "ollama":
            with http_json(base(conf) + "/api/tags") as r:
                ids = [m.get("name") for m in json.load(r).get("models", [])]
        else:
            with http_json(base(conf) + "/v1/models") as r:
                ids = [m.get("id") for m in json.load(r).get("data", [])]
        emit({"t": "models", "list": [i for i in ids if i]})
    except (urllib.error.URLError, OSError, ValueError) as e:
        emit({"t": "error", "msg": "server not responding: " + str(getattr(e, "reason", e))})


def local_ask(conf, messages):
    kind = conf.get("kind") or "ollama"
    model = conf.get("model") or ""
    msgs = [{"role": "system", "content": SYSTEM}] + messages
    try:
        if kind == "ollama":
            with http_json(base(conf) + "/api/chat", {"model": model, "messages": msgs, "stream": True}, timeout=300) as r:
                for line in r:
                    line = line.strip()
                    if not line:
                        continue
                    d = json.loads(line)
                    if d.get("error"):
                        emit({"t": "error", "msg": d["error"]})
                        return
                    t = (d.get("message") or {}).get("content")
                    if t:
                        emit({"t": "delta", "text": t})
                    if d.get("done"):
                        break
        else:
            with http_json(base(conf) + "/v1/chat/completions", {"model": model, "messages": msgs, "stream": True}, timeout=300) as r:
                for line in r:
                    line = line.decode("utf-8", "replace").strip()
                    if not line.startswith("data:"):
                        continue
                    data = line[5:].strip()
                    if data == "[DONE]":
                        break
                    d = json.loads(data)
                    ch = (d.get("choices") or [{}])[0]
                    t = (ch.get("delta") or {}).get("content")
                    if t:
                        emit({"t": "delta", "text": t})
        emit({"t": "done", "model": model})
    except urllib.error.HTTPError as e:
        emit({"t": "error", "msg": "server returned %d" % e.code})
    except (urllib.error.URLError, OSError, ValueError) as e:
        emit({"t": "error", "msg": "server not responding: " + str(getattr(e, "reason", e))})


# ---------------- main ----------------

def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if cmd == "status":
            c = load_conf()
            emit({"t": "status", "provider": c.get("provider", ""), "model": c.get("model", ""),
                  "hasKey": bool(c.get("key")), "host": c.get("host", ""), "port": c.get("port", ""),
                  "kind": c.get("kind", "")})
        elif cmd == "save":
            new = read_stdin()
            old = load_conf()
            conf = {"provider": new.get("provider", "")}
            if conf["provider"] == "claude":
                # пустое поле ключа — оставляем прежний ключ
                conf["key"] = new.get("key") or (old.get("key") if old.get("provider") == "claude" else "")
                conf["model"] = new.get("model") or DEFAULT_CLAUDE_MODEL
            else:
                for k in ("host", "port", "kind", "model"):
                    conf[k] = new.get(k, "")
            save_conf(conf)
            emit({"t": "saved"})
        elif cmd == "models":
            given = read_stdin()
            conf = dict(load_conf())
            if given:
                if given.get("provider") == "claude" and not given.get("key") and conf.get("provider") == "claude":
                    given["key"] = conf.get("key")
                conf = given
            (claude_models if conf.get("provider") == "claude" else local_models)(conf)
        elif cmd == "ask":
            conf = load_conf()
            msgs = [m for m in read_stdin().get("messages", []) if m.get("content")]
            if not conf.get("provider"):
                emit({"t": "error", "msg": "AI is not set up", "setup": True})
            elif not msgs:
                emit({"t": "error", "msg": "empty question"})
            elif conf["provider"] == "claude":
                claude_ask(conf, msgs)
            else:
                local_ask(conf, msgs)
        else:
            emit({"t": "error", "msg": "unknown command"})
    except RuntimeError as e:
        emit({"t": "error", "msg": str(e)})


if __name__ == "__main__":
    main()
