#!/usr/bin/env python3
"""Build the social secretary "Today" list once a day (#191 phase 3).

Reads NOTES_DIR (one .md per friend) and writes STATE_DIR/today.json:
who is due for a talk and which dates are in the next 14 days. The page
(serve-social-secretary.py) shows that file. Page only: no push, no email
(#191 answer 2). Run by the clock job social-secretary-today; safe to run by hand.
Exit 0 = written (or both dirs unset: "not set up here"), 2 = bad setup (message on stderr).
Master log (#2981, part of #1728): social-secretary.built (level 1 when the
due list changed, level 0 = no line) and social-secretary.failed (level 2:
bad setup or a build error). Best effort: a missing or failing tools/master-log
changes nothing. Env MASTER_LOG_CMD replaces the command (tests).
"""
import datetime as dt
import json
import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import friends as F  # noqa: E402


def master_log(kind, level, subject, msg):
    """One master-log line, best effort; level 0 writes nothing."""
    if level < 1:
        return
    cmd = os.environ.get("MASTER_LOG_CMD") or str(
        Path(__file__).resolve().parents[2] / "tools" / "master-log")
    try:
        subprocess.run([cmd, "add", "social-secretary", kind, str(level), subject, msg[:200]],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def old_due(state_dir):
    try:
        return json.loads(Path(state_dir, "today.json").read_text()).get("due")
    except (OSError, ValueError, AttributeError):
        return None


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
    if not notes and not state:  # not set up on this host: not a failure, no log call
        print("build-today-list: not set up here (NOTES_DIR and STATE_DIR unset)")
        return 0
    if not notes or not Path(notes).is_dir() or not state or not Path(state).is_dir():
        print("build-today-list: NOTES_DIR and STATE_DIR must be folders", file=sys.stderr)
        master_log("social-secretary.failed", 2, "setup", "NOTES_DIR and STATE_DIR must be folders")
        return 2
    day = os.environ.get("TODAY")  # tests only: pretend it is this day
    today = dt.date.fromisoformat(day) if day else dt.date.today()
    before = old_due(state)
    try:
        d = build(notes, state, today)
    except Exception as e:  # noqa: BLE001 -- log, then fail as before
        master_log("social-secretary.failed", 2, "build", f"build failed: {type(e).__name__}: {e}")
        raise
    changed = d["due"] != before
    master_log("social-secretary.built", 1 if changed and d["due"] else 0, "today",
               f"today list changed: {len(d['due'])} due ({d['date']})")
    print(f"today.json: {len(d['due'])} due, {len(d['dates'])} dates ({d['date']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
