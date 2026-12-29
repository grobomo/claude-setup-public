"""Receptionist activity log in a local hash chain (#3819, decision 0264).

A second chain beside notes_chain.py, same format: file
`receptionist-activity` in the app state dir (0600), written only by the
app server (the receptionist model keeps Read, Grep, Glob and never
writes). A line is JSON with `prev` (hash of the line before) and `h`
(sha256 of prev + the line without h, notes_chain._hash). The `.head`
file holds the line count and last hash, so a cut last line is caught.
Reading verifies the whole chain and raises ActivityError on any edit,
cut or reorder. Event: one line per receptionist turn (at, sid, kind,
text capped at TEXT_MAX; secret-shaped text is refused, not stored).
"""
import json, os, threading, time

from notes_chain import _hash, screen

NAME = "receptionist-activity"
TEXT_MAX = 300
KIND_MAX = 20
LOCK = threading.Lock()


class ActivityError(Exception):
    pass


def read(state):
    """All events, oldest first; raises ActivityError if the chain is broken."""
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
                raise ActivityError("activity chain broken at line %d" % (i + 1))
            prev = r["h"]
            recs.append(r)
    try:
        head = open(p + ".head", encoding="utf-8").read().split()
    except OSError:
        head = []
    if (recs or head) and head != [str(len(recs)), prev]:
        raise ActivityError("activity chain cut or head mismatch")
    return recs


def append(state, sid, kind, text):
    """Add one receptionist-turn line; returns the stored record."""
    kind, text = screen(kind, KIND_MAX), screen(text, TEXT_MAX)
    if not kind:
        raise ValueError("empty kind")
    with LOCK:
        recs = read(state)
        prev = recs[-1]["h"] if recs else ""
        rec = {"at": time.time(), "sid": str(sid)[:36], "kind": kind, "text": text}
        rec["prev"] = prev
        rec["h"] = _hash(prev, rec)
        p = os.path.join(state, NAME)
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as f:
            f.write(json.dumps(rec, sort_keys=True, ensure_ascii=True) + "\n")
        fd = os.open(p + ".head", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write("%d %s\n" % (len(recs) + 1, rec["h"]))
    return rec
