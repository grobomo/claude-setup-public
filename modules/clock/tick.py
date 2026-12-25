#!/usr/bin/env python3
"""tick (#1762, plan rebuild-phase-2 step 1): one clock tick against the hub.

usage: tick.py          env: HUB_SOCK (Unix socket), HUB_TOKEN (default "clock"), HUB_MIRROR (mirror file, optional),
                        CLOCK_STATE_DIR (tick-state.json, #2692), CLOCK_TICK_BUDGET (seconds, default 150)
Exit 0 tick done, 1 hub down or hub error (so OnFailure= fires, step 2).

tick(hub, mirror=None) does, in order: record a tick journal entry, read hub
time, scan pending deadlines, send each reminder whose threshold is crossed.
Time comes only from GET /time (contract rule 5), never the local clock.
"One reminder per threshold" comes from the Idempotency-Key, not from memory:
a repeated or replayed tick sends nothing new.

State (#2692): with state_dir, tick-state.json keeps the deadline start times,
the last event id read and the keys the hub already answered, so a tick reads
only newer events and skips calls already made. No file or a bad one: read all
events as before. budget (seconds) stops sending once used; the next tick sends
the rest (the unit limit is 3 min).
"""
import contextlib, http.client, json, os, socket, sys, time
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


@contextlib.contextmanager
def step(name, out=None, clock=time.monotonic):
    """Log "tick: start NAME" now and "tick: end NAME 1.23s" when done (#2809).
    Lines go to stderr (the journal), flushed at once: a tick killed by its
    unit timeout leaves the hung step's start line last, with no end line."""
    out = out or sys.stderr
    print("tick: start %s" % name, file=out, flush=True)
    t0 = clock()
    ok = "end"
    try:
        yield
    except BaseException:
        ok = "fail"
        raise
    finally:
        print("tick: %s %s %.2fs" % (ok, name, clock() - t0), file=out, flush=True)


class StepHub:
    """Wraps a hub: each call is one logged step, "hub GET /time" (query dropped)."""

    def __init__(self, hub, out=None):
        self.hub, self.out = hub, out

    def call(self, method, path, body=None, key=None):
        with step("hub %s %s" % (method, path.split("?")[0]), self.out):
            return self.hub.call(method, path, body, key=key)


def _pct(t):
    return int(round(t * 100))


STATE_FILE = "tick-state.json"
DEFAULT_BUDGET = 150  # seconds, under the unit's 3 min limit


def _load_state(state_dir):
    """-> {"after", "created", "sent"}; empty (read everything) on no file or a bad one."""
    empty = {"after": 0, "created": {}, "sent": {}}
    if not state_dir:
        return empty
    try:
        with open(os.path.join(state_dir, STATE_FILE)) as f:
            st = json.load(f)
        if (isinstance(st.get("after"), int) and isinstance(st.get("created"), dict)
                and isinstance(st.get("sent"), dict)):
            return st
    except (OSError, ValueError, AttributeError):
        pass
    return empty


def _save_state(state_dir, st):
    if not state_dir:
        return
    p = os.path.join(state_dir, STATE_FILE)
    tmp = p + ".tmp"
    with open(tmp, "w") as f:
        json.dump(st, f)
    os.replace(tmp, p)  # atomic: a killed tick never leaves half a file


def _created_times(hub, after=0, out=None):
    """deadline id -> hub time of its deadline.created event (the contract has no created_at).
    Reads events with id > after into out; returns (out, last id read)."""
    out = {} if out is None else out
    while True:  # GET /events answers one page (#2352): read them all
        evs = hub.call("GET", "/events?after=%d&limit=1000" % after).get("events", [])
        for e in evs:
            if e.get("type") == "deadline.created":
                out[(e.get("data") or {}).get("deadline_id")] = e["at"]
        if evs:
            after = evs[-1].get("id", after)
        if len(evs) < 1000:  # a short page is the last one
            return out, after


