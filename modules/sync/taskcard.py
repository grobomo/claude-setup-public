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
