#!/usr/bin/env python3
"""UserPromptSubmit hook: each direct chat has a manager card (#4589).

stdin: {"prompt": TEXT}. A follow-up (my task line names a card that got
a direct chat in the last 30 min) opens no card. Else: board add Now
"TITLE" -F BODY --manager (body = the chat verbatim + CST time), then
doing "#N TITLE". A correction (user-corrections.py is_correction, read
only) always gets its own card. The same chat text twice = one card
(hash). Board down: say so, log, no card. stdout (the hook reply) names
the card. Skips automated prompts, workers (claude2..9), receptionist.
Env (tests): STATE_DIR, BOARD_CMD, DOING_CMD, STATUS_CMD, FOLLOWUP_MIN.
Always exits 0; errors go to STATE_DIR/direct-chat.log.
"""
import hashlib, json, os, re, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.join(HERE, "..", "..", "..", "tools")
ST = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
WINDOW = int(os.environ.get("FOLLOWUP_MIN") or 30) * 60
SKIP_START = ("<task-notification", "<system-reminder", "<command-",
              "Fresh session started by start-claude-work")
STATE = "direct-chat-cards.json"


def log(msg):
    try:
        with open(os.path.join(ST, "direct-chat.log"), "a", encoding="utf-8") as f:
            f.write(time.strftime("%F %T ") + "open-card: " + msg + "\n")
    except OSError:
        pass


def automated(text):
    t = text.lstrip()
    return t.startswith(SKIP_START) or bool(re.match(r"[^:\n]{0,40}\(automated wake-up\)", t))


def is_correction(text):
    import importlib.util
    sp = importlib.util.spec_from_file_location("uc", os.path.join(HERE, "user-corrections.py"))
    m = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(m)
    return m.is_correction(text)


def load():
    try:
        with open(os.path.join(ST, STATE), encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict):
            return {"hashes": d.get("hashes") or {}, "cards": d.get("cards") or {}}
    except (OSError, ValueError):
        pass
    return {"hashes": {}, "cards": {}}


def save(d):
    os.makedirs(ST, exist_ok=True)
    p = os.path.join(ST, STATE)
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(d, f)
    os.replace(p + ".tmp", p)


def title_of(text):
    words = " ".join(text.split()).split(" ")
    t = " ".join(words[:9])[:60].rstrip(" ,.;:-")
    return "Direct chat: " + t.replace('"', "'")


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=60)


def main():
    if re.fullmatch(r"claude[2-9]", os.environ.get("CLAUDE_AGENT", "")) or os.environ.get("DIRECT_CHAT") == "0":
        return
    try:
        text = json.load(sys.stdin).get("prompt") or ""
    except (ValueError, AttributeError):
        return
    if not isinstance(text, str) or not text.strip() or automated(text):
        return
    text = text.strip()
    now = int(time.time())
    h = hashlib.sha256(text.encode("utf-8", "replace")).hexdigest()[:16]
    d = load()
    if h in d["hashes"]:
        print("Direct chat already on manager card #%s; no new card." % d["hashes"][h])
        return
    status = os.environ.get("STATUS_CMD") or os.path.join(HERE, "record-claude-status.py")
    try:
        m = re.match(r"\s*#(\d+)\b", run(["python3", "-I", status, "--current"]).stdout)
    except (OSError, subprocess.SubprocessError):
        m = None
    cur = m.group(1) if m else None
    try:
        corr = is_correction(text)
    except Exception as e:
        log("correction check failed: %r" % e)
        corr = False
    if cur and not corr and now - int(d["cards"].get(cur, 0)) < WINDOW:
        d["cards"][cur] = now
        d["hashes"][h] = cur
        save(d)
        print("Direct chat follows up manager card #%s; no new card." % cur)
        return
    try:
        from datetime import datetime
        from zoneinfo import ZoneInfo
        when = datetime.now(ZoneInfo("America/Chicago")).strftime("%F %H:%M CST")
    except Exception:
        when = time.strftime("%F %H:%M %Z")
    title = title_of(text)
    body = "Direct chat from the user (Claude Code), %s:\n\n%s\n" % (
        when, "\n".join("> " + l for l in text.splitlines()))
    with tempfile.NamedTemporaryFile("w", suffix=".md", delete=False, encoding="utf-8") as f:
        f.write(body)
    try:
        board = os.environ.get("BOARD_CMD") or os.path.join(TOOLS, "board")
        r = run([board, "add", "Now", title, "-F", f.name, "--manager"])
        n = re.search(r"#(\d+)", r.stdout)
        if r.returncode or not n:
            log("board add failed %d: %s" % (r.returncode, (r.stderr or r.stdout)[-300:]))
            print("Direct chat has NO manager card: the board refused or is down (see direct-chat.log).")
            return
        card = n.group(1)
        d["cards"][card] = now
        d["hashes"][h] = card
        save(d)
        doing = os.environ.get("DOING_CMD") or os.path.join(TOOLS, "doing")
        r = run([doing, "#%s %s" % (card, title)])
        if r.returncode:
            log("doing failed %d: %s" % (r.returncode, (r.stderr or r.stdout)[-300:]))
        print("Direct chat opened manager card #%s (%s); task line %s." % (
            card, title, "set" if not r.returncode else "NOT set"))
    except (OSError, subprocess.SubprocessError) as e:
        log("failed: %s" % e)
        print("Direct chat has NO manager card: board unreachable (see direct-chat.log).")
    finally:
        os.remove(f.name)


try:
    main()
except Exception as e:  # best effort: never fail the hook
    log("error: %r" % e)
sys.exit(0)
