#!/usr/bin/env python3
"""recall-notes.py - Claude Code hook: auto-recall of lessons and
decision records (#1415, plan wiki/plans/auto-recall-notes.md, #1147).

Events (all PostToolUse or SessionStart; see "Why not PreToolUse"):
- PostToolUse, Bash that ran `tools/doing` (task line changed): full
  query = card text (cached) + transcript steps + task phrase.
- PostToolUse, Bash/Edit/Write/NotebookEdit: only a NEW path or tool
  name (once per session) is looked up, paths boost the match.
- SessionStart source=compact: forget what was shown, re-inject the
  top notes for the current task.
Search is tools/find-relevant-notes (BM25, no LLM, main's committed
wiki only). Adds context only; blocks nothing.

Budget: at most 3 lessons + 2 decisions, 1500 characters (about 400 tokens), then a
"(trimmed)" marker. A note is shown once per session. Fails open and
silent (any error, a headless `claude -p` run, 4 s search timeout).
Off switch: env RECALL_OFF=1 or the marker file STATE/recall/off.
Hit log: STATE/recall/hits.jsonl {time, agent, session, event, query,
notes}. The query text is logged cut to 120 chars.

Why not PreToolUse: its additionalContext is documented
(code.claude.com/docs/en/hooks) but a run on this server could not
prove it reaches the model without a deny; PostToolUse is proven by
remind-secretary-midturn.py, which the plan names as the fallback.
Env (tests): STATE_DIR, RECALL_REPO, RECALL_FIND, RECALL_CARD_CMD,
CLAUDE_STATUS_NAME, REMIND_HEADLESS (1/0).
"""
import getpass
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
REPO = os.path.realpath(os.environ.get("RECALL_REPO") or
                        os.path.join(HERE, "..", "..", ".."))
CAP = 1500
EDIT_TOOLS = ("Bash", "Edit", "Write", "NotebookEdit")
TOOL_WORDS = re.compile(r"\b(tools/[\w.-]+|gh pr \w+|gh issue \w+|"
                        r"git \w+|systemctl|dnf|sudo)\b")


def state():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def agent():
    return os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def headless():
    forced = os.environ.get("REMIND_HEADLESS")
    if forced in ("0", "1"):
        return forced == "1"
    return load("kwos", "keep-working-on-stop.py").headless()


def task_line():
    try:
        with open(os.path.join(state(), "status", agent() + ".task"),
                  encoding="utf-8") as f:
            return str(json.load(f).get("task") or "")
    except (OSError, ValueError):
        return ""


def card_text(task):
    """Title + body of the card the task line leads with; cached by
    card number (a card's text rarely changes within a task)."""
    m = re.match(r"#(\d+)", task)
    if not m:
        return ""
    n, d = m.group(1), os.path.join(state(), "recall")
    cache = os.path.join(d, "card-%s.txt" % n)
    try:
        with open(cache, encoding="utf-8") as f:
            return f.read()
    except OSError:
        pass
    cmd = (os.environ.get("RECALL_CARD_CMD") or
           os.path.join(REPO, "tools", "read-card")).split() + [n]
    try:
        p = subprocess.run(cmd, capture_output=True, timeout=3)
        text = p.stdout.decode(errors="replace")[:3000] if p.returncode == 0 else ""
    except Exception:
        text = ""
    if text:   # a 404 or timeout is not cached: try again next time
        os.makedirs(d, exist_ok=True)
        with open(cache, "w", encoding="utf-8") as f:
            f.write(text)
    return text


def transcript_text(path):
    if not path or not os.path.exists(path):
        return ""
    mod = load("wtl", "write-task-line-from-transcript.py")
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.readlines()[-400:]
    return "\n".join(mod.steps(lines))


def find(query, paths):
    exe = (os.environ.get("RECALL_FIND") or
           os.path.join(REPO, "tools", "find-relevant-notes")).split()
    cmd = exe + [query, "--json", "--repo", REPO,
                 "--limit-lessons", "8", "--limit-decisions", "6"]
    if paths:
        cmd += ["--paths"] + paths
    p = subprocess.run(cmd, capture_output=True, timeout=4)
    return json.loads(p.stdout) if p.returncode == 0 and p.stdout.strip() else []


