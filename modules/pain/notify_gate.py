"""The one gate for messaging the user about pain (#1789, Phase 3 step 5).

usage (library): notify(call, case_id, text, say, tz) -> "sent" | "held"

Cap: CAP user messages per local day, counted on the hub clock. The count is
kept in the hub (messages to "pain.ledger"), never in a local file, so a
restart cannot reset it.
- Reserve first: each send writes a `user.notify_try` entry, then ranks itself
  among the day's tries in hub order. Rank <= CAP sends, a higher rank is held.
  Two responders cannot both take slot 3 (the hub orders the writes), and a
  crash after the try only under-sends. Never a 4th.
- Held cases get `user.notify_held`. The first pass of a later day sends one
  digest first (it uses 1 of that day's CAP), oldest held first, then the new
  case uses what is left. A digest is recorded as `user.notified` with the ids.
call(method, path, body) -> (status, json). say(text) sends to the user.
"""
import json, os, subprocess
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

CAP = 3
LEDGER = "pain.ledger"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")


def default_say(text):
    subprocess.run([os.path.join(ROOT, "tools", "secretary"), "say", text], check=True, timeout=120)


def day_start(now, tz):
    z = ZoneInfo(tz or os.environ.get("PAIN_TZ") or "UTC")
    local = datetime.fromtimestamp(now, z)
    return int(local.replace(hour=0, minute=0, second=0, microsecond=0).timestamp())


def _ledger(call):
    st, out = call("GET", "/messages?to=" + LEDGER, None)
    if st != 200:
        raise OSError("ledger read failed: %s" % st)
    return [dict(m, body=json.loads(m["body"])) for m in out["messages"]]


def _write(call, typ, body):
    st, m = call("POST", "/messages", {"to": LEDGER, "type": typ, "body": json.dumps(body)})
    if st != 201:
        raise OSError("ledger write failed: %s" % st)
    return m


def _try(call, start, body):
    """Reserve a slot. True when this try is within the day's CAP."""
    mine = _write(call, "user.notify_try", body)
    tries = [m for m in _ledger(call) if m["type"] == "user.notify_try" and m["at"] >= start]
    return [m["id"] for m in tries].index(mine["id"]) < CAP


def pending(ledger, start):
    """Case ids held on an earlier day and not yet in a digest, oldest first."""
    done = {c for m in ledger if m["type"] == "user.notified" for c in m["body"].get("digested", [])}
    return [m["body"]["case"] for m in ledger
            if m["type"] == "user.notify_held" and m["at"] < start and m["body"]["case"] not in done]


def notify(call, case_id, text, say=default_say, tz=None):
    st, out = call("GET", "/time", None)
    start = day_start(out["now"], tz)
    old = pending(_ledger(call), start)
    if old and _try(call, start, {"kind": "digest"}):
        say("Held pain alerts from earlier (%d): %s" % (len(old), ", ".join(old)))
        _write(call, "user.notified", {"kind": "digest", "digested": old})
    if _try(call, start, {"kind": "case", "case": case_id}):
        say(text)
        _write(call, "user.notified", {"kind": "case", "case": case_id})
        return "sent"
    _write(call, "user.notify_held", {"case": case_id})
    return "held"
