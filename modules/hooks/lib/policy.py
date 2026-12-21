"""policy.py - decisions (#1758). decide() returns (verdict, reason).

verdict is "allow" or "deny". operator allows everything here (the old
hooks keep guarding it until Phase 5). The safe default allows reads,
denies writes outside the task directory (env TASK_DIR; unset means
nowhere) and Bash that is not read-only per the old splitter.
"""
import os

from lib import splitter

WRITE_TOOLS = {"Edit": "file_path", "Write": "file_path",
               "NotebookEdit": "notebook_path", "MultiEdit": "file_path"}


def _inside(path, root):
    if not path or not root:
        return False
    path, root = os.path.realpath(path), os.path.realpath(root)
    return path == root or path.startswith(root.rstrip(os.sep) + os.sep)


def safe_default(event, data, env):
    if event != "PreToolUse":
        return "allow", ""
    tool = data.get("tool_name", "")
    inp = data.get("tool_input") or {}
    if tool in WRITE_TOOLS:
        path = inp.get(WRITE_TOOLS[tool], "")
        if not _inside(path, env.get("TASK_DIR", "")):
            return "deny", ("unknown role: writes only inside the task "
                            "directory")
        return "allow", ""
    if tool == "Bash":
        if splitter.read_only(inp.get("command", "")):
            return "allow", ""
        return "deny", "unknown role: only read-only commands"
    if tool in ("Read", "Grep", "Glob", "WebFetch", "WebSearch", "TodoWrite"):
        return "allow", ""
    return "deny", "unknown role: tool %s not allowed" % tool


def decide(policy, event, data, env):
    if policy == "operator":
        return "allow", ""
    return safe_default(event, data, env)
