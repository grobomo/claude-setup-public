# Lesson: before a tool writes to the board, check tools/board's rules; a card's "move to Now" can clash with them (#1535)
Topics: board-and-github

Card #1535 asked tools/worker-alarm to move stuck PR cards to Now with a manager label. `tools/board --help` says `move N Now` is refused and `sync-now` is the only way cards enter Now (#219), and the board has no plain add-label command. Shipping the write would have bypassed a board rule.

- Read `tools/board --help` before planning any board write.
- When the card and a board rule clash, ship the part that fits (here: a reason and an ESCALATE tag on the alarm line) and leave the write as a manager decision in the PR.
