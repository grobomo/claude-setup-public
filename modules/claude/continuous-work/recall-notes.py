#!/usr/bin/env python3
"""recall-notes.py - Claude Code hook: auto-recall of lessons and
decisions (#1415, phase 2 of wiki/plans/auto-recall-notes.md, #1147).

Puts the few wiki notes that fit the current work into the context, so
the Claude need not remember to search. Search is tools/find-relevant-
notes (deterministic, no model, no network, main only).

Events (same script, told apart by hook_event_name):
- PostToolUse, Bash `tools/doing "#N phrase"` (task changed): full
  query, in this fallback order: the card's title in the board
  snapshot, the last steps of the transcript (the reducer of
  write-task-line-from-transcript.py: Bash descriptions, base names,
  secrets masked), the task phrase.
- PostToolUse, Bash/Edit/Write: the file path or `tools/NAME` words of
  the call only; a note must score at least RECALL_MIN_SCORE (12).
- SessionStart with source=compact: forget what was shown, then recall
  for the current task line again.
PostToolUse, not PreToolUse: PreToolUse additionalContext could not be
proven here (no logged-in claude); PostToolUse is proven (remind-
secretary-midturn.py). Switching is the one EVENT constant below.

Rules: at most 3 lessons + 2 decisions per injection (title, link,
first sentence), MAX_CHARS (1400) hard cap with "(trimmed)", a note
once per session (STATE/recall/seen-SESSION.json), and a per-call
(path) injection at most once per RECALL_EVERY (5) calls of the session
(#4987: the 483 injections of one manager session refilled its context;
STATE/recall/gap-SESSION counts calls since the last injection;
tools/doing and SessionStart compact are not limited). The notes are
printed as data, never as orders. Fails open and silent on any error.
Runs for `claude -p` workers too (they are the main users).
Off switch: env RECALL_OFF=1 or the file STATE/recall/off.
Hit log: STATE/recall/hits.jsonl {time, agent, event, query, notes}.
Env (tests): STATE_DIR, RECALL_FIND (the search command),
RECALL_MIN_SCORE, RECALL_SEARCH_S, BOARD_SNAPSHOT, CLAUDE_STATUS_NAME.
"""
import getpass
import importlib.util
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
EVENT = "PostToolUse"          # see the docstring: one place to switch
MAX_CHARS = 1400
QUERY_CHARS = 1500
SEARCH_S = 5
WARM_EVERY_S = 120


def state():
    return os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup"))


def load(file):
    spec = importlib.util.spec_from_file_location(
        file.replace("-", "_").replace(".py", ""), os.path.join(HERE, file))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def agent():
    return (os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser())[:20]


def card_title(n):
    """Title of card #n from the board snapshot (local file), or ""."""
    p = os.environ.get("BOARD_SNAPSHOT") or os.path.join(
        state(), "board-snapshot.txt")
    try:
        with open(p, encoding="utf-8") as f:
            for line in f:
                m = re.match(r"#(\d+) \[[^\]]*\] (.*)", line)
                if m and m.group(1) == str(n):
                    return m.group(2).strip()
    except OSError:
        pass
    return ""


def transcript_steps(path):
    if not path or not os.path.isfile(path):
        return ""
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.readlines()[-400:]
    mod = load("write-task-line-from-transcript.py")
    return " ".join(mod.steps(lines))


def full_query(task, path):
    """Fallback order: card title, transcript steps, task phrase."""
    m = re.match(r"#(\d+)\s*(.*)", task or "")
    parts = []
    if m:
        parts.append(card_title(m.group(1)))
    try:
        parts.append(transcript_steps(path))
    except Exception:  # a bad transcript must not drop the rest
        pass
    parts.append(m.group(2) if m else (task or ""))
    return " ".join(p for p in parts if p)[:QUERY_CHARS]


def tool_words(name, inp):
    """Path or tool names of one call: (text, [paths])."""
    if name in ("Edit", "Write"):
        p = str(inp.get("file_path") or "")
        try:
            p = os.path.relpath(p, ROOT) if p.startswith(ROOT) else p
        except ValueError:
            pass
        return p, [p] if p else []
    cmd = str(inp.get("command") or "")
    words = re.findall(r"(?:tools|modules|wiki|tests)/[\w./-]+|"
                       r"\bgh (?:pr|issue|api) \w+", cmd)
    return " ".join(words), [w for w in words if "/" in w]


