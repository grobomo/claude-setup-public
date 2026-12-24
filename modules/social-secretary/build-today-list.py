#!/usr/bin/env python3
"""Build the social secretary "Today" list once a day (#191 phase 3).

Reads NOTES_DIR (one .md per friend) and writes STATE_DIR/today.json:
who is due for a talk and which dates are in the next 14 days. The page
(serve-social-secretary.py) shows that file. Page only: no push, no email
(#191 answer 2). Run by the clock job social-secretary-today; safe to run by hand.
Exit 0 = written, 2 = bad setup (message on stderr).
"""
import datetime as dt
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import friends as F  # noqa: E402


def build(notes_dir, state_dir, today):
    data = F.today_payload(F.load_friends(notes_dir), today)
    out = Path(state_dir, "today.json")
    tmp = out.with_name(".today.json.tmp")
    tmp.write_text(json.dumps(data, indent=1) + "\n")
    os.replace(tmp, out)  # atomic: the page never reads half a file
    return data


def main():
    notes = os.environ.get("NOTES_DIR", "")
    state = os.environ.get("STATE_DIR", "")
    if not notes or not Path(notes).is_dir() or not state or not Path(state).is_dir():
        print("build-today-list: NOTES_DIR and STATE_DIR must be folders", file=sys.stderr)
        return 2
    day = os.environ.get("TODAY")  # tests only: pretend it is this day
    today = dt.date.fromisoformat(day) if day else dt.date.today()
    d = build(notes, state, today)
    print(f"today.json: {len(d['due'])} due, {len(d['dates'])} dates ({d['date']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
