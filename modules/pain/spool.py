"""Pain spool (#1775): signals that could not reach the hub wait here.

One JSON file per signal: {key, body, queued_ts}. The key is the signal's
Idempotency-Key and survives the spool, so a replay after a long outage cannot
open a second case (plan: wiki/plans/rebuild-phase-3.md, "If the hub is down").
Written by tmp + fsync + rename, so a kill leaves a whole file or none.
A file older than MAX_AGE_S is dropped with a log line.
"""
import json
import os
import re

MAX_AGE_S = 24 * 3600
_KEY = re.compile(r"[A-Za-z0-9._-]+")


def _path(spool_dir, key):
    if not _KEY.fullmatch(key):
        raise ValueError("bad key: %r" % (key,))
    return os.path.join(spool_dir, key + ".json")


def add(spool_dir, key, body, now):
    """Queue a signal. Same key again keeps the first copy."""
    os.makedirs(spool_dir, exist_ok=True)
    path = _path(spool_dir, key)
    if os.path.exists(path):
        return path
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"key": key, "body": body, "queued_ts": now}, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)
    return path


def pending(spool_dir):
    try:
        names = sorted(n for n in os.listdir(spool_dir) if n.endswith(".json"))
    except FileNotFoundError:
        return []
    return [os.path.join(spool_dir, n) for n in names]


def drain(spool_dir, post, now, log=print):
    """Send queued signals oldest first. post(key, body) -> HTTP status; it raises
    OSError when the hub is unreachable. Returns {"sent", "dropped", "left"}.

    2xx: delete. 5xx or OSError: stop, keep the rest (hub still down).
    Other 4xx: the hub will never take it; rename to .rejected, log, go on.
    """
    out = {"sent": 0, "dropped": 0, "left": 0}
    recs = []
    for p in pending(spool_dir):
        with open(p) as f:
            recs.append((json.load(f), p))
    recs.sort(key=lambda r: (r[0]["queued_ts"], r[0]["key"]))
    for i, (rec, p) in enumerate(recs):
        if now - rec["queued_ts"] > MAX_AGE_S:
            log("pain spool: dropped %s, older than 24 h" % rec["key"])
            os.remove(p)
            out["dropped"] += 1
            continue
        try:
            status = post(rec["key"], rec["body"])
        except OSError:
            status = 503
        if 200 <= status < 300:
            os.remove(p)
            out["sent"] += 1
        elif status >= 500:
            out["left"] = len(recs) - i
            return out
        else:
            log("pain spool: hub refused %s with %d, kept as .rejected" % (rec["key"], status))
            os.replace(p, p + ".rejected")
            out["dropped"] += 1
    return out
