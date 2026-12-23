"""Pain spool (#1775, Phase 3 step 2). Stdlib only.

When the hub is down, `tools/pain-raise` writes the signal here; the next raise
(or `pain-raise --drain`, later the responder) replays it with the same
idempotency key, so a replay cannot store a signal twice. Entries older than
24 h are dropped with a log line. Signals from `pain.responder` go to a separate
file (self-pain, read by the clock, never drained into a case by the responder).
A body with the same fingerprint as a live entry is not added again (#2319).
One JSON object per line: {"key", "body", "spooled_at"}. A lock file guards writes.
"""
import fcntl, json, os, sys, time

MAX_AGE = 24 * 3600
SELF_SOURCE = "pain.responder"


def default_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("PAIN_SPOOL_DIR") or os.path.join(base, "pain")


def path_for(body, d=None):
    d = d or default_dir()
    self_pain = (body.get("source") or "").startswith(SELF_SOURCE)
    return os.path.join(d, "self-pain.jsonl" if self_pain else "spool.jsonl")


class _Locked:
    def __init__(self, path):
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        self.f = open(path + ".lock", "a")

    def __enter__(self):
        fcntl.flock(self.f, fcntl.LOCK_EX)

    def __exit__(self, *a):
        fcntl.flock(self.f, fcntl.LOCK_UN)
        self.f.close()


def _read(path):
    out = []
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                try:
                    out.append(json.loads(line))
                except ValueError:
                    print("pain-spool: bad line dropped", file=sys.stderr)
    return out


def _write(path, entries):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        for e in entries:
            f.write(json.dumps(e, sort_keys=True) + "\n")
    os.replace(tmp, path)


def append(key, body, d=None, now=None):
    """Skip a body whose fingerprint is already spooled and not expired (#2319): the hub
    merges repeats into one case anyway, so a long outage must not grow the file per raise."""
    path = path_for(body, d)
    now = int(now if now is not None else time.time())
    fp = body.get("fingerprint")
    with _Locked(path):
        if fp and any(e.get("body", {}).get("fingerprint") == fp and now - e.get("spooled_at", 0) <= MAX_AGE
                      for e in _read(path)):
            return path
        with open(path, "a") as f:
            f.write(json.dumps({"key": key, "body": body, "spooled_at": now}, sort_keys=True) + "\n")
    return path


def drain(post, d=None, now=None):
    """post(key, body) -> True when the hub stored it. Returns (sent, dropped, kept).
    Stops at the first failure (hub still down) and keeps the rest in order."""
    path = os.path.join(d or default_dir(), "spool.jsonl")
    now = int(now if now is not None else time.time())
    sent = dropped = 0
    with _Locked(path):
        entries, keep = _read(path), []
        for i, e in enumerate(entries):
            if now - e.get("spooled_at", 0) > MAX_AGE:
                print("pain-spool: dropped %s (older than 24 h)" % e.get("key"), file=sys.stderr)
                dropped += 1
            elif post(e["key"], e["body"]):
                sent += 1
            else:
                keep = entries[i:]
                break
        if entries:
            _write(path, keep)
    return sent, dropped, len(keep)
