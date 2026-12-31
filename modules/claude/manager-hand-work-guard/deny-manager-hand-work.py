#!/usr/bin/env python3
"""deny-manager-hand-work.py - PreToolUse hook (Bash, Edit, Write, NotebookEdit), manager (#4380).

The user, 2026-12-30: "stop doing anything by hand!!!". The manager
watches signals, files cards and delegates. Refused (exit 2):
  git fetch of pull/N/head or refs/qa/pr*     git worktree add
  tools/run-local-tests, run-mutation, approve-pr
  git commit / git push in a repo (not under the temp dir or ~/.claude)
  Edit/Write/NotebookEdit of a file outside the temp dir, ~/.claude,
    ~/.local/state (repo files are worker jobs)
  tools/secretary say whose command or -F file has ' manager: changes '
Allowed: reads, drafts in the temp dir, memory, tools/delegate,
tools/board, tools/secretary, tools/answer-flag, route-act.
No bypass: a down reviewer or worker becomes a pain card via
tools/delegate. Installed only in the manager's settings
(install-manager-hand-work-guard.sh): workers and the auto reviewer
never get it. Quoted strings and heredoc bodies are data
(shell_text of block-sudo-probes.py). Fails open on bad input.
RCA: wiki/howto/manager-role.md.
"""
import importlib.util
import json
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.realpath(__file__))
SUDO_PROBES = os.path.join(HERE, "..", "continuous-work",
                           "block-sudo-probes.py")
MSG = ("manager does not do this by hand: file it with tools/delegate "
       "(what is wrong, numbers, the decision). Why: wiki/howto/"
       "manager-role.md (#4380).")
SEGMENT = re.compile(r"&&|\|\||[;|&\n]")
# command position: ( , VAR=x, and wrappers that run the next word
PRE = (r"^[(]*\s*(?:\w+=\S*\s+|(?:env|nice|time|nohup|setsid|sudo|bash|sh"
       r"|timeout\s+\S+|\S*/keep-output)\s+)*")
TOOL = re.compile(PRE + r"(?:\S*/)?(?:tools/)?(run-local-tests|run-mutation|approve-pr)(?:\s|$)")
GIT = PRE + r"(?:\S*/)?git\s+(?:-C\s+(\S+)\s+|-c\s+\S+\s+|--no-pager\s+)*"
FETCH = re.compile(GIT + r"fetch\b")
FETCH_REF = re.compile(r"pull/\d+/head|refs/qa/pr")
WORKTREE = re.compile(GIT + r"worktree\s+add\b")
COMMIT = re.compile(GIT + r"(commit|push)\b")
SAY = re.compile(PRE + r"(?:\S*/)?(?:tools/)?secretary\s+say\b")
MARKER = re.compile(r"\smanager: changes\s")
ALLOWED_DIRS = [tempfile.gettempdir(), "/tmp", "/var/tmp",
                os.path.expanduser("~/.claude"),
                os.path.expanduser("~/.local/state")]


def under(path, dirs=None):
    p = os.path.realpath(os.path.expanduser(path))
    for d in dirs or ALLOWED_DIRS:
        d = os.path.realpath(d)
        if p == d or p.startswith(d + os.sep):
            return True
    return False


def shell_text(command):
    spec = importlib.util.spec_from_file_location("bsp", SUDO_PROBES)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.shell_text(command)


def file_arg(seg):
    m = re.search(r"(?:^|\s)(?:-F|--file)[=\s]+(\S+)", seg)
    return m.group(1).strip("'\"") if m else None


def bash_hand_work(command, cwd):
    text = shell_text(command).replace("$(", ";").replace("`", ";")
    for seg in SEGMENT.split(text):
        seg = seg.strip()
        if TOOL.match(seg) or WORKTREE.match(seg):
            return True
        if FETCH.match(seg) and FETCH_REF.search(seg):
            return True
        if COMMIT.match(seg):
            where = re.match(GIT, seg).group(1) or cwd
            if not under(where or ".", [tempfile.gettempdir(), "/tmp",
                                        os.path.expanduser("~/.claude")]):
                return True
    for seg in SEGMENT.split(command):
        seg = seg.strip()
        if SAY.match(seg):
            if MARKER.search(" " + command + " "):
                return True
            f = file_arg(seg)
            if f:
                try:
                    with open(os.path.join(cwd or ".", f),
                              encoding="utf-8", errors="replace") as fh:
                        if any(MARKER.search(" " + ln + " ")
                               for ln in fh):
                            return True
                except OSError:
                    pass
    return False


def main():
    try:
        data = json.load(sys.stdin)
        name = data.get("tool_name", "")
        ti = data.get("tool_input") or {}
        cwd = data.get("cwd") or os.getcwd()
        deny = False
        if name == "Bash":
            cmd = ti.get("command", "")
            deny = isinstance(cmd, str) and bash_hand_work(cmd, cwd)
        elif name in ("Edit", "Write", "NotebookEdit"):
            p = ti.get("file_path") or ti.get("notebook_path") or ""
            deny = bool(p) and not under(p)
        if deny:
            print(MSG, file=sys.stderr)
            return 2
    except Exception:  # fail open: a bug must not stop the manager
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
