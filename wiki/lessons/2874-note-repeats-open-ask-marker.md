# Lesson: a card note must repeat the open ask's marker, and a repeated marker must not move the card (#2874)
Topics: board-and-github workers
<!-- Index: Lesson: a card note repeats the open ask marker (#2874) -->

`secretary say` refuses any comment without an ask marker while the card has an open ask (#177), even with `--no-ask`: it would hide the app's buttons. So the approval queue's notes on #2356, #2367 and #2553 were lost.

Fix: `approval-queue note()` first asks `secretary open-ask OWNER/NAME#N`. If a marker comes back, it goes last in the note and `--no-ask` is dropped. If none comes back, or open-ask fails, the note posts as before.

The marker made the say look like a new ask, so it would also have moved the card to Waiting on user. `secretary say` now reads the open ask (`asked()`) before it inserts its own row, and skips `board_after_ask` when every marker is one of the open ask's. A new marker still moves the card.

Rule: compare against the open ask BEFORE the insert; after it, the new comment is the open ask.
