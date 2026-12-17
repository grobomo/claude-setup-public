#!/usr/bin/env python3
"""Write a readable summary of the current Claude session (session state).

Reads the last N lines of the session transcript (JSONL) backwards, keeps
what a fresh session needs (user messages, Claude's text, one-line tool
summaries with short results, compaction marks), drops noise (hook text,
tool output bodies, thinking), masks secrets, forces ASCII, and writes
~/.local/state/claude-setup/session-state.md. The start hook shows its end.

Ported from the user's context-reset (new_session.py: _tail_lines,
_parse_and_render_tail); clutter for Windows tabs left out.

Usage: write-session-state.py [--transcript FILE] [--out FILE]
                              [--lines 2000] [--max-chars 24000]
Default transcript: newest *.jsonl in ~/.claude/projects/<project folder>/.
"""
import argparse
import glob
import gzip
import json
import os
import re
import sys
from datetime import datetime

STATE = os.path.expanduser("~/.local/state/claude-setup")

NOISE = [  # user-role texts that are hook/system output, not the user
    re.compile(r"^Stop hook feedback:", re.M),
    re.compile(r"^KEEP WORKING\. Assume the user is away"),
    re.compile(r"^SESSION FACTS \("),
    re.compile(r"^<task-notification>"),
    re.compile(r"^\[SYSTEM NOTIFICATION"),
    re.compile(r"^(Session \(re\)started|Fresh session started) by start-claude-work"),
    re.compile(r"^## Context Usage"),  # /context output, stored as a user message
    re.compile(r"^<(command-name|command-message|local-command-stdout)>"),
]

SECRETS = [
    (re.compile(r"gh[pousr]_[A-Za-z0-9]{20,}"), "[GITHUB-TOKEN]"),
    (re.compile(r"github_pat_[A-Za-z0-9_]{20,}"), "[GITHUB-TOKEN]"),
    (re.compile(r"sk-ant-[A-Za-z0-9_\-]{10,}"), "[ANTHROPIC-KEY]"),
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?-----END [A-Z ]*PRIVATE KEY-----", re.S), "[PRIVATE-KEY]"),
]


def tail_lines(path, max_lines=500, chunk=65536):
    """Last max_lines non-empty lines, reading backwards (no full load)."""
    if path.endswith(".gz"):  # gzipped by clean-claude-scratch (#1045)
        try:
            with gzip.open(path, "rb") as f:
                rows = [r for r in f.read().split(b"\n") if r.strip()]
        except (OSError, EOFError):
            return []
        return [r.decode("utf-8", "replace") for r in rows[-max_lines:]]
    lines, size = [], os.path.getsize(path)
    with open(path, "rb") as f:
        rest, off = b"", size
        while off > 0 and len(lines) < max_lines:
            n = min(chunk, off); off -= n
            f.seek(off)
            parts = (f.read(n) + rest).split(b"\n")
            rest = parts[0]
            for p in reversed(parts[1:]):
                if p.strip():
                    lines.append(p.decode("utf-8", "replace"))
                    if len(lines) >= max_lines:
                        break
        if rest.strip() and len(lines) < max_lines:
            lines.append(rest.decode("utf-8", "replace"))
    return list(reversed(lines))


def clean(text):
    for pat, repl in SECRETS:
        text = pat.sub(repl, text)
    return text.encode("ascii", "replace").decode("ascii")


def short(text, n):
    text = " ".join(text.split())
    return text if len(text) <= n else text[: n - 3] + "..."


def tool_summary(name, inp):
    if name in ("Write", "Read", "Edit"):
        return f"{name} {inp.get('file_path', '?')}"
    if name == "Bash":
        return "$ " + short(inp.get("command", ""), 100)
    if name in ("WebSearch",):
        return f"WebSearch: {inp.get('query', '?')}"
    if name in ("WebFetch",):
        return f"WebFetch: {inp.get('url', '?')[:80]}"
    if name in ("Agent", "Task"):
        return "Agent: " + short(inp.get("description", inp.get("prompt", "?")), 70)
    if name == "Skill":
        return f"Skill: {inp.get('skill', '?')}"
    if name.startswith("mcp__"):
        return "MCP " + "/".join(name.split("__")[1:3])
    return f"{name}()"


