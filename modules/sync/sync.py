#!/usr/bin/env python3
"""Sync core (#1829, Phase 6 step 2). Stdlib only, pure logic.

The only writer of board columns and labels (wiki/howto/board-field-owners.md).
One direction: hub state -> board. It never changes the hub.

- want(task) -> (card, column, labels) or None. Column from task state
  (ready Queued, claimed Now, done Done or Verify when payload.verify).
  A hold "approval" -> Pending approval, "user" -> Waiting on user (#2250).
  Labels from payload flags: blocked, manager. Only OWNED labels are managed;
  any other label on the card is left alone.
- reconcile(tasks, read, write) reads each card, diffs, and writes only the
  difference. A board that already matches gets no write, so a replay of the
  same state writes nothing (idempotent). A failed write is retried up to
  RETRIES times in the same pass; if it still fails the card is listed in
  `failed` and the next pass retries it (nothing is remembered as done).
- read(card) -> {"column": str, "labels": iterable}; write(card, column,
  add, remove) -> True on success (column None: leave the column alone).
"""
import importlib.util
import os

_s = importlib.util.spec_from_file_location(
    "taskcard", os.path.join(os.path.dirname(os.path.abspath(__file__)), "taskcard.py"))
taskcard = importlib.util.module_from_spec(_s)
_s.loader.exec_module(taskcard)

STATE_COLUMN = {"ready": "Queued", "claimed": "Now", "done": "Done"}
# #2250: a task hold shows as a column (the hold beats the state column;
# any other hold, e.g. "imported", leaves the state column alone).
HOLD_COLUMN = {"approval": "Pending approval", "user": "Waiting on user"}
OWNED = ("blocked", "manager")
RETRIES = 3
MASTER_LOG = os.environ.get("SYNC_MASTER_LOG") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "master-log")


def _mlog(kind, card, msg):
    """Best effort master-log line (#2939, part of #1728): part=cards,
    subject=card number. Level 1: the writer drops level 0, and the rules file maps card.moved to 0 itself. Any error is ignored: the log must never stop sync."""
    try:
        import importlib.machinery
        loader = importlib.machinery.SourceFileLoader("master_log", MASTER_LOG)
        spec = importlib.util.spec_from_loader("master_log", loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
        mod.add("cards", kind, 1, str(card), msg)
    except (Exception, SystemExit):  # a broken tool may sys.exit on load
        pass


def want(task):
    """(card, column, labels frozenset) for a hub task, or None."""
    payload = (task or {}).get("payload") or {}
    card = taskcard.card_of(payload)
    if card is None:
        return None
    col = STATE_COLUMN.get((task or {}).get("state"))
    if not col:
        return None
    if col == "Done" and payload.get("verify") is True:
        col = "Verify"
    if (task or {}).get("hold") in HOLD_COLUMN and col != "Done":
        col = HOLD_COLUMN[task["hold"]]
    labels = frozenset(n for n in OWNED if payload.get(n) is True)
    return card, col, labels


def diff(wanted, have):
    """(column or None, labels to add, labels to remove); empty = no write."""
    _, col, labels = wanted
    have_labels = frozenset(have.get("labels") or ()) & frozenset(OWNED)
    return (col if have.get("column") != col else None,
            sorted(labels - have_labels), sorted(have_labels - labels))


def reconcile(tasks, read, write, retries=RETRIES):
    """Project TASKS onto the board. Returns {"writes": n, "failed": [cards]}.
    A successful column write logs card.opened (card had no column) or
    card.moved (#2939). Only this live path logs; shadow.compare never does."""
    writes, failed, seen = 0, [], set()
    for task in tasks:
        w = want(task)
        if not w or w[0] in seen:
            continue
        seen.add(w[0])
        try:
            have = read(w[0])
            col, add, rem = diff(w, have)
        except Exception:  # unreadable card: retried next pass
            failed.append(w[0])
            continue
        if col is None and not add and not rem:
            continue
        for _ in range(max(1, retries)):
            try:
                ok = write(w[0], col, add, rem)
            except Exception:
                ok = False
            if ok:
                writes += 1
                if col is not None:
                    old = have.get("column")
                    if old:
                        _mlog("card.moved", w[0], "%s -> %s" % (old, col))
                    else:
                        _mlog("card.opened", w[0], "opened in " + col)
                break
        else:
            failed.append(w[0])
    return {"writes": writes, "failed": failed}
