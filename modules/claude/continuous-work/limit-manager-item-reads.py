#!/usr/bin/env python3
"""limit-manager-item-reads.py - Claude Code PreToolUse hook (all tools),
manager only (#4574, part of #1728).

The manager hands work off; it does not read code like a worker (RCA
0069: 29 tool calls on one alarm item). While a secretary item is
given (status 'given' in SECRETARY_DB), every tool call is counted.
After LIMIT (8) calls with no hand-off, the next read of code or logs
is denied: Read/Grep/Glob of a path under tools/ or modules/, and
Bash grep, rg, cat, sed, head, tail, awk, less, journalctl on such a
path (journalctl always). gh pr view/diff/checks are never denied.

A hand-off resets the count to 0: tools/delegate, tools/secretary
done/defer/say, tools/board add, tools/approve-pr. The count also
restarts when the given item changes or none is given.

State: STATE_DIR/item-reads.json {"item": ID, "n": COUNT}.
Env (tests): STATE_DIR, SECRETARY_DB. Allowed always: a worker
account, a headless run, any bug (fail open). Exit 2 = deny.
"""
import getpass
import importlib.util
import json
import os
import re
import sqlite3
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402

LIMIT = 8
READERS = {"grep", "egrep", "rg", "cat", "sed", "head", "tail", "awk",
           "less", "journalctl"}
HANDOFF = re.compile(r"(?:^|/)tools/(?:delegate|approve-pr)$")
HANDOFF_SUB = {"secretary": set("done defer say".split()), "board": {"add"}}
CODE = re.compile(r"(?:^|/)(?:tools|modules)(?:/|$)")
MSG = ("Manager: this is worker work. Hand it off: tools/delegate with "
       "the symptom and numbers you have.")


def load(name):
    spec = importlib.util.spec_from_file_location(
        re.sub(r"\W", "_", name), os.path.join(HERE, name))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def is_manager():
    me = os.environ.get("CLAUDE_AGENT") or getpass.getuser()
    return not re.fullmatch(r"claude[2-9]", me)


def given_item():
    db = os.environ.get("SECRETARY_DB") or os.path.join(
        state_dir(), "secretary.db")
    if not os.path.exists(db):
        return None
    c = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=2)
    try:
        r = c.execute("SELECT id FROM items WHERE status='given' "
                      "ORDER BY id LIMIT 1").fetchone()
    finally:
        c.close()
    return r[0] if r else None


def segments(cmd):
    dpa = load("deny-pipeline-actions.py")
    text = dpa.shell_text(cmd).replace("$(", ";").replace("`", ";")
    return [w for w in (dpa.command_words(s) for s in dpa.SEGMENT.split(text))
            if w]


def classify(tool, ti):
    """'handoff', 'read' or None."""
    if tool in ("Read", "Grep", "Glob"):
        p = ti.get("file_path") or ti.get("path") or ti.get("pattern") or ""
        return "read" if isinstance(p, str) and CODE.search(p) else None
    if tool != "Bash" or not isinstance(ti.get("command"), str):
        return None
    kind = None
    for w in segments(ti["command"]):
        prog = w[0]
        base = prog.rsplit("/", 1)[-1]
        if HANDOFF.search(prog):
            return "handoff"
        if base in HANDOFF_SUB and len(w) > 1 and w[1] in HANDOFF_SUB[base]:
            return "handoff"
        if base in READERS and (base == "journalctl" or
                                any(CODE.search(a) for a in w[1:])):
            kind = "read"
    return kind


def decide(tool, ti):
    if not is_manager():
        return 0, ""
    item = given_item()
    path = os.path.join(state_dir(), "item-reads.json")
    try:
        with open(path, encoding="utf-8") as f:
            st = json.load(f)
    except (OSError, ValueError):
        st = {}
    if item is None:
        if st:
            os.remove(path)
        return 0, ""
    n = st.get("n", 0) if st.get("item") == item else 0
    kind = classify(tool, ti)
    if kind == "handoff":
        n = 0
    elif kind == "read" and n >= LIMIT:
        return 2, MSG
    else:
        n += 1
    os.makedirs(state_dir(), exist_ok=True)
    write_atomic(path, json.dumps({"item": item, "n": n}))
    return 0, ""


def main():
    try:
        data = json.load(sys.stdin)
        rc, msg = decide(data.get("tool_name", ""),
                         data.get("tool_input") or {})
    except Exception:  # fail open
        return 0
    if msg:
        print(msg, file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
