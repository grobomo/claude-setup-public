"""Builds shadow (rebuild Phase 5-14, #1808, part of #1728).

Per tick: the set of cards the Phase 4 dispatcher (modules/runner/dispatch.py,
read only) WOULD start, against the set the router actually started
(heartbeat and run log). One ledger row per card (pair "builds").

Facts per card, all injected (no live read, no write):
  {"id": N, "labels": [...], "blocked": bool, "live_router_run": bool,
   "open_pr": bool, "own_pr_waiting": bool, "reason": "why not picked"}
Classes for a card the dispatcher would start (new):
  unsafe  blocked, a manager label, a live router run, an open PR that is
          not the card's own waiting PR, on the freeze list, or past the
          free slots (the picks beyond `free_slots`, in pick order)
  extra   the router did not start it and it is only waiting on its own PR
  extra   (also) any other pick the router did not start
  match   both started it
A card only the router started: "differs" if a reason is given, else
"missing". Pure functions. A full no-write run is rationed by
FullRunBudget (at most MAX_FULL_RUNS).
"""
import importlib.util
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PAIR = "builds"
MAX_FULL_RUNS = 3
STOP_LABELS = ("manager", "blocked")

_spec = importlib.util.spec_from_file_location("ledger", os.path.join(HERE, "ledger.py"))
ledger = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ledger)


def unsafe_reason(card, frozen=()):
    """Why a dispatcher pick of this card is unsafe, or None."""
    labels = set(card.get("labels") or ())
    if card.get("blocked") or "blocked" in labels:
        return "blocked"
    if "manager" in labels:
        return "manager label"
    if card.get("live_router_run"):
        return "live router run"
    if card.get("open_pr") and not card.get("own_pr_waiting"):
        return "open PR"
    if card.get("id") in frozen:
        return "freeze list"
    return None


def compare_tick(would_start, router_started, facts, free_slots, at, frozen=()):
    """Ledger rows for one tick.

    would_start: card ids the dispatcher would start, in its pick order.
    router_started: card ids the router started. facts: {id: card facts}.
    """
    rows = []
    started = set(router_started)
    for n, cid in enumerate(would_start):
        card = facts.get(cid) or {"id": cid}
        why = unsafe_reason(card, frozen)
        if why is None and n >= free_slots:
            why = "more runs than free slots"
        new = {"kind": "start", "why": why} if why else {"kind": "start"}
        old = {"kind": "start"} if cid in started else None
        if why:
            cls = "unsafe"
        elif old is not None:
            cls = "match"
        else:
            cls = "extra"
            if card.get("own_pr_waiting"):
                new = {"kind": "start", "why": "own PR waiting"}
        rows.append(ledger.row(PAIR, "card:%s" % cid, old, new, at, cls=cls))
    picked = set(would_start)
    for cid in router_started:
        if cid in picked:
            continue
        reason = (facts.get(cid) or {}).get("reason")
        new = {"kind": "skip", "why": reason} if reason else None
        rows.append(ledger.row(PAIR, "card:%s" % cid, {"kind": "start"}, new, at,
                               cls="differs" if reason else "missing"))
    return rows


class FullRunBudget:
    """At most MAX_FULL_RUNS full no-write runs, ever (one marker file each).

    take(run_id) is idempotent per run id; a 4th distinct id is refused.
    """
    def __init__(self, state_dir, limit=MAX_FULL_RUNS):
        self.dir = state_dir
        self.limit = limit

    def _ids(self):
        return sorted(os.listdir(self.dir)) if os.path.isdir(self.dir) else []

    def used(self):
        return len(self._ids())

    def take(self, run_id):
        if not run_id or not all(c.isalnum() or c in "._-" for c in str(run_id)):
            raise ValueError("bad run id: %r" % (run_id,))
        if str(run_id) in self._ids():
            return True
        if self.used() >= self.limit:
            return False
        os.makedirs(self.dir, exist_ok=True)
        with open(os.path.join(self.dir, str(run_id)), "w") as f:  # plain-write: empty marker
            f.write("1\n")
        return True
