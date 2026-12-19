"""Read-only view: which worker is on which card, in what state (#1556).

Slice S1 of decision 0124 (P0 #1420). Reads the router's routes.db
(sqlite URI mode=ro, never written) and, for workers with no row, the
router heartbeat file. No router code is imported or changed.

    assignment(db, hosts=None, host_up=None, alive=None) -> [(worker, card, state, since)]
    worker_state(worker, ...) -> one of STATES

Mapping (routes.state and friends -> state):
  running, pid alive (or pid 0: start just sent) ... working
  running, remote host not confirmed up ........... unknown (never "stopped")
  running, pid gone (or start time changed) ....... orphan
  review, PR in waits (CI done, manager's turn) ... waiting-review
  review, PR not in waits (CI pending, fix run) ... waiting-ci
  no row, LIMIT-ONE/WORKER reset still ahead ...... paused
  no row, heartbeat state error ................... error
  no row, heartbeat state stop-all / limits ....... stopped
  no row, heartbeat state no-cards / p0-standby ... no-startable-card
  no row, anything else or no heartbeat ........... unknown
A worker with a running row and a review row is shown by the running row.
Row order of precedence: running, review, then the no-row rules.
"""
import json
import os
import sqlite3
import sys
import time

STATES = ("working", "waiting-review", "waiting-ci", "no-startable-card",
          "paused", "error", "stopped", "orphan", "unknown")

HEARTBEAT = {"error": "error", "stop-all": "stopped", "limits": "stopped",
             "no-cards": "no-startable-card", "p0-standby": "no-startable-card"}


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
        "claude-setup")


def db_path():
    return os.environ.get("ROUTE_DB") or os.path.join(state_dir(), "routes.db")


def connect(path=None):
    """Open read-only; raises sqlite3.OperationalError if the file is missing."""
    p = os.path.abspath(path or db_path())
    return sqlite3.connect("file:%s?mode=ro" % p.replace("?", "%3f").replace("#", "%23"),
                           uri=True)


def proc_alive(pid, st):
    """pid exists AND has the start time the router saw (as the router's alive())."""
    try:
        with open("/proc/%d/stat" % pid) as f:
            s = f.read()
        return int(s[s.rindex(")") + 2:].split()[19]) == st
    except (OSError, ValueError, IndexError):
        return False


def heartbeat(path=None):
    """{worker: state} from the router heartbeat; {} if missing or broken."""
    p = path or os.environ.get("ROUTE_HEARTBEAT") or os.path.join(
        state_dir(), "router-heartbeat.json")
    try:
        with open(p) as f:
            w = json.load(f).get("workers") or {}
        return {k: str((v or {}).get("state") or "") for k, v in w.items()}
    except (OSError, ValueError, AttributeError):
        return {}


def limit_until(worker):
    try:
        with open(os.path.join(state_dir(), "LIMIT-ONE", worker)) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return 0


def _rows(c):
    """(worker, card, started, pid, st, state, pr, wait_since) per routes row."""
    waits = dict(c.execute("SELECT pr, since FROM waits"))
    return [(w, card, started, pid or 0, st or 0, state, pr, waits.get(pr))
            for card, w, started, pid, st, state, pr in c.execute(
                "SELECT card, worker, started, pid, st, state, pr FROM routes"
                " ORDER BY worker, card")]


def _one(row, host, host_up, alive):
    w, card, started, pid, st, state, pr, wsince = row
    if state == "running":
        if host and host_up(host) is not True:
            return "unknown", started
        return ("working" if not pid or alive(pid, st) else "orphan"), started
    if state == "review":
        return ("waiting-review", wsince) if wsince is not None else ("waiting-ci", started)
    return "unknown", started


def assignment(c, hosts=None, host_up=None, alive=None, hb=None, now=None, workers=()):
    """[(worker, card, state, since)], one per worker, sorted by worker.
    A worker with no row has card None and since None. `workers` adds
    names to show (workers in the heartbeat are always shown)."""
    hosts = hosts or {}
    host_up = host_up or (lambda h: None)  # cannot ask: unknown, not stopped
    alive = alive or proc_alive
    hb = heartbeat() if hb is None else hb
    now = int(time.time() if now is None else now)
    best = {}
    for row in _rows(c):
        s, since = _one(row, hosts.get(row[0]), host_up, alive)
        cur = best.get(row[0])
        if cur is None or (cur[2] != "working" and row[5] == "running"):
            best[row[0]] = (row[0], row[1], s, since)
    for w in sorted(set(hb) | set(workers)):
        if w in best:
            continue
        if limit_until(w) > now:
            s = "paused"
        else:
            s = HEARTBEAT.get(hb.get(w, ""), "unknown")
        best[w] = (w, None, s, None)
    return [best[w] for w in sorted(best)]


def worker_state(worker, c, **kw):
    for w, _card, s, _since in assignment(c, workers=(worker,), **kw):
        if w == worker:
            return s
    return "unknown"


def line(row, now):
    """One line, at most 38 columns: 'worker #card state age'."""
    w, card, s, since = row
    age = ""
    if since:
        m = max(0, (now - since) // 60)
        age = " %dh" % (m // 60) if m >= 60 else " %dm" % m
    return ("%s %s %s%s" % (w[:10], "#%d" % card if card else "-", s, age))[:38]


def main(argv=None):
    hosts = dict(x.split("=", 1) for x in os.environ.get("ASSIGN_HOSTS", "").split(",") if "=" in x)
    try:
        c = connect()
        rows = assignment(c, hosts=hosts)
    except sqlite3.Error as e:
        print("assignment: no routes.db (%s)" % e, file=sys.stderr)
        return 1
    now = int(time.time())
    for r in rows:
        print(line(r, now))
    return 0


if __name__ == "__main__":
    sys.exit(main())