def render(jsonl_lines, max_chars=24000):
    records, results = [], {}
    for line in jsonl_lines:
        try:
            d = json.loads(line)
        except (ValueError, TypeError):
            continue
        records.append(d)
        c = (d.get("message") or {}).get("content")
        if d.get("type") == "user" and isinstance(c, list):
            for b in c:
                if isinstance(b, dict) and b.get("type") == "tool_result":
                    rc = b.get("content", "")
                    if isinstance(rc, list):
                        rc = "\n".join(x.get("text", "") for x in rc if isinstance(x, dict))
                    results[b.get("tool_use_id", "")] = str(rc).strip()

    turns = []
    for d in records:
        if d.get("type") == "system" and d.get("subtype") == "compact_boundary":
            turns.append("=== context compacted here ===\n")
            continue
        if d.get("type") == "queue-operation" and d.get("operation") == "enqueue":
            # user message typed while Claude was working (recorded when queued)
            text = str(d.get("content") or "").strip()
            if text and not any(p.search(text) for p in NOISE):  # task notices are queued too
                d = {"type": "user", "timestamp": d.get("timestamp", ""),
                     "message": {"content": [{"type": "text", "text": "(sent while Claude worked) " + text}]}}
        if d.get("type") not in ("user", "assistant"):
            continue
        content = (d.get("message") or {}).get("content", [])
        if isinstance(content, str):
            content = [{"type": "text", "text": content}]
        role = "User" if d["type"] == "user" else "Claude"
        ts = d.get("timestamp", "")
        try:
            ts = datetime.fromisoformat(ts.replace("Z", "+00:00")).strftime("%H:%M")
        except ValueError:
            ts = ""
        parts = []
        for b in content:
            if not isinstance(b, dict):
                continue
            t = b.get("type")
            if t == "text":
                text = re.sub(r"<system-reminder>.*?</system-reminder>", "", b.get("text", ""), flags=re.S).strip()
                if not text or (role == "User" and any(p.search(text) for p in NOISE)):
                    continue
                parts.append(text if len(text) <= 1500 else text[:1500] + " [...]")
            elif t == "tool_use":
                r = results.get(b.get("id", ""), "")
                s = "  [" + tool_summary(b.get("name", "?"), b.get("input") or {}) + "]"
                parts.append(s + (" -> " + short(r, 160) if r else ""))
            # thinking, tool_result (shown with its tool_use), images: skipped
        if parts:
            if turns and isinstance(turns[-1], list) and turns[-1][0] == role:
                turns[-1][2].extend(parts)  # same speaker continues: one block
            else:
                turns.append([role, ts, parts])

    if not turns:
        return ""
    user = [t for t in turns if isinstance(t, list) and t[0] == "User"][-5:]
    head = "## User's last messages (newest last)\n\n" + "\n".join(
        f"[{t[1]}] " + " / ".join(t[2]) + "\n" for t in user) + "\n## Recent activity\n\n"
    text = "\n".join(t if isinstance(t, str) else
                     f"--- {t[0]}{' [' + t[1] + ']' if t[1] else ''} ---\n" + "\n".join(t[2]) + "\n"
                     for t in turns)
    budget = max(1000, max_chars - len(head))
    if len(text) > budget:  # keep the newest part: that is what comes next
        text = "[... older part cut ...]\n" + text[-budget:]
    return clean(head + text)


def newest_transcript():
    """Newest transcript (by change time) among the project folders of
    $CLAUDE_PROJECT_DIR or the current folder and all its parents. (Taking
    only the nearest folder is wrong: an old session started in a subfolder
    has its own transcript folder.)"""
    d = os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()
    files = []
    while True:
        folder = os.path.expanduser("~/.claude/projects/" + re.sub(r"[^A-Za-z0-9]", "-", d))
        files += glob.glob(os.path.join(folder, "*.jsonl"))
        files += glob.glob(os.path.join(folder, "*.jsonl.gz"))
        if d in ("/", ""):
            break
        d = os.path.dirname(d)
    return max(files, key=os.path.getmtime) if files else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--transcript")
    ap.add_argument("--out", default=os.path.join(STATE, "session-state.md"))
    ap.add_argument("--lines", type=int, default=2000)
    ap.add_argument("--max-chars", type=int, default=24000)
    a = ap.parse_args()
    src = a.transcript or newest_transcript()
    if not src or not os.path.isfile(src):
        print("no transcript found", file=sys.stderr)
        return 1
    body = render(tail_lines(src, a.lines), a.max_chars)
    os.makedirs(os.path.dirname(a.out), exist_ok=True)
    head = (f"# Session state ({datetime.now().astimezone().strftime('%Y-%m-%d %H:%M %Z')})\n"
            f"From the last {a.lines} transcript lines of {os.path.basename(src)}.\n\n")
    with open(a.out, "w", encoding="ascii") as f:
        f.write(head + body)
    print(f"wrote {a.out} ({len(head + body)} chars)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
