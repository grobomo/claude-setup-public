"""settings.py - the --settings snippet that wires the dispatcher (#1758).

Every entry sets onFailure "block" (needs CLI 2.1.295 or later; master
6.6): a hook that crashes or times out blocks the tool call instead of
letting it through. Nothing here writes a live settings file.
"""
EVENTS = ("PreToolUse", "PostToolUse", "UserPromptSubmit", "Stop",
          "SessionStart")


def hooks_block(dispatch_path, python="/usr/bin/python3"):
    entry = {"type": "command", "command": python,
             "args": ["-I", dispatch_path], "onFailure": "block"}
    return {"hooks": {e: [{"hooks": [dict(entry)]}] for e in EVENTS}}
