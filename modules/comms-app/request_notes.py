"""request_notes.py: requests routed from one chat as sticky notes
with full history (#4866, dl-33c0aa1b; data as in #3888).

notes(db, items, state_fn, now) -> list of dicts, one per secretary
item routed from the chat (chat-watch.json "items"):
  id, title, state (state_fn(status, note)), open (bool), result,
  late (open and waiting longer than LATE_MIN), history.
history is [{at, what}] oldest first: sent (created + body), given to
Claude (given_at), each answer Claude posted (outbox), closed
(closed_at + result). Read-only; a missing row is "waiting".
A closed item with no card, issue or dl- key says "closed, no result"
(until dl-02358a75 records results), never a bare "closed".
"""
import calendar
import re
import time

LATE_MIN = 60                            # open this long: flagged late
TEXT_MAX = 600                           # chars of body / answer shown


def _ts(s):
    try:
        return calendar.timegm(time.strptime(s or "", "%Y-%m-%dT%H:%M:%SZ"))
    except ValueError:
        return None


def _trim(s, n=TEXT_MAX):
    s = " ".join((s or "").split())
    return s if len(s) <= n else s[:n - 3] + "..."


def result(status, note, issue):
    """Closed-request result text; '' while the request is open."""
    if status not in ("done", "deferred"):
        return ""
    note = " ".join((note or "").split())
    m = re.search(r"\b(?:filed|opened|new card)\b\D{0,20}#(\d+)", note, re.I)
    if m:
        return f"card #{m.group(1)}"
    m = re.match(r"#(\d+)", note)
    if m:
        return f"answered on #{m.group(1)}"
    m = re.search(r"\bdl-[0-9a-f]{8}\b", note)
    if m:
        return m.group(0)
    if issue:
        return f"answered on #{issue}"
    return "closed, no result" + (": " + _trim(note, 200) if note else "")


def notes(db, items, state_fn, now=None):
    now = time.time() if now is None else now
    out = []
    for i in items:
        r = db.execute("SELECT status, note, title, body, created, given_at,"
                       " closed_at, issue FROM items WHERE id=?", (i,)).fetchone()
        st, note, title, body, cr, ga, ca, iss = r or ("pending", "", "", "", "", "", "", None)
        title = re.sub(r"^SUSPECT \([^)]*\): ", "", title or "")
        h = []
        if cr:
            h.append({"at": _ts(cr), "what": "Sent: " + (_trim(body) or title or "(no text)")})
        if ga:
            h.append({"at": _ts(ga), "what": "Given to Claude"})
        for ob, sa, oi in db.execute("SELECT body, sent_at, issue FROM outbox WHERE item=?"
                                     " ORDER BY id", (i,)):
            h.append({"at": _ts(sa), "what": "Claude answered" + (f" on #{oi}" if oi else "")
                      + (" (not sent yet)" if not sa else "") + ": " + _trim(ob)})
        res = result(st, note, iss)
        if res:
            h.append({"at": _ts(ca), "what": "Closed: " + res})
        h.sort(key=lambda e: e["at"] or 0)
        t0 = _ts(cr)
        op = not res
        out.append({"id": i, "title": _trim(title, 120) or f"item {i}",
                    "state": state_fn(st, note), "open": op, "result": res,
                    "late": bool(op and t0 and now - t0 > LATE_MIN * 60),
                    "history": h})
    return out
