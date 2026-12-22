"""Hub events file for tools/phase5-measure (#2151, part of #1728).

phase5-measure reads one JSON object per line {type, at, data}. This module
builds that file from what already exists:
  journal entries, task "phase5-events": entry type = event type, body =
      data, at = entry at. Units record facts (reply_sent, user_wait,
      user_done, switch_flip, break_glass, ...) with POST /journal.
  secretary-routed.log lines "TS routed item ID (kind) on #N to W":
      msg_in{key=ID} at TS (the inbound item the reply is measured from).
Re-running never duplicates: the file is merged with its old lines and each
distinct line is kept once, sorted by time. Written atomically.
Default path: STATE/phase5-events.jsonl (STATE = $STATE_DIR or
~/.local/state/claude-setup); $PHASE5_EVENTS overrides it.
"""
import calendar
import json
import os
import re
import time

JOURNAL_TASK = "phase5-events"
ROUTED_RX = re.compile(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ) routed item (\S+) ")


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")


def default_path():
    return os.environ.get("PHASE5_EVENTS") or os.path.join(state_dir(), "phase5-events.jsonl")


def from_journal(entries):
    return [{"type": e["type"], "at": int(e["at"]), "data": e.get("body") or {}}
            for e in entries if e.get("task") == JOURNAL_TASK]


def from_secretary_log(lines):
    out = []
    for l in lines:
        m = ROUTED_RX.match(l)
        if m:
            at = calendar.timegm(time.strptime(m.group(1), "%Y-%m-%dT%H:%M:%SZ"))
            out.append({"type": "msg_in", "at": at, "data": {"key": m.group(2)}})
    return out


def _line(e):
    return json.dumps(e, sort_keys=True, separators=(",", ":"))


def merge(old_lines, events):
    """Sorted, de-duplicated lines of old + new events."""
    seen = {_line(json.loads(l)) for l in old_lines if l.strip()}
    seen |= {_line(e) for e in events}
    return sorted(seen, key=lambda l: (json.loads(l)["at"], l))


def export(path, entries, log_lines):
    old = open(path, encoding="utf-8").read().splitlines() if os.path.exists(path) else []
    lines = merge(old, from_journal(entries) + from_secretary_log(log_lines))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("".join(l + "\n" for l in lines))
    os.replace(tmp, path)
    return len(lines)
