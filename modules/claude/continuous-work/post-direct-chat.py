#!/usr/bin/env python3
"""Post a direct Claude Code chat from the user as a card comment (#4000).

Started in the background by mark-board-working.sh (never blocks the
prompt). stdin: {"prompt": TEXT}. Skips automated prompts (task
notifications, start-claude-work, wake-timer lines, system blocks).
Target: the card on my task line (record-claude-status.py --current),
else the card `board ensure "Secretary queue"`. Posts through
`secretary say`, so the outbox checks (secrets, deny list) apply.
Env (tests): STATE_DIR, SECRETARY_CMD, BOARD_CMD, STATUS_CMD.
Always exits 0; errors go to STATE_DIR/direct-chat.log.
"""
import json, os, re, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.join(HERE, "..", "..", "..", "tools")
ST = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
HEADER = "Direct chat to the manager (Claude Code):"
SKIP_START = ("<task-notification", "<system-reminder", "<command-",
              "Fresh session started by start-claude-work")


def automated(text):
    t = text.lstrip()
    return t.startswith(SKIP_START) or bool(re.match(r"[^:\n]{0,40}\(automated wake-up\)", t))


def log(msg):
    try:
        with open(os.path.join(ST, "direct-chat.log"), "a", encoding="utf-8") as f:
            f.write(time.strftime("%F %T ") + msg + "\n")
    except OSError:
        pass


def load_corrections():
    import importlib.util
    sp = importlib.util.spec_from_file_location("user_corrections", os.path.join(HERE, "user-corrections.py"))
    m = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(m)
    return m


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=60)


def main():
    try:
        text = json.load(sys.stdin).get("prompt") or ""
    except (ValueError, AttributeError):
        return
    if not isinstance(text, str) or not text.strip() or automated(text):
        return
    try:
        from datetime import datetime
        from zoneinfo import ZoneInfo
        when = datetime.now(ZoneInfo("America/Chicago")).strftime("%F %H:%M CST")
    except Exception:
        when = time.strftime("%F %H:%M %Z")
    try:  # dl-da3926be, #4142: tools/delegate --quote-chat reads this file
        from datetime import datetime
        from zoneinfo import ZoneInfo
        at = datetime.now(ZoneInfo("America/Chicago")).strftime("%F %H:%M:%S CST")
    except Exception:
        at = time.strftime("%F %T %Z")
    try:
        os.makedirs(ST, exist_ok=True)
        with open(os.path.join(ST, "direct-chats.jsonl"), "a", encoding="utf-8") as f:
            f.write(json.dumps({"at": at, "q": text.strip()}) + "\n")
    except OSError as e:
        log("direct-chats row failed: %s" % e)
    status = os.environ.get("STATUS_CMD") or os.path.join(HERE, "record-claude-status.py")
    card = None
    try:
        m = re.match(r"\s*#(\d+)\b", run(["python3", "-I", status, "--current"]).stdout)
        card = m.group(1) if m else None
        if not card:
            board = os.environ.get("BOARD_CMD") or os.path.join(TOOLS, "board")
            out = run([board, "ensure", "Secretary queue"]).stdout.strip()
            card = out if out.isdigit() else None
    except (OSError, subprocess.SubprocessError) as e:
        log("find card failed: %s" % e)
    try:  # #4370: a correction opens a case that needs an RCA
        uc = load_corrections()
        if uc.is_correction(text):
            uc.record(text.strip(), when, card)
    except Exception as e:
        log("correction record failed: %r" % e)
    if not card:
        log("no target card; chat not posted")
        return
    quoted = "\n".join("> " + l for l in text.strip().splitlines())
    body = "%s\n%s\n\n%s" % (HEADER, when, quoted)
    with tempfile.NamedTemporaryFile("w", suffix=".md", delete=False, encoding="utf-8") as f:
        f.write(body)
    try:
        sec = os.environ.get("SECRETARY_CMD") or os.path.join(TOOLS, "secretary")
        sys.path.insert(0, TOOLS)
        import board_repo
        repo = board_repo.board_repo()
        ref = "%s#%s" % (repo, card) if repo else "%s%s" % (chr(35), card)
        r = run([sec, "say", "--no-ask", ref, "-F", f.name])
        if r.returncode:
            log("say failed %d: %s" % (r.returncode, (r.stderr or r.stdout)[-300:]))
    except (OSError, subprocess.SubprocessError) as e:
        log("say failed: %s" % e)
    finally:
        os.remove(f.name)


try:
    main()
except Exception as e:  # best effort: never fail the hook
    log("error: %r" % e)
sys.exit(0)
