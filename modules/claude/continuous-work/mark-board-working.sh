#!/bin/sh
# UserPromptSubmit hook: a turn starts, so Claude is working.
# Removes the idle flag (wake timer) and keeps the user's last 5
# messages (state/user-messages.txt) for the Stop judge. Prints nothing
# (stdout would go into Claude's context).
# #1744: every `claude -p` run of this Linux user also runs this hook,
# so: the flag goes only when the prompt's session_id matches the one
# the Stop hook wrote to claude-idle.sid (a flag with no .sid file,
# from older code: any non-headless prompt removes it); a headless run
# (-p/--print, found like keep-working-on-stop.py headless(), #84)
# never writes user-messages.txt.
# Source: https://code.claude.com/docs/en/hooks (UserPromptSubmit
# input: session_id, prompt).
# #4000: also posts the prompt as a card comment (post-direct-chat.py).
# Env (tests): DIRECT_CHAT=0 (off), STATE_DIR, MARK_HEADLESS (1 = act as headless, 0 = not).
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
mkdir -p "$ST"
python3 -I -c '
import json, os, sys, time
st = sys.argv[1]
idle, sidf = os.path.join(st, "claude-idle"), os.path.join(st, "claude-idle.sid")
def headless():
    e = os.environ.get("MARK_HEADLESS")
    if e in ("0", "1"):
        return e == "1"
    try:  # parent chain: python <- sh <- claude
        pid = os.getppid()
        for _ in range(8):
            if pid <= 1:
                return False
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                argv = f.read().decode(errors="replace").split("\0")
            if any(os.path.basename(a) == "claude" for a in argv[:2]):
                return "-p" in argv or "--print" in argv
            with open(f"/proc/{pid}/stat") as f:
                pid = int(f.read().rsplit(")", 1)[1].split()[1])
    except (OSError, ValueError, IndexError):
        pass
    return False
try:
    data = json.load(sys.stdin)
except ValueError:
    data = {}
if not isinstance(data, dict):
    data = {}
sid = str(data.get("session_id") or "")
try:
    owner = open(sidf, encoding="utf-8").read().strip() or None
except OSError:
    owner = None
hl = headless()
# a turn of the session that went idle starts: it is no longer idle
if (owner is not None and sid and sid == owner) or (owner is None and not hl):
    for p in (idle, sidf):
        try:
            os.remove(p)
        except OSError:
            pass
if hl:
    sys.exit(0)
msg = data.get("prompt") or ""
if not isinstance(msg, str) or not msg.strip():
    sys.exit(0)
line = time.strftime("%H:%M ") + " / ".join(l.strip() for l in msg.splitlines() if l.strip())[:600]
p = os.path.join(st, "user-messages.txt")
try:
    old = open(p, encoding="utf-8").read().splitlines()
except OSError:
    old = []
open(p, "w", encoding="utf-8").write("\n".join((old + [line])[-5:]) + "\n")
# #4000: post the chat on the manager card, in the background (the
# helper skips automated prompts; workers never post)
import re, subprocess
if not re.fullmatch(r"claude[2-9]", os.environ.get("CLAUDE_AGENT", "")) and os.environ.get("DIRECT_CHAT") != "0":
    try:
        h = subprocess.Popen(["python3", "-I", os.path.join(sys.argv[2], "post-direct-chat.py")],
                             stdin=subprocess.PIPE, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
        h.stdin.write(json.dumps({"prompt": msg}).encode())
        h.stdin.close()
    except OSError:
        pass
' "$ST" "$(dirname "$0")" 2>/dev/null || true
exit 0