def _remind(hub, d, t, pct, sent=None):
    """sent: keys the hub already answered (skipped, then added to)."""
    did = d["id"]
    done = set() if sent is None else sent

    def post(path, body, key):
        if key in done:
            return
        hub.call("POST", path, body, key=key)
        done.add(key)
    to = d.get("task_id") or "manager"
    note = d.get("note", "")
    if t == 2.0:
        post("/messages", {"to": "user", "type": "deadline-late",
             "body": "Deadline %s is at %d%% of its time. %s" % (did, pct, note)},
             key="deadline-%s-%d" % (did, pct))
        return
    post("/messages", {"to": to, "type": "deadline-reminder",
             "body": "Deadline %s is at %d%% of its time. %s" % (did, pct, note)},
             key="deadline-%s-%d" % (did, pct))
    if t == 1.0:  # pain at 100% only (master 6.3): one signal per deadline
        pain = {"kind": "deadline-late", "text": "Deadline %s passed its due time. %s" % (did, note)}
        if d.get("task_id"):
            pain["task_id"] = d["task_id"]
        post("/pain", pain, key="deadline-%s-%d-pain" % (did, pct))


def tick(hub, mirror=None, state_dir=None, budget=None, clock=time.monotonic):
    """Run one tick. Returns {"hub": "up"|"down", "now", "crossed": [(id, pct)...], "error", "left"}.
    left = pending deadlines not handled because the budget ran out.
    mirror(result), if given, runs last even when the hub is down (step 2)."""
    res = {"hub": "up", "now": None, "crossed": [], "error": None, "left": 0}
    t0 = clock()
    st = _load_state(state_dir)
    try:
        res["now"] = now = hub.call("GET", "/time")["now"]
        hub.call("POST", "/journal", {"task": "clock", "type": "tick", "body": {"now": now}})
        deadlines = hub.call("GET", "/deadlines").get("deadlines", [])
        pending = [d for d in deadlines if d.get("state") == "pending"]
        created = st["created"]
        if pending:
            had = set(created)
            created, st["after"] = _created_times(hub, st["after"], created)
            if any(d["id"] not in created for d in pending) and had:
                # a start time is missing (hub reset, or a stale file): read all once
                created, st["after"] = _created_times(hub, 0, {})
            keep = {d["id"] for d in deadlines} | (set(created) - had)
            st["created"] = {k: v for k, v in created.items() if k in keep}
        live = {d["id"] for d in pending}
        st["sent"] = {k: v for k, v in st["sent"].items() if k in live}
        for n, d in enumerate(pending):
            if budget is not None and clock() - t0 >= budget:
                res["left"] = len(pending) - n
                print("tick: budget %ss used, %d deadlines left for the next tick"
                      % (budget, res["left"]), file=sys.stderr)
                break
            sent = set(st["sent"].get(d["id"], []))
            try:
                start, due = created.get(d["id"]), d.get("due_at")
                if start is None or due is None or due <= start:
                    key = "deadline-%s-bad" % d["id"]
                    if key not in sent:
                        hub.call("POST", "/pain", {"kind": "bad-deadline",
                                 "text": "Deadline %s has no usable start or due time." % d["id"]},
                                 key=key)
                        sent.add(key)
                    continue
                share = (now - start) / (due - start)
                for t in THRESHOLDS:
                    if share >= t:
                        _remind(hub, d, t, _pct(t), sent)
                        res["crossed"].append((d["id"], _pct(t)))
            finally:
                if sent:
                    st["sent"][d["id"]] = sorted(sent)
    except (HubError, KeyError, TypeError) as e:
        res["hub"], res["error"] = "down", str(e)
    try:
        _save_state(state_dir, st)
    except OSError as e:
        res["state_error"] = str(e)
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
    hub = StepHub(Hub(sock, os.environ.get("HUB_TOKEN", "clock")))  # per-call times (#2809)
    mirror = None
    if os.environ.get("HUB_MIRROR"):  # path of the mirror file (#1768); unset = no mirror
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import mirror as mirror_mod
        mirror = mirror_mod.make_mirror(hub, os.environ["HUB_MIRROR"])
    try:
        budget = float(os.environ.get("CLOCK_TICK_BUDGET", DEFAULT_BUDGET))
    except ValueError:
        budget = DEFAULT_BUDGET
    res = tick(hub, mirror=mirror, state_dir=os.environ.get("CLOCK_STATE_DIR"), budget=budget)
    if os.environ.get("CLOCK_JOBS_DIR"):  # job drop-dir (#1920); unset = no jobs
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import jobs
        res["jobs"] = jobs.run_due(hub, os.environ["CLOCK_JOBS_DIR"],
                                   os.environ.get("CLOCK_STATE_DIR", "/var/lib/clock"), step=step)
    print(json.dumps(res))
    return 0 if res["hub"] == "up" and not res.get("mirror_error") else 1


if __name__ == "__main__":
    sys.exit(main())
