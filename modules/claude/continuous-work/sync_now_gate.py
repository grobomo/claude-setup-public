#!/usr/bin/env python3
"""sync_now_gate: run `board sync-now` only when its inputs changed (#4746).

  sync_now_gate.py BOARD [TIMEOUT_S]

sync-now makes Now follow the task lines, the P0 file and the running routes.
The timers called it every tick (402 an hour). Now it runs when:
  - the fingerprint of those inputs differs from the last successful run, or
  - the last successful run is older than SYNC_GATE_MAX_MIN (default 30; the
    safety net for a missed change), or
  - there is no stamp yet.
It is skipped (exit 0, no gh call) when gh is blocked by the rate limit: the
wrapper would refuse it anyway. Exit: 0 ran fine or skipped; else sync-now's.
Env: STATE_DIR, SYNC_GATE_NOW_CMD (prints the task lines; default
record-claude-status.py --now), SYNC_GATE_FORCE=1 runs it always."""
import hashlib, os, sqlite3, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "tools"))


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "claude-setup")


def blocked():
    try:
        import gh_limit
        return gh_limit.blocked_for() > 0
    except Exception:  # noqa: BLE001 -- no limiter module: not blocked
        return False


def fingerprint():
    cmd = (os.environ.get("SYNC_GATE_NOW_CMD") or "").split() or [
        sys.executable, "-I", os.path.join(HERE, "record-claude-status.py"), "--now"]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=20).stdout
    except (OSError, subprocess.SubprocessError):
        return None  # cannot tell: run sync-now
    try:
        p0 = open(os.path.join(state_dir(), "P0"), encoding="utf-8", errors="replace").read()
    except OSError:
        p0 = ""
    routes = ""
    db = os.environ.get("ROUTE_DB") or os.path.join(state_dir(), "routes.db")
    if os.path.exists(db):
        try:
            c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
            try:
                routes = repr(sorted(c.execute(
                    "SELECT card, worker FROM routes WHERE state='running'").fetchall()))
            finally:
                c.close()
        except sqlite3.Error:
            return None
    return hashlib.sha256("\n".join((out, p0, routes)).encode()).hexdigest()


def main(argv):
    board = argv[1]
    t = argv[2] if len(argv) > 2 else "20"
    stamp = os.path.join(state_dir(), "sync-now-gate.stamp")
    if os.environ.get("SYNC_GATE_FORCE") != "1" and blocked():
        return 0
    fp = fingerprint()
    max_s = float(os.environ.get("SYNC_GATE_MAX_MIN", "30")) * 60
    if fp is not None and os.environ.get("SYNC_GATE_FORCE") != "1":
        try:
            if time.time() - os.path.getmtime(stamp) < max_s and open(stamp).read() == fp:
                return 0  # nothing changed since the last good run
        except OSError:
            pass
    r = subprocess.run(["timeout", "-k", "10", t, board, "sync-now"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if r.returncode == 0 and fp is not None:
        os.makedirs(os.path.dirname(stamp), exist_ok=True)
        with open(stamp + ".tmp", "w") as f:
            f.write(fp)
        os.replace(stamp + ".tmp", stamp)
    return r.returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv))
