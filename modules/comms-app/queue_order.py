"""queue_order.py: the saved order of the Queued cards (#542).

The user drags queued cards in the todo app; the order is saved as a
JSON list of card numbers (top to bottom) in STATE/queue-order.json.
The app list and the router both sort with sort_cards(), so work
starts in the order shown on screen. Cards not in the list (new ones)
come after the saved ones, in their normal order, i.e. at the bottom.
Stdlib only.
"""
import json, os, tempfile

FILE = "queue-order.json"


def path(state_dir):
    return os.path.join(state_dir, FILE)


def load(state_dir):
    """The saved list of ints; a missing or damaged file -> []."""
    try:
        with open(path(state_dir), encoding="utf-8") as f:
            v = json.load(f)
    except (OSError, ValueError):
        return []
    if not isinstance(v, list):
        return []
    return [n for n in dict.fromkeys(v) if isinstance(n, int) and not isinstance(n, bool)]


def save(state_dir, order):
    """Atomic write (temp file + rename), so a reader never sees half."""
    os.makedirs(state_dir, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=state_dir, prefix=FILE + ".")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(order, f)
    os.replace(tmp, path(state_dir))


def sort_cards(cards, order, number=lambda c: c, fallback=None, group=None):
    """Sort key (group, saved rank, fallback order). Priority (group)
    always wins: a drag only reorders inside one group. Saved cards
    come first inside their group, in saved order; the others after
    them in their existing order (stable), or by fallback(card)."""
    rank = {n: i for i, n in enumerate(order)}
    base = list(cards)
    if fallback:
        base.sort(key=fallback)
    return sorted(base, key=lambda c: ((group(c) if group else 0),
                                       rank.get(number(c), len(rank))))


def move(shown, n, before, group=None):
    """New order after card n is dropped just above card `before`
    in `shown` (queued card numbers, top to bottom, as on screen);
    before = 0 means the end (of n's group, if group(number) is given).
    Unknown card, a drop on the same spot, or a drop above a card of
    another group -> None (nothing to save)."""
    if n not in shown or n == before or (before and before not in shown):
        return None
    if group and before and group(before) != group(n):
        return None
    rest = [x for x in shown if x != n]
    if before:
        at = rest.index(before)
    else:
        same = [k for k, x in enumerate(rest) if not group or group(x) == group(n)]
        at = same[-1] + 1 if same else len(rest)
    out = rest[:at] + [n] + rest[at:]
    return None if out == shown else out
