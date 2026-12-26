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
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token and socket (#2649)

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
                  headers={"X-Agent-Token": client_env.token(), "Content-Type": "application/json"})
        return c.getresponse().status == 201
    except (OSError, http.client.HTTPException, client_env.ClientEnvError):
        return False
    finally:
        c.close()


def set_word(pair, word, state=None, sock=None):
    """Write the switch atomically (temp file + rename), then journal it.
    Returns "journal" if the hub took the entry, else "spool" (a line in cutover/spool.jsonl).
    The switch is written first: a hub outage never blocks a switch-back.
    Socket: sock, else CUTOVER_HUB_SOCKET, else client_env.socket_path().
    Spooled lines go to the hub first, in order; each one taken leaves the spool (#2649)."""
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
    return _deliver(d, entry, sock)


def _deliver(d, entry, sock=None):
    """Send ENTRY to the hub, spooled lines first; "journal" or "spool" (see set_word)."""
    sock = sock or os.environ.get("CUTOVER_HUB_SOCKET") or client_env.socket_path()
    path = os.path.join(d, SPOOL)
    tried = not os.path.exists(path)  # no spool: nothing to send first
    if tried and _journal(sock, entry):
        return "journal"
    with open(path, "a+") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        f.seek(0)
        old = f.read().splitlines()
        keep, up = [], True
        for line in old:
            if up:
                try:
                    if _journal(sock, json.loads(line)):
                        continue
                    up = False
                except ValueError:
                    pass  # a broken line stays for a person to read; it never blocks the rest
            keep.append(line)
        if up and not tried and _journal(sock, entry):
            how = "journal"
        else:
            keep.append(json.dumps(entry, sort_keys=True))
            how = "spool"
        if keep != old:
            f.seek(0)
            f.truncate()
            f.write("".join(k + "\n" for k in keep))
    return how  # an empty spool file stays: unlinking it could lose a racing append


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
    if ok:  # #3304: the hub journal holds every break-glass use
        try:
            _deliver(_dir(state), {"task": "cutover:" + pair, "type": "break_glass",
                                   "body": {"pair": pair, "who": who, "what": what,
                                            "at": int(time.time())}})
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


def release_builds(held, free_slots, state=None, record=True):
    """#1924 (Phase 5 step 16): ids of held `imported` cards to release now.
    Each id returned is recorded in cutover/builds-released.json and never
    returned again until rehold_builds, so a rerun cannot release a card twice.
    HELD: [{"id", "priority" (0 = P0, lower first), "hold", "live_router_run",
    "open_pr"}]. Only when builds is new/retired, hold is "imported", and the
    card has no live router run and no open PR. At most FREE_SLOTS ids, in
    (priority, id) order. The caller removes the hold from each id.
    record=False (#1944): pick only; release_pass records each id itself,
    after the hub confirms the clear."""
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
    if ids and record:
        _save_released(done | set(ids), state)
    return ids


def rehold_builds(held_now, state=None, record=True):
    """Switching builds back to old: ids to hold again with `imported`
    (released earlier and not held now; a card already held is skipped, so
    nothing is held twice). Clears the record, so a later `new` releases anew.
    Does nothing while builds is still new/retired. HELD_NOW: ids held now."""
    if is_new("builds", state):
        return []
    now = set(held_now)
    ids = [i for i in _released(state) if i not in now]
    if record:
        _save_released([], state)
    return ids


# --- #1944: the hub side of the release (tools/cutover builds new|old,
# tools/cutover release-pass SLOTS). Ids are board card numbers
# (payload.board_card, set by modules/ingest/import_board.py).
HOLD = "imported"


def _hub(sock, method, path, body=None):
    """(status, parsed JSON or None); (0, None) if the hub is unreachable."""
    class C(http.client.HTTPConnection):
        def connect(c):
            c.sock = socket.socket(socket.AF_UNIX)
            c.sock.settimeout(10)
            c.sock.connect(sock)
    c = C("localhost")
    try:
        c.request(method, path, body=None if body is None else json.dumps(body),
                  headers={"X-Agent-Token": client_env.token(), "Content-Type": "application/json"})
        r = c.getresponse()
        raw = r.read()
        try:
            return r.status, json.loads(raw) if raw else None
        except ValueError:
            return r.status, None
    except (OSError, client_env.ClientEnvError):
        return 0, None
    finally:
        c.close()


def _prio(v):
    """0 = P0. An int stays; "P2" or "2" -> 2; anything else last (9)."""
    if isinstance(v, int) and not isinstance(v, bool):
        return v
    s = str(v or "").strip().upper().lstrip("P")
    return int(s) if s.isdigit() else 9


def _tasks(sock):
    """{card: task} for every hub task with a board card. OSError on a hub error."""
    st, out = _hub(sock, "GET", "/tasks")
    if st != 200 or not isinstance(out, dict):
        raise OSError("hub GET /tasks: status %s" % st)
    by_card = {}
    for t in out.get("tasks", []):
        n = (t.get("payload") or {}).get("board_card")
        if isinstance(n, int):
            by_card[n] = t
    return by_card


def _set_hold(sock, tid, hold):
    """True only when the hub answered 200 and the task shows the new hold."""
    st, t = _hub(sock, "POST", "/tasks/%s/hold" % tid, {"hold": hold} if hold else {})
    return st == 200 and isinstance(t, dict) and t.get("hold") == hold


ASK_HOLDS = ("approval", "user")  # #2250: sync shows these as columns


def clear_ask_hold(sock, card):
    """#2250: a card the user answered goes back to its state column: clear
    its approval/user hold through the hub. True when the task is not held
    for an ask any more; False (retry later) on a hub error or when the card
    has no hub task. Another hold (`imported`) is left alone."""
    t = _tasks(sock).get(card)
    if t is None:
        return False
    if t.get("hold") not in ASK_HOLDS:
        return True
    return _set_hold(sock, t["id"], None)


def release_pass(sock, free_slots, busy, state=None):
    """Release up to FREE_SLOTS held `imported` tasks, priority order.
    BUSY: card numbers with a live router run or an open PR (skipped).
    An id is recorded only after the hub confirms the clear (review nit on
    #1702): a hub error leaves it unrecorded and the task held, so the
    next pass tries it again. Returns (released, failed) card lists."""
    held = {n: t for n, t in _tasks(sock).items() if t.get("hold") == HOLD}
    cards = [{"id": n, "priority": _prio((t.get("payload") or {}).get("priority")),
              "hold": HOLD, "live_router_run": n in busy} for n, t in held.items()]
    released, failed = [], []
    for n in release_builds(cards, free_slots, state, record=False):
        if _set_hold(sock, held[n]["id"], None):
            _save_released(set(_released(state)) | {n}, state)
            released.append(n)
        else:
            failed.append(n)
    return released, failed


def rehold_pass(sock, state=None):
    """builds back to old: hold again (with `imported`) each card released
    earlier and not held now. An id leaves the record only after the hub
    confirms the hold, so old/new/old/new never holds a card twice and a
    hub error is retried on the next pass. Returns (reheld, failed)."""
    if is_new("builds", state):
        return [], []
    by_card = _tasks(sock)
    held = [n for n, t in by_card.items() if t.get("hold") == HOLD]
    reheld, failed = [], []
    for n in rehold_builds(held, state, record=False):
        if n in by_card and _set_hold(sock, by_card[n]["id"], HOLD):
            reheld.append(n)
        elif n not in by_card:
            reheld.append(n)  # no hub task (deleted): nothing to hold, drop it
        else:
            failed.append(n)
    left = set(_released(state)) - set(reheld) - set(held)
    _save_released(left, state)
    return reheld, failed