def seen_file(sid):
    safe = re.sub(r"[^A-Za-z0-9_-]", "", sid or "none")[:60] or "none"
    return os.path.join(state(), "recall", "seen-%s.json" % safe)


def read_seen(sid):
    try:
        with open(seen_file(sid), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"notes": [], "keys": []}


def write_seen(sid, seen):
    os.makedirs(os.path.dirname(seen_file(sid)), exist_ok=True)
    with open(seen_file(sid), "w", encoding="utf-8") as f:
        json.dump(seen, f)


def render(notes):
    text = "Related notes (auto-recall, read only if useful):\n"
    for n in notes:
        first = re.sub(r"<!--.*?-->|Topics:.*", "", n["first"]).strip()
        text += ("- %s %s: %s %s\n" % (n["kind"], n["file"], n["title"], first)).replace(" \n", "\n")
    text = text.rstrip("\n")
    if len(text) > CAP:
        text = text[:CAP - 10].rstrip() + " (trimmed)"
    return text


def pick(hits, shown):
    out, cnt = [], {"lesson": 0, "decision": 0}
    lim = {"lesson": 3, "decision": 2}
    for h in hits:
        if h["file"] in shown or cnt[h["kind"]] >= lim[h["kind"]]:
            continue
        cnt[h["kind"]] += 1
        out.append(h)
    return out


def log_hit(sid, event, query, notes):
    d = os.path.join(state(), "recall")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "hits.jsonl"), "a", encoding="utf-8") as f:
        f.write(json.dumps({"time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                            "agent": agent(), "session": sid, "event": event,
                            "query": " ".join(query.split())[:120],
                            "notes": [n["file"] for n in notes]}) + "\n")


def build_query(ev, d):
    """(query, paths, key) or None when nothing to look up."""
    tool, inp = d.get("tool_name", ""), d.get("tool_input") or {}
    cmd = str(inp.get("command") or "")
    if ev == "SessionStart" or (tool == "Bash" and "tools/doing" in cmd):
        task = task_line()
        q = "\n".join([card_text(task), task,
                       transcript_text(d.get("transcript_path"))])
        return q, [], "task:" + hashlib.sha1(task.encode()).hexdigest()[:10]
    if tool not in EDIT_TOOLS:
        return None
    path = str(inp.get("file_path") or "")
    words = TOOL_WORDS.findall(cmd) if tool == "Bash" else []
    if not path and not words:
        return None
    paths = ([path] if path else []) + [w for w in words if "/" in w]
    key = "tool:" + (os.path.basename(path) or " ".join(sorted(set(words))))
    return " ".join([task_line()] + words + [os.path.basename(path)]), paths, key


def main():
    try:
        d = json.load(sys.stdin)
        ev = d.get("hook_event_name") or "PostToolUse"
        if os.environ.get("RECALL_OFF") == "1" or os.path.exists(
                os.path.join(state(), "recall", "off")) or headless():
            return 0
        if ev == "SessionStart" and d.get("source") != "compact":
            return 0
        sid = d.get("session_id") or ""
        seen = read_seen(sid)
        if ev == "SessionStart":
            seen = {"notes": [], "keys": []}   # compaction: forget
        q = build_query(ev, d)
        if not q:
            return 0
        query, paths, key = q
        task_ev = key.startswith("task:")
        if not task_ev and key in seen["keys"]:
            return 0
        if key not in seen["keys"]:
            seen["keys"].append(key)
        notes = pick(find(query, paths), seen["notes"])
        write_seen(sid, seen)
        if not notes:
            return 0
        seen["notes"] += [n["file"] for n in notes]
        write_seen(sid, seen)
        log_hit(sid, ev, query, notes)
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": ev, "additionalContext": render(notes)}}))
    except Exception:   # fail open and silent
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
