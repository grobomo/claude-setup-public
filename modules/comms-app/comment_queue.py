"""comment_queue.py: comments typed while GitHub is not reachable (#1656).

A comment that cannot reach GitHub (rate limit, timeout, no network) is
saved in STATE/comment-queue.json instead of being refused. The app shows
it as "queued"; a timer calls flush() which posts the queue oldest first
and stops at the first failure, so the order is kept. A comment is
removed from the file only after GitHub accepted it, and the client's
key (one per tap) is remembered, so a send repeated by a retry is not
queued or posted twice. Stdlib only.
"""
import json, os, re, tempfile, threading, time

FILE = "comment-queue.json"
DONE_KEEP = 200  # posted keys remembered for the duplicate check
LOCK = threading.Lock()
FLUSH_LOCK = threading.Lock()  # one flusher at a time (#1656)
# What a gh failure looks like when GitHub is the problem, not the comment.
TRANSIENT = re.compile(r"rate limit|server slow|timed out|timeout|could not resolve|"
                       r"error connecting|connection|network|dial tcp|HTTP 5\d\d|\b50[0-4]\b",
                       re.I)


def is_transient(err):
    return bool(TRANSIENT.search(str(err)))


def _path(state):
    return os.path.join(state, FILE)


def _load(state):
    try:
        with open(_path(state), encoding="utf-8") as f:
            v = json.load(f)
    except (OSError, ValueError):
        v = {}
    if not isinstance(v, dict):
        v = {}
    return {"q": [e for e in v.get("q", []) if isinstance(e, dict)],
            "done": [k for k in v.get("done", []) if isinstance(k, str)]}


def _save(state, v):
    os.makedirs(state, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=state, prefix=FILE + ".")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(v, f)
    os.replace(tmp, _path(state))


def pending(state, n=None):
    """The queued comments (oldest first), of issue n if given."""
    with LOCK:
        return [e for e in _load(state)["q"] if n is None or e.get("n") == n]


def add(state, n, body, key=""):
    """Queue a comment. Returns False if this key is already queued or
    already posted (a repeated send), True if it was added."""
    with LOCK:
        v = _load(state)
        if key and (key in v["done"] or any(e.get("key") == key for e in v["q"])):
            return False
        v["q"].append({"n": n, "body": body, "key": key,
                       "at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})
        _save(state, v)
        return True


def seen(state, key):
    """True when the key was queued or posted before."""
    with LOCK:
        v = _load(state)
        return bool(key) and (key in v["done"] or any(e.get("key") == key for e in v["q"]))


def note_posted(state, key):
    """Remember a key that was posted directly (not through the queue)."""
    if not key:
        return
    with LOCK:
        v = _load(state)
        v["done"] = (v["done"] + [key])[-DONE_KEEP:]
        _save(state, v)


def flush(state, post):
    """Post the queue oldest first with post(n, body). The first failure
    stops the run (later comments must not pass an earlier one). The file
    is saved after each success. Returns the number posted.

    post() is a gh call that can take its whole timeout, so LOCK is NOT
    held while it runs (pending(), seen() and add() stay fast); FLUSH_LOCK
    keeps to one flusher at a time. Only the head entry is removed, by
    key or position, so a comment added meanwhile is kept."""
    sent = 0
    if not FLUSH_LOCK.acquire(blocking=False):
        return 0  # another flush is running
    try:
        while True:
            with LOCK:
                q = _load(state)["q"]
                e = q[0] if q else None
            if e is None:
                break
            try:
                post(e.get("n"), e.get("body", ""))  # outside LOCK
            except RuntimeError:
                break
            with LOCK:  # re-read: add() may have run meanwhile
                v = _load(state)
                if v["q"] and v["q"][0] == e:
                    v["q"].pop(0)
                if e.get("key"):
                    v["done"] = (v["done"] + [e["key"]])[-DONE_KEEP:]
                _save(state, v)
            sent += 1
    finally:
        FLUSH_LOCK.release()
    return sent
