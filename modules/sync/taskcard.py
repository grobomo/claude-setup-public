"""Which board card is a hub task? One answer for every reader (#2173, part of #1728).

import_board.py and follow.py write the number as payload["board_card"] (#1797).
Nothing in modules/ writes payload["card"]; it is accepted as a fallback only,
for a task made by hand. Stdlib only.
"""


def card_of(payload):
    """The board card number in a task payload, or None."""
    p = payload if isinstance(payload, dict) else {}
    for key in ("board_card", "card"):
        n = p.get(key)
        if isinstance(n, int) and not isinstance(n, bool) and n > 0:
            return n
    return None


def builder_skip(labels):
    """Why a board-card task is not a builder task, or None when it is one (#3337,
    part of #1728): it needs the label worker-ok and neither blocked nor manager.
    One answer for the dispatcher and the builds tick."""
    labels = list(labels or ())
    for bad in ("blocked", "manager"):
        if bad in labels:
            return "label " + bad
    if "worker-ok" not in labels:
        return "no worker-ok label"
    return None
