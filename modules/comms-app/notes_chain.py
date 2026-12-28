"""Receptionist sticky notes in a local hash chain (#3733, decision 0240).

One file `receptionist-notes` in the app state dir (0600), written only by
the app server. A line is JSON with `prev` (hash of the line before) and `h`
(sha256 of prev + the line without h). `receptionist-notes.head` holds the
line count and last hash, so cutting the last line is caught too. Reading
verifies the whole chain and raises NotesError on any edit or cut.
Events: op "add" (id, ask, waits, sid) and op "done" (id).
"""
import hashlib, json, os, re, threading, time

NAME = "receptionist-notes"
ASK_MAX = 400
WAITS_MAX = 100
LOCK = threading.Lock()
# Token-like strings: a note is refused, never stored redacted (text is user input).
SECRET = re.compile(
    r"(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{16,}"
    r"|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}|eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{10,}"
    r"|-----BEGIN [A-Z ]*PRIVATE KEY|(?i:bearer\s+[A-Za-z0-9._~+/=-]{16,})"
    r"|(?i:(password|passwd|secret|token|api[_-]?key)\s*[:=]\s*\S{6,})|[A-Za-z0-9+/_-]{40,})")


class NotesError(Exception):
    pass


def _hash(prev, rec):
    body = json.dumps({k: v for k, v in rec.items() if k != "h"}, sort_keys=True, ensure_ascii=True)
    return hashlib.sha256((prev + "\n" + body).encode()).hexdigest()


def _read_all(state):
    p = os.path.join(state, NAME)
    recs, prev = [], ""
    if os.path.exists(p):
        with open(p, encoding="utf-8") as f:
            lines = f.read().split("\n")
        if lines and lines[-1] == "":
            lines.pop()
        for i, ln in enumerate(lines):
            try:
                r = json.loads(ln)
                ok = isinstance(r, dict) and r.get("prev") == prev and r.get("h") == _hash(prev, r)
            except ValueError:
                ok = False
            if not ok:
                raise NotesError("sticky notes chain broken at line %d" % (i + 1))
            prev = r["h"]
            recs.append(r)
    try:
        head = open(p + ".head", encoding="utf-8").read().split()
    except OSError:
        head = []
    if recs or head:
        if head != [str(len(recs)), prev]:
            raise NotesError("sticky notes chain cut or head mismatch")
    return recs, prev


def screen(text, cap):
    """Return the capped text, or raise ValueError if it looks like a secret."""
    t = " ".join(str(text).split())[:cap]
    if SECRET.search(t):
        raise ValueError("looks like a secret")
    return t


def _append(state, rec):
    recs, prev = _read_all(state)
    rec["prev"] = prev
    rec["h"] = _hash(prev, rec)
    p = os.path.join(state, NAME)
    fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(fd, "a", encoding="utf-8") as f:
        f.write(json.dumps(rec, sort_keys=True, ensure_ascii=True) + "\n")
    fd = os.open(p + ".head", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write("%d %s\n" % (len(recs) + 1, rec["h"]))


def add(state, ask, waits="", sid=""):
    ask, waits = screen(ask, ASK_MAX), screen(waits, WAITS_MAX)
    if not ask:
        raise ValueError("empty note")
    with LOCK:
        recs, _ = _read_all(state)
        nid = 1 + max([r["id"] for r in recs] + [0])
        _append(state, {"op": "add", "id": nid, "ask": ask, "waits": waits,
                        "sid": str(sid)[:36], "at": time.time()})
    return nid


def done(state, nid):
    with LOCK:
        _append(state, {"op": "done", "id": int(nid), "at": time.time()})


def done_for_sid(state, sid):
    """An L4 chat answer on thread sid closes that thread's open notes."""
    n = 0
    with LOCK:
        for r in open_notes(state):
            if r["sid"] and r["sid"] == sid:
                _append(state, {"op": "done", "id": r["id"], "at": time.time()})
                n += 1
    return n


def open_notes(state):
    """Open notes in order added; last = newest event time for the note."""
    recs, _ = _read_all(state)
    notes = {}
    for r in recs:
        if r["op"] == "add":
            notes[r["id"]] = dict(r, last=r["at"], open=True)
        elif r["id"] in notes:
            notes[r["id"]]["last"] = r["at"]
            if r["op"] == "done":
                notes[r["id"]]["open"] = False
    return [n for _, n in sorted(notes.items()) if n["open"]]  # done filter
