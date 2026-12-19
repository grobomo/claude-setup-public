"""refresh_slot: the one refresh slot the merge sweep and hand-merge-pr share (#1563, #1357).

Every gh pr update-branch restarts a PR's CI, and only one behind PR can
merge next, so only one PR is refreshed at a time. The slot is the
"refresh" entry in the sweep's state file (merge-sweep.json):
  {"pr": N, "head_before": SHA, "head_after": SHA or "", "at": EPOCH, "count": K}

  holder(rec, n, pr, now)  the PR (str) holding the slot for PR n, or ""
                           (pr: the holder's open-PR dict, None if it is
                           merged or closed; may fill head_after)
  take(n, head, count)     write the record after a successful update
  read()                   the record from disk, or None
  pending(pr)              True while a check of the PR still runs
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from atomic_write import write_atomic  # noqa: E402

KEY = "refresh"


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser(
            "~/.local/state"), "claude-setup")


def path():
    return os.path.join(state_dir(), "merge-sweep.json")


def _load():
    try:
        with open(path(), encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def read():
    s = _load().get(KEY)
    return s if isinstance(s, dict) else None


def pending(pr):
    for c in pr.get("statusCheckRollup") or []:
        if "status" in c or c.get("__typename") == "CheckRun":
            if c.get("status") not in (None, "COMPLETED"):
                return True
        elif c.get("state") in ("PENDING", "EXPECTED"):
            return True
    return False


def holder(s, n, pr, now=None):
    """The PR (str) holding the slot for PR n, or "" if it is free.
    Frees when the holder is merged or closed (pr None), its new CI
    finished, a worker pushed over the refreshed head, or after
    SLOT_MAX_MIN (90) minutes."""
    if not isinstance(s, dict) or s.get("pr") in (None, n, str(n)):
        return ""
    age = (time.time() if now is None else now) - float(s.get("at") or 0)
    if pr is None or age > 60 * float(os.environ.get("SLOT_MAX_MIN") or "90"):
        return ""
    head = pr.get("headRefOid") or ""
    if head == s.get("head_before"):
        return s["pr"]  # GitHub has not made the new head yet
    if not s.get("head_after"):
        s["head_after"] = head  # first look at the refreshed head
    if head != s["head_after"] or not pending(pr):
        return ""
    return s["pr"]


def newer(a, b):
    """The record with the later take time (a or b may be None)."""
    if not isinstance(b, dict):
        return a
    if not isinstance(a, dict):
        return b
    return b if float(b.get("at") or 0) > float(a.get("at") or 0) else a


def take(n, head, count=1, now=None):
    """Write the slot for PR n (read-modify-write of the state file)."""
    d = _load()
    d[KEY] = {"pr": n, "head_before": head, "head_after": "",
              "at": int(time.time() if now is None else now),
              "count": count}
    os.makedirs(state_dir(), mode=0o700, exist_ok=True)
    write_atomic(path(), json.dumps(d))
    return d[KEY]
