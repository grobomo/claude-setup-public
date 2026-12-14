# Lesson: build a derived line from the source of truth in one shared function, not per code path (#423)

The board snapshot line ends in tags ({owner} {worker-ok} {blocked}) that mirror GitHub labels and the Agent field. `list` built them from GitHub; every other writer (move, focus, block) patched the old line by hand, and each patch remembered a different subset: one kept {worker-ok}, one dropped {blocked} on purpose, one stripped {owner}. Each fix (#297, #347, #358, #410) was right for its own path and the sum was wrong: a blocked, owned card lost both tags on a move, and the Stop hook handed it back to the manager.

Fix: one function (`snap_tags`) turns the card's labels and Agent into tags; `list` and `snapshot_set` both call it, and the writers that move cards fetch the labels first. Where no fresh data exists, keep the old tags rather than guess.

Rule: when several code paths write the same derived value, give them one builder fed by the truth. A fallback should keep the last known value, not invent a new one.

Check: grep for every writer of the value; each one calls the shared builder or keeps the old value unchanged.
