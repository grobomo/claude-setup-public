# Lesson: a parent card and its sub-card must not both be worker-ok (#1208)

#1172 (worker-ok) and its sub-card #1178 were both given to workers, so the same work was built twice (two PRs). The router picks every open worker-ok card, and it cannot tell that one card is the other's child. `board add` now takes worker-ok off #N when the new title ends "(from #N)" (the "(part of #P)" case was already handled, #655).

Check: `bash tests/test_board_add_from_parent.sh`. When you split a card by hand (not through `board add`), take worker-ok off the parent yourself.
