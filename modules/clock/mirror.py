#!/usr/bin/env python3
"""mirror (#1768, plan rebuild-phase-2 section 2): the local mirror file the clock rewrites each tick.

make_mirror(hub, path) returns fn(result) for tick(hub, mirror=fn).
Hub up: body = open cases, running tasks, newest clock journal entries, waiting user
messages; written_at = hub time (integer seconds) + ISO text; hub = "up".
Hub down (or the body cannot be read): keep the old body, set hub = "down" and
written_at_attempt (local time: the hub clock is not reachable); written_at stays old,
so a reader can tell "stale" from "rewritten but empty".
The write is a temp file in the same directory, fsync, os.replace: a reader never
sees half a file. Exit-code policy stays in tick.main (a mirror error is reported, not raised).
"""
import json, os, time

NEWEST = 20  # newest journal entries kept


def iso(seconds):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(seconds))


def write_atomic(path, doc):
    d = os.path.dirname(os.path.abspath(path))
    tmp = os.path.join(d, ".%s.%d.tmp" % (os.path.basename(path), os.getpid()))
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(doc, f, sort_keys=True)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def read_old(path):
    try:
        with open(path) as f:
            doc = json.load(f)
        return doc if isinstance(doc, dict) else {}
    except (OSError, ValueError):
        return {}


def read_body(hub):
    """The hub's current picture. Raises HubError-like exceptions to the caller."""
    cases = hub.call("GET", "/cases").get("cases", [])
    tasks = hub.call("GET", "/tasks").get("tasks", [])
    tasks = [t for t in tasks if t.get("state") in ("running", "claimed")]
    journal = hub.call("GET", "/journal?task=clock").get("entries", [])
    for t in tasks:  # handoffs of running tasks: what session-brief shows (#1934)
        journal += hub.call("GET", "/journal?task=" + t["id"]).get("entries", [])
    journal.sort(key=lambda e: e.get("at", 0))  # stable: equal times keep hub order
    waiting = hub.call("GET", "/messages?to=user").get("messages", [])
    # key names are what modules/runner/session-brief reads (#1934)
    return {
        "open_cases": [c for c in cases if c.get("state") != "closed"],
        "running_tasks": tasks,
        "newest_journal": journal[-NEWEST:],
        "waiting_user": waiting[-NEWEST:],  # hub order is oldest first (ORDER BY rowid)
        "waiting_user_total": len(waiting),
    }


def update(path, res, body=None, attempt=None):
    """Write the mirror for tick result res. body=None means no fresh body."""
    old = read_old(path)
    doc = dict(old)
    if res.get("hub") == "up" and body is not None:
        doc.update(body)
        doc["hub"] = "up"
        doc["written_at"] = res["now"]
        doc["written_at_iso"] = iso(res["now"])
        doc.pop("written_at_attempt", None)
    else:
        doc["hub"] = "down"
        doc["written_at_attempt"] = int(time.time() if attempt is None else attempt)
    write_atomic(path, doc)
    return doc


def make_mirror(hub, path):
    def fn(res):
        body = None
        if res.get("hub") == "up":
            try:
                body = read_body(hub)
            except Exception as e:  # hub went away between tick and mirror: same as down
                res["hub"], res["error"] = "down", str(e)
        try:
            update(path, res, body)
        except OSError as e:
            res["mirror_error"] = str(e)
    return fn
