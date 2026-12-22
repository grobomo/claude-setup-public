"""Record moves into and out of the board column "Pending approval" (#2168).

No local file kept both times: board-snapshot.txt has only the current column
and board-prior.json only the pre-focus column of a card pulled into Now. So
the two writers of the snapshot (tools/board snapshot_set and the wake script's
full list) call log_moves(old, new, path) before replacing it. It compares the
two snapshots and appends one JSON line per change:
  {"card": N, "column": "Pending approval", "move": "enter"|"leave", "at": T}
No GitHub call. Never raises (a log failure must not break a board move).
events_export.from_pending_moves turns the lines into user_wait / user_done.
"""
import json
import re
import time

COLUMN = "Pending approval"
LINE_RX = re.compile(r"^#(\d+) \[([^\]]*)\]")


def waiting(text):
    """Set of card numbers in the column, from snapshot text."""
    return {int(m.group(1)) for m in map(LINE_RX.match, (text or "").splitlines())
            if m and m.group(2) == COLUMN}


def log_moves(old, new, path, now=None):
    """Append enter/leave lines for the difference old -> new; return count."""
    try:
        at = int(time.time() if now is None else now)
        a, b = waiting(old), waiting(new)
        rows = [{"card": n, "column": COLUMN, "move": m, "at": at}
                for m, s in (("leave", sorted(a - b)), ("enter", sorted(b - a))) for n in s]
        if rows:
            with open(path, "a", encoding="utf-8") as f:
                f.write("".join(json.dumps(r, sort_keys=True) + "\n" for r in rows))
        return len(rows)
    except (OSError, ValueError, TypeError):
        return 0
