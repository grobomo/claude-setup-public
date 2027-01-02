"""Worker-status reader shared by the comms app and the office
watchdog (#4989): one reader, one threshold, so the watchdog raises
the same symptom the app shows (lesson 1116)."""
import json
import os
import time

HIST_TAIL = 65536  # #812: bytes read from the end of router-history.jsonl
QUIET_S = 600  # #812: a workers row older than 10 min = router quiet


def last_workers_row(state):
    """The LAST row with a "workers" dict in STATE/router-history.jsonl
    (tail read; other row kinds and a cut first line are skipped).
    Missing file or no such row -> None."""
    try:
        with open(os.path.join(state, "router-history.jsonl"), "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - HIST_TAIL))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return None
    for ln in reversed(lines):
        try:
            row = json.loads(ln)
        except ValueError:
            continue
        if isinstance(row, dict) and isinstance(row.get("workers"), dict):
            return row
    return None


def router_quiet(row, now=None):
    """"router quiet since HH:MM" when the row is older than QUIET_S,
    else "". The app puts it on every worker row; the watchdog alarms
    on it. A row with no usable time -> ""."""
    try:
        t = float(row["time"])
    except (TypeError, KeyError, ValueError):
        return ""
    if (now or time.time()) - t > QUIET_S:
        return "router quiet since " + time.strftime("%H:%M", time.localtime(t))
    return ""
