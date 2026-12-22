#!/usr/bin/env python3
"""Sync shim (#1809, Phase 5 step 15). Stdlib only, a hub client.

usage: shim.py [--socket PATH] [--state DIR] [--board CMD] [--once]

A follower of GET /events. Per task-state change it runs `tools/board move
CARD STATE` once, and does nothing else. Phase 6 replaces it.
- Switch: acts only when pair `builds` is new (cutover.is_new). Not new:
  events are read and skipped, no move, nothing recorded.
- Mapping (hub event -> board column): task.created Queued, lease.released
  Queued, task.claimed Now, task.completed Done (Verify when the task payload
  has "verify": true). The card is payload["card"] of the task; no card, no move.
- Dedupe: `sync-shim.json` in the state dir holds the last event id seen (a
  replay of an old event is skipped) and `moves`, card -> column of the last
  move made. A move to the column a card is already recorded in is skipped.
  The board follower reads `moves` so it never re-imports a move made here.
- A failed board call is not recorded, so the next change of that card retries.
"""
import argparse, http.client, json, os, socket, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "cutover"))
import cutover  # noqa: E402
sys.path.insert(0, HERE)
import taskcard  # noqa: E402

TOKEN = "sync.shim"
PAIR = "builds"
EVENT_STATE = {"task.created": "Queued", "lease.released": "Queued",
               "task.claimed": "Now", "task.completed": "Done"}
DEFAULT_BOARD = os.path.join(ROOT, "tools", "board")


def state_file(state=None):
    return os.path.join(state or cutover.state_dir(), "sync-shim.json")


def load(state=None):
    try:
        with open(state_file(state)) as f:
            d = json.load(f)
        return {"after": int(d.get("after", 0)), "moves": dict(d.get("moves", {}))}
    except (OSError, ValueError, TypeError, AttributeError):
        return {"after": 0, "moves": {}}


def save(rec, state=None):
    p = state_file(state)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    tmp = "%s.%d.tmp" % (p, os.getpid())
    with open(tmp, "w") as f:
        json.dump(rec, f, sort_keys=True)
    os.replace(tmp, p)


def recorded_moves(state=None):
    """card (str) -> column of the shim's last move. The board follower reads this."""
    return load(state)["moves"]


def wanted(ev, task):
    """(card, column) for a hub event, or None when it is not a state change."""
    col = EVENT_STATE.get(ev.get("type"))
    if not col:
        return None
    payload = (task or {}).get("payload") or {}
    card = taskcard.card_of(payload)
    if card is None:
        return None
    if col == "Done" and payload.get("verify") is True:
        col = "Verify"
    return card, col


def board_move(board, card, col):
    r = subprocess.run(board.split() + ["move", str(card), col],
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=120)
    return r.returncode == 0


def process(events, get_task, board_move_fn, is_new_fn, state=None):
    """Handle EVENTS in order. Returns the number of board moves made."""
    rec = load(state)
    made = 0
    for ev in events:
        if ev["id"] <= rec["after"]:
            continue  # replay
        if is_new_fn(PAIR):
            w = wanted(ev, get_task(ev.get("data", {}).get("task_id")))
            if w and rec["moves"].get(str(w[0])) != w[1]:
                if board_move_fn(w[0], w[1]):
                    rec["moves"][str(w[0])] = w[1]
                    made += 1
        rec["after"] = ev["id"]
        save(rec, state)
    return made


class _Conn(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("localhost", timeout=70)
        self._path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(70)
        self.sock.connect(self._path)


def call(sock, path):
    c = _Conn(sock)
    try:
        c.request("GET", path, headers={"X-Agent-Token": os.environ.get("HUB_AGENT_TOKEN", TOKEN)})
        r = c.getresponse()
        raw = r.read()
    except http.client.HTTPException as e:
        raise OSError(str(e))
    finally:
        c.close()
    return r.status, (json.loads(raw) if raw else None)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--socket", default=os.environ.get("HUB_SOCKET"))
    ap.add_argument("--state")
    ap.add_argument("--board", default=os.environ.get("BOARD_TOOL", DEFAULT_BOARD))
    ap.add_argument("--once", action="store_true")
    a = ap.parse_args(argv)
    if not a.socket:
        sys.exit("shim: need --socket or HUB_SOCKET")

    def get_task(tid):
        if not tid:
            return None
        st, out = call(a.socket, "/tasks/%s" % tid)
        return out if st == 200 else None

    while True:
        try:
            after = load(a.state)["after"]
            st, out = call(a.socket, "/events?after=%d&wait=%d" % (after, 0 if a.once else 30))
            if st == 200:
                process(out["events"], get_task, lambda c, col: board_move(a.board, c, col),
                        lambda p: cutover.is_new(p, a.state), a.state)
        except (OSError, ValueError, subprocess.SubprocessError) as e:
            print("sync-shim: %s" % e, file=sys.stderr, flush=True)
            if a.once:
                return 1
            time.sleep(5)
        if a.once:
            return 0


if __name__ == "__main__":
    sys.exit(main())
