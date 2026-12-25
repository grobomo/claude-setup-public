"""One tick of the planner shadow (#2166, part of #1728; plan 5-14).

tick(...) does nothing unless the switch for "builds" reads `shadow`.
In shadow it:
  1. reads the planner brief (modules/runner/roles/planner.json, read only).
  2. takes the titles the new planner WOULD file (a JSON list of strings,
     written by a no-write planner pass; the tick never runs the planner).
  3. lists the cards the old planner filed in the window (read-only board
     listing: board.filed() -> [{"title", "created" epoch}]).
  4. matches them by title (planner_shadow.compare_plan) and writes each
     ledger row to the hub journal once (key shadow-planner-TITLEHASH,
     TITLEHASH = hash of the normalised title, so a repeat adds nothing).
A would-file that is missing, unreadable, not a list or over 2 h old
writes one invalid row a day (planner_inputs.skip_post), so the gate
stays closed; every skip line goes to stderr (#3075).
Files no card and makes no GitHub write: the board object only needs a
read method.
Env (main): HUB_SOCKET, PLANNER_WOULD_FILE (JSON list file),
PLANNER_FILED_CMD (prints the board listing as JSON; read-only).
"""
import hashlib
import importlib.util
import json
import os
import subprocess
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
ROLE = os.path.join(_HERE, "..", "runner", "roles", "planner.json")
WOULD_MAX_AGE = 2 * 3600  # an older would-file is stale: invalid row
WINDOW = 24 * 3600  # filed cards older than this are not looked at


def _load(name, *parts):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, *parts))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


shadow = _load("planner_shadow", "planner_shadow.py")
ledger = shadow.ledger
cutover = _load("cutover", "..", "cutover", "cutover.py")


def brief_ok(path=ROLE):
    """True if the planner brief is readable and is the planner role."""
    try:
        with open(path) as f:
            return json.load(f).get("role") == "planner"
    except (OSError, ValueError, AttributeError):
        return False


def title_hash(title):
    return hashlib.sha1(shadow.norm_title(title).encode()).hexdigest()[:16]


def tick(hub, board, would_file, now, state=None, role=ROLE):
    """Returns the new ledger rows ([] when the switch is not shadow)."""
    if cutover.get(shadow.PAIR, state) != "shadow":
        return []
    if not brief_ok(role):
        return []
    filed = [c["title"] for c in board.filed() if now - int(c.get("created", now)) <= WINDOW]
    rows = shadow.compare_plan(list(would_file), filed, now)
    for r in rows:
        st, _ = hub.post("/journal", ledger.to_journal(r),
                         key="shadow-planner-" + title_hash(r["key"].split(":", 1)[1]))
        if st not in (200, 201):
            raise RuntimeError("hub refused the ledger row: %s" % st)
    return rows


class CmdBoard:
    """Read-only listing: runs PLANNER_FILED_CMD, JSON list on stdout."""
    def __init__(self, cmd):
        self.cmd = cmd

    def filed(self):
        r = subprocess.run([self.cmd], capture_output=True, text=True, timeout=120)
        if r.returncode != 0:
            raise RuntimeError("board listing failed: %s" % r.returncode)
        return json.loads(r.stdout or "[]")


def main():
    import time
    state = cutover.state_dir()
    if cutover.get(shadow.PAIR, state) != "shadow":
        return 0
    def say(msg):
        print("planner tick: " + msg, file=sys.stderr)

    cmd, wf = os.environ.get("PLANNER_FILED_CMD"), os.environ.get("PLANNER_WOULD_FILE")
    if not cmd or not wf:
        say("PLANNER_FILED_CMD or PLANNER_WOULD_FILE unset, skipped")
        return 0
    now = int(time.time())
    why = None
    try:
        age = now - os.path.getmtime(wf)
        with open(wf) as f:
            would = json.load(f)
        if not isinstance(would, list):
            why = "would-file is not a list"
        elif age > WOULD_MAX_AGE:
            why = "would-file is %d s old (max %d)" % (age, WOULD_MAX_AGE)
    except (OSError, ValueError):
        why = "would-file missing or unreadable"
    if why:
        say(why + ": journal row class invalid")
        hub = _load("replies_live", "replies_live.py").HubClient(os.environ["HUB_SOCKET"])
        _load("planner_inputs", "planner_inputs.py").skip_post(hub, ["would-file"], now)
        return 0
    hub = _load("replies_live", "replies_live.py").HubClient(os.environ["HUB_SOCKET"])
    rows = tick(hub, CmdBoard(cmd), would, now, state)
    print("planner tick: %d ledger rows" % len(rows))
    return 0


if __name__ == "__main__":
    import sys
    sys.exit(main())
