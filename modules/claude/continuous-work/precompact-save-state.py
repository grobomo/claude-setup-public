#!/usr/bin/env python3
"""PreCompact hook (#4745, dl-dad06338): save a short state note and set
the restart-wanted mark, so the next stop can hand off and restart.
Hook input (stdin JSON) has trigger (manual|auto), session_id,
transcript_path. Docs: https://code.claude.com/docs/en/hooks (PreCompact).
Writes STATE_DIR/precompact-state.md and STATE_DIR/restart-wanted.
Never blocks the compaction: always exit 0, no output.
"""
import json, os, sys, time


def main():
    try:
        d = json.load(sys.stdin)
        if not isinstance(d, dict):
            d = {}
    except ValueError:
        d = {}
    st = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
    try:
        os.makedirs(st, exist_ok=True)
        now = time.strftime("%Y-%m-%d %H:%M:%S")
        with open(os.path.join(st, "precompact-state.md"), "w", encoding="utf-8") as f:
            f.write("# State before compaction (%s)\ntrigger: %s\nsession: %s\ntranscript: %s\n" % (
                now, str(d.get("trigger", ""))[:20], str(d.get("session_id", ""))[:60],
                str(d.get("transcript_path", ""))[:300]))
        mark = os.path.join(st, "restart-wanted")
        if not os.path.exists(mark):
            with open(mark, "w", encoding="utf-8") as f:
                f.write("%s PreCompact (%s)\n" % (now, str(d.get("trigger", ""))[:20]))
            with open(os.path.join(st, "restart-wanted.log"), "a", encoding="utf-8") as f:
                f.write("%d PreCompact hook\n" % time.time())
    except OSError:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
