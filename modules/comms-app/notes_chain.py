"""Receptionist sticky notes in a local hash chain (#3733, decision 0240).

One file `receptionist-notes` in the app state dir (0600), written only by
the app server. A line is JSON with `prev` (hash of the line before) and `h`
(sha256 of prev + the line without h). `receptionist-notes.head` holds the
line count and last hash, so cutting the last line is caught too. Reading
verifies the whole chain and raises NotesError on any edit or cut.
Events: op "add" (id, ask, waits, sid, follows), op "done" (id),
op "case" (id, case), op "answer" (id, text, case) and op "ack" (id) (#3900).
A note is open until an answer is written on it; "done" drops it.
An answered note is archived ARCHIVE_AFTER s after its ack, or after the
answer if nobody acks it (ignored) (#3919, step 4 of #3900).
"""
import datetime, hashlib, json, os, re, sqlite3, threading, time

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


ANSWER_MAX = 1500
ARCHIVE_AFTER = 48 * 3600


def add(state, ask, waits="", sid="", follows=0):
    """follows = id of the note this one follows up (#3900); 0 = none."""
    ask, waits = screen(ask, ASK_MAX), screen(waits, WAITS_MAX)
    if not ask:
        raise ValueError("empty note")
    with LOCK:
        recs, _ = _read_all(state)
        ids = [r["id"] for r in recs if r["op"] == "add"]
        if follows and int(follows) not in ids:
            raise ValueError("no such note to follow up")
        nid = 1 + max(ids + [0])
        _append(state, {"op": "add", "id": nid, "ask": ask, "waits": waits,
                        "sid": str(sid)[:36], "follows": int(follows or 0), "at": time.time()})
    return nid


def link_case(state, nid, case):
    """Link note nid to the case (issue number) that should answer it."""
    with LOCK:
        _append(state, {"op": "case", "id": int(nid), "case": int(case), "at": time.time()})


def answer(state, nid, text, case=0):
    """Write the answer on note nid; the note is answered from then on."""
    text = screen(text, ANSWER_MAX)
    if not text:
        raise ValueError("empty answer")
    with LOCK:
        _append(state, {"op": "answer", "id": int(nid), "text": text,
                        "case": int(case or 0), "at": time.time()})


def ack(state, nid):
    """The user saw the answer on note nid; archive starts from now."""
    with LOCK:
        _append(state, {"op": "ack", "id": int(nid), "at": time.time()})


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


def _fold(state):
    """id -> note: last (newest event time), status open/answered/done,
    case, answer, answered_at, follows (#3900)."""
    recs, _ = _read_all(state)
    notes = {}
    for r in recs:
        if r["op"] in ("remind", "rclear"):
            continue                    # #4867: reminders.py, own ids
        if r["op"] == "add":
            notes[r["id"]] = dict(r, kind="question", last=r["at"], status="open", case=0,
                                  answer="", answered_at=0, acked_at=0, follows=r.get("follows", 0))
            continue
        n = notes.get(r["id"])
        if n is None:
            continue
        n["last"] = r["at"]
        if r["op"] == "done":
            n["status"] = "done"
        elif r["op"] == "ack":
            n["acked_at"] = r["at"]
        elif r["op"] == "case":
            n["case"] = r["case"]
        elif r["op"] == "answer" and n["status"] != "done":
            n.update(status="answered", answer=r["text"], answered_at=r["at"])
            n["case"] = r["case"] or n["case"]
    return notes


def archived(n, now=None):
    """Answered and 48 h past its ack (or its answer, if ignored)."""
    t = n.get("acked_at") or n.get("answered_at") or 0
    return n["status"] == "answered" and (now or time.time()) - t > ARCHIVE_AFTER


def notes(state, now=None):
    """Open and answered notes in order added (done and archived dropped)."""
    return [n for _, n in sorted(_fold(state).items())
            if n["status"] != "done" and not archived(n, now)]


def open_notes(state):
    """Notes still waiting for an answer, in order added."""
    return [n for n in notes(state) if n["status"] == "open"]  # answered filter


def thread(state, nid):
    """The follow-up chain that ends at note nid, oldest first (#3900)."""
    all_ = _fold(state)
    out, seen = [], set()
    while nid in all_ and nid not in seen:
        seen.add(nid)
        out.append(all_[nid])
        nid = all_[nid]["follows"]
    return out[::-1]


# Request items (#4286): a ROUTE item the receptionist sent is watched in
# chat-watch.json (watch_add in serve-comms-app.py, #3888). That file and
# the secretary DB are read here read-only; no second store. A request is
# open until the secretary files its card, then follows that card
# (case_open(case) -> bool) until it closes.
WATCH = "chat-watch.json"
FILED = re.compile(r"\b(?:filed|opened|new card)\b\D{0,20}#(\d+)", re.I)


def _ts(text):
    try:
        t = datetime.datetime.fromisoformat(str(text).replace("Z", "+00:00"))
    except ValueError:
        return 0.0
    if t.tzinfo is None:
        t = t.replace(tzinfo=datetime.timezone.utc)
    return t.timestamp()


def requests(state, sec_db=None, case_open=None):
    """kind=request items, one per watched secretary item, in item order."""
    try:
        w = json.load(open(os.path.join(state, WATCH), encoding="utf-8"))
    except (OSError, ValueError):
        return []
    rows = {}
    try:
        db = sqlite3.connect("file:%s?mode=ro" % (sec_db or os.path.join(state, "secretary.db")),
                             uri=True, timeout=5)
        for e in w.values():
            for i in e.get("items", []):
                rows[i] = db.execute("SELECT status, note, created FROM items WHERE id=?",
                                     (i,)).fetchone()
        db.close()
    except sqlite3.Error:
        pass
    out = []
    for sid, e in sorted(w.items()):
        for i in e.get("items", []):
            st, note, created = rows.get(i) or ("waiting", "", "")
            m = FILED.search(" ".join((note or "").split()))
            case = int(m.group(1)) if m and st == "done" else 0
            if case:
                status = "open" if case_open and case_open(case) else "closed"
            else:
                status = "closed" if st in ("done", "deferred") else "open"
            out.append({"kind": "request", "id": i, "sid": sid, "case": case,
                        "status": status, "at": _ts(created)})
    return out


def items(state, now=None, sec_db=None, case_open=None):
    """Both kinds: questions (notes()) then requests."""
    return [dict(n, kind="question") for n in notes(state, now)] + \
        requests(state, sec_db, case_open)

