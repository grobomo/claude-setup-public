#!/usr/bin/env python3
"""deny-pipeline-actions.py - Claude Code PreToolUse hook (Bash), manager (#1597).

The manager session must not do the pipeline's own jobs by hand
(plan wiki/plans/pipeline-rebuild-1420.md step B6, #1420 item 4285:
rules a hook enforces, not rules the manager must remember). Refused:
  tools/hand-merge-pr ...      tools/approve-pr ...
  gh pr merge ...              tools/board add ... --label worker-ok
The router and the merge sweep do these; they run outside this hook.

Break-glass: a flag file BREAK_GLASS_FILE (default
STATE_DIR/break-glass-pipeline, STATE_DIR default
~/.local/state/claude-setup) with two lines
    reason: WHY (not empty)
    expires: ISO 8601 time with zone, or epoch seconds
lets the command run while now < expires. An expiry more than
MAX_HOURS ahead, a missing reason or an unreadable file counts as no
flag. Every allowed use appends one line to STATE_DIR/break-glass.log
(when, reason, expiry, command up to 200 chars). If that log cannot be
written the command is denied (no unlogged use).

Workers do not run install-continuous-work.sh: they never get this hook.
Quoted strings and heredoc bodies are data (shell_text of
block-sudo-probes.py), so `echo "gh pr merge"` is allowed.

Input: hook JSON on stdin. Exit 2 = deny (stderr shown to Claude), 0 =
allow. Unreadable hook input allows. Once a pipeline action is found,
any error denies (fail closed).
"""
import importlib.util
import json
import os
import re
import sys
import time
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.realpath(__file__))
MAX_HOURS = 4
SEGMENT = re.compile(r"&&|\|\||[;|&\n]")
# command position: optional ( , VAR=value prefixes, an interpreter
START = (r"^[(]*\s*(?:\w+=\S*\s+)*(?:(?:python3?|bash|sh)\s+(?:-\w+\s+)*)?"
         r"(?:\S*/)?")
RULES = [
    ("tools/hand-merge-pr", re.compile(START + r"hand-merge-pr(?:\s|$)")),
    ("tools/approve-pr", re.compile(START + r"approve-pr(?:\s|$)")),
    ("gh pr merge", re.compile(
        START + r"gh(?:\s+(?:-R|--repo)[=\s]\S+)?\s+pr\s+merge(?:\s|$)")),
]
BOARD_ADD = re.compile(START + r"board\s+add(?:\s|$)")
WORKER_OK = re.compile(r"--label[=\s]+[\"']?worker-ok\b")


def shell_text(command):
    p = os.path.join(HERE, "block-sudo-probes.py")
    spec = importlib.util.spec_from_file_location("bsp", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.shell_text(command)


def hit(command):
    """Name of the first pipeline action in command, or None."""
    text = shell_text(command).replace("$(", ";").replace("`", ";")
    for seg in SEGMENT.split(text):
        seg = seg.strip()
        for name, rx in RULES:
            if rx.match(seg):
                return name
        # quotes are blanked in text: read the label from the raw command
        if BOARD_ADD.match(seg) and WORKER_OK.search(command):
            return "tools/board add --label worker-ok"
    return None


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def flag_path():
    return os.environ.get("BREAK_GLASS_FILE") or os.path.join(
        state_dir(), "break-glass-pipeline")


def read_flag(now):
    """(reason, expires) of a valid flag, else (None, why)."""
    try:
        with open(flag_path(), encoding="utf-8") as f:
            lines = f.read().splitlines()
    except (OSError, UnicodeDecodeError):
        return None, "no flag file"
    kv = {}
    for ln in lines:
        k, sep, v = ln.partition(":")
        if sep and k.strip().lower() in ("reason", "expires"):
            kv.setdefault(k.strip().lower(), v.strip())
    reason, raw = kv.get("reason", ""), kv.get("expires", "")
    if not reason:
        return None, "flag has no reason"
    try:
        exp = float(raw) if re.fullmatch(r"\d+(?:\.\d+)?", raw) else _iso(raw)
    except ValueError:
        return None, "flag has no readable expires"
    if exp <= now:
        return None, "flag expired"
    if exp > now + MAX_HOURS * 3600:
        return None, f"flag expires more than {MAX_HOURS} h ahead"
    return (reason, exp), ""


def _iso(raw):
    d = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    if d.tzinfo is None:
        raise ValueError("no time zone")
    return d.timestamp()


def log_use(now, reason, exp, action, command):
    cmd = " ".join(command.split())[:200]
    stamp = datetime.fromtimestamp(now, timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ")
    line = (f"{stamp} break-glass used: {action} | reason: {reason} | "
            f"expires: {datetime.fromtimestamp(exp, timezone.utc):%Y-%m-%dT%H:%M:%SZ}"
            f" | {cmd}\n")
    os.makedirs(state_dir(), exist_ok=True)
    with open(os.path.join(state_dir(), "break-glass.log"), "a",
              encoding="utf-8") as f:
        f.write(line)


def decide(command, now):
    """(exit code, stderr message)."""
    action = hit(command)
    if action is None:
        return 0, ""
    try:
        flag, why = read_flag(now)
        if flag:
            log_use(now, flag[0], flag[1], action, command)
            return 0, ""
    except Exception as e:  # fail closed once an action is found
        why = f"error: {e}"
    return 2, (f"#1597: {action} is a pipeline action; the router and the "
               f"merge sweep do it, not the manager ({why}). Break-glass: "
               f"write {flag_path()} with 'reason: WHY' and 'expires: "
               f"TIME' (at most {MAX_HOURS} h ahead); each use is logged.")


def main():
    try:
        data = json.load(sys.stdin)
        cmd = (data.get("tool_input") or {}).get("command", "")
        if not isinstance(cmd, str):
            return 0
    except Exception:
        return 0
    rc, msg = decide(cmd, time.time())
    if msg:
        print(msg, file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
