#!/usr/bin/env python3
"""#4797 (part of #1728): session facts alarm for a user-priority
delegate key with no card after 60 min.
usage: user-key-facts.py [STATE_DIR]
Prints one line per such key (at most 3):
  - user key no card: KEY N min (ALARM: file it now, tools/delegate --help)
Reuses p0_step.cardless_user_keys on the feed file named by
STATE_DIR/planner-feed.path (STATE_DIR = $PLANNER_STATE_DIR, else
~/.local/state/planner-run); age limit 1 h (P0_STEP_USER_AGE_H). Local
files only; no gh call (the feed already leaves out a key a card title
names). A missing file prints nothing. Never fails: exit 0."""
import json
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "runner"))


def main():
    d = (sys.argv[1] if len(sys.argv) > 1 else "") \
        or os.environ.get("PLANNER_STATE_DIR") \
        or os.path.expanduser("~/.local/state/planner-run")
    try:
        import p0_step
        with open(os.path.join(d, "planner-feed.path"),
                  encoding="utf-8") as f:
            feed = f.read().strip()
        now = time.time()
        keys = p0_step.cardless_user_keys(
            feed, os.path.join(d, "p0-step-claims.jsonl"), "", now, "",
            int(os.environ.get("P0_STEP_MAX_CLAIMS") or 2))
        age = {}
        with open(feed, encoding="utf-8", errors="replace") as f:
            for ln in f:
                try:
                    r = json.loads(ln)
                except ValueError:
                    continue
                if isinstance(r, dict) and isinstance(r.get("t"), (int, float)):
                    age.setdefault(r.get("key"), r["t"])
        for k, _ in keys[:3]:
            if k in age:
                print(f"- user key no card: {k} {int((now - age[k]) / 60)}"
                      " min (ALARM: file it now, it has waited over 60 min)")
    except Exception:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
