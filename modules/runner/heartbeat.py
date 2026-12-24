"""Heartbeat and bell writer for one run (rebuild Phase 4-2, #1771).

The runner, not the model, proves life: a thread sends the lease heartbeat
every `every` seconds and writes RUN_DIR/bell.json for the bell hook (card
B). It never kills anything itself; run-task reads its state:
  lease_gone   the hub refused the heartbeat (404 or 403): stop now
  silent_for() seconds since the last good heartbeat, on THIS host's
               monotonic clock (never the hub's), for the self-fence
Stdlib only.
"""
import http.client
import json
import os
import socket
import threading
import time
import sys as _sys
_sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token and socket (#2649)

PAGE = 100  # events asked per GET /events call (the hub default, #2352)
MAX_PAGES = 100  # one follow reads at most this many pages (a runaway guard)
BELL_EVENTS = ("deadline.fired", "clock.tick", "message.sent")


class _Conn(http.client.HTTPConnection):
    def __init__(self, path, timeout):
        super().__init__("localhost", timeout=timeout)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self._path)


def call(sock, method, path, body=None, token=None, timeout=5):
    """(status, JSON or None). Raises OSError when the hub is down.
    token overrides the account token (client_env.token())."""
    c = _Conn(sock, timeout)
    try:
        c.request(method, path, body=None if body is None else json.dumps(body),
                  headers={"X-Agent-Token": token or client_env.token(),
                           "Content-Type": "application/json"})
        r = c.getresponse()
        raw = r.read()
    finally:
        c.close()
    try:
        return r.status, json.loads(raw) if raw else None
    except ValueError:
        return r.status, None


def write_bell(run_dir, bell):
    """Atomic write, so the hook never reads half a file."""
    tmp = os.path.join(run_dir, "bell.json.tmp")
    with open(tmp, "w") as f:  # plain-write: temp file, os.replace below
        json.dump(bell, f)
    os.replace(tmp, os.path.join(run_dir, "bell.json"))


class Heartbeat(threading.Thread):
    def __init__(self, sock, token, lease_id, task_id, ttl, run_dir,
                 every=None, clock=time.monotonic):
        super().__init__(daemon=True)
        self.sock, self.token, self.lease_id = sock, token, lease_id
        self.task_id, self.ttl, self.run_dir = task_id, ttl, run_dir
        self.every = every if every else max(1.0, ttl / 4.0)
        self.clock = clock
        self.last_ok = clock()
        self.lease_gone = False
        self.after = None  # unset until start_cursor() (#2358)
        self.bell = {"bell": 0, "messages": 0, "task": task_id}
        self.stop_ev = threading.Event()

    def silent_for(self):
        return self.clock() - self.last_ok

    def beat(self):
        """One heartbeat plus one bell update. Returns True if the hub said yes."""
        try:
            st, _ = call(self.sock, "POST", "/leases/%s/heartbeat" % self.lease_id,
                         {"ttl": int(self.ttl)}, self.token)
        except OSError:
            return False  # hub down: the self-fence decides, not us
        if st in (403, 404):
            self.lease_gone = True
            return False
        if st != 200:
            return False
        self.last_ok = self.clock()
        self.follow()
        return True

    def met(self, deadline_id):
        """True when `tools/deadline done` journaled this deadline before firing it (#1917).

        Unknown (hub error) counts as not met: a bell too many beats a missed one.
        """
        try:
            st, out = call(self.sock, "GET", "/journal?task=deadline", None, self.token)
        except OSError:
            return False
        if st != 200 or not out:
            return False
        return any(e.get("type") == "done" and isinstance(e.get("body"), dict)
                   and e["body"].get("deadline_id") == deadline_id
                   for e in out.get("entries", []))

    def start_cursor(self):
        """Start at the newest event, so old events ring no bell (#2358). True when set."""
        if self.after is not None:
            return True
        try:
            st, out = call(self.sock, "GET", "/events?limit=0", None, self.token)
        except OSError:
            return False
        if st != 200 or not out or not isinstance(out.get("last_id"), int):
            return False
        self.after = out["last_id"]
        return True

    def follow(self):
        """Read every new event, page by page, until a page is short (#2358)."""
        if not self.start_cursor():
            return
        changed = False
        for _ in range(MAX_PAGES):
            try:
                st, out = call(self.sock, "GET",
                               "/events?after=%d&limit=%d" % (self.after, PAGE),
                               None, self.token)
            except OSError:
                break
            if st != 200 or not out:
                break
            events = out.get("events", [])
            for e in events:
                self.after = max(self.after, e["id"])
                if e["type"] == "deadline.fired" and self.met((e.get("data") or {}).get("deadline_id")):
                    continue  # done -> fire: the deadline was met, not reached (#1917)
                if e["type"] in BELL_EVENTS:
                    if e["type"] == "message.sent":
                        self.bell["messages"] += 1
                    else:
                        self.bell["bell"] = e["id"]
                    self.bell["at"] = e.get("at")
                    changed = True
            if len(events) < PAGE:
                break
        if changed:
            write_bell(self.run_dir, self.bell)

    def run(self):
        self.start_cursor()  # before the first wait: events from now on count
        while not self.stop_ev.wait(self.every):
            if self.lease_gone:
                return
            self.beat()

    def stop(self):
        self.stop_ev.set()
