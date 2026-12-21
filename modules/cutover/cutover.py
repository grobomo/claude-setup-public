#!/usr/bin/env python3
"""cutover.py: the per-pair cut-over switch (#1799, Phase 5 step 1).
Plan: wiki/plans/rebuild-phase-5.md, "The cut-over switch".
One flat file per pair: $STATE/cutover/PAIR holds old, shadow, new or retired.
Missing, empty or unknown reads as old (fail to what works today).
is_new(pair) is true for new and retired. Stdlib only; no hub needed to read.
Python: import cutover; cutover.is_new("replies"). Shell: tools/cutover is-new replies."""
import fcntl
import http.client
import json
import os
import socket
import time

PAIRS = ("replies", "review", "builds", "board")
WORDS = ("old", "shadow", "new", "retired")
SPOOL = "spool.jsonl"


def state_dir():
    """$STATE is the manager account's state dir; CUTOVER_STATE overrides (tests)."""
    d = os.environ.get("CUTOVER_STATE") or os.environ.get("STATE")
    if not d:
        base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
        d = os.path.join(base, "claude")
    return d


def _dir(state=None):
    return os.path.join(state or state_dir(), "cutover")


def _check_pair(pair):
    if pair not in PAIRS:
        raise ValueError("unknown pair %r (use one of %s)" % (pair, ", ".join(PAIRS)))


def get(pair, state=None):
    """The word for PAIR. Anything unreadable or unknown is 'old'."""
    _check_pair(pair)
    try:
        with open(os.path.join(_dir(state), pair)) as f:
            word = f.read().strip()
    except OSError:
        return "old"
    return word if word in WORDS else "old"


def is_new(pair, state=None):
    return get(pair, state) in ("new", "retired")


def _journal(sock, entry):
    class C(http.client.HTTPConnection):
        def connect(c):
            c.sock = socket.socket(socket.AF_UNIX)
            c.sock.settimeout(5)
            c.sock.connect(sock)
    c = C("localhost")
    try:
        c.request("POST", "/journal", body=json.dumps(entry),
                  headers={"X-Agent-Token": "cutover", "Content-Type": "application/json"})
        return c.getresponse().status == 201
    except OSError:
        return False
    finally:
        c.close()


def set_word(pair, word, state=None, sock=None):
    """Write the switch atomically (temp file + rename), then journal it.
    Returns "journal" if the hub took the entry, else "spool" (a line in cutover/spool.jsonl).
    The switch is written first: a hub outage never blocks a switch-back."""
    _check_pair(pair)
    if word not in WORDS:
        raise ValueError("unknown word %r (use one of %s)" % (word, ", ".join(WORDS)))
    d = _dir(state)
    os.makedirs(d, mode=0o700, exist_ok=True)
    prev = get(pair, state)
    tmp = os.path.join(d, ".%s.%d.tmp" % (pair, os.getpid()))
    with open(tmp, "w") as f:
        f.write(word + "\n")
        f.flush()
        os.fsync(f.fileno())
    os.rename(tmp, os.path.join(d, pair))
    entry = {"task": "cutover:" + pair, "type": "cutover",
             "body": {"pair": pair, "from": prev, "to": word, "at": int(time.time())}}
    sock = sock or os.environ.get("CUTOVER_HUB_SOCKET")
    if sock and _journal(sock, entry):
        return "journal"
    with open(os.path.join(d, SPOOL), "a") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        f.write(json.dumps(entry, sort_keys=True) + "\n")
    return "spool"


def guard(pair, who, what, state=None):
    """#1835 (Phase 6 step 3a): may WHO do WHAT (a column or label write)?
    Not new: True, no log (old behavior). New: BREAK_GLASS=1 -> True, logged
    "break-glass"; else False, logged "skipped". Log: cutover/guard.log."""
    if not is_new(pair, state):
        return True
    ok = os.environ.get("BREAK_GLASS") == "1"
    try:
        d = _dir(state)
        os.makedirs(d, mode=0o700, exist_ok=True)
        with open(os.path.join(d, "guard.log"), "a") as f:
            f.write("%d %s %s %s %s\n" % (time.time(), pair, who, what,
                                          "break-glass" if ok else "skipped"))
    except OSError:
        pass
    return ok


RELEASED = "builds-released.json"


def _released(state=None):
    try:
        with open(os.path.join(_dir(state), RELEASED)) as f:
            return [int(x) for x in json.load(f)]
    except (OSError, ValueError, TypeError):
        return []


def _save_released(ids, state=None):
    d = _dir(state)
    os.makedirs(d, mode=0o700, exist_ok=True)
    tmp = os.path.join(d, ".%s.%d.tmp" % (RELEASED, os.getpid()))
    with open(tmp, "w") as f:
        json.dump(sorted(ids), f)
        f.flush()
        os.fsync(f.fileno())
    os.rename(tmp, os.path.join(d, RELEASED))


def release_builds(held, free_slots, state=None):
    """#1924 (Phase 5 step 16): ids of held `imported` cards to release now.
    Each id returned is recorded in cutover/builds-released.json and never
    returned again until rehold_builds, so a rerun cannot release a card twice.
    HELD: [{"id", "priority" (0 = P0, lower first), "hold", "live_router_run",
    "open_pr"}]. Only when builds is new/retired, hold is "imported", and the
    card has no live router run and no open PR. At most FREE_SLOTS ids, in
    (priority, id) order. The caller removes the hold from each id."""
    if not is_new("builds", state) or free_slots <= 0:
        return []
    done = set(_released(state))
    ok = [c for c in held
          if c.get("hold") == "imported" and c["id"] not in done
          and not c.get("live_router_run") and not c.get("open_pr")]
    ok.sort(key=lambda c: (c.get("priority", 9), c["id"]))
    ids = []
    for c in ok:
        if len(ids) < free_slots and c["id"] not in ids:
            ids.append(c["id"])
    if ids:
        _save_released(done | set(ids), state)
    return ids


def rehold_builds(held_now, state=None):
    """Switching builds back to old: ids to hold again with `imported`
    (released earlier and not held now; a card already held is skipped, so
    nothing is held twice). Clears the record, so a later `new` releases anew.
    Does nothing while builds is still new/retired. HELD_NOW: ids held now."""
    if is_new("builds", state):
        return []
    now = set(held_now)
    ids = [i for i in _released(state) if i not in now]
    _save_released([], state)
    return ids
