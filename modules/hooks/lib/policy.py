"""Role policy: pure decision code, no I/O except the spool (#1758).

A policy file is JSON:
  {"onFailure": "block",
   "roles": {"operator": [ROW...], "builder": [ROW...]}}
ROW: {"id", "event", "tool" (regex, full match), "command" (regex,
searched in each shell segment), "action": allow|deny|context|count,
"reason"}. Top-down, first match wins. A role with no matching row
is allowed (the table lists what to stop). A role NOT in "roles" gets
SAFE_DEFAULT, which lives in code so a missing or empty table can
never open things up.
"""
import os
import re

from . import splitter

ACTIONS = ("allow", "deny", "context", "count")
ROLE_OK = re.compile(r"[a-z][a-z0-9_-]{0,31}")
WRITE_TOOLS = ("Write", "Edit", "MultiEdit", "NotebookEdit")
OUTSIDE = ("safe default: writes outside the task directory are "
           "denied for an unknown role")


def role_of(env):
    """Unset or empty means a hand-started session: operator (6.13).
    A set but malformed name is kept as-is-unknown, never operator."""
    r = (env.get("CLAUDE_ROLE") or "").strip()
    return r or "operator"


def _inside(path, base):
    path = os.path.realpath(path)
    base = os.path.realpath(base)
    return path == base or path.startswith(base.rstrip("/") + "/")


def safe_default(event, data, env):
    """(action, id, reason) for an unknown role: deny file writes
    outside the task directory, allow reads, count everything."""
    tool = data.get("tool_name", "")
    if event == "PreToolUse" and tool in WRITE_TOOLS:
        ti = data.get("tool_input") or {}
        path = ti.get("file_path") or ti.get("notebook_path") or ""
        base = env.get("TASK_DIR") or data.get("cwd") or ""
        if not path or not base:
            return "deny", "safe-default-write", OUTSIDE
        if not os.path.isabs(path):
            path = os.path.join(base, path)
        if not _inside(path, base):
            return "deny", "safe-default-write", OUTSIDE
    return "count", "safe-default-count", ""


def row_matches(row, event, data):
    if row.get("event", event) != event:
        return False
    tool = data.get("tool_name", "")
    if not re.fullmatch(row.get("tool", ".*"), tool):
        return False
    pat = row.get("command")
    if pat is not None:
        cmd = (data.get("tool_input") or {}).get("command", "")
        if not any(re.search(pat, s) for s in splitter.segments(cmd)):
            return False
    return True


def decide(policy, env, data):
    """-> (action, row id, reason, role). Raises on a broken table:
    the caller applies onFailure."""
    event = data.get("hook_event_name", "")
    role = role_of(env)
    roles = policy.get("roles") or {}
    if role == "operator" and "operator" not in roles:
        return "allow", "operator-default", "", role
    if role not in roles or not ROLE_OK.fullmatch(role):
        a, i, r = safe_default(event, data, env)
        return a, i, r, role
    for row in roles[role]:
        if row.get("action") not in ACTIONS:
            raise ValueError("bad action in row %r" % row.get("id"))
        if row_matches(row, event, data):
            return row["action"], row.get("id", "?"), \
                row.get("reason", ""), role
    return "allow", "no-row", "", role
