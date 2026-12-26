"""One tick of the builds shadow (#2164, part of #1728; plan 5-14).

tick(...) does nothing unless the switch for "builds" reads `shadow`.
In shadow it:
  1. asks the hub for the ready tasks and orders them like the dispatcher
     (limiter.order): that is the would-start set. DECISIONS ONLY: this
     module never imports dispatch.py and never starts a run.
  2. reads what the router started from its heartbeat file (read-only):
     the "routes" rows in state running.
  3. calls builds_shadow.compare_tick and writes each ledger row to the hub
     journal once (key shadow-builds-TICK-CARD; TICK = the heartbeat time,
     so a repeat tick on the same heartbeat adds nothing).
Writes nothing to the board, GitHub or the router files.
Facts per task (#2173), from what the hub really holds:
  card = payload.board_card (modules/sync/taskcard.py), the key import_board writes;
  labels, pr = the payload overlaid by board.update journal entries
    (follow.overlay, the newest entry wins);
  blocked = "blocked" in labels; a card is listed only if taskcard.builder_skip(labels)
    is None (worker-ok, not blocked or manager: what dispatch.py starts, #3337); open_pr = the card has a PR (pr set);
  own_pr_waiting = the card is in the heartbeat "review" list (the router's own
    "worker PR waits for review" list, Router.waiting).
GUESSED: P0..P3 map to 4..1 for limiter.order (null and unknown words rank 0); the router start window (RUN_WINDOW) and that a PR on the card is
open (the hub keeps no PR state; a merged PR clears pr only when the board does).
A card the router already runs is the router's start, not a second one,
so live_router_run is not set here.
"""
import importlib.util
import datetime
import glob
import json
import os
import re

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, *parts):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, *parts))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


shadow = _load("builds_shadow", "builds_shadow.py")
ledger = shadow.ledger
cutover = _load("cutover", "..", "cutover", "cutover.py")
limiter = _load("limiter", "..", "runner", "limiter.py")
taskcard = _load("taskcard", "..", "sync", "taskcard.py")
follow = _load("follow", "..", "ingest", "follow.py")

# tools/as-worker step log, one file per worker (STATE/as-WORKER.log), lines
# ISO-TIME<TAB>route-CARD<TAB>start<TAB>COMMAND (#2025). A run that started and
# ended between two heartbeats shows only here.
START_RX = re.compile(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d{4})\troute-(\d+)\tstart\t")
RUN_WINDOW = 600  # seconds before the heartbeat that still count (guess: the tick gap)
LOG_TAIL = 65536


def log_starts(log_dir, until, window=RUN_WINDOW):
    """Card ids with a route-CARD start line in log_dir/as-*.log between until-window and until."""
    out = []
    for p in sorted(glob.glob(os.path.join(log_dir, "as-*.log"))):
        try:
            with open(p, "rb") as f:
                f.seek(0, 2)
                f.seek(max(0, f.tell() - LOG_TAIL))
                lines = f.read().decode("utf-8", "replace").splitlines()
        except OSError:
            continue
        for ln in lines:
            m = START_RX.match(ln)
            if not m:
                continue
            try:
                t = datetime.datetime.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S%z").timestamp()
            except ValueError:
                continue
            if until - window <= t <= until:
                out.append(int(m.group(2)))
    return out


def read_heartbeat(path):
    """(tick id, [card ids the router started], {cards waiting for review}); (None, [], set())
    if unreadable. Started = "routes" rows in state running plus the as-worker start lines
    just before the heartbeat (a run that began and ended between ticks)."""
    try:
        with open(path) as f:
            hb = json.load(f)
        started = [int(r["card"]) for r in hb.get("routes") or [] if r.get("state") == "running"]
        review = {int(r["card"]) for r in hb.get("review") or [] if isinstance(r, dict)}
        tick_id = hb.get("time")
        d = os.environ.get("ROUTE_AS_WORKER_LOG_DIR") or os.path.dirname(os.path.abspath(path))
        if isinstance(tick_id, int):
            started += [c for c in log_starts(d, tick_id) if c not in started]
        return tick_id, started, review
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        return None, [], set()


