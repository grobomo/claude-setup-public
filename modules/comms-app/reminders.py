"""#4867 (dl-872947ba, part of #1728): receptionist reminders that last
between runs. The receptionist cannot write files (decision 0260); it
writes reply lines and the app server stores them (decision 0240):
  REMIND: +4h follow up on item 12      (+N m, h or d from now)
  REMIND: 2027-01-02 09:00 check #4397  (server local time)
  REMIND-DONE: r3                       (clear reminder 3)
Stored in the local notes chain (notes_chain.py) as op "remind" and
op "rclear", never on GitHub. lines() lists them for recent.md, due
ones first, so a later run with a fresh session sees them."""
import re
import time

import notes_chain as nc

TAG = re.compile(r"^[ \t]*REMIND:[ \t]*(\+\d{1,4}[mhd]|\d{4}-\d\d-\d\d[ T]\d\d:\d\d)"
                 r"[ \t]+(\S.*?)[ \t]*$", re.M | re.I)
DONE = re.compile(r"^[ \t]*REMIND-DONE:[ \t]*r?(\d+)\b.*$", re.M | re.I)
ANY = re.compile(r"^[ \t]*REMIND(-DONE)?:.*(\n|$)", re.M | re.I)
UNIT = {"m": 60, "h": 3600, "d": 86400}
MAX_OPEN = 50


def due_at(when, now):
    """Epoch seconds for '+4h' or 'YYYY-MM-DD HH:MM' (local time)."""
    if when.startswith("+"):
        return now + int(when[1:-1]) * UNIT[when[-1].lower()]
    return time.mktime(time.strptime(when.replace("T", " "), "%Y-%m-%d %H:%M"))


def strip(text):
    """The reply without REMIND / REMIND-DONE lines (also bad ones)."""
    return re.sub(r"\n{3,}", "\n\n", ANY.sub("", text)).strip()


def _fold(state):
    recs, _ = nc._read_all(state)
    out = {}
    for r in recs:
        if r.get("op") == "remind":
            out[r["id"]] = r
        elif r.get("op") == "rclear":
            out.pop(r["id"], None)
    return out


def open_reminders(state):
    """Reminders not cleared yet, soonest due first."""
    return sorted(_fold(state).values(), key=lambda r: (r["due"], r["id"]))


def act(state, text, sid="", now=None):
    """Store every REMIND / clear every REMIND-DONE in `text`. Returns
    one reply line per tag saying what the server did."""
    now = time.time() if now is None else now
    out = []
    for m in TAG.finditer(text):
        try:
            due = due_at(m.group(1), now)
            what = nc.screen(m.group(2), nc.ASK_MAX)
            with nc.LOCK:
                cur = _fold(state)
                if len(cur) >= MAX_OPEN:
                    raise ValueError("%d reminders open already" % MAX_OPEN)
                recs, _ = nc._read_all(state)
                rid = 1 + max([r["id"] for r in recs if r.get("op") == "remind"] + [0])
                nc._append(state, {"op": "remind", "id": rid, "text": what, "due": due,
                                   "sid": str(sid)[:36], "at": now})
            out.append("Reminder r%d set for %s." % (rid, stamp(due)))
        except (ValueError, OverflowError, nc.NotesError) as e:
            out.append("I did not set a reminder: %s." % e)
    for m in DONE.finditer(text):
        rid = int(m.group(1))
        try:
            with nc.LOCK:
                if rid not in _fold(state):
                    raise ValueError("no open reminder r%d" % rid)
                nc._append(state, {"op": "rclear", "id": rid, "at": now})
            out.append("Reminder r%d cleared." % rid)
        except (ValueError, nc.NotesError) as e:
            out.append("I did not clear a reminder: %s." % e)
    return out


def stamp(t):
    return time.strftime("%Y-%m-%d %H:%M %Z", time.localtime(t))


def lines(state, now=None):
    """recent.md lines: due reminders first, then later ones."""
    now = time.time() if now is None else now
    try:
        rs = open_reminders(state)
    except nc.NotesError as e:
        return ["(reminders unreadable: %s)" % e]
    due = [r for r in rs if r["due"] <= now]
    later = [r for r in rs if r["due"] > now]
    fmt = lambda r, w: "- r%d %s %s: %s" % (r["id"], w, stamp(r["due"]), r["text"])
    return ([fmt(r, "DUE since") for r in due] + [fmt(r, "due") for r in later]) or ["(none)"]
