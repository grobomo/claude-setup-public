"""queue_order: the user's manual order of Queued cards (#542).

One small file, STATE_DIR/queue-order.json: a JSON list of card
numbers, top to bottom as the app shows the Queued group. The app
writes it (POST /api/queue-order); the app list and the router
(route-cards-to-workers) both sort by it, so "top to bottom on my
screen" is also the order workers take cards.

rank(order) -> {card: position}; a card not listed gets
  len(order), so a new card sits below every ordered one.
sort_key(ranks, n) -> the rank to put first in a sort key.
check(new, queued) -> "" if `new` is a good order, else the reason:
  a list of unique positive ints, every one currently Queued.
  Only Queued cards can be ordered (a Now, Verify or Done card is
  refused, never moved above or among them).
load(state_dir) -> list ([] if missing or unreadable: fail soft,
  the old priority order then applies).
save(state_dir, order) -> writes atomically (temp file + rename).
"""
import json
import os

MAX = 500


def rank(order):
    return {n: i for i, n in enumerate(order)}


def sort_key(ranks, n):
    return ranks.get(n, len(ranks))


def check(new, queued):
    if not isinstance(new, list) or not 0 < len(new) <= MAX:
        return "order must be a list of 1-%d cards" % MAX
    if any(type(n) is not int or n <= 0 for n in new):
        return "cards must be positive integers"
    if len(set(new)) != len(new):
        return "a card is listed twice"
    bad = [n for n in new if n not in set(queued)]
    if bad:
        return "not in Queued: #%d" % bad[0]
    return ""


def load(state_dir):
    try:
        with open(os.path.join(state_dir, "queue-order.json"), encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError):
        return []
    if not isinstance(d, list):
        return []
    return [n for n in d if type(n) is int and n > 0][:MAX]


def save(state_dir, order):
    os.makedirs(state_dir, exist_ok=True)
    p = os.path.join(state_dir, "queue-order.json")
    t = "%s.%d.tmp" % (p, os.getpid())
    with open(t, "w", encoding="utf-8") as f:
        json.dump(order, f)
    os.replace(t, p)
