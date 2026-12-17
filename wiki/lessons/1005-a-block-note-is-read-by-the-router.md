# Lesson: a block note is read by the router, not only by people (#1005)

I blocked two cards and the router lifted both blocks within two minutes.

Why, twice over:
- Card 559 (a standing card): my note said "holds the one approval ask (#450)". The router reads every "#N" in the newest "Blocked:" note as a blocker. #450 was done, so it unblocked the card. The number was only a citation.
- Card 663: `board block` adds the label at once, but the note goes out through the secretary outbox about 90 s later. The router ran in between, read the OLD note (blocker #660, done) and unblocked. The new note named #831 (still open) but came too late. Fix filed as card 1005.

Rule: in a block note, write "#N" only for real blockers. For a standing card, write no card numbers.

Check: two router ticks after a block, the card still has the `blocked` label (`gh api .../timeline`: no "unlabeled blocked" after it).
