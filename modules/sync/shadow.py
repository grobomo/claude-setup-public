"""Sync shadow (#1836, Phase 6 step 3b, part of #1728). Pure, no I/O.

Compares what sync.py WOULD write for a card with what the old writers
DID write. One Phase 5 ledger row per card (pair "board", key "card:N",
modules/phase5/ledger.py classes).

Outcomes: {"kind": "write", "column": C or None, "add": [...], "remove": [...]}
  match    both wrote the same column and labels
  differs  both wrote, but not the same
  missing  old wrote, sync would not (the board already matches the hub)
  extra    sync would write, the old writers did not
  unsafe   sync would touch a label it does not own
Only column and the owned labels are compared (sync.OWNED).
"""
import importlib.util
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PAIR = "board"


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


ledger = _load("ledger", os.path.join(HERE, "..", "phase5", "ledger.py"))
sync = _load("sync_core", os.path.join(HERE, "sync.py"))


def _norm(w):
    """Comparable form of a write: column and OWNED labels only."""
    return (w.get("column"), tuple(sorted(set(w.get("add") or ()) & set(sync.OWNED))),
            tuple(sorted(set(w.get("remove") or ()) & set(sync.OWNED))))


def _outcome(w):
    return None if w is None else dict(w, kind="write")


def compare(tasks, read, old_writes, at):
    """Ledger rows. tasks: hub tasks; read(card) -> board state;
    old_writes: {card: {"column", "add", "remove"}} the old writers made."""
    rows, seen = [], set()
    for task in tasks:
        want = sync.want(task)
        if not want or want[0] in seen:
            continue
        seen.add(want[0])
        col, add, rem = sync.diff(want, read(want[0]))
        new = {"kind": "write", "column": col, "add": add, "remove": rem} \
            if (col or add or rem) else None
        rows.append(_row(want[0], old_writes.get(want[0]), new, at))
    for card, old in sorted(old_writes.items()):
        if card not in seen:  # old wrote a card the hub has no task for
            rows.append(_row(card, old, None, at))
    return rows


def _row(card, old, new, at):
    key = "card:%s" % card
    if new is None and old is None:  # nothing on either side: a match
        return ledger.row(PAIR, key, {"kind": "write"}, {"kind": "write"}, at, cls="match")
    if new is not None and (set(new["add"]) | set(new["remove"])) - set(sync.OWNED):
        return ledger.row(PAIR, key, _outcome(old), _outcome(new), at, cls="unsafe")
    if new is None:
        return ledger.row(PAIR, key, _outcome(old), None, at, cls="missing")
    if old is None:
        return ledger.row(PAIR, key, None, _outcome(new), at, cls="extra")
    same = _norm(old) == _norm(new)
    return ledger.row(PAIR, key, _outcome(old), _outcome(new), at,
                      cls="match" if same else "differs")
