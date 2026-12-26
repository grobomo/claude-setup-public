"""Replies live path, hub side (rebuild Phase 5-8 part 1, #1872, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, step 8. Three parts:
  reply_task(hub, comment, now)   one hub reply task per inbound comment.
      Idempotency-Key "reply-ID": a replay returns the same task, creates none.
      Start by +10 min, due +30 min (in the payload; a deadline row too).
  send_reply(...)                 the real outbox (modules/runner/outbox.py).
      The switch is read at WRITE time, on every call: only "new" (or
      "retired") writes. "old" and "shadow" write nothing here (the shadow
      draft is modules/phase5/replies_shadow.py's job, to its own dir).
  report_tasks(hub, now)          one reporter task per slot of a report with "at"
      in report-tasks.json (key report-NAME-SLOT; card MS, #1728).
  wake_dispatch(hub, after, run_pass)  a Wake tap (the comms app writes a
      journal entry, task "wake": modules/comms-app/hub_wake.py) starts one
      dispatch pass at once, only when the switch is new (#1879).
Hub client: HubClient talks HTTP over the hub's Unix socket (contract:
modules/hub/contract/hub-api.json). Tests inject a fake with the same post().
Run by tools/run-phase5-shadow-tick (timer, #2150) in shadow only.
"""
import datetime as dt
import http.client
import importlib.util
import json
import os
import socket
import sys as _sys
from zoneinfo import ZoneInfo
_sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token and socket (#2649)

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, *path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(_HERE, *path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cutover = _load("cutover", "..", "cutover", "cutover.py")
outbox = _load("outbox", "..", "runner", "outbox.py")

PAIR = "replies"
START_AFTER = 10 * 60
DUE_AFTER = 30 * 60
MAX_SLOT_AGE = 60 * 60  # an older slot makes no task
REPORT_TASKS = os.path.join(_HERE, "report-tasks.json")


class HubClient:
    """post(path, body, key) -> (status, json) over the hub's Unix socket."""

    def __init__(self, sock, token=None):
        """token overrides the account token (client_env.token(), read per call)."""
        self.sock, self.token = sock, token

    def get(self, path):
        return self.post(path, None, method="GET")

    def post(self, path, body, key=None, method="POST"):
        sock = self.sock

        class C(http.client.HTTPConnection):
            def connect(c):
                c.sock = socket.socket(socket.AF_UNIX)
                c.sock.settimeout(10)
                c.sock.connect(sock)
        h = {"X-Agent-Token": self.token or client_env.token(), "Content-Type": "application/json"}
        if key:
            h["Idempotency-Key"] = key
        c = C("localhost")
        try:
            c.request(method, path, body=None if body is None else json.dumps(body), headers=h)
            r = c.getresponse()
            return r.status, json.loads(r.read() or b"{}")
        finally:
            c.close()


def reply_task(hub, comment, now):
    """The hub reply task for one inbound comment {"id", "repo", "number", "text"}.
    Returns the hub's Task. Same comment twice: the same task (idempotent)."""
    cid = str(comment["id"])
    payload = {"item": cid, "repo": comment.get("repo", ""), "number": comment.get("number", 0),
               "start_by": now + START_AFTER, "due_at": now + DUE_AFTER, "role": "secretary"}
    st, task = hub.post("/tasks", {"title": "reply to item " + cid, "payload": payload},
                        key="reply-" + cid)
    if st not in (200, 201):
        raise RuntimeError("hub refused the reply task: %s" % st)
    st, _ = hub.post("/deadlines", {"due_at": now + DUE_AFTER, "task_id": task["id"],
                                    "note": "reply to item " + cid}, key="reply-dl-" + cid)
    if st not in (200, 201):
        raise RuntimeError("hub refused the deadline: %s" % st)
    return task


def end_reply_deadline(hub, cid, now):
    """The reply to item cid was handled: fire its hub deadline so the clock
    tick stops checking it (#2683). Same key as reply_task, so the post finds
    the stored deadline (idempotent). Fired already (409) is fine."""
    st, d = hub.post("/deadlines", {"due_at": now + DUE_AFTER, "note": "reply to item %s" % cid},
                     key="reply-dl-%s" % cid)
    if st not in (200, 201):
        raise RuntimeError("hub refused the deadline: %s" % st)
    st, _ = hub.post("/deadlines/%s/fire" % d["id"], {}, key="reply-dl-fire-%s" % cid)
    if st not in (200, 201, 409):
        raise RuntimeError("hub refused to end the deadline: %s" % st)


def close_late_cases(hub, task_ids, done_items=()):
    """Close open deadline-late cases of these reply tasks (handled items).
    Also close a case whose reply task's item (payload "item", read with
    GET /tasks/ID) is in done_items, whatever its age (#2688): the case
    text is not parsed. A case of an open item stays."""
    ids = set(task_ids)
    done = {str(i) for i in done_items}
    if not ids and not done:
        return 0
    st, body = hub.get("/cases")
    if st != 200:
        raise RuntimeError("hub refused the case list: %s" % st)
    n = 0
    for c in body.get("cases", []):
        if c.get("kind") != "deadline-late" or c.get("state") == "closed" or not c.get("task_id"):
            continue
        if c["task_id"] not in ids and not _task_item_done(hub, c["task_id"], done):
            continue
        st, _ = hub.post("/cases/%s/close" % c["id"], {"resolution": "item handled; deadline ended"},
                         key="reply-case-close-%s" % c["id"])
        if st not in (200, 201, 409):
            raise RuntimeError("hub refused to close the case: %s" % st)
        n += 1
    return n


def _task_item_done(hub, task_id, done):
    """True if this task is a reply task whose item is in done."""
    if not done:
        return False
    st, t = hub.get("/tasks/%s" % task_id)
    if st != 200:
        return False  # unknown task: keep the case
    p = (t or {}).get("payload") or {}
    return p.get("role") == "secretary" and str(p.get("item", "")) in done


def send_reply(outbox_dir, task_id, step, text, post, lookup, state=None):
    """Write one reply through the real outbox, only if the switch is new NOW.
    Returns "skipped" (nothing written) or outbox.send's "posted"/"found"/"already"."""
    if not cutover.is_new(PAIR, state):  # checked here, at write time, every call
        return "skipped"
    return outbox.send(outbox_dir, task_id, step, text, post, lookup)


def load_reports(path=REPORT_TASKS):
    with open(path) as f:
        return json.load(f)["reports"]


def _last_slot(now, at):
    """Newest slot (epoch seconds) <= now for an "at" entry, or None.
    Copied from last_slot in modules/claude/weekly-report/run-weekly-report.py
    (not imported). Raises on a bad "at"."""
    tz = ZoneInfo(at["tz"])
    days = at.get("weekdays")
    hours = list(range(24)) if at.get("hourly") else at.get("hours")
    if not hours or not all(isinstance(h, int) and 0 <= h < 24 for h in hours):
        raise ValueError("bad at.hours: %r" % (hours,))
    if days is not None and not all(isinstance(d, int) and 1 <= d <= 7 for d in days):
        raise ValueError("bad at.weekdays: %r" % (days,))
    t = dt.datetime.fromtimestamp(now, tz)
    for back in range(9):
        d = (t - dt.timedelta(days=back)).date()
        if days and d.isoweekday() not in days:
            continue
        for h in sorted(hours, reverse=True):
            s = dt.datetime(d.year, d.month, d.day, h, tzinfo=tz)
            if s <= t:
                return int(s.timestamp())
    return None


def report_tasks(hub, now, path=REPORT_TASKS):
    """One reporter task per slot, for each report with "at" (card MS, #1728).
    The newest slot at or before now, if at most 60 min old. Key
    report-NAME-SLOT (SLOT in epoch seconds): a second call in the same slot
    makes no new task. Due SLOT + DUE_AFTER. A report with no "at" gets none.
    A bad "at" raises before any post."""
    plan = []
    for r in load_reports(path):
        if "at" not in r:
            continue
        slot = _last_slot(now, r["at"])
        if slot is not None and now - slot <= MAX_SLOT_AGE:
            plan.append((r, slot))
    out = []
    for r, slot in plan:
        st, t = hub.post("/tasks", {"title": "report " + r["name"],
                                    "payload": dict(r, role="reporter", slot=slot,
                                                    due_at=slot + DUE_AFTER)},
                         key="report-%s-%d" % (r["name"], slot))
        if st not in (200, 201):
            raise RuntimeError("hub refused report task %s: %s" % (r["name"], st))
        out.append(t)
    return out


WAKE_TASK = "wake"  # modules/comms-app/hub_wake.py TASK


def wake_dispatch(hub, after, run_pass, state=None):
    """One look at the hub events after cursor `after`. If a Wake tap's
    journal entry is among them and the switch is new, call run_pass()
    once (a dispatch pass). Returns (new cursor, True if a pass ran).
    Under old or shadow the cursor moves on and nothing runs: the old
    wake path (wake-request file) owns the tap then."""
    st, doc = hub.get("/events?after=%d" % after)
    if st != 200:
        return after, False
    evs = doc.get("events", [])
    if not evs:
        return after, False
    cur = max(e["id"] for e in evs)
    added = {(e.get("data") or {}).get("entry_id") for e in evs if e["type"] == "journal.added"}
    if not added or not cutover.is_new(PAIR, state):
        return cur, False
    st, j = hub.get("/journal?task=" + WAKE_TASK)
    if st != 200 or not added & {e["id"] for e in j.get("entries", [])}:
        return cur, False
    run_pass()
    return cur, True
