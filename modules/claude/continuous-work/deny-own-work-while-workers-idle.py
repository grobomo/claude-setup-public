#!/usr/bin/env python3
"""deny-own-work-while-workers-idle.py - Claude Code PreToolUse hook
(Bash, Edit, Write, NotebookEdit), manager (#3535, part of #1728).

Idle-first gate (decision 0250): while `tools/worker-alarm show`
prints an idle line (LOW-SUPPLY, ALL IDLE, NO CARDS,
LOW-BUSY), the manager may not do its own work. Denied:
  Bash: podman ..., a run of a tests/ script (tests/harness, bash
        tests/x.sh, ...), also behind wrappers (timeout, env, ...)
  Edit, Write, NotebookEdit of a file under the repo tree
Everything else runs: tools/delegate, tools/follow-up,
tools/secretary, tools/approve-pr, Read, gh, board commands.

An idle line is "due" when `worker-alarm show` prints it (its own
rule: past the key's threshold, not acked; "shown" is ignored, only
`check` sets it). It runs only for calls that are own work. Alarm
start = the oldest "first" of those keys in ALARM_STATE.

Release: the manager did the idle-first step when delegate.jsonl
(STATE_DIR) has a row with t >= alarm start AND a follow-up record
(FOLLOWUP_DIR, default STATE_DIR/follow-up, fu-*.rec) with posted=0
and a due time still ahead. Then own work is allowed.

Allowed always: a non-manager account (CLAUDE_AGENT or the login
matches claude2..claude9: workers), a headless `claude -p` run
(IDLE_GATE_HEADLESS 1/0 forces it, else keep-working-on-stop.py
headless()), worker-alarm failing or hanging, any bug (fail open).
Break-glass: flag file IDLE_GATE_FLAG (default
STATE_DIR/break-glass-idle-gate), same format and limits as
deny-pipeline-actions.py ("reason:" and "expires:", at most 4 h
ahead); each allowed use adds one line to STATE_DIR/break-glass.log,
and a log that cannot be written denies.

Env (tests): STATE_DIR, ALARM_STATE, IDLE_GATE_ALARM, FOLLOWUP_DIR,
IDLE_GATE_REPO (repo root, default three levels up from this file), IDLE_GATE_NOW.
Exit 2 = deny (stderr to Claude), 0 = allow.
"""
import getpass
import glob
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime

HERE = os.path.dirname(os.path.realpath(__file__))
IDLE_NAMES = ("LOW-SUPPLY", "ALL IDLE", "NO CARDS", "LOW-BUSY")
IDLE = {"flow:lowsupply": "LOW-SUPPLY", "router:allidle": "ALL IDLE",
        "router:nocards": "NO CARDS"}
EDIT_TOOLS = {"Edit", "Write", "NotebookEdit"}


def load(name):
    spec = importlib.util.spec_from_file_location(
        re.sub(r"\W", "_", name), os.path.join(HERE, name))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def repo_root():
    return os.path.realpath(os.environ.get("IDLE_GATE_REPO") or
                            os.path.join(HERE, "..", "..", ".."))


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def is_manager():
    me = os.environ.get("CLAUDE_AGENT") or getpass.getuser()
    return not re.fullmatch(r"claude[2-9]", me)


def headless():
    forced = os.environ.get("IDLE_GATE_HEADLESS")
    if forced in ("0", "1"):
        return forced == "1"
    return load("keep-working-on-stop.py").headless()


def due_idle(now):
    """[(name, first)] of due idle lines; None if unknown (fail open).

    Due is worker-alarm's own rule (now - first >= threshold, not
    acked), so ask it: run `worker-alarm show` (IDLE_GATE_ALARM, default
    REPO/tools/worker-alarm) and keep its idle lines. `show` saves the
    state, so "first" comes from ALARM_STATE afterwards. "shown" is
    not used: only `check` sets it, and the live caller runs `show`.
    """
    cmd = os.environ.get("IDLE_GATE_ALARM") or os.path.join(
        repo_root(), "tools", "worker-alarm")
    try:
        r = subprocess.run([cmd, "show"], capture_output=True, text=True,
                           timeout=20)
    except (OSError, subprocess.SubprocessError):
        return None
    if r.returncode != 0:
        return None
    names = [n for ln in r.stdout.splitlines() for n in IDLE_NAMES
             if ln.startswith(n)]
    if not names:
        return []
    p = os.environ.get("ALARM_STATE") or os.path.join(
        state_dir(), "worker-alarm.json")
    firsts = {}
    try:
        with open(p, encoding="utf-8") as f:
            for k, e in json.load(f)["seen"].items():
                n = IDLE.get(k) or ("LOW-BUSY" if k.startswith(
                    "lowbusy:fleet:") else None)
                if n:
                    firsts[n] = min(firsts.get(n, now), int(e["first"]))
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        pass  # no start known: the alarm starts now
    return [(n, firsts.get(n, now)) for n in names]