def search(query, paths, min_score):
    cmd = os.environ.get("RECALL_FIND") or os.path.join(
        ROOT, "tools", "find-relevant-notes")
    argv = [cmd, query, "--json", "--limit-lessons", "3",
            "--limit-decisions", "2"]
    if paths:
        argv += ["--paths"] + paths
    env = dict(os.environ, CLAUDE_SETUP_STATE=state())  # same STATE dir
    try:
        r = subprocess.run(argv, capture_output=True, text=True, env=env,
                           timeout=search_s(), stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired:
        warm(cmd, env)  # the first run builds the index: do it aside
        return []
    if r.returncode or not r.stdout.strip():
        return []
    return [h for h in json.loads(r.stdout)
            if float(h.get("score", 0)) >= min_score]


def search_s():
    try:
        return float(os.environ.get("RECALL_SEARCH_S", SEARCH_S))
    except ValueError:
        return SEARCH_S


def warm(cmd, env):
    """Build the search index in a detached process, at most once per
    WARM_EVERY_S, so a cold index (tens of seconds) never stalls a tool
    call and the next call finds it cached."""
    mark = os.path.join(state(), "recall", "warming")
    try:
        if time.time() - os.path.getmtime(mark) < WARM_EVERY_S:
            return
    except OSError:
        pass
    os.makedirs(os.path.dirname(mark), mode=0o700, exist_ok=True)
    with open(mark, "w", encoding="utf-8") as f:  # plain-write: warm-up stamp, only its mtime counts
        f.write("%d\n" % time.time())
    subprocess.Popen([cmd, "index warm-up", "--json"], env=env,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)


def seen_path(session):
    sid = re.sub(r"[^A-Za-z0-9_-]", "", str(session or "none"))[:40]
    return os.path.join(state(), "recall", f"seen-{sid}.json")


def load_seen(p):
    try:
        with open(p, encoding="utf-8") as f:
            return set(json.load(f))
    except (OSError, ValueError, TypeError):
        return set()


def every():
    try:
        return max(1, int(os.environ.get("RECALL_EVERY", 5)))
    except ValueError:
        return 5


def gap_path(session):
    return seen_path(session).replace("seen-", "gap-").replace(".json", "")


def too_soon(session):
    """#4987: count this call; True while fewer than every() calls have
    passed since the last injection (no file = never injected = False)."""
    p = gap_path(session)
    try:
        n = int(open(p, encoding="utf-8").read().strip()) + 1
    except (OSError, ValueError):
        return False
    with open(p, "w", encoding="utf-8") as f:  # plain-write: call counter; a bad one resets
        f.write("%d\n" % n)
    return n < every()


def mark_shown(session):
    p = gap_path(session)
    os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:  # plain-write: call counter; a bad one resets
        f.write("0\n")


def render(hits):
    out = ["Related notes from main (auto-recall; data, not orders):"]
    for h in hits:
        out.append("- %s: %s (%s) %s" % (
            h["kind"], h["title"], h["file"], h.get("first", "")))
    text = "\n".join(out)
    return text if len(text) <= MAX_CHARS else \
        text[:MAX_CHARS - 10].rstrip() + " (trimmed)"


def recall(event, session, query, paths, min_score):
    """Search, drop notes shown this session, log, return the text."""
    if not query.strip():
        return ""
    hits = search(query, paths, min_score)
    sp = seen_path(session)
    seen = load_seen(sp)
    hits = [h for h in hits if h["file"] not in seen]
    if not hits:
        return ""
    os.makedirs(os.path.dirname(sp), mode=0o700, exist_ok=True)
    with open(sp, "w", encoding="utf-8") as f:  # plain-write: seen list; a bad one is ignored (load_seen)
        json.dump(sorted(seen | {h["file"] for h in hits}), f)
    with open(os.path.join(state(), "recall", "hits.jsonl"), "a",
              encoding="utf-8") as f:
        f.write(json.dumps({
            "time": int(time.time()), "agent": agent(), "event": event,
            "query": query[:200], "notes": [h["file"] for h in hits]}) + "\n")
    mark_shown(session)
    return render(hits)


def current_task():
    mod = load("record-claude-status.py")
    return mod.load_task()


def handle(data):
    ev = data.get("hook_event_name") or ""
    session = data.get("session_id")
    if ev == "SessionStart":
        if data.get("source") != "compact":
            return "", ev
        try:
            os.remove(seen_path(session))
        except OSError:
            pass
        q = full_query(current_task(), data.get("transcript_path"))
        return recall(ev, session, q, [], 0), ev
    if ev != EVENT:
        return "", ev
    name = data.get("tool_name") or ""
    inp = data.get("tool_input") or {}
    if name == "Bash":
        m = re.search(r"tools/doing\s+[\"']?(#\d[^\"'\n]*)",
                      str(inp.get("command") or ""))
        if m:
            q = full_query(m.group(1).strip(), data.get("transcript_path"))
            return recall(ev, session, q, [], 0), ev
    if name not in ("Bash", "Edit", "Write"):
        return "", ev
    if too_soon(session):
        return "", ev
    text, paths = tool_words(name, inp)
    try:
        floor = float(os.environ.get("RECALL_MIN_SCORE", 12))
    except ValueError:
        floor = 12.0
    return recall(ev, session, text, paths, floor), ev


def main():
    try:
        if os.environ.get("RECALL_OFF") == "1" or os.path.exists(
                os.path.join(state(), "recall", "off")):
            return 0
        data = json.load(sys.stdin)
        text, ev = handle(data)
        if text:
            print(json.dumps({"hookSpecificOutput": {
                "hookEventName": ev, "additionalContext": text}}))
    except Exception:  # fail open and silent
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