PRIO_RANK = {"P0": 4, "P1": 3, "P2": 2, "P3": 1}


def prio_num(p):
    """The board writes P0..P3 (P0 first) or null; limiter.order wants an int, bigger first."""
    if isinstance(p, int) and not isinstance(p, bool):
        return p
    return PRIO_RANK.get(p, 0)


def would_start(tasks, entries=None, review=()):
    """(card ids in pick order, {card: facts}) from hub ready tasks.
    entries(task_id) -> journal entries of the task (None: payload only).
    The priority is read the same fresh way (a board.update can change it)."""
    seen, facts = [], {}
    for t in tasks:
        if t.get("hold") and t["hold"] != "imported":
            continue  # held (#2267): the dispatcher never starts it; "imported" only marks router-owned cards
        cid = taskcard.card_of(t.get("payload"))
        if cid is None:
            continue
        v = follow.overlay(dict(t, title=t.get("title") or ""), entries(t["id"]) if entries else ())
        labels = list(v.get("labels") or ())
        facts[cid] = {"id": cid, "labels": labels, "blocked": "blocked" in labels,
                      "open_pr": bool(v.get("pr")), "own_pr_waiting": cid in review}
        why = taskcard.builder_skip(labels)
        if why:  # #3337: the dispatcher skips it; a router start of it shows as differs
            facts[cid]["reason"] = "not a builder task: " + why
            continue
        seen.append(dict(t, payload=dict(t.get("payload") or {}, priority=prio_num(v.get("priority")))))
    ids = [taskcard.card_of(t["payload"]) for t in limiter.order(seen)]
    return ids, facts


def tick(hub, heartbeat_path, now, free_slots, state=None, frozen=()):
    """Returns the new ledger rows ([] when the switch is not shadow)."""
    if cutover.get(shadow.PAIR, state) != "shadow":
        return []
    tick_id, started, review = read_heartbeat(heartbeat_path)
    if tick_id is None:
        return []  # no router verdict to compare against
    st, body = hub.get("/tasks?state=ready")
    if st != 200:
        raise RuntimeError("hub refused the task list: %s" % st)
    def entries(task_id):
        st, j = hub.get("/journal?task=%s" % task_id)
        if st != 200:
            raise RuntimeError("hub refused the journal of %s: %s" % (task_id, st))
        return j.get("entries") or []
    ids, facts = would_start(body.get("tasks") or [], entries, review)
    rows = shadow.compare_tick(ids, started, facts, free_slots, now, frozen)
    for r in rows:
        card = r["key"].split(":", 1)[1]
        st, _ = hub.post("/journal", ledger.to_journal(r),
                         key="shadow-builds-%s-%s" % (tick_id, card))
        if st not in (200, 201):
            raise RuntimeError("hub refused the ledger row: %s" % st)
    return rows


def free_slots_now(state_dir):
    """Slots in slots.json minus runs alive now (read only)."""
    cfg = limiter.read_slots() or {"slots": []}
    return max(0, len(cfg["slots"]) - limiter.live_runs(state_dir))


def main():
    import time
    state = cutover.state_dir()
    if cutover.get(shadow.PAIR, state) != "shadow":
        return 0
    hub = _load("replies_live", "replies_live.py").HubClient(os.environ["HUB_SOCKET"])
    hb = os.environ.get("ROUTE_HEARTBEAT") or os.path.join(state, "router-heartbeat.json")
    rd = os.environ.get("RUNNER_STATE") or limiter.default_state_dir()
    rows = tick(hub, hb, int(time.time()), free_slots_now(rd), state)
    print("builds tick: %d ledger rows" % len(rows))
    return 0


if __name__ == "__main__":
    import sys
    sys.exit(main())
