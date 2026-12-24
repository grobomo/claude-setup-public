#!/usr/bin/env python3
"""tick (#1762, plan rebuild-phase-2 step 1): one clock tick against the hub.

usage: tick.py          env: HUB_SOCK (Unix socket), HUB_TOKEN (default "clock"), HUB_MIRROR (mirror file, optional)
Exit 0 tick done, 1 hub down or hub error (so OnFailure= fires, step 2).

tick(hub, mirror=None) does, in order: record a tick journal entry, read hub
time, scan pending deadlines, send each reminder whose threshold is crossed.
Time comes only from GET /time (contract rule 5), never the local clock.
"One reminder per threshold" comes from the Idempotency-Key, not from memory:
a repeated or replayed tick sends nothing new.
"""
import http.client, json, os, socket, sys
import sys as _sys
_sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token and socket (#2649)

# share of the deadline used -> (label for the key, kind)
THRESHOLDS = (0.5, 0.8, 1.0, 2.0)


class HubError(Exception):
    pass


class Hub:
    """Tiny HTTP-over-Unix-socket client. call() returns parsed JSON or raises HubError."""

    def __init__(self, sock, token=None):
        """token overrides the account token (client_env.token(), read per call)."""
        self.sock, self.token = sock, token

    def call(self, method, path, body=None, key=None):
        c = http.client.HTTPConnection("localhost", timeout=10)
        c.connect = lambda: self._connect(c)
        headers = {"X-Agent-Token": self.token or client_env.token(), "Content-Type": "application/json"}
        if key:
            headers["Idempotency-Key"] = key
        try:
            c.request(method, path, body=None if body is None else json.dumps(body), headers=headers)
            r = c.getresponse()
            raw = r.read()
        except (OSError, http.client.HTTPException) as e:
            raise HubError("%s %s: %s" % (method, path, e))
        finally:
            c.close()
        if r.status >= 400:
            raise HubError("%s %s: HTTP %s" % (method, path, r.status))
        try:
            return json.loads(raw) if raw else {}
        except ValueError:
            raise HubError("%s %s: bad JSON" % (method, path))

    def _connect(self, c):
        c.sock = socket.socket(socket.AF_UNIX)
        c.sock.settimeout(10)
        c.sock.connect(self.sock)


def _pct(t):
    return int(round(t * 100))


def _created_times(hub):
    """deadline id -> hub time of its deadline.created event (the contract has no created_at)."""
    out, after = {}, 0
    while True:  # GET /events answers one page (#2352): read them all
        evs = hub.call("GET", "/events?after=%d&limit=1000" % after).get("events", [])
        for e in evs:
            if e.get("type") == "deadline.created":
                out[(e.get("data") or {}).get("deadline_id")] = e["at"]
        if len(evs) < 1000:  # a short page is the last one
            return out
        after = evs[-1]["id"]


def _remind(hub, d, t, pct):
    did = d["id"]
    to = d.get("task_id") or "manager"
    note = d.get("note", "")
    if t == 2.0:
        hub.call("POST", "/messages", {"to": "user", "type": "deadline-late",
                 "body": "Deadline %s is at %d%% of its time. %s" % (did, pct, note)},
                 key="deadline-%s-%d" % (did, pct))
        return
    hub.call("POST", "/messages", {"to": to, "type": "deadline-reminder",
             "body": "Deadline %s is at %d%% of its time. %s" % (did, pct, note)},
             key="deadline-%s-%d" % (did, pct))
    if t == 1.0:  # pain at 100% only (master 6.3): one signal per deadline
        pain = {"kind": "deadline-late", "text": "Deadline %s passed its due time. %s" % (did, note)}
        if d.get("task_id"):
            pain["task_id"] = d["task_id"]
        hub.call("POST", "/pain", pain, key="deadline-%s-%d-pain" % (did, pct))


def tick(hub, mirror=None):
    """Run one tick. Returns {"hub": "up"|"down", "now", "crossed": [(id, pct)...], "error"}.
    mirror(result), if given, runs last even when the hub is down (step 2)."""
    res = {"hub": "up", "now": None, "crossed": [], "error": None}
    try:
        res["now"] = now = hub.call("GET", "/time")["now"]
        hub.call("POST", "/journal", {"task": "clock", "type": "tick", "body": {"now": now}})
        deadlines = hub.call("GET", "/deadlines").get("deadlines", [])
        created = _created_times(hub) if deadlines else {}
        for d in deadlines:
            if d.get("state") != "pending":
                continue
            start, due = created.get(d["id"]), d.get("due_at")
            if start is None or due is None or due <= start:
                hub.call("POST", "/pain", {"kind": "bad-deadline",
                         "text": "Deadline %s has no usable start or due time." % d["id"]},
                         key="deadline-%s-bad" % d["id"])
                continue
            share = (now - start) / (due - start)
            for t in THRESHOLDS:
                if share >= t:
                    _remind(hub, d, t, _pct(t))
                    res["crossed"].append((d["id"], _pct(t)))
    except (HubError, KeyError, TypeError) as e:
        res["hub"], res["error"] = "down", str(e)
    if mirror:
        mirror(res)
    return res


def main():
    if sys.argv[1:] == ["--list-jobs"]:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import jobs
        return jobs.main(sys.argv)
    sock = os.environ.get("HUB_SOCK")
    if not sock:
        print("tick: HUB_SOCK not set", file=sys.stderr)
        return 1
    hub = Hub(sock, os.environ.get("HUB_TOKEN", "clock"))
    mirror = None
    if os.environ.get("HUB_MIRROR"):  # path of the mirror file (#1768); unset = no mirror
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import mirror as mirror_mod
        mirror = mirror_mod.make_mirror(hub, os.environ["HUB_MIRROR"])
    res = tick(hub, mirror=mirror)
    if os.environ.get("CLOCK_JOBS_DIR"):  # job drop-dir (#1920); unset = no jobs
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import jobs
        res["jobs"] = jobs.run_due(hub, os.environ["CLOCK_JOBS_DIR"],
                                   os.environ.get("CLOCK_STATE_DIR", "/var/lib/clock"))
    print(json.dumps(res))
    return 0 if res["hub"] == "up" and not res.get("mirror_error") else 1


if __name__ == "__main__":
    sys.exit(main())
