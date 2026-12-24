# Lesson: a merged PR with an open ok|problem ask belongs in Verify, and any user signal can undo it (#2710)
Topics: board-and-github
<!-- Index: Lesson: a merged PR with an open ask stays in Verify (#2710) -->

Card #1906 went Verify -> Now -> Queued after its PR merged. The writer: `tools/board answered` (called by the secretary on any user comment or reaction; it moves any column except Now, Queued, Done to Queued) and the task-line sync that fills Now. Neither looks at an open test ask.

The sweep (sweep-needs-you.py) now puts a Queued card with a merged PR ("#N" in a closed PR title) and an open ok|problem prompt back to Verify, after 2 runs 15 min apart. Now is only listed (`--list-strays`, read-only).

**Lesson:** when a column move is driven by "a human signal", also check whether the card has an open question; the open ask is the truth about where it belongs. A sweep that repairs is simpler than touching each writer.