def released(start, now):
    """delegate row since start and a follow-up not yet due."""
    try:
        with open(os.path.join(state_dir(), "delegate.jsonl"),
                  encoding="utf-8") as f:
            rows = [json.loads(ln) for ln in f if ln.strip()]
        if not any(int(r.get("t", 0)) >= start for r in rows):
            return False
    except (OSError, ValueError, AttributeError, TypeError):
        return False
    d = os.environ.get("FOLLOWUP_DIR") or os.path.join(
        state_dir(), "follow-up")
    for p in glob.glob(os.path.join(d, "fu-*.rec")):
        try:
            with open(p, encoding="utf-8") as f:
                kv = dict(ln.rstrip("\n").split("=", 1)
                          for ln in f if "=" in ln)
            due = datetime.fromisoformat(
                kv.get("due", "").replace("Z", "+00:00")).timestamp()
        except (OSError, ValueError):
            continue
        if kv.get("posted") == "0" and due > now:
            return True
    return False


def own_work(tool, ti):
    """What own work the call is, or None."""
    if tool in EDIT_TOOLS:
        p = ti.get("file_path") or ti.get("notebook_path") or ""
        repo = repo_root()
        full = os.path.realpath(p) if p else ""
        if full == repo or full.startswith(repo + os.sep):
            return f"{tool} of {p}"
        return None
    if tool != "Bash":
        return None
    cmd = ti.get("command", "")
    if not isinstance(cmd, str):
        return None
    dpa = load("deny-pipeline-actions.py")
    text = dpa.shell_text(cmd).replace("$(", ";").replace("`", ";")
    for seg in dpa.SEGMENT.split(text):
        w = dpa.command_words(seg)
        if not w:
            continue
        if w[0].rsplit("/", 1)[-1] == "podman":
            return "podman"
        if re.match(r"(?:\./|.*/)?tests/", w[0]):
            return f"test run {w[0]}"
    return None


def decide(tool, ti, now):
    if not is_manager() or headless():
        return 0, ""
    work = own_work(tool, ti)
    if work is None:
        return 0, ""
    lines = due_idle(now)
    if not lines:  # none due, or unreadable state: allow
        return 0, ""
    start = min(f for _, f in lines)
    if released(start, now):
        return 0, ""
    names = ", ".join(sorted({n for n, _ in lines}))
    dpa = load("deny-pipeline-actions.py")
    os.environ.setdefault("BREAK_GLASS_FILE", os.environ.get(
        "IDLE_GATE_FLAG") or os.path.join(state_dir(),
                                          "break-glass-idle-gate"))
    flag, why = dpa.read_flag(now)
    if flag:
        try:
            dpa.log_use(now, flag[0], flag[1], "idle-first gate",
                        f"{tool}: {ti.get('command') or work}")
            return 0, ""
        except Exception as e:  # no unlogged use
            why = f"break-glass log not writable: {e}"
    m = (now - start) // 60
    return 2, (f"#3535: workers idle ({names} due, {m} min): feed them "
               f"first, not own work ({work}). Run tools/delegate "
               f"\"JOB\" and tools/follow-up add ... (a check due later); "
               f"then own work is allowed. Break-glass ({why}): write "
               f"{os.environ['BREAK_GLASS_FILE']} with 'reason: WHY' and "
               f"'expires: TIME' (at most {dpa.MAX_HOURS} h); each use "
               f"is logged.")


def main():
    try:
        data = json.load(sys.stdin)
        tool = data.get("tool_name", "")
        ti = data.get("tool_input") or {}
        now = int(os.environ.get("IDLE_GATE_NOW") or time.time())
        rc, msg = decide(tool, ti, now)
    except Exception:  # fail open: a bug never stops the manager
        return 0
    if msg:
        print(msg, file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
