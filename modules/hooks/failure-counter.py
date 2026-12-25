#!/usr/bin/env python3
"""failure-counter.py - PostToolUseFailure hook: raise pain on a repeated failure (#3016).

Reads the hook JSON on stdin (fields: session_id, tool_name, error,
is_interrupt; code.claude.com/docs/en/hooks#posttoolusefailure). An
interrupt is skipped. The key is tool name + the first line of the error;
the count per key is kept per session in a state file. The 2nd identical
failure calls tools/pain-raise ONCE (kind tool_failure_repeat, source = the
role from CLAUDE_ROLE, evidence = the tool and the error line); a 3rd and
later one adds no call. Always exits 0, also on bad input or a failing
pain-raise: a counter must never block a tool call.

Env: CLAUDE_ROLE (the role), FAILURE_COUNTER_DIR (state dir; else RUN_DIR,
else the temp dir), PAIN_RAISE (tool path, tests). Not wired into live
settings yet; a role's settings register it as a PostToolUseFailure
command (modules/hooks/README.md).
"""
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
RAISE_AT = 2
MAX_LINE = 300


def first_line(err):
    for line in str(err or "").splitlines():
        if line.strip():
            return line.strip()[:MAX_LINE]
    return ""


def state_path(session):
    d = (os.environ.get("FAILURE_COUNTER_DIR") or os.environ.get("RUN_DIR")
         or tempfile.gettempdir())
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", str(session or "nosession"))[:80]
    return os.path.join(d, "failure-counter-%s.json" % safe)


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def main():
    try:
        data = json.loads(sys.stdin.read())
    except ValueError:
        return 0
    if not isinstance(data, dict) or data.get("is_interrupt"):
        return 0
    tool = str(data.get("tool_name") or "")
    line = first_line(data.get("error"))
    if not tool and not line:
        return 0
    key = tool + "\n" + line
    path = state_path(data.get("session_id"))
    counts = load(path)
    n = counts.get(key, 0)
    n = (n if isinstance(n, int) else 0) + 1
    counts[key] = n
    try:
        tmp = path + ".tmp%d" % os.getpid()
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(counts, f)
        os.replace(tmp, path)
    except OSError:
        return 0
    if n != RAISE_AT:
        return 0
    role = os.environ.get("CLAUDE_ROLE") or "unknown"
    raise_tool = os.environ.get("PAIN_RAISE") or os.path.join(ROOT, "tools", "pain-raise")
    try:
        subprocess.run([sys.executable, "-I", raise_tool, "--kind", "tool_failure_repeat",
                        "--source", role, "--subject", tool,
                        "--evidence", "role=%s tool=%s error=%s" % (role, tool, line)],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=150)
    except (OSError, subprocess.SubprocessError):
        pass
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        sys.exit(0)
