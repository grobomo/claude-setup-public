#!/usr/bin/env python3
"""Token monitor (#4745, dl-dad06338, part of #1728). Plain script, no AI.

Reads the newest manager transcript (JSONL) and writes the mark file
STATE_DIR/restart-wanted when 2+ compactions (rows with subtype
compact_boundary) fall in the last 60 min, or the last assistant usage
is near the compaction point. One row per new mark goes to
STATE_DIR/restart-wanted.log. The mark is only a signal: the Stop-hook
side that acts on it is a later card.
Usage: watch-session-tokens.py [TRANSCRIPT]   (default: newest *.jsonl
under TRANSCRIPT_DIR or ~/.claude/projects/<project dir>)
Env: STATE_DIR, TRANSCRIPT_DIR, WST_NOW (epoch, tests),
WST_MAX_COMPACTIONS (2), WST_WINDOW_MIN (60), WST_CONTEXT_LIMIT (150000).
Format source: transcript rows are written by Claude Code (from memory,
not a documented API: a missing field means "no signal", never a crash).
"""
import glob, json, os, sys, time
from datetime import datetime

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
from atomic_write import write_atomic


def ts(v):
    try:
        return datetime.fromisoformat(v.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError):
        return None


def scan(path):
    """-> (list of compaction epochs, last context size in tokens)."""
    comps, ctx = [], 0
    try:
        f = open(path, encoding="utf-8", errors="replace")
    except OSError:
        return comps, ctx
    with f:
        for ln in f:
            try:
                r = json.loads(ln)
            except ValueError:
                continue
            if not isinstance(r, dict):
                continue
            if r.get("subtype") == "compact_boundary":
                t = ts(r.get("timestamp"))
                if t:
                    comps.append(t)
            u = (r.get("message") or {}).get("usage") if isinstance(r.get("message"), dict) else None
            if isinstance(u, dict) and not r.get("isSidechain"):
                try:
                    ctx = sum(int(u.get(k) or 0) for k in (
                        "input_tokens", "cache_creation_input_tokens",
                        "cache_read_input_tokens"))
                except (TypeError, ValueError):
                    pass
    return comps, ctx


def newest(d):
    fs = glob.glob(os.path.join(d, "*.jsonl"))
    return max(fs, key=os.path.getmtime) if fs else None


def main(argv):
    st = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
    path = argv[1] if len(argv) > 1 else None
    if not path:
        d = os.environ.get("TRANSCRIPT_DIR") or os.path.expanduser(
            "~/.claude/projects/" + os.getcwd().replace("/", "-"))
        path = newest(d)
    if not path:
        return 0
    now = float(os.environ.get("WST_NOW") or time.time())
    win = float(os.environ.get("WST_WINDOW_MIN", 60)) * 60
    lim = int(os.environ.get("WST_MAX_COMPACTIONS", 2))
    cap = int(os.environ.get("WST_CONTEXT_LIMIT", 150000))
    comps, ctx = scan(path)
    recent = [t for t in comps if 0 <= now - t <= win]
    why = ""
    if len(recent) >= lim:
        why = "%d compactions in %d min" % (len(recent), win // 60)
    elif ctx >= cap:
        why = "context %d tokens (limit %d)" % (ctx, cap)
    if not why:
        return 0
    os.makedirs(st, exist_ok=True)
    mark = os.path.join(st, "restart-wanted")
    if os.path.exists(mark):
        return 0  # one log row per restart: the mark is cleared by the restart
    write_atomic(mark, "%s %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(now)), why))
    with open(os.path.join(st, "restart-wanted.log"), "a", encoding="utf-8") as f:
        f.write("%s %s (%s)\n" % (int(now), why, os.path.basename(path)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
